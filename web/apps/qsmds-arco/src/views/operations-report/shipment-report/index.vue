<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type {
  ShipmentReportContainerMetric,
  ShipmentReportCountMetric,
  ShipmentReportGranularity,
  ShipmentReportPresetKey,
  ShipmentReportTimelinessMetric,
} from './shipment-report.logic'
import type { ShipmentReportIssuerOptionsDto, ShipmentReportOverviewDto } from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import shipmentReportsApi from '@/api/modules/shipment-reports'
import QsChart from '@/components/business/QsChart/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { REPORT_CARD_TONE_CLASSES } from '../shared/report-card-theme'
import ShipmentReportChartCard from './components/ShipmentReportChartCard.vue'
import ShipmentReportFilterBar from './components/ShipmentReportFilterBar.vue'
import ShipmentReportKpiCards from './components/ShipmentReportKpiCards.vue'
import ShipmentReportMetricToggle from './components/ShipmentReportMetricToggle.vue'
import {
  ALL_ISSUERS,
  ALL_PURCHASE_TYPES,
  buildContainerVolumeTrendOption,
  buildHorizontalRankingOption,
  buildIssuerSelectOptions,
  buildPurchaseTypeSelectOptions,
  buildShipmentFlowTrendOption,
  buildShipmentReportQuery,
  buildStorageTrendOption,
  buildTimelinessTrendOption,
  defaultGranularityForPreset,
  formatContainerMetricValue,
  formatShipmentCount,
  resolveIssuerFilterValue,
  resolvePresetRange,
  resolvePurchaseTypeFilterValue,
  resolveShanghaiTodayKey,
  SHIPMENT_REPORT_DEFAULT_METRICS,
  sortShipmentRankingByMetric,
} from './shipment-report.logic'

defineOptions({ name: 'OperationsReportShipmentReport' })

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth(['purchase-orders:read', 'purchase-orders:payment']))

const todayKey = resolveShanghaiTodayKey()
const maxDate = parseDate(todayKey)
const initialRange = resolvePresetRange('thisMonth', todayKey)

const preset = ref<ShipmentReportPresetKey>('thisMonth')
const dateFrom = ref(initialRange.dateFrom)
const dateTo = ref(initialRange.dateTo)
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: parseDate(initialRange.dateFrom),
  end: parseDate(initialRange.dateTo),
})
const granularity = ref<ShipmentReportGranularity>(defaultGranularityForPreset('thisMonth'))
const purchaseType = ref<string>(ALL_PURCHASE_TYPES)
const issuerSelectValue = ref<string>(ALL_ISSUERS)
const issuerOptions = ref<ShipmentReportIssuerOptionsDto | null>(null)
const overview = ref<ShipmentReportOverviewDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const trendMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.trend)
const stageMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.stage)
const warehouseMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.warehouse)
const channelMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.channel)
const issuerMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.issuer)
const storageMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.storage)
const storageTrendMetric = ref<ShipmentReportCountMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.storageTrend)
const containerMetric = ref<ShipmentReportContainerMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.containerVolume)
const timelinessMetric = ref<ShipmentReportTimelinessMetric>(SHIPMENT_REPORT_DEFAULT_METRICS.timeliness)

let overviewController: AbortController | null = null
let issuerOptionsController: AbortController | null = null

const canSelectIssuer = computed(() => (
  overview.value?.meta.canSelectIssuer === true
  && issuerOptions.value?.canSelectIssuer === true
))
const issuerSelectOptions = computed(() =>
  buildIssuerSelectOptions(issuerOptions.value?.items ?? []))
const purchaseTypeOptions = computed(() =>
  buildPurchaseTypeSelectOptions(overview.value?.meta.includesStockPurchase ?? true))

const countMetricOptions = computed(() => [
  { value: 'shipmentCount', label: t('shipmentReport.charts.metric.shipmentCount') },
  { value: 'quantity', label: t('shipmentReport.charts.metric.quantity') },
])
const containerMetricOptions = computed(() => [
  { value: 'containerBatchCount', label: t('shipmentReport.charts.containerMetric.containerBatchCount') },
  { value: 'packageCount', label: t('shipmentReport.charts.containerMetric.packageCount') },
  { value: 'grossWeightKg', label: t('shipmentReport.charts.containerMetric.grossWeightKg') },
  { value: 'volumeCai', label: t('shipmentReport.charts.containerMetric.volumeCai') },
  { value: 'chargeableVolumeCai', label: t('shipmentReport.charts.containerMetric.chargeableVolumeCai') },
])
const timelinessMetricOptions = computed(() => [
  { value: 'avg', label: t('shipmentReport.charts.timelinessMetric.avg') },
  { value: 'p50', label: t('shipmentReport.charts.timelinessMetric.p50') },
  { value: 'p90', label: t('shipmentReport.charts.timelinessMetric.p90') },
])

const overviewGranularity = computed<ShipmentReportGranularity>(() =>
  overview.value?.meta.granularity ?? granularity.value)
const rangeLabel = computed(() =>
  dateFrom.value === dateTo.value ? dateFrom.value : `${dateFrom.value} ~ ${dateTo.value}`)
const scopeLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF') {
    return t('shipmentReport.charts.scopeSelf')
  }
  return meta.selectedIssuerName ?? t('shipmentReport.charts.scopeAll')
})
const containerMeteringLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF' || meta.selectedIssuerUserId !== null) {
    return t('shipmentReport.charts.containerScopeOwn')
  }
  return t('shipmentReport.charts.containerScopeAll')
})

const flowTrendDescription = computed(() =>
  t('shipmentReport.charts.trendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const stageDescription = computed(() =>
  t('shipmentReport.charts.stageDescription', { scope: scopeLabel.value }))
const warehouseDescription = computed(() =>
  t('shipmentReport.charts.warehouseDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const channelDescription = computed(() =>
  t('shipmentReport.charts.channelDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const issuerDescription = computed(() =>
  issuerMetric.value === 'quantity'
    ? t('shipmentReport.charts.issuerQuantityDescription', { range: rangeLabel.value, scope: scopeLabel.value })
    : t('shipmentReport.charts.issuerCountDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const timelinessDescription = computed(() =>
  t('shipmentReport.charts.timelinessDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const containerDescription = computed(() =>
  t('shipmentReport.charts.containerDescription', {
    range: rangeLabel.value,
    scope: scopeLabel.value,
    metering: containerMeteringLabel.value,
  }))
const storageDescription = computed(() =>
  t('shipmentReport.charts.storageDescription', { scope: scopeLabel.value }))
const storageTrendDescription = computed(() =>
  t('shipmentReport.charts.storageTrendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const flowTrendAria = computed(() =>
  t('shipmentReport.charts.trendAria', { range: rangeLabel.value }))
const stageAria = computed(() =>
  stageMetric.value === 'quantity'
    ? t('shipmentReport.charts.stageQuantityAria', { scope: scopeLabel.value })
    : t('shipmentReport.charts.stageCountAria', { scope: scopeLabel.value }))
const warehouseAria = computed(() =>
  t('shipmentReport.charts.warehouseAria', { range: rangeLabel.value }))
const channelAria = computed(() =>
  t('shipmentReport.charts.channelAria', { range: rangeLabel.value }))
const issuerAria = computed(() =>
  issuerMetric.value === 'quantity'
    ? t('shipmentReport.charts.issuerQuantityAria', { range: rangeLabel.value })
    : t('shipmentReport.charts.issuerCountAria', { range: rangeLabel.value }))
const timelinessAria = computed(() =>
  t('shipmentReport.charts.timelinessAria', { range: rangeLabel.value }))
const containerAria = computed(() =>
  t('shipmentReport.charts.containerAria', { range: rangeLabel.value }))
const storageAria = computed(() =>
  t('shipmentReport.charts.storageAria', { scope: scopeLabel.value }))
const storageTrendAria = computed(() =>
  t('shipmentReport.charts.storageTrendAria', { range: rangeLabel.value }))

function metricLabel(metric: ShipmentReportCountMetric): string {
  return metric === 'quantity'
    ? t('shipmentReport.charts.metric.quantityLabel')
    : t('shipmentReport.charts.metric.shipmentCountLabel')
}

function metricValue(
  item: { shipmentCount: number, quantity: number },
  metric: ShipmentReportCountMetric,
): number {
  return metric === 'quantity' ? item.quantity : item.shipmentCount
}

function countTooltip(
  item: { shipmentCount: number, quantity: number },
  metric: ShipmentReportCountMetric,
): string {
  const shipmentText = `${t('shipmentReport.charts.metric.shipmentCountLabel')}：${formatShipmentCount(item.shipmentCount)} ${t('shipmentReport.kpi.shipmentUnit')}`
  const quantityText = `${t('shipmentReport.charts.metric.quantityLabel')}：${formatShipmentCount(item.quantity)} ${t('shipmentReport.kpi.quantityUnit')}`
  return metric === 'quantity'
    ? `${quantityText}<br/>${shipmentText}`
    : `${shipmentText}<br/>${quantityText}`
}

const trendPoints = computed(() => overview.value?.trend ?? [])
const flowTrendOption = computed(() =>
  buildShipmentFlowTrendOption(trendPoints.value, overviewGranularity.value, trendMetric.value))
const trendEmpty = computed(() =>
  !loading.value && trendPoints.value.every(point =>
    point.shippedCount + point.receivedCount + point.containerLoadedCount
    + point.seaExpressCount + point.deliveredCount === 0))

const stageItems = computed(() => (overview.value?.stageDistribution ?? []).map(item => ({
  label: t(`shipmentReport.charts.stage.${item.stage}`),
  value: metricValue(item, stageMetric.value),
  tooltip: countTooltip(item, stageMetric.value),
})))
const stageOption = computed(() => buildHorizontalRankingOption({
  items: stageItems.value,
  seriesName: metricLabel(stageMetric.value),
}))
const stageEmpty = computed(() =>
  !loading.value && (overview.value?.kpis.shippedShipmentCount ?? 0) === 0)

const warehouseItems = computed(() =>
  sortShipmentRankingByMetric(
    overview.value?.warehouseRanking ?? [],
    warehouseMetric.value,
  ).map(item => ({
    label: item.warehouseLabel,
    value: metricValue(item, warehouseMetric.value),
    tooltip: countTooltip(item, warehouseMetric.value),
  })))
const warehouseOption = computed(() => buildHorizontalRankingOption({
  items: warehouseItems.value,
  seriesName: metricLabel(warehouseMetric.value),
}))
const warehouseEmpty = computed(() =>
  !loading.value && (overview.value?.warehouseRanking.length ?? 0) === 0)

const channelItems = computed(() => (overview.value?.channelDistribution ?? []).map(item => ({
  label: t(`shipmentReport.charts.channel.${item.channel}`),
  value: metricValue(item, channelMetric.value),
  tooltip: countTooltip(item, channelMetric.value),
})))
const channelOption = computed(() => buildHorizontalRankingOption({
  items: channelItems.value,
  seriesName: metricLabel(channelMetric.value),
}))
const channelEmpty = computed(() =>
  !loading.value && (overview.value?.channelDistribution ?? [])
    .reduce((sum, item) => sum + item.shipmentCount, 0) === 0)

const showIssuerCard = computed(() =>
  overview.value?.meta.canSelectIssuer === true
  && overview.value?.meta.selectedIssuerUserId === null)
const issuerItems = computed(() =>
  sortShipmentRankingByMetric(
    overview.value?.issuerRanking ?? [],
    issuerMetric.value,
  ).map(item => ({
    label: item.displayName,
    value: metricValue(item, issuerMetric.value),
    tooltip: countTooltip(item, issuerMetric.value),
  })))
const issuerOption = computed(() => buildHorizontalRankingOption({
  items: issuerItems.value,
  seriesName: metricLabel(issuerMetric.value),
}))
const issuerEmpty = computed(() =>
  !loading.value && (overview.value?.issuerRanking.length ?? 0) === 0)

const timelinessPoints = computed(() => overview.value?.timelinessTrend ?? [])
const timelinessOption = computed(() =>
  buildTimelinessTrendOption(timelinessPoints.value, overviewGranularity.value, timelinessMetric.value))
const timelinessEmpty = computed(() =>
  !loading.value && timelinessPoints.value.every(point =>
    point.shipToReceiveSampleCount === 0
    && point.receiveToDepartSampleCount === 0
    && point.departToDeliverSampleCount === 0))

const containerPoints = computed(() => overview.value?.containerVolumeTrend ?? [])
const containerOption = computed(() =>
  buildContainerVolumeTrendOption(containerPoints.value, overviewGranularity.value, containerMetric.value))
const containerEmpty = computed(() =>
  !loading.value && containerPoints.value.every(point =>
    point.containerBatchCount === 0 && point.packageCount === 0))
const containerSummaryItems = computed(() => {
  const summary = overview.value?.containerVolumeSummary
  const definitions = [
    { key: 'containerBatchCount', metric: 'containerBatchCount' },
    { key: 'packageCount', metric: 'packageCount' },
    { key: 'grossWeightKg', metric: 'grossWeightKg' },
    { key: 'volumeCai', metric: 'volumeCai' },
    { key: 'chargeableVolumeCai', metric: 'chargeableVolumeCai' },
  ] as const
  return definitions.map((definition) => {
    const raw = summary === undefined ? null : summary[definition.metric]
    const value = raw === null ? '—' : formatContainerMetricValue(definition.metric, raw)
    return {
      key: definition.key,
      label: t(`shipmentReport.charts.containerSummary.${definition.key}`),
      value,
    }
  })
})

const storageItems = computed(() =>
  sortShipmentRankingByMetric(
    overview.value?.storageOverview.items ?? [],
    storageMetric.value,
  ).map(item => ({
    label: `${t(`shipmentReport.charts.storageScope.${item.locationScope}`)} · ${item.warehouseLabel}`,
    value: metricValue(item, storageMetric.value),
    tooltip: countTooltip(item, storageMetric.value),
  })))
const storageOption = computed(() => buildHorizontalRankingOption({
  items: storageItems.value,
  seriesName: metricLabel(storageMetric.value),
}))
const storageEmpty = computed(() =>
  !loading.value && (overview.value?.storageOverview.totalShipmentCount ?? 0) === 0)

const storageTrendPoints = computed(() => overview.value?.storageTrend ?? [])
const storageTrendOption = computed(() =>
  buildStorageTrendOption(storageTrendPoints.value, overviewGranularity.value, storageTrendMetric.value))
const storageTrendEmpty = computed(() =>
  !loading.value && storageTrendPoints.value.every(point =>
    point.releasedShipmentCount === 0 && point.claimedShipmentCount === 0))

function setTrendMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    trendMetric.value = value
  }
}

function setStageMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    stageMetric.value = value
  }
}

function setWarehouseMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    warehouseMetric.value = value
  }
}

function setChannelMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    channelMetric.value = value
  }
}

function setIssuerMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    issuerMetric.value = value
  }
}

function setStorageMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    storageMetric.value = value
  }
}

function setStorageTrendMetric(value: string): void {
  if (value === 'shipmentCount' || value === 'quantity') {
    storageTrendMetric.value = value
  }
}

function setContainerMetric(value: string): void {
  if (
    value === 'containerBatchCount'
    || value === 'packageCount'
    || value === 'grossWeightKg'
    || value === 'volumeCai'
    || value === 'chargeableVolumeCai'
  ) {
    containerMetric.value = value
  }
}

function setTimelinessMetric(value: string): void {
  if (value === 'avg' || value === 'p50' || value === 'p90') {
    timelinessMetric.value = value
  }
}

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
    const response = await shipmentReportsApi.overview(
      buildShipmentReportQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        purchaseType: resolvePurchaseTypeFilterValue(purchaseType.value),
        issuerUserId: resolveIssuerFilterValue(
          issuerSelectValue.value,
          canSelectIssuer.value,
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
      error.value = getApiClientFailureMessage(failure, t('shipmentReport.loadFailed'))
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
    const response = await shipmentReportsApi.issuerOptions(controller.signal)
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

function applyPreset(next: ShipmentReportPresetKey): void {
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

function setGranularity(value: ShipmentReportGranularity): void {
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

function handleIssuerChange(value: unknown): void {
  const next = typeof value === 'string' && value !== '' ? value : ALL_ISSUERS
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
      <FaEmpty icon="i-lucide:shield-alert" :title="t('shipmentReport.noPermission')" class="py-12" />
    </div>

    <div v-else class="min-w-0">
      <div class="flex flex-col gap-3 min-w-0">
        <ShipmentReportFilterBar
          :preset="preset"
          :date-range="dateRange"
          :granularity="granularity"
          :purchase-type="purchaseType"
          :purchase-type-options="purchaseTypeOptions"
          :can-select-issuer="canSelectIssuer"
          :issuer-select-value="issuerSelectValue"
          :issuer-options="issuerSelectOptions"
          :max-date="maxDate"
          :loading="loading"
          @update:date-range="dateRange = $event"
          @update:granularity="setGranularity"
          @update:purchase-type="handlePurchaseTypeChange"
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
              {{ t('shipmentReport.retry') }}
            </FaButton>
          </div>
        </FaAlert>

        <ShipmentReportKpiCards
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
                    {{ t('shipmentReport.charts.trendTitle') }}
                  </h2>
                  <p class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2" :title="flowTrendDescription">
                    {{ flowTrendDescription }}
                  </p>
                </header>
              </div>
              <ShipmentReportMetricToggle
                :model-value="trendMetric"
                :options="countMetricOptions"
                @update:model-value="setTrendMetric"
              />
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="flowTrendOption"
                :loading="loading"
                :empty="trendEmpty"
                height="300px"
                :aria-label="flowTrendAria"
                :empty-text="t('shipmentReport.charts.empty')"
                update-mode="replace"
              />
            </div>
          </FaCard>

          <ShipmentReportChartCard
            icon="i-lucide:workflow"
            tone="amber"
            :title="t('shipmentReport.charts.stageTitle')"
            :description="stageDescription"
            :option="stageOption"
            :loading="loading"
            :empty="stageEmpty"
            :aria-label="stageAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="stageMetric"
                :options="countMetricOptions"
                @update:model-value="setStageMetric"
              />
            </template>
          </ShipmentReportChartCard>

          <ShipmentReportChartCard
            icon="i-lucide:warehouse"
            tone="blue"
            :title="t('shipmentReport.charts.warehouseTitle')"
            :description="warehouseDescription"
            :option="warehouseOption"
            :loading="loading"
            :empty="warehouseEmpty"
            :aria-label="warehouseAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="warehouseMetric"
                :options="countMetricOptions"
                @update:model-value="setWarehouseMetric"
              />
            </template>
          </ShipmentReportChartCard>

          <ShipmentReportChartCard
            icon="i-lucide:ship"
            tone="violet"
            :title="t('shipmentReport.charts.channelTitle')"
            :description="channelDescription"
            :option="channelOption"
            :loading="loading"
            :empty="channelEmpty"
            :aria-label="channelAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="channelMetric"
                :options="countMetricOptions"
                @update:model-value="setChannelMetric"
              />
            </template>
          </ShipmentReportChartCard>

          <ShipmentReportChartCard
            v-if="showIssuerCard"
            icon="i-lucide:user-round"
            tone="sky"
            :title="t('shipmentReport.charts.issuerTitle')"
            :description="issuerDescription"
            :option="issuerOption"
            :loading="loading"
            :empty="issuerEmpty"
            :aria-label="issuerAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="issuerMetric"
                :options="countMetricOptions"
                @update:model-value="setIssuerMetric"
              />
            </template>
          </ShipmentReportChartCard>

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
                  <FaIcon name="i-lucide:timer" class="size-4" aria-hidden="true" />
                </span>
                <header class="min-w-0">
                  <h2 class="text-sm text-foreground leading-5 tracking-tight font-semibold m-0 sm:text-base sm:leading-6">
                    {{ t('shipmentReport.charts.timelinessTitle') }}
                  </h2>
                  <p class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2" :title="timelinessDescription">
                    {{ timelinessDescription }}
                  </p>
                </header>
              </div>
              <ShipmentReportMetricToggle
                :model-value="timelinessMetric"
                :options="timelinessMetricOptions"
                @update:model-value="setTimelinessMetric"
              />
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="timelinessOption"
                :loading="loading"
                :empty="timelinessEmpty"
                height="300px"
                :aria-label="timelinessAria"
                :empty-text="t('shipmentReport.charts.empty')"
                update-mode="replace"
              />
            </div>
          </FaCard>

          <FaCard
            class="group py-0 border-border/70 gap-0 min-w-0 shadow-sm transition-shadow duration-200 overflow-hidden xl:col-span-2 hover:shadow-md motion-reduce:transition-none"
            content-class="relative flex flex-col gap-3 p-4 sm:p-5 min-w-0"
          >
            <span
              class="rounded-full opacity-60 size-44 pointer-events-none absolute blur-3xl -right-12 -top-20"
              :class="REPORT_CARD_TONE_CLASSES.blue.glow"
              aria-hidden="true"
            />
            <div class="flex gap-3 min-w-0 items-start justify-between relative">
              <div class="flex gap-3 min-w-0 items-center">
                <span class="rounded-xl flex shrink-0 size-9 ring-1 ring-inset items-center justify-center" :class="REPORT_CARD_TONE_CLASSES.blue.icon">
                  <FaIcon name="i-lucide:container" class="size-4" aria-hidden="true" />
                </span>
                <header class="min-w-0">
                  <h2 class="text-sm text-foreground leading-5 tracking-tight font-semibold m-0 sm:text-base sm:leading-6">
                    {{ t('shipmentReport.charts.containerTitle') }}
                  </h2>
                  <p class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2" :title="containerDescription">
                    {{ containerDescription }}
                  </p>
                </header>
              </div>
              <ShipmentReportMetricToggle
                :model-value="containerMetric"
                :options="containerMetricOptions"
                @update:model-value="setContainerMetric"
              />
            </div>
            <div class="gap-2 grid grid-cols-2 min-w-0 relative sm:grid-cols-3 xl:grid-cols-5">
              <div
                v-for="item in containerSummaryItems"
                :key="item.key"
                class="p-2.5 border border-border/50 rounded-lg bg-muted/25 flex flex-col gap-1 min-w-0"
              >
                <span class="qs-type-compact-label truncate">{{ item.label }}</span>
                <strong
                  class="text-base leading-6 font-mono font-semibold truncate tabular-nums sm:text-lg"
                  :title="item.value"
                >
                  {{ item.value }}
                </strong>
              </div>
            </div>
            <div class="min-w-0 relative">
              <QsChart
                :option="containerOption"
                :loading="loading"
                :empty="containerEmpty"
                height="300px"
                :aria-label="containerAria"
                :empty-text="t('shipmentReport.charts.empty')"
                update-mode="replace"
              />
            </div>
          </FaCard>

          <ShipmentReportChartCard
            icon="i-lucide:archive"
            tone="amber"
            :title="t('shipmentReport.charts.storageTitle')"
            :description="storageDescription"
            :option="storageOption"
            :loading="loading"
            :empty="storageEmpty"
            :aria-label="storageAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="storageMetric"
                :options="countMetricOptions"
                @update:model-value="setStorageMetric"
              />
            </template>
          </ShipmentReportChartCard>

          <ShipmentReportChartCard
            icon="i-lucide:history"
            tone="violet"
            :title="t('shipmentReport.charts.storageTrendTitle')"
            :description="storageTrendDescription"
            :option="storageTrendOption"
            :loading="loading"
            :empty="storageTrendEmpty"
            :aria-label="storageTrendAria"
            :empty-text="t('shipmentReport.charts.empty')"
          >
            <template #actions>
              <ShipmentReportMetricToggle
                :model-value="storageTrendMetric"
                :options="countMetricOptions"
                @update:model-value="setStorageTrendMetric"
              />
            </template>
          </ShipmentReportChartCard>
        </div>
      </div>
    </div>
  </div>
</template>
