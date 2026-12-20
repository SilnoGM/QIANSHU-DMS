<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type {
  PurchaseReportGranularity,
  PurchaseReportPresetKey,
  PurchaseReportProductMetric,
  PurchaseReportRankingMetric,
} from './purchase-report.logic'
import type { PurchaseReportBuyerOptionsDto, PurchaseReportOverviewDto } from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import purchaseReportsApi from '@/api/modules/purchase-reports'
import QsChart from '@/components/business/QsChart/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { REPORT_CARD_TONE_CLASSES } from '../shared/report-card-theme'
import PurchaseReportChartCard from './components/PurchaseReportChartCard.vue'
import PurchaseReportFilterBar from './components/PurchaseReportFilterBar.vue'
import PurchaseReportKpiCards from './components/PurchaseReportKpiCards.vue'
import PurchaseReportMetricToggle from './components/PurchaseReportMetricToggle.vue'
import {
  ALL_BUYERS,
  ALL_PURCHASE_TYPES,
  buildBuyerSelectOptions,
  buildHorizontalRankingOption,
  buildPaymentTrendOption,
  buildPurchaseAmountTrendOption,
  buildPurchaseOrderCountTrendOption,
  buildPurchaseReportQuery,
  buildPurchaseTypeSelectOptions,
  buildSupplierDurationOption,
  defaultGranularityForPreset,
  formatPurchaseReportFull,
  PURCHASE_REPORT_DEFAULT_METRICS,
  resolveBuyerFilterValue,
  resolvePaymentSeries,
  resolvePresetRange,
  resolvePurchaseTypeFilterValue,
  resolveShanghaiTodayKey,
  sortPurchaseProductRankingByMetric,
  sortPurchaseRankingByMetric,
} from './purchase-report.logic'

defineOptions({ name: 'OperationsReportPurchaseReport' })

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth(['purchase-orders:read', 'purchase-orders:payment']))

const todayKey = resolveShanghaiTodayKey()
const maxDate = parseDate(todayKey)
const initialRange = resolvePresetRange('thisMonth', todayKey)

const preset = ref<PurchaseReportPresetKey>('thisMonth')
const dateFrom = ref(initialRange.dateFrom)
const dateTo = ref(initialRange.dateTo)
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: parseDate(initialRange.dateFrom),
  end: parseDate(initialRange.dateTo),
})
const granularity = ref<PurchaseReportGranularity>(defaultGranularityForPreset('thisMonth'))
const purchaseType = ref<string>(ALL_PURCHASE_TYPES)
const buyerSelectValue = ref<string>(ALL_BUYERS)
const buyerOptions = ref<PurchaseReportBuyerOptionsDto | null>(null)
const overview = ref<PurchaseReportOverviewDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const trendMetric = ref<PurchaseReportRankingMetric>(PURCHASE_REPORT_DEFAULT_METRICS.trend)
const supplierMetric = ref<PurchaseReportRankingMetric>(PURCHASE_REPORT_DEFAULT_METRICS.supplier)
const productMetric = ref<PurchaseReportProductMetric>(PURCHASE_REPORT_DEFAULT_METRICS.product)
const buyerMetric = ref<PurchaseReportRankingMetric>(PURCHASE_REPORT_DEFAULT_METRICS.buyer)
const fulfillmentMetric = ref<PurchaseReportRankingMetric>(PURCHASE_REPORT_DEFAULT_METRICS.fulfillment)

let overviewController: AbortController | null = null
let buyerOptionsController: AbortController | null = null

const canSelectBuyer = computed(() => (
  overview.value?.meta.canSelectBuyer === true
  && buyerOptions.value?.canSelectBuyer === true
))
const buyerSelectOptions = computed(() =>
  buildBuyerSelectOptions(buyerOptions.value?.items ?? []))
const purchaseTypeOptions = computed(() =>
  buildPurchaseTypeSelectOptions(overview.value?.meta.includesStockPurchase ?? true))

const rankingMetricOptions = computed(() => [
  { value: 'purchaseAmount', label: t('purchaseReport.charts.metric.purchaseAmount') },
  { value: 'orderCount', label: t('purchaseReport.charts.metric.orderCount') },
])
const productMetricOptions = computed(() => [
  { value: 'purchaseAmount', label: t('purchaseReport.charts.metric.purchaseAmount') },
  { value: 'quantity', label: t('purchaseReport.charts.metric.quantity') },
])

const overviewGranularity = computed<PurchaseReportGranularity>(() =>
  overview.value?.meta.granularity ?? granularity.value)
const rangeLabel = computed(() =>
  dateFrom.value === dateTo.value ? dateFrom.value : `${dateFrom.value} ~ ${dateTo.value}`)
const scopeLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF') {
    return t('purchaseReport.charts.scopeSelf')
  }
  return meta.selectedBuyerName ?? t('purchaseReport.charts.scopeAll')
})

const trendDescription = computed(() =>
  t('purchaseReport.charts.trendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const supplierDescription = computed(() =>
  supplierMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.supplierRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('purchaseReport.charts.supplierRankingCountDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const productDescription = computed(() =>
  productMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.productRankingAmountDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('purchaseReport.charts.productRankingQuantityDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const buyerDescription = computed(() =>
  buyerMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.buyerRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('purchaseReport.charts.buyerRankingCountDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const fulfillmentDescription = computed(() =>
  fulfillmentMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.fulfillmentAmountDescription', { scope: scopeLabel.value })
    : t('purchaseReport.charts.fulfillmentCountDescription', { scope: scopeLabel.value }))
const paymentDescription = computed(() =>
  t('purchaseReport.charts.paymentDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const supplierDeliveryDescription = computed(() =>
  t('purchaseReport.charts.supplierDeliveryDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const supplierCompletionDescription = computed(() =>
  t('purchaseReport.charts.supplierCompletionDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const supplierTransitDescription = computed(() =>
  t('purchaseReport.charts.supplierTransitDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const trendAmountAria = computed(() =>
  t('purchaseReport.charts.trendAmountAria', { range: rangeLabel.value }))
const trendOrderCountAria = computed(() =>
  t('purchaseReport.charts.trendOrderCountAria', { range: rangeLabel.value }))
const supplierAria = computed(() =>
  supplierMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.supplierRankingAria', { range: rangeLabel.value })
    : t('purchaseReport.charts.supplierRankingCountAria', { range: rangeLabel.value }))
const productAria = computed(() =>
  productMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.productRankingAmountAria', { range: rangeLabel.value })
    : t('purchaseReport.charts.productRankingQuantityAria', { range: rangeLabel.value }))
const buyerAria = computed(() =>
  buyerMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.buyerRankingAria', { range: rangeLabel.value })
    : t('purchaseReport.charts.buyerRankingCountAria', { range: rangeLabel.value }))
const fulfillmentAria = computed(() =>
  fulfillmentMetric.value === 'purchaseAmount'
    ? t('purchaseReport.charts.fulfillmentAmountAria')
    : t('purchaseReport.charts.fulfillmentCountAria'))
const paymentAria = computed(() =>
  t('purchaseReport.charts.paymentAria', { range: rangeLabel.value }))
const supplierDeliveryAria = computed(() =>
  t('purchaseReport.charts.supplierDeliveryAria', { range: rangeLabel.value }))
const supplierCompletionAria = computed(() =>
  t('purchaseReport.charts.supplierCompletionAria', { range: rangeLabel.value }))
const supplierTransitAria = computed(() =>
  t('purchaseReport.charts.supplierTransitAria', { range: rangeLabel.value }))

const trendPoints = computed(() => overview.value?.trend ?? [])
const purchaseAmountTrendOption = computed(() =>
  buildPurchaseAmountTrendOption(
    trendPoints.value,
    overviewGranularity.value,
    trendMetric.value === 'purchaseAmount' ? 'line' : 'bar',
  ))
const orderCountTrendOption = computed(() =>
  buildPurchaseOrderCountTrendOption(
    trendPoints.value,
    overviewGranularity.value,
    trendMetric.value === 'purchaseAmount' ? 'bar' : 'line',
  ))
const trendEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.orderCount ?? 0) === 0)

function setTrendMetric(value: string): void {
  if (value === 'purchaseAmount' || value === 'orderCount') {
    trendMetric.value = value
  }
}

function setSupplierMetric(value: string): void {
  if (value === 'purchaseAmount' || value === 'orderCount') {
    supplierMetric.value = value
  }
}

function setBuyerMetric(value: string): void {
  if (value === 'purchaseAmount' || value === 'orderCount') {
    buyerMetric.value = value
  }
}

function setFulfillmentMetric(value: string): void {
  if (value === 'purchaseAmount' || value === 'orderCount') {
    fulfillmentMetric.value = value
  }
}

function setProductMetric(value: string): void {
  if (value === 'purchaseAmount' || value === 'quantity') {
    productMetric.value = value
  }
}

function metricValueType(metric: PurchaseReportRankingMetric): 'amount' | 'count' {
  return metric === 'purchaseAmount' ? 'amount' : 'count'
}

function metricSeriesName(metric: PurchaseReportRankingMetric): string {
  return metric === 'purchaseAmount'
    ? t('purchaseReport.kpi.purchaseAmount')
    : t('purchaseReport.charts.metric.orderCountLabel')
}

function metricTooltip(
  purchaseAmount: string,
  orderCount: number,
  metric: PurchaseReportRankingMetric,
): string {
  const amountText = `${t('purchaseReport.kpi.purchaseAmount')}：${formatPurchaseReportFull(purchaseAmount)}`
  const countText = `${t('purchaseReport.charts.metric.orderCountLabel')}：${orderCount} ${t('purchaseReport.kpi.orderUnit')}`
  return metric === 'purchaseAmount'
    ? `${amountText}<br/>${countText}`
    : `${countText}<br/>${amountText}`
}

function buildMetricRankingItems<T extends { purchaseAmount: string, orderCount: number }>(
  items: readonly T[],
  metric: PurchaseReportRankingMetric,
  labelOf: (item: T) => string,
  extraTooltip?: (item: T) => string,
) {
  return sortPurchaseRankingByMetric(items, metric).map((item) => {
    const base = metricTooltip(item.purchaseAmount, item.orderCount, metric)
    return {
      label: labelOf(item),
      value: metric === 'purchaseAmount' ? Number(item.purchaseAmount) : item.orderCount,
      tooltip: extraTooltip === undefined ? base : `${base}<br/>${extraTooltip(item)}`,
    }
  })
}

const supplierRankingOption = computed(() => buildHorizontalRankingOption({
  items: buildMetricRankingItems(
    overview.value?.supplierRanking ?? [],
    supplierMetric.value,
    item => item.supplierName,
    item => `${t('purchaseReport.charts.supplierSourceLabel')}：${t(`purchaseReport.charts.supplierSource.${item.supplierSource}`)}`,
  ),
  seriesName: metricSeriesName(supplierMetric.value),
  valueType: metricValueType(supplierMetric.value),
}))
const supplierRankingEmpty = computed(() =>
  !loading.value && (overview.value?.supplierRanking.length ?? 0) === 0)

const productRankingOption = computed(() => {
  const metric = productMetric.value
  const items = sortPurchaseProductRankingByMetric(
    overview.value?.productRanking ?? [],
    metric,
  )
  const seriesName = metric === 'purchaseAmount'
    ? t('purchaseReport.kpi.purchaseAmount')
    : t('purchaseReport.charts.metric.quantityLabel')
  return buildHorizontalRankingOption({
    items: items.map((item) => {
      const amountText = `${t('purchaseReport.kpi.purchaseAmount')}：${formatPurchaseReportFull(item.purchaseAmount)}`
      const quantityText = `${t('purchaseReport.charts.metric.quantityLabel')}：${item.quantity}`
      const countText = `${t('purchaseReport.charts.metric.orderCountLabel')}：${item.orderCount} ${t('purchaseReport.kpi.orderUnit')}`
      return {
        label: item.productName,
        value: metric === 'purchaseAmount' ? Number(item.purchaseAmount) : item.quantity,
        tooltip: metric === 'purchaseAmount'
          ? `${amountText}<br/>${quantityText}<br/>${countText}`
          : `${quantityText}<br/>${amountText}<br/>${countText}`,
      }
    }),
    seriesName,
    valueType: metric === 'purchaseAmount' ? 'amount' : 'count',
  })
})
const productRankingEmpty = computed(() =>
  !loading.value && (overview.value?.productRanking.length ?? 0) === 0)

const buyerRankingOption = computed(() => buildHorizontalRankingOption({
  items: buildMetricRankingItems(
    overview.value?.buyerRanking ?? [],
    buyerMetric.value,
    item => item.displayName,
  ),
  seriesName: metricSeriesName(buyerMetric.value),
  valueType: metricValueType(buyerMetric.value),
}))
const buyerRankingEmpty = computed(() =>
  !loading.value && (overview.value?.buyerRanking.length ?? 0) === 0)

const fulfillmentOption = computed(() => buildHorizontalRankingOption({
  items: (overview.value?.fulfillmentStatusDistribution ?? []).map(item => ({
    label: t(`purchaseReport.charts.fulfillmentStatus.${item.status}`),
    value: fulfillmentMetric.value === 'purchaseAmount' ? Number(item.purchaseAmount) : item.orderCount,
    tooltip: metricTooltip(item.purchaseAmount, item.orderCount, fulfillmentMetric.value),
  })),
  seriesName: metricSeriesName(fulfillmentMetric.value),
  valueType: metricValueType(fulfillmentMetric.value),
}))
const fulfillmentEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.orderCount ?? 0) === 0)

const supplierDeliveryOption = computed(() =>
  buildSupplierDurationOption(overview.value?.supplierDeliveryMetrics ?? []))
const supplierDeliveryEmpty = computed(() =>
  !loading.value && (overview.value?.supplierDeliveryMetrics.length ?? 0) === 0)
const supplierCompletionOption = computed(() =>
  buildSupplierDurationOption(overview.value?.supplierCompletionMetrics ?? []))
const supplierCompletionEmpty = computed(() =>
  !loading.value && (overview.value?.supplierCompletionMetrics.length ?? 0) === 0)
const supplierTransitOption = computed(() =>
  buildSupplierDurationOption(overview.value?.supplierTransitMetrics ?? []))
const supplierTransitEmpty = computed(() =>
  !loading.value && (overview.value?.supplierTransitMetrics.length ?? 0) === 0)

const paymentPoints = computed(() => overview.value?.paymentTrend ?? [])
const paymentOption = computed(() =>
  buildPaymentTrendOption(paymentPoints.value, overviewGranularity.value))
const paymentEmpty = computed(() =>
  !loading.value && resolvePaymentSeries(paymentPoints.value).length === 0)

async function loadOverview(): Promise<void> {
  if (!canRead.value) {
    overview.value = null
    loading.value = false
    return
  }
  overviewController?.abort()
  const controller = new AbortController()
  overviewController = controller
  loading.value = true
  error.value = null
  try {
    const response = await purchaseReportsApi.overview(
      buildPurchaseReportQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        purchaseType: resolvePurchaseTypeFilterValue(purchaseType.value),
        buyerUserId: resolveBuyerFilterValue(
          buyerSelectValue.value,
          canSelectBuyer.value,
        ),
      }),
      controller.signal,
    )
    if (!controller.signal.aborted) {
      overview.value = response.data
    }
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, t('purchaseReport.loadFailed'))
      overview.value = null
    }
  }
  finally {
    if (overviewController === controller) {
      loading.value = false
      overviewController = null
    }
  }
}

async function loadBuyerOptions(): Promise<void> {
  if (!canRead.value) {
    return
  }
  buyerOptionsController?.abort()
  const controller = new AbortController()
  buyerOptionsController = controller
  try {
    const response = await purchaseReportsApi.buyerOptions(controller.signal)
    if (!controller.signal.aborted) {
      buyerOptions.value = response.data
    }
  }
  catch {
    if (!controller.signal.aborted) {
      buyerOptions.value = null
    }
  }
  finally {
    if (buyerOptionsController === controller) {
      buyerOptionsController = null
    }
  }
}

function applyPreset(next: PurchaseReportPresetKey): void {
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
  void loadOverview()
}

function handleDateRangeComplete(value: CalendarDateRangeCompleteValue): void {
  dateFrom.value = value.start.toString()
  dateTo.value = value.end.toString()
  dateRange.value = { start: value.start, end: value.end }
  preset.value = 'custom'
  void loadOverview()
}

function clearDateRange(): void {
  applyPreset('thisMonth')
}

function setGranularity(value: PurchaseReportGranularity): void {
  granularity.value = value
  void loadOverview()
}

function handlePurchaseTypeChange(value: string): void {
  const next = value === '' ? ALL_PURCHASE_TYPES : value
  if (next === purchaseType.value) {
    return
  }
  purchaseType.value = next
  void loadOverview()
}

function handleBuyerChange(value: unknown): void {
  const next = typeof value === 'string' && value !== '' ? value : ALL_BUYERS
  if (next === buyerSelectValue.value) {
    return
  }
  buyerSelectValue.value = next
  void loadOverview()
}

onMounted(() => {
  void Promise.all([loadBuyerOptions(), loadOverview()])
})

onBeforeUnmount(() => {
  overviewController?.abort()
  buyerOptionsController?.abort()
})
</script>

<template>
  <div class="p-3 min-w-0">
    <div v-if="!canRead" class="min-w-0">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('purchaseReport.noPermission')" class="py-12" />
    </div>

    <div v-else class="min-w-0">
      <div class="flex flex-col gap-3 min-w-0">
        <PurchaseReportFilterBar
          :preset="preset"
          :date-range="dateRange"
          :granularity="granularity"
          :purchase-type="purchaseType"
          :purchase-type-options="purchaseTypeOptions"
          :can-select-buyer="canSelectBuyer"
          :buyer-select-value="buyerSelectValue"
          :buyer-options="buyerSelectOptions"
          :max-date="maxDate"
          :loading="loading"
          @update:date-range="dateRange = $event"
          @update:granularity="setGranularity"
          @update:purchase-type="handlePurchaseTypeChange"
          @update:buyer-select-value="handleBuyerChange"
          @complete="handleDateRangeComplete"
          @clear="clearDateRange"
          @select-preset="applyPreset"
        />

        <FaAlert
          v-if="error !== null"
          variant="destructive"
          icon="i-lucide:circle-alert"
        >
          <div class="flex flex-wrap gap-3 items-center justify-between">
            <span>{{ error }}</span>
            <FaButton type="button" size="sm" variant="outline" @click="loadOverview">
              {{ t('purchaseReport.retry') }}
            </FaButton>
          </div>
        </FaAlert>

        <PurchaseReportKpiCards
          :kpis="overview?.kpis ?? null"
          :loading="loading && overview === null"
        />

        <div
          v-if="overview !== null || loading"
          class="gap-3 grid grid-cols-1 min-w-0 xl:grid-cols-2"
        >
          <FaCard
            class="group py-0 border-border/70 gap-0 min-w-0 shadow-sm transition-shadow duration-200 overflow-hidden xl:col-span-2 hover:shadow-md motion-reduce:transition-none"
            content-class="relative flex flex-col gap-3 p-4 sm:p-5 min-w-0"
          >
            <span
              class="rounded-full opacity-60 size-44 pointer-events-none absolute blur-3xl -right-12 -top-20"
              :class="REPORT_CARD_TONE_CLASSES.primary.glow"
              aria-hidden="true"
            />
            <div class="flex gap-3 min-w-0 items-start justify-between relative">
              <div class="flex gap-3 min-w-0 items-center">
                <span class="rounded-xl flex shrink-0 size-9 ring-1 ring-inset items-center justify-center" :class="REPORT_CARD_TONE_CLASSES.primary.icon">
                  <FaIcon name="i-lucide:chart-line" class="size-4" aria-hidden="true" />
                </span>
                <header class="min-w-0">
                  <h2 class="text-sm text-foreground leading-5 tracking-tight font-semibold m-0 sm:text-base sm:leading-6">
                    {{ t('purchaseReport.charts.trendTitle') }}
                  </h2>
                  <p class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2" :title="trendDescription">
                    {{ trendDescription }}
                  </p>
                </header>
              </div>
              <PurchaseReportMetricToggle
                :model-value="trendMetric"
                :options="rankingMetricOptions"
                @update:model-value="setTrendMetric"
              />
            </div>

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between relative">
              <span class="qs-type-compact-label">
                {{ t('purchaseReport.charts.purchaseAmountCaption') }}
              </span>
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="purchaseAmountTrendOption"
                :loading="loading"
                :empty="trendEmpty"
                height="210px"
                :aria-label="trendAmountAria"
                :empty-text="t('purchaseReport.charts.empty')"
                update-mode="replace"
              />
            </div>

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between relative">
              <span class="qs-type-compact-label">
                {{ t('purchaseReport.charts.orderCountCaption') }}
              </span>
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="orderCountTrendOption"
                :loading="loading"
                :empty="trendEmpty"
                height="140px"
                :aria-label="trendOrderCountAria"
                :empty-text="t('purchaseReport.charts.empty')"
                update-mode="replace"
              />
            </div>
          </FaCard>

          <PurchaseReportChartCard
            icon="i-lucide:factory"
            tone="amber"
            :title="t('purchaseReport.charts.supplierRankingTitle')"
            :description="supplierDescription"
            :option="supplierRankingOption"
            :loading="loading"
            :empty="supplierRankingEmpty"
            :aria-label="supplierAria"
            :empty-text="t('purchaseReport.charts.empty')"
          >
            <template #actions>
              <PurchaseReportMetricToggle
                :model-value="supplierMetric"
                :options="rankingMetricOptions"
                @update:model-value="setSupplierMetric"
              />
            </template>
          </PurchaseReportChartCard>

          <PurchaseReportChartCard
            icon="i-lucide:package"
            tone="blue"
            :title="t('purchaseReport.charts.productRankingTitle')"
            :description="productDescription"
            :option="productRankingOption"
            :loading="loading"
            :empty="productRankingEmpty"
            :aria-label="productAria"
            :empty-text="t('purchaseReport.charts.empty')"
          >
            <template #actions>
              <PurchaseReportMetricToggle
                :model-value="productMetric"
                :options="productMetricOptions"
                @update:model-value="setProductMetric"
              />
            </template>
          </PurchaseReportChartCard>

          <PurchaseReportChartCard
            icon="i-lucide:user-round"
            tone="sky"
            :title="t('purchaseReport.charts.buyerRankingTitle')"
            :description="buyerDescription"
            :option="buyerRankingOption"
            :loading="loading"
            :empty="buyerRankingEmpty"
            :aria-label="buyerAria"
            :empty-text="t('purchaseReport.charts.empty')"
          >
            <template #actions>
              <PurchaseReportMetricToggle
                :model-value="buyerMetric"
                :options="rankingMetricOptions"
                @update:model-value="setBuyerMetric"
              />
            </template>
          </PurchaseReportChartCard>

          <PurchaseReportChartCard
            icon="i-lucide:truck"
            tone="violet"
            :title="t('purchaseReport.charts.fulfillmentTitle')"
            :description="fulfillmentDescription"
            :option="fulfillmentOption"
            :loading="loading"
            :empty="fulfillmentEmpty"
            :aria-label="fulfillmentAria"
            :empty-text="t('purchaseReport.charts.empty')"
          >
            <template #actions>
              <PurchaseReportMetricToggle
                :model-value="fulfillmentMetric"
                :options="rankingMetricOptions"
                @update:model-value="setFulfillmentMetric"
              />
            </template>
          </PurchaseReportChartCard>

          <div class="gap-3 grid grid-cols-1 min-w-0 xl:col-span-2 xl:grid-cols-3">
            <PurchaseReportChartCard
              icon="i-lucide:timer"
              tone="sky"
              :title="t('purchaseReport.charts.supplierDeliveryTitle')"
              :description="supplierDeliveryDescription"
              :option="supplierDeliveryOption"
              :loading="loading"
              :empty="supplierDeliveryEmpty"
              :aria-label="supplierDeliveryAria"
              :empty-text="t('purchaseReport.charts.empty')"
            />

            <PurchaseReportChartCard
              icon="i-lucide:calendar-check"
              tone="primary"
              :title="t('purchaseReport.charts.supplierCompletionTitle')"
              :description="supplierCompletionDescription"
              :option="supplierCompletionOption"
              :loading="loading"
              :empty="supplierCompletionEmpty"
              :aria-label="supplierCompletionAria"
              :empty-text="t('purchaseReport.charts.empty')"
            />

            <PurchaseReportChartCard
              icon="i-lucide:route"
              tone="amber"
              :title="t('purchaseReport.charts.supplierTransitTitle')"
              :description="supplierTransitDescription"
              :option="supplierTransitOption"
              :loading="loading"
              :empty="supplierTransitEmpty"
              :aria-label="supplierTransitAria"
              :empty-text="t('purchaseReport.charts.empty')"
            />
          </div>

          <PurchaseReportChartCard
            class="xl:col-span-2"
            icon="i-lucide:hand-coins"
            tone="primary"
            :title="t('purchaseReport.charts.paymentTitle')"
            :description="paymentDescription"
            :option="paymentOption"
            :loading="loading"
            :empty="paymentEmpty"
            :aria-label="paymentAria"
            :empty-text="t('purchaseReport.charts.empty')"
            height="300px"
          />
        </div>
      </div>
    </div>
  </div>
</template>
