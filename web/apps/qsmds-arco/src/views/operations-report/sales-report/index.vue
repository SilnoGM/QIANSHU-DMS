<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type { SalesReportGranularity, SalesReportPresetKey, SalesReportRankingMetric } from './sales-report.logic'
import type { SalesReportIssuerOptionsDto, SalesReportOverviewDto } from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import salesReportsApi from '@/api/modules/sales-reports'
import QsChart from '@/components/business/QsChart/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { formatTwdFull } from '../personal-home/home.logic'
import { REPORT_CARD_TONE_CLASSES } from '../shared/report-card-theme'
import SalesReportChartCard from './components/SalesReportChartCard.vue'
import SalesReportFilterBar from './components/SalesReportFilterBar.vue'
import SalesReportKpiCards from './components/SalesReportKpiCards.vue'
import SalesReportMetricToggle from './components/SalesReportMetricToggle.vue'
import {
  ALL_ISSUERS,
  buildCollectionTrendOption,
  buildHorizontalRankingOption,
  buildIssuerSelectOptions,
  buildOrderCountTrendOption,
  buildSalesReportQuery,
  buildSalesTrendOption,
  defaultGranularityForPreset,
  resolveCollectionSeries,
  resolveIssuerFilterValue,
  resolvePresetRange,
  resolveShanghaiTodayKey,
  SALES_REPORT_DEFAULT_METRICS,
  sortRankingByMetric,
} from './sales-report.logic'

defineOptions({ name: 'OperationsReportSalesReport' })

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth('sales-orders:read'))

const todayKey = resolveShanghaiTodayKey()
const maxDate = parseDate(todayKey)
const initialRange = resolvePresetRange('thisMonth', todayKey)

const preset = ref<SalesReportPresetKey>('thisMonth')
const dateFrom = ref(initialRange.dateFrom)
const dateTo = ref(initialRange.dateTo)
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: parseDate(initialRange.dateFrom),
  end: parseDate(initialRange.dateTo),
})
const granularity = ref<SalesReportGranularity>(defaultGranularityForPreset('thisMonth'))
const issuerSelectValue = ref<string>(ALL_ISSUERS)
const issuerOptions = ref<SalesReportIssuerOptionsDto | null>(null)
const overview = ref<SalesReportOverviewDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const trendMetric = ref<SalesReportRankingMetric>(SALES_REPORT_DEFAULT_METRICS.trend)
const issuerMetric = ref<SalesReportRankingMetric>(SALES_REPORT_DEFAULT_METRICS.issuer)
const productMetric = ref<SalesReportRankingMetric>(SALES_REPORT_DEFAULT_METRICS.product)
const regionMetric = ref<SalesReportRankingMetric>(SALES_REPORT_DEFAULT_METRICS.city)
const fulfillmentMetric = ref<SalesReportRankingMetric>(SALES_REPORT_DEFAULT_METRICS.fulfillment)

let overviewController: AbortController | null = null
let issuerOptionsController: AbortController | null = null

const canSelectIssuer = computed(() => (
  overview.value?.meta.canSelectIssuer === true
  && issuerOptions.value?.canSelectIssuer === true
))
const issuerSelectOptions = computed(() =>
  buildIssuerSelectOptions(issuerOptions.value?.items ?? []))

const overviewGranularity = computed<SalesReportGranularity>(() =>
  overview.value?.meta.granularity ?? granularity.value)
const rangeLabel = computed(() =>
  dateFrom.value === dateTo.value ? dateFrom.value : `${dateFrom.value} ~ ${dateTo.value}`)
const scopeLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF') {
    return t('salesReport.charts.scopeSelf')
  }
  return meta.selectedIssuerName ?? t('salesReport.charts.scopeAll')
})

const trendDescription = computed(() =>
  t('salesReport.charts.trendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const issuerRankingDescription = computed(() =>
  issuerMetric.value === 'salesAmount'
    ? t('salesReport.charts.issuerRankingDescription', { range: rangeLabel.value })
    : t('salesReport.charts.issuerRankingCountDescription', { range: rangeLabel.value }))
const productRankingDescription = computed(() =>
  productMetric.value === 'orderCount'
    ? t('salesReport.charts.productRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('salesReport.charts.productRankingAmountDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const regionRankingDescription = computed(() =>
  regionMetric.value === 'salesAmount'
    ? t('salesReport.charts.regionRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('salesReport.charts.regionRankingCountDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const fulfillmentDescription = computed(() =>
  fulfillmentMetric.value === 'salesAmount'
    ? t('salesReport.charts.fulfillmentAmountDescription')
    : t('salesReport.charts.fulfillmentCountDescription'))
const collectionDescription = computed(() =>
  t('salesReport.charts.collectionDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const trendSalesAria = computed(() =>
  t('salesReport.charts.trendSalesAria', { range: rangeLabel.value }))
const trendOrderCountAria = computed(() =>
  t('salesReport.charts.trendOrderCountAria', { range: rangeLabel.value }))
const issuerRankingAria = computed(() =>
  issuerMetric.value === 'salesAmount'
    ? t('salesReport.charts.issuerRankingAria', { range: rangeLabel.value })
    : t('salesReport.charts.issuerRankingCountAria', { range: rangeLabel.value }))
const productRankingAria = computed(() =>
  productMetric.value === 'salesAmount'
    ? t('salesReport.charts.productRankingAmountAria', { range: rangeLabel.value })
    : t('salesReport.charts.productRankingAria', { range: rangeLabel.value }))
const regionRankingAria = computed(() =>
  regionMetric.value === 'salesAmount'
    ? t('salesReport.charts.regionRankingAria', { range: rangeLabel.value })
    : t('salesReport.charts.regionRankingCountAria', { range: rangeLabel.value }))
const fulfillmentAria = computed(() =>
  fulfillmentMetric.value === 'salesAmount'
    ? t('salesReport.charts.fulfillmentAmountAria')
    : t('salesReport.charts.fulfillmentAria'))
const collectionAria = computed(() =>
  t('salesReport.charts.collectionAria', { range: rangeLabel.value }))

const trendPoints = computed(() => overview.value?.trend ?? [])
const salesTrendOption = computed(() =>
  buildSalesTrendOption(
    trendPoints.value,
    overviewGranularity.value,
    trendMetric.value === 'salesAmount' ? 'line' : 'bar',
  ))
const orderCountTrendOption = computed(() =>
  buildOrderCountTrendOption(
    trendPoints.value,
    overviewGranularity.value,
    trendMetric.value === 'salesAmount' ? 'bar' : 'line',
  ))
const trendEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.orderCount ?? 0) === 0)

function metricValueType(metric: SalesReportRankingMetric): 'amount' | 'count' {
  return metric === 'salesAmount' ? 'amount' : 'count'
}

function metricSeriesName(metric: SalesReportRankingMetric): string {
  return metric === 'salesAmount'
    ? t('salesReport.kpi.salesAmount')
    : t('salesReport.charts.metric.orderCountLabel')
}

function metricTooltip(
  salesAmount: string,
  orderCount: number,
  metric: SalesReportRankingMetric,
): string {
  const salesText = `${t('salesReport.kpi.salesAmount')}：${formatTwdFull(salesAmount)}`
  const countText = `${t('salesReport.charts.metric.orderCountLabel')}：${orderCount} ${t('salesReport.kpi.orderUnit')}`
  return metric === 'salesAmount'
    ? `${salesText}<br/>${countText}`
    : `${countText}<br/>${salesText}`
}

function buildMetricRankingItems<T extends { salesAmount: string, orderCount: number }>(
  items: readonly T[],
  metric: SalesReportRankingMetric,
  labelOf: (item: T) => string,
) {
  return sortRankingByMetric(items, metric).map(item => ({
    label: labelOf(item),
    value: metric === 'salesAmount' ? Number(item.salesAmount) : item.orderCount,
    tooltip: metricTooltip(item.salesAmount, item.orderCount, metric),
  }))
}

const showIssuerRanking = computed(() => (
  overview.value?.meta.viewScope === 'ALL'
  && overview.value?.meta.selectedIssuerUserId === null
))
const issuerRankingOption = computed(() => buildHorizontalRankingOption({
  items: buildMetricRankingItems(
    overview.value?.issuerRanking ?? [],
    issuerMetric.value,
    item => item.displayName,
  ),
  seriesName: metricSeriesName(issuerMetric.value),
  valueType: metricValueType(issuerMetric.value),
}))
const issuerRankingEmpty = computed(() =>
  !loading.value && (overview.value?.issuerRanking.length ?? 0) === 0)

const productRankingOption = computed(() => buildHorizontalRankingOption({
  items: buildMetricRankingItems(
    overview.value?.productRanking ?? [],
    productMetric.value,
    item => item.productName,
  ),
  seriesName: metricSeriesName(productMetric.value),
  valueType: metricValueType(productMetric.value),
}))
const productRankingEmpty = computed(() =>
  !loading.value && (overview.value?.productRanking.length ?? 0) === 0)

const cityItems = computed(() => overview.value?.cityRanking ?? [])
const regionRankingOption = computed(() => buildHorizontalRankingOption({
  items: buildMetricRankingItems(
    cityItems.value,
    regionMetric.value,
    item => item.regionName,
  ),
  seriesName: metricSeriesName(regionMetric.value),
  valueType: metricValueType(regionMetric.value),
}))
const regionRankingEmpty = computed(() =>
  !loading.value && cityItems.value.length === 0)

const fulfillmentOption = computed(() => buildHorizontalRankingOption({
  items: (overview.value?.fulfillmentStatusDistribution ?? []).map(item => ({
    label: t(`salesReport.charts.fulfillmentStatus.${item.status}`),
    value: fulfillmentMetric.value === 'salesAmount' ? Number(item.salesAmount) : item.orderCount,
    tooltip: metricTooltip(item.salesAmount, item.orderCount, fulfillmentMetric.value),
  })),
  seriesName: metricSeriesName(fulfillmentMetric.value),
  valueType: metricValueType(fulfillmentMetric.value),
}))
const fulfillmentEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.orderCount ?? 0) === 0)

const collectionPoints = computed(() => overview.value?.collectionTrend ?? [])
const collectionOption = computed(() =>
  buildCollectionTrendOption(collectionPoints.value, overviewGranularity.value))
const collectionEmpty = computed(() =>
  !loading.value && resolveCollectionSeries(collectionPoints.value).length === 0)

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
    const response = await salesReportsApi.overview(
      buildSalesReportQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        issuerUserId: resolveIssuerFilterValue(
          issuerSelectValue.value,
          issuerOptions.value?.canSelectIssuer === true,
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
      error.value = getApiClientFailureMessage(failure, t('salesReport.loadFailed'))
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

async function loadIssuerOptions(): Promise<void> {
  if (!canRead.value) {
    return
  }
  issuerOptionsController?.abort()
  const controller = new AbortController()
  issuerOptionsController = controller
  try {
    const response = await salesReportsApi.issuerOptions(controller.signal)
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

function applyPreset(next: SalesReportPresetKey): void {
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

function setGranularity(value: SalesReportGranularity): void {
  granularity.value = value
  void loadOverview()
}

function handleIssuerChange(value: unknown): void {
  const next = typeof value === 'string' ? value : ALL_ISSUERS
  if (next === issuerSelectValue.value) {
    return
  }
  issuerSelectValue.value = next
  void loadOverview()
}

onMounted(() => {
  void Promise.all([loadIssuerOptions(), loadOverview()])
})

onBeforeUnmount(() => {
  overviewController?.abort()
  issuerOptionsController?.abort()
})
</script>

<template>
  <div class="p-3 min-w-0">
    <div v-if="!canRead" class="min-w-0">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('salesReport.noPermission')" class="py-12" />
    </div>

    <div v-else class="min-w-0">
      <div class="flex flex-col gap-3 min-w-0">
        <SalesReportFilterBar
          :preset="preset"
          :date-range="dateRange"
          :granularity="granularity"
          :can-select-issuer="canSelectIssuer"
          :issuer-select-value="issuerSelectValue"
          :issuer-options="issuerSelectOptions"
          :max-date="maxDate"
          :loading="loading"
          @update:date-range="dateRange = $event"
          @update:granularity="setGranularity"
          @update:issuer-select-value="handleIssuerChange"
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
              {{ t('salesReport.retry') }}
            </FaButton>
          </div>
        </FaAlert>

        <SalesReportKpiCards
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
                    {{ t('salesReport.charts.trendTitle') }}
                  </h2>
                  <p class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2" :title="trendDescription">
                    {{ trendDescription }}
                  </p>
                </header>
              </div>
              <SalesReportMetricToggle v-model="trendMetric" />
            </div>

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between relative">
              <span class="qs-type-compact-label">
                {{ t('salesReport.charts.salesTrendCaption') }}
              </span>
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="salesTrendOption"
                :loading="loading"
                :empty="trendEmpty"
                height="210px"
                :aria-label="trendSalesAria"
                :empty-text="t('salesReport.charts.empty')"
                update-mode="replace"
              />
            </div>

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between relative">
              <span class="qs-type-compact-label">
                {{ t('salesReport.charts.orderCountTrendCaption') }}
              </span>
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="orderCountTrendOption"
                :loading="loading"
                :empty="trendEmpty"
                height="140px"
                :aria-label="trendOrderCountAria"
                :empty-text="t('salesReport.charts.empty')"
                update-mode="replace"
              />
            </div>
          </FaCard>

          <SalesReportChartCard
            v-if="showIssuerRanking"
            icon="i-lucide:trophy"
            tone="amber"
            :title="t('salesReport.charts.issuerRankingTitle')"
            :description="issuerRankingDescription"
            :option="issuerRankingOption"
            :loading="loading"
            :empty="issuerRankingEmpty"
            :aria-label="issuerRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          >
            <template #actions>
              <SalesReportMetricToggle v-model="issuerMetric" />
            </template>
          </SalesReportChartCard>

          <SalesReportChartCard
            :class="{ 'xl:col-span-2': !showIssuerRanking }"
            icon="i-lucide:package"
            tone="blue"
            :title="t('salesReport.charts.productRankingTitle')"
            :description="productRankingDescription"
            :option="productRankingOption"
            :loading="loading"
            :empty="productRankingEmpty"
            :aria-label="productRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          >
            <template #actions>
              <SalesReportMetricToggle v-model="productMetric" />
            </template>
          </SalesReportChartCard>

          <SalesReportChartCard
            icon="i-lucide:map-pin"
            tone="sky"
            :title="t('salesReport.charts.regionRankingTitle')"
            :description="regionRankingDescription"
            :option="regionRankingOption"
            :loading="loading"
            :empty="regionRankingEmpty"
            :aria-label="regionRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          >
            <template #actions>
              <SalesReportMetricToggle v-model="regionMetric" />
            </template>
          </SalesReportChartCard>

          <SalesReportChartCard
            icon="i-lucide:truck"
            tone="violet"
            :title="t('salesReport.charts.fulfillmentTitle')"
            :description="fulfillmentDescription"
            :option="fulfillmentOption"
            :loading="loading"
            :empty="fulfillmentEmpty"
            :aria-label="fulfillmentAria"
            :empty-text="t('salesReport.charts.empty')"
          >
            <template #actions>
              <SalesReportMetricToggle v-model="fulfillmentMetric" />
            </template>
          </SalesReportChartCard>

          <SalesReportChartCard
            class="xl:col-span-2"
            icon="i-lucide:hand-coins"
            tone="primary"
            :title="t('salesReport.charts.collectionTitle')"
            :description="collectionDescription"
            :option="collectionOption"
            :loading="loading"
            :empty="collectionEmpty"
            :aria-label="collectionAria"
            :empty-text="t('salesReport.charts.empty')"
            height="300px"
          />
        </div>
      </div>
    </div>
  </div>
</template>
