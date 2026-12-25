<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type {
  OrderProfitCostKey,
  OrderProfitCostRateLabels,
  OrderProfitCostStructureLabels,
  OrderProfitListFilterState,
  OrderProfitListSortBy,
  OrderProfitListSortOrder,
  OrderProfitMarginDistributionLabels,
  OrderProfitRankingMetric,
  OrderProfitReportGranularity,
  OrderProfitReportPresetKey,
  OrderProfitTrendLabels,
} from './order-profit-report.logic'
import type {
  OrderProfitReportIssuerOptionsDto,
  OrderProfitReportOrderPageDto,
  OrderProfitReportOrderRowDto,
  OrderProfitReportOverviewDto,
} from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import orderProfitReportsApi from '@/api/modules/order-profit-reports'
import { CHART_SERIES_COLORS } from '@/components/business/QsChart/chart-theme'
import { useAppAuth } from '@/composables/app/auth'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { useDictionaryCatalog } from '@/dictionary-catalog/use-dictionary-catalog'
import SalesOrderCloseoutModal from '@/views/operations/sales-orders/sales-order-closeout-modal.vue'
import OrderProfitChartCard from './components/OrderProfitChartCard.vue'
import OrderProfitFilterBar from './components/OrderProfitFilterBar.vue'
import OrderProfitKpiCards from './components/OrderProfitKpiCards.vue'
import OrderProfitList from './components/OrderProfitList.vue'
import OrderProfitMetricToggle from './components/OrderProfitMetricToggle.vue'
import OrderProfitQualityBar from './components/OrderProfitQualityBar.vue'
import {
  ALL_ISSUERS,
  ALL_SUPPLIERS,
  buildIssuerSelectOptions,
  buildOrderProfitCostRateTrendOption,
  buildOrderProfitCostStructureOption,
  buildOrderProfitHorizontalRankingOption,
  buildOrderProfitMarginDistributionOption,
  buildOrderProfitOrderListQuery,
  buildOrderProfitReportQuery,
  buildOrderProfitSupplierSelectOptions,
  buildOrderProfitTrendOption,
  DEFAULT_ORDER_PROFIT_LIST_FILTER,
  defaultGranularityForPreset,
  formatOrderProfitFull,
  formatOrderProfitPercent,
  ORDER_PROFIT_LIST_PAGE_SIZE,
  ORDER_PROFIT_RANKING_METRICS,
  resolveOrderProfitColors,
  resolveOrderProfitDateRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
  sortOrderProfitIssuerRanking,
} from './order-profit-report.logic'

defineOptions({ name: 'OperationsReportOrderProfitReport' })

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth('sales-orders:read'))
const canOpenCloseout = computed(() => auth('purchase-orders:read'))
const appSettingsStore = useAppSettingsStore()
const currencyCatalog = useCurrencyCatalog()
const supplierCatalog = useDictionaryCatalog('service_provider.supplier')

const chartColors = computed(() => resolveOrderProfitColors(
  CHART_SERIES_COLORS[appSettingsStore.currentColorScheme === 'dark' ? 'dark' : 'light'],
))

const todayKey = resolveShanghaiTodayKey()
const maxDate = parseDate(todayKey)
// 订单从下单到完成结算通常需要 1～2 个月，默认看本年避免本月因无完成单全是 0。
const initialRange = resolvePresetRange('thisYear', todayKey)

const preset = ref<OrderProfitReportPresetKey>('thisYear')
const dateFrom = ref(initialRange.dateFrom)
const dateTo = ref(initialRange.dateTo)
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: parseDate(initialRange.dateFrom),
  end: parseDate(initialRange.dateTo),
})
const granularity = ref<OrderProfitReportGranularity>(defaultGranularityForPreset('thisYear'))
const issuerSelectValue = ref<string>(ALL_ISSUERS)
const issuerOptions = ref<OrderProfitReportIssuerOptionsDto | null>(null)
const supplierSelectValue = ref<string>(ALL_SUPPLIERS)
const overview = ref<OrderProfitReportOverviewDto | null>(null)
const overviewLoading = ref(false)
const overviewError = ref<string | null>(null)

const ordersPage = ref<OrderProfitReportOrderPageDto | null>(null)
const ordersLoading = ref(false)
const ordersError = ref<string | null>(null)
const page = ref(1)
const sortBy = ref<OrderProfitListSortBy>('orderDate')
const sortOrder = ref<OrderProfitListSortOrder>('desc')
const listFilter = ref<OrderProfitListFilterState>(DEFAULT_ORDER_PROFIT_LIST_FILTER)
const listKeyword = ref('')

const closeoutVisible = ref(false)
const closeoutTarget = shallowRef<{
  readonly id: string
  readonly orderNo: string
  readonly customerName: string
  readonly currencyCode: string
} | null>(null)

const issuerRankingMetric = ref<OrderProfitRankingMetric>('grossProfitCny')

let overviewController: AbortController | null = null
let ordersController: AbortController | null = null
let issuerOptionsController: AbortController | null = null

const canSelectIssuer = computed(() => (
  overview.value?.meta.canSelectIssuer === true
  && issuerOptions.value?.canSelectIssuer === true
))
const issuerSelectOptions = computed(() =>
  buildIssuerSelectOptions(issuerOptions.value?.items ?? []))
const supplierSelectOptions = computed(() =>
  buildOrderProfitSupplierSelectOptions(supplierCatalog.catalog.value?.items ?? []))

const overviewGranularity = computed<OrderProfitReportGranularity>(() =>
  overview.value?.meta.granularity ?? granularity.value)
const rangeLabel = computed(() => resolveOrderProfitDateRangeLabel(dateFrom.value, dateTo.value))
const scopeLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF') {
    return t('orderProfitReport.charts.scopeSelf')
  }
  return meta.selectedIssuerName ?? t('orderProfitReport.charts.scopeAll')
})
const showIssuerCard = computed(() =>
  overview.value?.meta.canSelectIssuer === true
  && overview.value?.meta.selectedIssuerUserId === null)

const trendDescription = computed(() =>
  t('orderProfitReport.charts.trendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const costStructureDescription = computed(() =>
  t('orderProfitReport.charts.costStructureDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const costRateDescription = computed(() =>
  t('orderProfitReport.charts.costRateDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const marginDescription = computed(() =>
  t('orderProfitReport.charts.marginDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const issuerDescription = computed(() =>
  t('orderProfitReport.charts.issuerDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const trendAria = computed(() => t('orderProfitReport.charts.trendAria', { range: rangeLabel.value }))
const costStructureAria = computed(() => t('orderProfitReport.charts.costStructureAria', { range: rangeLabel.value }))
const costRateAria = computed(() => t('orderProfitReport.charts.costRateAria', { range: rangeLabel.value }))
const marginAria = computed(() => t('orderProfitReport.charts.marginAria', { range: rangeLabel.value }))
const issuerAria = computed(() => t('orderProfitReport.charts.issuerAria', { range: rangeLabel.value }))

const costLabels = computed<Record<OrderProfitCostKey, string>>(() => ({
  PURCHASE: t('orderProfitReport.costs.PURCHASE'),
  PACKAGING: t('orderProfitReport.costs.PACKAGING'),
  FREIGHT: t('orderProfitReport.costs.FREIGHT'),
  NTD_SURCHARGE: t('orderProfitReport.costs.NTD_SURCHARGE'),
  PAYMENT_FEE: t('orderProfitReport.costs.PAYMENT_FEE'),
  INVOICE_COST: t('orderProfitReport.costs.INVOICE_COST'),
}))

const trendPoints = computed(() => overview.value?.trend ?? [])
const overviewOrderCount = computed(() => overview.value?.kpis.orderCount ?? 0)
const trendEmpty = computed(() => !overviewLoading.value && overviewOrderCount.value === 0)

const trendLabels = computed<OrderProfitTrendLabels>(() => ({
  revenue: t('orderProfitReport.charts.series.revenue'),
  cost: t('orderProfitReport.charts.series.cost'),
  grossProfit: t('orderProfitReport.charts.series.grossProfit'),
  grossMargin: t('orderProfitReport.charts.series.grossMargin'),
  orderCount: t('orderProfitReport.charts.series.orderCount'),
}))
const trendOption = computed(() =>
  buildOrderProfitTrendOption(trendPoints.value, overviewGranularity.value, chartColors.value, trendLabels.value))

const costStructureOption = computed(() => {
  const labels: OrderProfitCostStructureLabels = {
    costLabels: costLabels.value,
    centerLabel: t('orderProfitReport.charts.costStructureCenter'),
    centerValue: formatOrderProfitFull(overview.value?.kpis.costCny ?? null),
    costShareLabel: t('orderProfitReport.charts.costShare'),
    revenueShareLabel: t('orderProfitReport.charts.revenueShare'),
  }
  return buildOrderProfitCostStructureOption(
    overview.value?.costStructure ?? [],
    chartColors.value,
    labels,
  )
})

const costRateOption = computed(() => {
  const labels: OrderProfitCostRateLabels = {
    costLabels: costLabels.value,
    costTotal: t('orderProfitReport.charts.costTotalRate'),
    grossMargin: t('orderProfitReport.charts.series.grossMargin'),
    revenue: t('orderProfitReport.charts.series.revenue'),
  }
  return buildOrderProfitCostRateTrendOption(
    trendPoints.value,
    overviewGranularity.value,
    chartColors.value,
    labels,
  )
})

const marginDistributionOption = computed(() => {
  const labels: OrderProfitMarginDistributionLabels = {
    bucketLabels: {
      'NEGATIVE': t('orderProfitReport.charts.marginBuckets.NEGATIVE'),
      '0_10': t('orderProfitReport.charts.marginBuckets.0_10'),
      '10_20': t('orderProfitReport.charts.marginBuckets.10_20'),
      '20_30': t('orderProfitReport.charts.marginBuckets.20_30'),
      '30_40': t('orderProfitReport.charts.marginBuckets.30_40'),
      '40_PLUS': t('orderProfitReport.charts.marginBuckets.40_PLUS'),
    },
    orderCount: t('orderProfitReport.charts.series.orderCount'),
    revenue: t('orderProfitReport.charts.series.revenue'),
    grossProfit: t('orderProfitReport.charts.series.grossProfit'),
  }
  return buildOrderProfitMarginDistributionOption(
    overview.value?.marginDistribution ?? [],
    chartColors.value,
    labels,
  )
})
const marginEmpty = computed(() => !overviewLoading.value && overviewOrderCount.value === 0)

const issuerMetricOptions = computed(() => ORDER_PROFIT_RANKING_METRICS.map(value => ({
  value,
  label: t(`orderProfitReport.charts.rankingMetrics.${value}`),
})))
const ISSUER_RANKING_SERIES_KEYS: Record<OrderProfitRankingMetric, string> = {
  grossProfitCny: 'grossProfit',
  revenueCny: 'revenue',
  grossMarginPercent: 'grossMargin',
}
const issuerRankingOption = computed(() => {
  const metric = issuerRankingMetric.value
  const items = sortOrderProfitIssuerRanking(overview.value?.issuerRanking ?? [], metric)
    .map((item) => {
      const value = metric === 'grossMarginPercent'
        ? Number(item.grossMarginPercent ?? 0)
        : Number(item[metric])
      const tooltip = [
        `${t('orderProfitReport.charts.series.orderCount')}：${item.orderCount}`,
        `${t('orderProfitReport.charts.series.revenue')}：${formatOrderProfitFull(item.revenueCny)}`,
        `${t('orderProfitReport.charts.series.cost')}：${formatOrderProfitFull(item.costCny)}`,
        `${t('orderProfitReport.charts.series.grossProfit')}：${formatOrderProfitFull(item.grossProfitCny)}`,
        `${t('orderProfitReport.charts.series.grossMargin')}：${formatOrderProfitPercent(item.grossMarginPercent)}`,
      ].join('<br/>')
      return { label: item.displayName, value, tooltip }
    })
  return buildOrderProfitHorizontalRankingOption({
    items,
    seriesName: t(`orderProfitReport.charts.series.${ISSUER_RANKING_SERIES_KEYS[metric]}`),
    valueType: metric === 'grossMarginPercent' ? 'percent' : 'amount',
  })
})
const issuerEmpty = computed(() =>
  !overviewLoading.value && (overview.value?.issuerRanking.length ?? 0) === 0)

const listItems = computed(() => ordersPage.value?.items ?? [])
const listTotal = computed(() => ordersPage.value?.total ?? 0)
const listPageSize = computed(() => ordersPage.value?.pageSize ?? ORDER_PROFIT_LIST_PAGE_SIZE)

async function loadOverview(): Promise<void> {
  if (!canRead.value) {
    overview.value = null
    overviewLoading.value = false
    return
  }
  overviewController?.abort()
  const controller = new AbortController()
  overviewController = controller
  overviewLoading.value = true
  overviewError.value = null
  try {
    const response = await orderProfitReportsApi.overview(
      buildOrderProfitReportQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        issuerSelectValue: issuerSelectValue.value,
        canSelectIssuer: canSelectIssuer.value,
        supplierSelectValue: supplierSelectValue.value,
      }),
      controller.signal,
    )
    if (!controller.signal.aborted) {
      overview.value = response.data
    }
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      overviewError.value = getApiClientFailureMessage(failure, t('orderProfitReport.loadFailed'))
      overview.value = null
    }
  }
  finally {
    if (overviewController === controller) {
      overviewLoading.value = false
      overviewController = null
    }
  }
}

async function loadOrders(): Promise<void> {
  if (!canRead.value) {
    ordersPage.value = null
    ordersLoading.value = false
    return
  }
  ordersController?.abort()
  const controller = new AbortController()
  ordersController = controller
  ordersLoading.value = true
  ordersError.value = null
  try {
    const response = await orderProfitReportsApi.orders(
      buildOrderProfitOrderListQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        issuerSelectValue: issuerSelectValue.value,
        canSelectIssuer: canSelectIssuer.value,
        supplierSelectValue: supplierSelectValue.value,
        page: page.value,
        pageSize: ORDER_PROFIT_LIST_PAGE_SIZE,
        sortBy: sortBy.value,
        sortOrder: sortOrder.value,
        filter: listFilter.value,
        keyword: listKeyword.value,
      }),
      controller.signal,
    )
    if (!controller.signal.aborted) {
      ordersPage.value = response.data
    }
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      ordersError.value = getApiClientFailureMessage(failure, t('orderProfitReport.ordersLoadFailed'))
      ordersPage.value = null
    }
  }
  finally {
    if (ordersController === controller) {
      ordersLoading.value = false
      ordersController = null
    }
  }
}

async function loadIssuerOptions(): Promise<void> {
  if (!canRead.value) {
    return
  }
  issuerOptionsController?.abort()
  const controller = new AbortController()
  issuerOptionsController = controller
  try {
    const response = await orderProfitReportsApi.issuerOptions(controller.signal)
    if (!controller.signal.aborted) {
      issuerOptions.value = response.data
    }
  }
  catch {
    if (!controller.signal.aborted) {
      issuerOptions.value = null
    }
  }
  finally {
    if (issuerOptionsController === controller) {
      issuerOptionsController = null
    }
  }
}

function reloadAll(): void {
  page.value = 1
  void Promise.all([loadOverview(), loadOrders()])
}

function applyPreset(next: OrderProfitReportPresetKey): void {
  if (next === 'custom') {
    preset.value = next
    return
  }
  preset.value = next
  const range = resolvePresetRange(next, todayKey)
  dateFrom.value = range.dateFrom
  dateTo.value = range.dateTo
  dateRange.value = {
    start: parseDate(range.dateFrom),
    end: parseDate(range.dateTo),
  }
  granularity.value = defaultGranularityForPreset(next)
  void Promise.all([loadIssuerOptions(), loadOverview(), loadOrders()])
}

function handleDateRangeComplete(value: CalendarDateRangeCompleteValue): void {
  dateFrom.value = value.start.toString()
  dateTo.value = value.end.toString()
  dateRange.value = { start: value.start, end: value.end }
  preset.value = 'custom'
  reloadAll()
}

function clearDateRange(): void {
  applyPreset('thisYear')
}

function setGranularity(value: OrderProfitReportGranularity): void {
  granularity.value = value
  reloadAll()
}

function handleIssuerChange(value: unknown): void {
  const next = typeof value === 'string' && value !== '' ? value : ALL_ISSUERS
  if (next === issuerSelectValue.value) {
    return
  }
  issuerSelectValue.value = next
  reloadAll()
}

function handleSupplierChange(value: unknown): void {
  const next = typeof value === 'string' && value !== '' ? value : ALL_SUPPLIERS
  if (next === supplierSelectValue.value) {
    return
  }
  supplierSelectValue.value = next
  reloadAll()
}

function applyListFilter(filter: OrderProfitListFilterState): void {
  listFilter.value = filter
  page.value = 1
  void loadOrders()
}

function updateListKeyword(value: string): void {
  listKeyword.value = value
}

function searchListOrders(value: string): void {
  listKeyword.value = value
  page.value = 1
  void loadOrders()
}

function resetListFilters(): void {
  listFilter.value = DEFAULT_ORDER_PROFIT_LIST_FILTER
  listKeyword.value = ''
  page.value = 1
  void loadOrders()
}

function updateSortBy(value: OrderProfitListSortBy): void {
  sortBy.value = value
  page.value = 1
  void loadOrders()
}

function updateSortOrder(value: OrderProfitListSortOrder): void {
  sortOrder.value = value
  page.value = 1
  void loadOrders()
}

function updatePage(value: number): void {
  page.value = value
  void loadOrders()
}

function handleOpenCloseout(row: OrderProfitReportOrderRowDto): void {
  closeoutTarget.value = {
    id: row.salesOrderId,
    orderNo: row.orderNo,
    customerName: row.customerName,
    currencyCode: row.currencyCode,
  }
  closeoutVisible.value = true
}

onMounted(() => {
  void Promise.all([loadIssuerOptions(), loadOverview(), loadOrders()])
})

onBeforeUnmount(() => {
  overviewController?.abort()
  ordersController?.abort()
  issuerOptionsController?.abort()
})
</script>

<template>
  <div class="p-3 min-w-0">
    <div v-if="!canRead" class="min-w-0">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('orderProfitReport.noPermission')" class="py-12" />
    </div>

    <div v-else class="flex flex-col gap-4 min-w-0">
      <OrderProfitFilterBar
        :preset="preset"
        :date-range="dateRange"
        :granularity="granularity"
        :can-select-issuer="canSelectIssuer"
        :issuer-select-value="issuerSelectValue"
        :issuer-options="issuerSelectOptions"
        :supplier-select-value="supplierSelectValue"
        :supplier-options="supplierSelectOptions"
        :supplier-loading="supplierCatalog.loading.value"
        :max-date="maxDate"
        :loading="overviewLoading || ordersLoading"
        @update:date-range="dateRange = $event"
        @update:granularity="setGranularity"
        @update:issuer-select-value="handleIssuerChange"
        @update:supplier-select-value="handleSupplierChange"
        @complete="handleDateRangeComplete"
        @clear="clearDateRange"
        @select-preset="applyPreset"
      />

      <FaAlert
        v-if="overviewError !== null"
        variant="destructive"
        icon="i-lucide:circle-alert"
      >
        <div class="flex flex-wrap gap-3 items-center justify-between">
          <span>{{ overviewError }}</span>
          <FaButton type="button" size="sm" variant="outline" @click="reloadAll">
            {{ t('orderProfitReport.retry') }}
          </FaButton>
        </div>
      </FaAlert>

      <OrderProfitQualityBar
        :kpis="overview?.kpis ?? null"
        :meta="overview?.meta ?? null"
        :loading="overviewLoading && overview === null"
        @select-filter="applyListFilter"
      />

      <OrderProfitKpiCards
        :kpis="overview?.kpis ?? null"
        :loading="overviewLoading && overview === null"
      />

      <div
        v-if="overview !== null || overviewLoading"
        class="gap-4 grid grid-cols-1 min-w-0 xl:grid-cols-2"
      >
        <OrderProfitChartCard
          class="xl:col-span-2"
          icon="i-lucide:chart-line"
          tone="primary"
          :title="t('orderProfitReport.charts.trendTitle')"
          :description="trendDescription"
          :option="trendOption"
          :loading="overviewLoading"
          :empty="trendEmpty"
          :aria-label="trendAria"
          :empty-text="t('orderProfitReport.charts.empty')"
          height="320px"
        />

        <OrderProfitChartCard
          icon="i-lucide:chart-pie"
          tone="amber"
          :title="t('orderProfitReport.charts.costStructureTitle')"
          :description="costStructureDescription"
          :option="costStructureOption"
          :loading="overviewLoading"
          :empty="trendEmpty"
          :aria-label="costStructureAria"
          :empty-text="t('orderProfitReport.charts.empty')"
        />

        <OrderProfitChartCard
          icon="i-lucide:chart-column-stacked"
          tone="violet"
          :title="t('orderProfitReport.charts.costRateTitle')"
          :description="costRateDescription"
          :option="costRateOption"
          :loading="overviewLoading"
          :empty="trendEmpty"
          :aria-label="costRateAria"
          :empty-text="t('orderProfitReport.charts.empty')"
        />

        <OrderProfitChartCard
          icon="i-lucide:chart-bar"
          tone="blue"
          :title="t('orderProfitReport.charts.marginTitle')"
          :description="marginDescription"
          :option="marginDistributionOption"
          :loading="overviewLoading"
          :empty="marginEmpty"
          :aria-label="marginAria"
          :empty-text="t('orderProfitReport.charts.empty')"
          :class="showIssuerCard ? '' : 'xl:col-span-2'"
        />

        <OrderProfitChartCard
          v-if="showIssuerCard"
          icon="i-lucide:users"
          tone="sky"
          :title="t('orderProfitReport.charts.issuerTitle')"
          :description="issuerDescription"
          :option="issuerRankingOption"
          :loading="overviewLoading"
          :empty="issuerEmpty"
          :aria-label="issuerAria"
          :empty-text="t('orderProfitReport.charts.empty')"
        >
          <template #actions>
            <OrderProfitMetricToggle
              :model-value="issuerRankingMetric"
              :options="issuerMetricOptions"
              @update:model-value="issuerRankingMetric = $event as OrderProfitRankingMetric"
            />
          </template>
        </OrderProfitChartCard>
      </div>

      <OrderProfitList
        :items="listItems"
        :total="listTotal"
        :page="page"
        :page-size="listPageSize"
        :loading="ordersLoading"
        :error="ordersError"
        :sort-by="sortBy"
        :sort-order="sortOrder"
        :filter="listFilter"
        :keyword="listKeyword"
        :can-open-closeout="canOpenCloseout"
        :colors="chartColors"
        @update:sort-by="updateSortBy"
        @update:sort-order="updateSortOrder"
        @apply-filter="applyListFilter"
        @update:keyword="updateListKeyword"
        @search="searchListOrders"
        @reset-filters="resetListFilters"
        @update:page="updatePage"
        @retry="loadOrders"
        @open-closeout="handleOpenCloseout"
      />
    </div>

    <SalesOrderCloseoutModal
      v-model="closeoutVisible"
      :order="closeoutTarget"
      :currencies="currencyCatalog.currencies.value"
    />
  </div>
</template>
