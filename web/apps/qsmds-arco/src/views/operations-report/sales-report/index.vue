<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type { SalesReportGranularity, SalesReportPresetKey } from './sales-report.logic'
import type { SalesReportIssuerOptionsDto, SalesReportOverviewDto } from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import salesReportsApi from '@/api/modules/sales-reports'
import QsChart from '@/components/business/QsChart/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { formatTwdFull } from '../personal-home/home.logic'
import SalesReportChartCard from './components/SalesReportChartCard.vue'
import SalesReportFilterBar from './components/SalesReportFilterBar.vue'
import SalesReportKpiCards from './components/SalesReportKpiCards.vue'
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
  t('salesReport.charts.issuerRankingDescription', { range: rangeLabel.value }))
const productRankingDescription = computed(() =>
  t('salesReport.charts.productRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const regionRankingDescription = computed(() =>
  t('salesReport.charts.regionRankingDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const collectionDescription = computed(() =>
  t('salesReport.charts.collectionDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const trendSalesAria = computed(() =>
  t('salesReport.charts.trendSalesAria', { range: rangeLabel.value }))
const trendOrderCountAria = computed(() =>
  t('salesReport.charts.trendOrderCountAria', { range: rangeLabel.value }))
const issuerRankingAria = computed(() =>
  t('salesReport.charts.issuerRankingAria', { range: rangeLabel.value }))
const productRankingAria = computed(() =>
  t('salesReport.charts.productRankingAria', { range: rangeLabel.value }))
const regionRankingAria = computed(() =>
  t('salesReport.charts.regionRankingAria', { range: rangeLabel.value }))
const collectionAria = computed(() =>
  t('salesReport.charts.collectionAria', { range: rangeLabel.value }))

const trendPoints = computed(() => overview.value?.trend ?? [])
const salesTrendOption = computed(() =>
  buildSalesTrendOption(trendPoints.value, overviewGranularity.value))
const orderCountTrendOption = computed(() =>
  buildOrderCountTrendOption(trendPoints.value, overviewGranularity.value))
const trendEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.orderCount ?? 0) === 0)

const showIssuerRanking = computed(() => (
  overview.value?.meta.viewScope === 'ALL'
  && overview.value?.meta.selectedIssuerUserId === null
))
const issuerRankingOption = computed(() => buildHorizontalRankingOption({
  items: (overview.value?.issuerRanking ?? []).map(item => ({
    label: item.displayName,
    value: Number(item.salesAmount),
    tooltip: `销售额：${formatTwdFull(item.salesAmount)}<br/>订单数：${item.orderCount} 单`,
  })),
  seriesName: t('salesReport.kpi.salesAmount'),
  valueType: 'amount',
}))
const issuerRankingEmpty = computed(() =>
  !loading.value && (overview.value?.issuerRanking.length ?? 0) === 0)

const productRankingOption = computed(() => buildHorizontalRankingOption({
  items: (overview.value?.productRanking ?? []).map(item => ({
    label: item.productName,
    value: item.orderCount,
    tooltip: `单量：${item.orderCount} 单`,
  })),
  seriesName: t('salesReport.kpi.orderCount'),
  valueType: 'count',
}))
const productRankingEmpty = computed(() =>
  !loading.value && (overview.value?.productRanking.length ?? 0) === 0)

const cityItems = computed(() => overview.value?.cityRanking ?? [])
const regionRankingOption = computed(() => buildHorizontalRankingOption({
  items: cityItems.value.map(item => ({
    label: item.regionName,
    value: Number(item.salesAmount),
    tooltip: `销售额：${formatTwdFull(item.salesAmount)}<br/>订单数：${item.orderCount} 单`,
  })),
  seriesName: t('salesReport.kpi.salesAmount'),
  valueType: 'amount',
}))
const regionRankingEmpty = computed(() =>
  !loading.value && cityItems.value.length === 0)

const fulfillmentItems = computed(() =>
  (overview.value?.fulfillmentStatusDistribution ?? []).map(item => ({
    label: t(`salesReport.charts.fulfillmentStatus.${item.status}`),
    value: item.orderCount,
    tooltip: `订单数：${item.orderCount} 单<br/>销售额：${formatTwdFull(item.salesAmount)}`,
  })))
const fulfillmentOption = computed(() => buildHorizontalRankingOption({
  items: fulfillmentItems.value,
  seriesName: t('salesReport.kpi.orderCount'),
  valueType: 'count',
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

function applyPreset(next: Exclude<SalesReportPresetKey, 'custom'>): void {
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
  <div class="min-w-0">
    <FaPageHeader :title="t('salesReport.title')" :description="t('salesReport.description')" />

    <FaPageMain v-if="!canRead" class="min-w-0">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('salesReport.noPermission')" class="py-12" />
    </FaPageMain>

    <FaPageMain v-else class="min-w-0">
      <div class="flex flex-col gap-4 min-w-0">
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
          class="gap-4 grid grid-cols-1 min-w-0 xl:grid-cols-2"
        >
          <FaCard
            class="py-0 gap-0 min-w-0 xl:col-span-2"
            content-class="flex flex-col gap-3 p-4 min-w-0"
          >
            <div class="flex gap-3 min-w-0 items-start justify-between">
              <div class="flex gap-2.5 min-w-0 items-start">
                <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-8 items-center justify-center dark:bg-primary/15">
                  <FaIcon name="i-lucide:chart-line" class="size-4" aria-hidden="true" />
                </span>
                <header class="min-w-0">
                  <h2 class="qs-type-component-title m-0">
                    {{ t('salesReport.charts.trendTitle') }}
                  </h2>
                  <p class="qs-type-meta m-0 mt-0.5">
                    {{ trendDescription }}
                  </p>
                </header>
              </div>
            </div>

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label">
                {{ t('salesReport.charts.salesTrendCaption') }}
              </span>
            </div>
            <QsChart
              :option="salesTrendOption"
              :loading="loading"
              :empty="trendEmpty"
              height="210px"
              :aria-label="trendSalesAria"
              :empty-text="t('salesReport.charts.empty')"
              update-mode="replace"
            />

            <div class="pt-3 border-t border-border/50 flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label">
                {{ t('salesReport.charts.orderCountTrendCaption') }}
              </span>
            </div>
            <QsChart
              :option="orderCountTrendOption"
              :loading="loading"
              :empty="trendEmpty"
              height="140px"
              :aria-label="trendOrderCountAria"
              :empty-text="t('salesReport.charts.empty')"
              update-mode="replace"
            />
          </FaCard>

          <SalesReportChartCard
            v-if="showIssuerRanking"
            icon="i-lucide:trophy"
            :title="t('salesReport.charts.issuerRankingTitle')"
            :description="issuerRankingDescription"
            :option="issuerRankingOption"
            :loading="loading"
            :empty="issuerRankingEmpty"
            :aria-label="issuerRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          />

          <SalesReportChartCard
            :class="{ 'xl:col-span-2': !showIssuerRanking }"
            icon="i-lucide:package"
            :title="t('salesReport.charts.productRankingTitle')"
            :description="productRankingDescription"
            :option="productRankingOption"
            :loading="loading"
            :empty="productRankingEmpty"
            :aria-label="productRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          />

          <SalesReportChartCard
            icon="i-lucide:map-pin"
            :title="t('salesReport.charts.regionRankingTitle')"
            :description="regionRankingDescription"
            :option="regionRankingOption"
            :loading="loading"
            :empty="regionRankingEmpty"
            :aria-label="regionRankingAria"
            :empty-text="t('salesReport.charts.empty')"
          />

          <SalesReportChartCard
            icon="i-lucide:truck"
            :title="t('salesReport.charts.fulfillmentTitle')"
            :description="t('salesReport.charts.fulfillmentDescription')"
            :option="fulfillmentOption"
            :loading="loading"
            :empty="fulfillmentEmpty"
            :aria-label="t('salesReport.charts.fulfillmentAria')"
            :empty-text="t('salesReport.charts.empty')"
          />

          <SalesReportChartCard
            class="xl:col-span-2"
            icon="i-lucide:hand-coins"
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
    </FaPageMain>
  </div>
</template>
