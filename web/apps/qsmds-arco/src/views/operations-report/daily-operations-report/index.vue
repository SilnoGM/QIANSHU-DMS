<script setup lang="ts">
import type { CalendarDateRangeCompleteValue, CalendarDateRangeValue } from '@fantastic-admin/components'
import type {
  DailyOperationsReportCategoryLabels,
  DailyOperationsReportChartLabels,
  DailyOperationsReportGranularity,
  DailyOperationsReportMiscCategory,
  DailyOperationsReportPresetKey,
} from './daily-operations-report.logic'
import type {
  DailyOperationsReportIssuerOptionsDto,
  DailyOperationsReportOverviewDto,
} from '@/api/generated/types.gen'
import { parseDate } from '@internationalized/date'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import dailyOperationsReportsApi from '@/api/modules/daily-operations-reports'
import { CHART_SERIES_COLORS } from '@/components/business/QsChart/chart-theme'
import { useAppAuth } from '@/composables/app/auth'
import DailyOperationsReportChartCard from './components/DailyOperationsReportChartCard.vue'
import DailyOperationsReportFilterBar from './components/DailyOperationsReportFilterBar.vue'
import DailyOperationsReportKpiCards from './components/DailyOperationsReportKpiCards.vue'
import {
  ALL_ISSUERS,
  buildDailyOperationsCompanySplitOption,
  buildDailyOperationsCompositionOption,
  buildDailyOperationsMiscCategoryOption,
  buildDailyOperationsReportQuery,
  buildDailyOperationsTrendOption,
  buildIssuerSelectOptions,
  DAILY_OPERATIONS_REPORT_MISC_CATEGORIES,
  defaultGranularityForPreset,
  formatDailyOperationsFull,
  resolveDailyOperationsReportColors,
  resolvePresetRange,
  resolveShanghaiTodayKey,
} from './daily-operations-report.logic'

defineOptions({ name: 'OperationsReportDailyOperationsReport' })

const { t } = useI18n()
const { auth } = useAppAuth()
const appSettingsStore = useAppSettingsStore()
const canRead = computed(() => auth([
  'invoice-requests:read',
  'advertising-recharges:read-self',
  'advertising-recharges:read',
  'proxy-node-renewals:read-self',
  'proxy-node-renewals:read',
  'operating-misc-expenses:read',
  'operating-misc-expenses:read-self',
]))

const todayKey = resolveShanghaiTodayKey()
const maxDate = parseDate(todayKey)
const initialRange = resolvePresetRange('thisMonth', todayKey)

const preset = ref<DailyOperationsReportPresetKey>('thisMonth')
const dateFrom = ref(initialRange.dateFrom)
const dateTo = ref(initialRange.dateTo)
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: parseDate(initialRange.dateFrom),
  end: parseDate(initialRange.dateTo),
})
const granularity = ref<DailyOperationsReportGranularity>(defaultGranularityForPreset('thisMonth'))
const issuerSelectValue = ref<string>(ALL_ISSUERS)
const issuerOptions = ref<DailyOperationsReportIssuerOptionsDto | null>(null)
const overview = ref<DailyOperationsReportOverviewDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)

let overviewController: AbortController | null = null
let issuerOptionsController: AbortController | null = null

const canSelectIssuer = computed(() => (
  overview.value?.meta.canSelectIssuer === true
  && issuerOptions.value?.canSelectIssuer === true
))
const issuerSelectOptions = computed(() => buildIssuerSelectOptions(
  issuerOptions.value?.items ?? [],
  {
    all: t('dailyOperationsReport.charts.scopeAll'),
    disabled: t('dailyOperationsReport.filter.disabledIssuer'),
  },
))

const overviewGranularity = computed<DailyOperationsReportGranularity>(() =>
  overview.value?.meta.granularity ?? granularity.value)
const rangeLabel = computed(() =>
  dateFrom.value === dateTo.value ? dateFrom.value : `${dateFrom.value} ~ ${dateTo.value}`)
const scopeLabel = computed(() => {
  const meta = overview.value?.meta
  if (meta === undefined || meta.viewScope === 'SELF') {
    return t('dailyOperationsReport.charts.scopeSelf')
  }
  return meta.selectedIssuerName ?? t('dailyOperationsReport.charts.scopeAll')
})

const visibleDomains = computed(() => overview.value?.meta.visibleDomains ?? [])
const categories = computed(() => overview.value?.kpis.categories ?? [])
const totalCount = computed(() => overview.value?.kpis.totalCount ?? 0)
const miscCategory = computed(() => categories.value.find(item => item.domain === 'MISC'))
const showMiscCard = computed(() => visibleDomains.value.includes('MISC'))

const categoryLabels = computed<DailyOperationsReportCategoryLabels>(() => ({
  INVOICE: t('dailyOperationsReport.categories.INVOICE'),
  ADVERTISING: t('dailyOperationsReport.categories.ADVERTISING'),
  PROXY_NODE: t('dailyOperationsReport.categories.PROXY_NODE'),
  MISC: t('dailyOperationsReport.categories.MISC'),
}))
const chartLabels = computed<DailyOperationsReportChartLabels>(() => ({
  total: t('dailyOperationsReport.charts.total'),
  company: t('dailyOperationsReport.charts.company'),
  user: t('dailyOperationsReport.charts.user'),
  count: t('dailyOperationsReport.charts.count'),
  empty: t('dailyOperationsReport.charts.empty'),
}))
const combinedLabels = computed(() => ({
  ...categoryLabels.value,
  ...chartLabels.value,
}))
const miscCategoryLabels = computed<Record<DailyOperationsReportMiscCategory, string>>(() =>
  Object.fromEntries(DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.map(category => [
    category,
    t(`dailyOperationsReport.miscCategories.${category}`),
  ])) as Record<DailyOperationsReportMiscCategory, string>,
)
const chartColors = computed(() => resolveDailyOperationsReportColors(
  CHART_SERIES_COLORS[appSettingsStore.currentColorScheme === 'dark' ? 'dark' : 'light'],
))

const trendDescription = computed(() =>
  t('dailyOperationsReport.charts.trendDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const compositionDescription = computed(() =>
  t('dailyOperationsReport.charts.compositionDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const companySplitDescription = computed(() =>
  t('dailyOperationsReport.charts.companySplitDescription', { range: rangeLabel.value, scope: scopeLabel.value }))
const miscCategoryDescription = computed(() =>
  t('dailyOperationsReport.charts.miscCategoryDescription', { range: rangeLabel.value, scope: scopeLabel.value }))

const trendAria = computed(() => t('dailyOperationsReport.charts.trendAria', { range: rangeLabel.value }))
const compositionAria = computed(() => t('dailyOperationsReport.charts.compositionAria', { range: rangeLabel.value }))
const companySplitAria = computed(() => t('dailyOperationsReport.charts.companySplitAria', { range: rangeLabel.value }))
const miscCategoryAria = computed(() => t('dailyOperationsReport.charts.miscCategoryAria', { range: rangeLabel.value }))

const trendPoints = computed(() => overview.value?.trend ?? [])
const trendOption = computed(() => buildDailyOperationsTrendOption(
  trendPoints.value,
  overviewGranularity.value,
  visibleDomains.value,
  chartColors.value,
  combinedLabels.value,
))
const compositionOption = computed(() => buildDailyOperationsCompositionOption(
  categories.value,
  chartColors.value,
  combinedLabels.value,
  t('dailyOperationsReport.charts.compositionCenter'),
  formatDailyOperationsFull(overview.value?.kpis.totalAmountCny ?? null),
))
const companySplitOption = computed(() => buildDailyOperationsCompanySplitOption(
  categories.value,
  chartColors.value,
  combinedLabels.value,
))
const miscCategoryOption = computed(() => buildDailyOperationsMiscCategoryOption(
  overview.value?.miscCategoryDistribution ?? [],
  chartColors.value,
  miscCategoryLabels.value,
  chartLabels.value,
))

const trendEmpty = computed(() => !loading.value && totalCount.value === 0)
const compositionEmpty = computed(() => !loading.value && totalCount.value === 0)
const companySplitEmpty = computed(() => !loading.value && totalCount.value === 0)
const miscCategoryEmpty = computed(() => !loading.value && (miscCategory.value?.count ?? 0) === 0)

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
    const response = await dailyOperationsReportsApi.overview(
      buildDailyOperationsReportQuery({
        dateFrom: dateFrom.value,
        dateTo: dateTo.value,
        granularity: granularity.value,
        issuerSelectValue: issuerSelectValue.value,
        canSelectIssuer: canSelectIssuer.value,
      }),
      controller.signal,
    )
    if (!controller.signal.aborted) {
      overview.value = response.data
    }
  }
  catch (failure) {
    if (!controller.signal.aborted) {
      error.value = getApiClientFailureMessage(failure, t('dailyOperationsReport.loadFailed'))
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
    const response = await dailyOperationsReportsApi.issuerOptions(controller.signal)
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

function applyPreset(next: DailyOperationsReportPresetKey): void {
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

function setGranularity(value: DailyOperationsReportGranularity): void {
  granularity.value = value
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
      <FaEmpty icon="i-lucide:shield-alert" :title="t('dailyOperationsReport.noPermission')" class="py-12" />
    </div>

    <div v-else class="flex flex-col gap-4 min-w-0">
      <DailyOperationsReportFilterBar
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
            {{ t('dailyOperationsReport.retry') }}
          </FaButton>
        </div>
      </FaAlert>

      <DailyOperationsReportKpiCards
        :kpis="overview?.kpis ?? null"
        :loading="loading && overview === null"
      />

      <div
        v-if="overview !== null || loading"
        class="gap-3 grid grid-cols-1 min-w-0 xl:grid-cols-2"
      >
        <DailyOperationsReportChartCard
          class="xl:col-span-2"
          icon="i-lucide:chart-line"
          tone="primary"
          :title="t('dailyOperationsReport.charts.trendTitle')"
          :description="trendDescription"
          :option="trendOption"
          :loading="loading"
          :empty="trendEmpty"
          :aria-label="trendAria"
          :empty-text="t('dailyOperationsReport.charts.empty')"
          height="320px"
        />

        <DailyOperationsReportChartCard
          icon="i-lucide:chart-pie"
          tone="violet"
          :title="t('dailyOperationsReport.charts.compositionTitle')"
          :description="compositionDescription"
          :option="compositionOption"
          :loading="loading"
          :empty="compositionEmpty"
          :aria-label="compositionAria"
          :empty-text="t('dailyOperationsReport.charts.empty')"
          height="300px"
        />

        <DailyOperationsReportChartCard
          icon="i-lucide:scale"
          tone="blue"
          :title="t('dailyOperationsReport.charts.companySplitTitle')"
          :description="companySplitDescription"
          :option="companySplitOption"
          :loading="loading"
          :empty="companySplitEmpty"
          :aria-label="companySplitAria"
          :empty-text="t('dailyOperationsReport.charts.empty')"
          height="300px"
        />

        <DailyOperationsReportChartCard
          v-if="showMiscCard"
          class="xl:col-span-2"
          icon="i-lucide:list-checks"
          tone="amber"
          :title="t('dailyOperationsReport.charts.miscCategoryTitle')"
          :description="miscCategoryDescription"
          :option="miscCategoryOption"
          :loading="loading"
          :empty="miscCategoryEmpty"
          :aria-label="miscCategoryAria"
          :empty-text="t('dailyOperationsReport.charts.empty')"
          height="420px"
        />
      </div>
    </div>
  </div>
</template>
