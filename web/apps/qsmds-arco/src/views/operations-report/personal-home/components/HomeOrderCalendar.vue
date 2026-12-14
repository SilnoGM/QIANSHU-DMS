<script setup lang="ts">
import type { SalesOrderCalendarDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import { getApiClientFailureMessage } from '@/api/errors'
import salesOrdersApi from '@/api/modules/sales-orders'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { formatComparisonPercent } from '../home.logic'

defineOptions({ name: 'HomeOrderCalendar' })

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth('sales-orders:read'))
const isManagementView = computed(() => auth('sales-performance:read-team') || auth('sales-performance:manage'))

const WEEKDAY_KEYS = [
  'weekdaySun',
  'weekdayMon',
  'weekdayTue',
  'weekdayWed',
  'weekdayThu',
  'weekdayFri',
  'weekdaySat',
] as const
const WEEKDAY_ORDER = [1, 2, 3, 4, 5, 6, 0] as const
const TIME_FORMATTER = new Intl.DateTimeFormat('zh-TW', {
  timeZone: 'Asia/Shanghai',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
})
const AVATAR_TONES = ['avatar-tone-0', 'avatar-tone-1', 'avatar-tone-2', 'avatar-tone-3'] as const
const HEAT_THRESHOLDS = {
  // goldMin 是绿档上界：金额严格大于该值才进入金色档。
  operations: { redMax: 40_000, amberMax: 100_000, goldMin: 200_000 },
  management: { redMax: 200_000, amberMax: 450_000, goldMin: 800_000 },
} as const
const CUSTOMER_NAME_DISPLAY_LIMIT = 3

function shanghaiTodayKey(): string {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(new Date())
  const part = (type: string): string => parts.find(item => item.type === type)?.value ?? ''
  return `${part('year')}-${part('month')}-${part('day')}`
}

const todayKey = shanghaiTodayKey()
const currentMonth = ref(todayKey.slice(0, 7))
const selectedDate = ref(todayKey)
const calendar = ref<SalesOrderCalendarDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const detailLoading = ref(false)
const detailError = ref<string | null>(null)
const detailModalOpen = ref(false)
const isNarrow = ref(false)
let controller: AbortController | null = null
let narrowMedia: MediaQueryList | null = null

const monthDate = computed(() => {
  const [year, month] = currentMonth.value.split('-').map(Number)
  return { year, month }
})
const monthLabel = computed(() => t('home.orderCalendar.monthLabel', monthDate.value))
const summary = computed(() => calendar.value?.summary ?? null)
const salesAmountYearOverYearComparison = computed(() => (
  formatComparisonPercent(summary.value?.salesAmountYearOverYearPercent)
))
const salesAmountComparison = computed(() => (
  formatComparisonPercent(summary.value?.salesAmountMonthOverMonthPercent)
))
const salesAmountPreviousMonthSamePeriodComparison = computed(() => (
  formatComparisonPercent(summary.value?.salesAmountPreviousMonthSamePeriodPercent)
))
const daysByDate = computed(() => new Map((calendar.value?.days ?? []).map(day => [day.date, day])))
// 单日对比由服务端按「前一日 + 上月同日」下发；未来日期不生成条目。
const dayComparisonsByDate = computed(() => (
  new Map((calendar.value?.dayComparisons ?? []).map(comparison => [comparison.date, comparison]))
))
const selectedDayComparison = computed(() => (
  dayComparisonsByDate.value.get(selectedDate.value) ?? null
))
const previousMonthSameDayComparison = computed(() => (
  formatComparisonPercent(selectedDayComparison.value?.salesAmountPreviousMonthSameDayPercent)
))
const previousDayComparison = computed(() => (
  formatComparisonPercent(selectedDayComparison.value?.salesAmountDayOverDayPercent)
))
const previousMonthSameDayHint = computed(() => {
  const comparison = selectedDayComparison.value
  if (comparison === null || comparison.previousMonthSameDayDate === null) {
    return null
  }
  return t('home.orderCalendar.trendLastMonthSameDayHint', { date: comparison.previousMonthSameDayDate })
})
const previousDayHint = computed(() => {
  const comparison = selectedDayComparison.value
  return comparison === null
    ? null
    : t('home.orderCalendar.trendPreviousDayHint', { date: comparison.previousDayDate })
})
const selectedDay = computed(() => {
  // 月份数据未返回前不展示 0 单，避免把加载中误报成当日无出单。
  if (calendar.value === null) {
    return null
  }
  return daysByDate.value.get(selectedDate.value) ?? { orderCount: 0, salesAmount: '0.00' }
})
const orders = computed(() => calendar.value?.orders ?? [])
const selectedWeekday = computed(() => t(`home.orderCalendar.${WEEKDAY_KEYS[new Date(`${selectedDate.value}T00:00:00.000Z`).getUTCDay()]}`))
const isSelectedToday = computed(() => selectedDate.value === todayKey)

interface CalendarCell {
  readonly date: string
  readonly day: number
  readonly orderCount: number
  readonly salesAmount: string
  readonly isToday: boolean
  readonly isSelected: boolean
  readonly heatClass: string
}

const calendarCells = computed<Array<CalendarCell | null>>(() => {
  const { year, month } = monthDate.value
  const firstDay = new Date(Date.UTC(year, month - 1, 1))
  const startOffset = (firstDay.getUTCDay() + 6) % 7
  const daysInMonth = new Date(Date.UTC(year, month, 0)).getUTCDate()
  const cells: Array<CalendarCell | null> = []
  for (let index = 0; index < startOffset; index++) {
    cells.push(null)
  }
  for (let day = 1; day <= daysInMonth; day++) {
    const date = `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`
    const stats = daysByDate.value.get(date)
    const amount = stats?.salesAmount ?? '0.00'
    cells.push({
      date,
      day,
      orderCount: stats?.orderCount ?? 0,
      salesAmount: amount,
      isToday: date === todayKey,
      isSelected: date === selectedDate.value,
      heatClass: heatClass(Number(amount)),
    })
  }
  return cells
})

function heatClass(amount: number): string {
  if (amount <= 0) {
    return 'heat-none'
  }
  // 运营按 4 万/10 万/20 万，管理视角按 20 万/45 万/80 万；上界包含在琥珀档，金色档为严格大于。
  const thresholds = isManagementView.value
    ? HEAT_THRESHOLDS.management
    : HEAT_THRESHOLDS.operations
  if (amount < thresholds.redMax) {
    return 'heat-low'
  }
  if (amount <= thresholds.amberMax) {
    return 'heat-mid'
  }
  if (amount <= thresholds.goldMin) {
    return 'heat-high'
  }
  return 'heat-gold'
}

const legendLabels = computed(() => {
  const suffix = isManagementView.value ? 'Management' : 'Operations'
  return {
    low: t(`home.orderCalendar.legendLow${suffix}`),
    mid: t(`home.orderCalendar.legendMid${suffix}`),
    high: t(`home.orderCalendar.legendHigh${suffix}`),
    gold: t(`home.orderCalendar.legendGold${suffix}`),
  }
})

function formatAmount(value: string | null | undefined, compact = false): string {
  if (value === null || value === undefined || value === '') {
    return '—'
  }
  const amount = Number(value)
  if (!Number.isFinite(amount)) {
    return '—'
  }
  if (compact && Math.abs(amount) >= 99_995_000) {
    // 万元保留两位小数时会在 9999.995 万进位成 10000.00 万，提前切换成亿更易读。
    return `NT$${(amount / 100_000_000).toLocaleString('zh-TW', { maximumFractionDigits: 3 })}亿`
  }
  if (compact && Math.abs(amount) >= 10_000) {
    return `NT$${(amount / 10_000).toFixed(2)}万`
  }
  return `NT$${amount.toLocaleString('zh-TW', {
    minimumFractionDigits: 0,
    maximumFractionDigits: 2,
  })}`
}

function formatTime(value: string): string {
  const date = new Date(value)
  return Number.isNaN(date.getTime()) ? '—' : TIME_FORMATTER.format(date)
}

function truncateCustomerName(value: string): string {
  // 明细行空间有限，客户名最多展示三个字符；按 code point 截断避免拆散 emoji。
  const characters = Array.from(value)
  if (characters.length <= CUSTOMER_NAME_DISPLAY_LIMIT) {
    return value
  }
  return `${characters.slice(0, CUSTOMER_NAME_DISPLAY_LIMIT).join('')}...`
}

function avatarTone(name: string): string {
  return AVATAR_TONES[(Array.from(name)[0]?.codePointAt(0) ?? 0) % AVATAR_TONES.length]
}

function formatOrderCount(count: number): string {
  return t('home.orderCalendar.orderCountValue', { count })
}

async function loadCalendar(mode: 'month' | 'detail' = 'month'): Promise<void> {
  if (!canRead.value) {
    return
  }
  controller?.abort()
  const next = new AbortController()
  controller = next
  if (mode === 'month') {
    loading.value = true
    error.value = null
    calendar.value = null
  }
  else {
    detailLoading.value = true
    detailError.value = null
  }
  try {
    const response = await salesOrdersApi.calendar({
      month: currentMonth.value,
      date: selectedDate.value,
    }, next.signal)
    if (!next.signal.aborted) {
      calendar.value = response.data
    }
  }
  catch (failure) {
    if (!next.signal.aborted) {
      const message = getApiClientFailureMessage(failure, t('home.orderCalendar.loadFailed'))
      if (mode === 'month') {
        error.value = message
      }
      else {
        detailError.value = message
      }
    }
  }
  finally {
    if (controller === next) {
      controller = null
      // 月份与明细共用一条在途请求；后发请求接管后要同时收口两种加载态。
      loading.value = false
      detailLoading.value = false
    }
  }
}

function shiftMonth(offset: number): void {
  const { year, month } = monthDate.value
  const next = new Date(Date.UTC(year, month - 1 + offset, 1))
  const nextMonth = `${next.getUTCFullYear()}-${String(next.getUTCMonth() + 1).padStart(2, '0')}`
  currentMonth.value = nextMonth
  selectedDate.value = nextMonth === todayKey.slice(0, 7) ? todayKey : `${nextMonth}-01`
  void loadCalendar('month')
}

function goToday(): void {
  currentMonth.value = todayKey.slice(0, 7)
  selectedDate.value = todayKey
  void loadCalendar('month')
}

function selectDate(date: string): void {
  if (date === selectedDate.value && calendar.value !== null) {
    if (isNarrow.value) {
      detailModalOpen.value = true
    }
    return
  }
  selectedDate.value = date
  if (isNarrow.value) {
    detailModalOpen.value = true
  }
  void loadCalendar('detail')
}

function handleNarrowChange(event: MediaQueryListEvent): void {
  isNarrow.value = event.matches
  if (!event.matches) {
    detailModalOpen.value = false
  }
}

onMounted(() => {
  narrowMedia = window.matchMedia('(max-width: 1279px)')
  isNarrow.value = narrowMedia.matches
  narrowMedia.addEventListener('change', handleNarrowChange)
  if (canRead.value) {
    void loadCalendar('month')
  }
})

onBeforeUnmount(() => {
  controller?.abort()
  controller = null
  narrowMedia?.removeEventListener('change', handleNarrowChange)
})
</script>

<template>
  <div v-if="!canRead" class="calendar-empty-card">
    <FaIcon name="i-lucide:shield-x" class="text-muted-foreground size-8" aria-hidden="true" />
    <p class="qs-type-meta m-0">
      {{ t('home.orderCalendar.noPermission') }}
    </p>
  </div>

  <div v-else class="order-calendar">
    <section class="calendar-panel">
      <header class="calendar-head">
        <div class="calendar-title">
          <span class="title-icon">
            <svg fill="none" stroke="currentColor" viewBox="0 0 24 24" aria-hidden="true">
              <path stroke-linecap="round" stroke-linejoin="round" stroke-width="1.8" d="M8 7V3m8 4V3m-9 8h10M5 21h14a2 2 0 002-2V7a2 2 0 00-2-2H5a2 2 0 00-2 2v12a2 2 0 002 2z" />
            </svg>
          </span>
          <h2>{{ t('home.orderCalendar.title') }}</h2>
        </div>
        <div class="month-switcher">
          <button type="button" class="icon-btn" :aria-label="t('home.orderCalendar.prevMonth')" :title="t('home.orderCalendar.prevMonth')" @click="shiftMonth(-1)">
            <FaIcon name="i-lucide:chevron-left" class="size-3.5" aria-hidden="true" />
          </button>
          <span class="month-label">{{ monthLabel }}</span>
          <button type="button" class="icon-btn" :aria-label="t('home.orderCalendar.nextMonth')" :title="t('home.orderCalendar.nextMonth')" @click="shiftMonth(1)">
            <FaIcon name="i-lucide:chevron-right" class="size-3.5" aria-hidden="true" />
          </button>
          <button type="button" class="today-btn" @click="goToday">
            {{ t('home.orderCalendar.today') }}
          </button>
        </div>
      </header>

      <div class="metrics">
        <div class="metric">
          <span class="metric-label">{{ t('home.orderCalendar.monthOrderCount') }}</span>
          <strong class="metric-value">{{ summary ? formatOrderCount(summary.orderCount) : '—' }}</strong>
        </div>
        <div class="metric">
          <span class="metric-label">{{ t('home.orderCalendar.monthSalesAmount') }}</span>
          <strong class="metric-value sales">{{ summary ? formatAmount(summary.salesAmount, true) : '—' }}</strong>
        </div>
        <div class="metric">
          <span class="metric-label">{{ t('home.orderCalendar.averageOrderValue') }}</span>
          <strong class="metric-value avg">{{ summary ? formatAmount(summary.averageOrderValue) : '—' }}</strong>
        </div>
      </div>

      <div class="weekdays">
        <span v-for="weekday in WEEKDAY_ORDER" :key="weekday" :class="weekday === 6 || weekday === 0 ? 'weekend' : ''">
          {{ t(`home.orderCalendar.${WEEKDAY_KEYS[weekday]}`) }}
        </span>
      </div>

      <div class="calendar-grid">
        <div v-if="loading && calendar === null" class="grid-state">
          <FaIcon name="i-lucide:loader-circle" class="size-4 animate-spin motion-reduce:animate-none" aria-hidden="true" />
          <span>{{ t('home.orderCalendar.loading') }}</span>
        </div>
        <div v-else-if="error !== null && calendar === null" class="grid-state">
          <FaIcon name="i-lucide:circle-alert" class="text-destructive size-5" aria-hidden="true" />
          <span>{{ error }}</span>
          <button type="button" class="retry-btn" @click="loadCalendar('month')">
            {{ t('home.orderCalendar.retry') }}
          </button>
        </div>
        <template v-else>
          <div v-for="(cell, index) in calendarCells" :key="cell?.date ?? `empty-${index}`" class="calendar-cell-wrap">
            <div v-if="cell === null" class="calendar-empty" aria-hidden="true" />
            <button
              v-else
              type="button"
              class="calendar-cell"
              :class="[cell.heatClass, cell.isSelected ? 'is-selected' : '', cell.isToday ? 'is-today' : '']"
              :data-date="cell.date"
              @click="selectDate(cell.date)"
            >
              <div class="cell-top">
                <span class="day-number">{{ cell.day }}</span>
                <div v-if="cell.isToday" class="today-meta">
                  <span class="today-mark">{{ t('home.orderCalendar.today') }}</span>
                </div>
              </div>
              <div v-if="cell.orderCount > 0" class="day-stats">
                <div class="day-count">
                  {{ formatOrderCount(cell.orderCount) }}
                </div>
                <FaTextShiny
                  v-if="cell.heatClass === 'heat-gold'"
                  class="day-amount"
                  :title="formatAmount(cell.salesAmount)"
                >
                  {{ formatAmount(cell.salesAmount, true) }}
                </FaTextShiny>
                <div v-else class="day-amount" :title="formatAmount(cell.salesAmount)">
                  {{ formatAmount(cell.salesAmount, true) }}
                </div>
              </div>
              <div v-else class="day-none">
                -
              </div>
            </button>
          </div>
        </template>
      </div>

      <div class="calendar-legend">
        <div class="legend-items">
          <span class="legend-item"><i class="swatch heat-none" />{{ t('home.orderCalendar.legendNone') }}</span>
          <span class="legend-item"><i class="swatch heat-low" />{{ legendLabels.low }}</span>
          <span class="legend-item"><i class="swatch heat-mid" />{{ legendLabels.mid }}</span>
          <span class="legend-item"><i class="swatch heat-high" />{{ legendLabels.high }}</span>
          <span class="legend-item"><i class="swatch heat-gold" />{{ legendLabels.gold }}</span>
        </div>
        <div class="summary-trends">
          <FaTooltip
            v-if="summary && salesAmountYearOverYearComparison"
            :text="t('home.orderCalendar.trendYearOverYearHint', { month: monthDate.month })"
          >
            <span
              class="summary-trend"
              :class="`is-${salesAmountYearOverYearComparison.direction}`"
            >
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendYearOverYear') }}</span>
              {{ salesAmountYearOverYearComparison.text }}
            </span>
          </FaTooltip>
          <FaTooltip v-else-if="summary" :text="t('home.orderCalendar.trendNoBaseline')">
            <span class="summary-trend is-none">
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendYearOverYear') }}</span>
              —
            </span>
          </FaTooltip>
          <FaTooltip
            v-if="summary && salesAmountComparison"
            :text="t('home.orderCalendar.trendMonthOverMonthHint')"
          >
            <span
              class="summary-trend"
              :class="`is-${salesAmountComparison.direction}`"
            >
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendMonthOverMonth') }}</span>
              {{ salesAmountComparison.text }}
            </span>
          </FaTooltip>
          <FaTooltip v-else-if="summary" :text="t('home.orderCalendar.trendNoBaseline')">
            <span class="summary-trend is-none">
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendMonthOverMonth') }}</span>
              —
            </span>
          </FaTooltip>
          <FaTooltip
            v-if="summary && salesAmountPreviousMonthSamePeriodComparison"
            :text="t('home.orderCalendar.trendPreviousMonthSamePeriodHint')"
          >
            <span
              class="summary-trend"
              :class="`is-${salesAmountPreviousMonthSamePeriodComparison.direction}`"
            >
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendPreviousMonthSamePeriod') }}</span>
              {{ salesAmountPreviousMonthSamePeriodComparison.text }}
            </span>
          </FaTooltip>
          <FaTooltip v-else-if="summary" :text="t('home.orderCalendar.trendNoBaseline')">
            <span class="summary-trend is-none">
              <span class="summary-trend-prefix">{{ t('home.orderCalendar.trendPreviousMonthSamePeriod') }}</span>
              —
            </span>
          </FaTooltip>
        </div>
      </div>
    </section>

    <aside v-if="!isNarrow" class="detail-panel">
      <div class="detail-head">
        <div class="detail-title-row">
          <div class="detail-date">
            <h3>{{ selectedDate }}</h3>
            <span class="weekday">{{ selectedWeekday }}</span>
            <span v-if="isSelectedToday" class="today-badge">{{ t('home.orderCalendar.today') }}</span>
          </div>
          <span class="detail-kicker">{{ t('home.orderCalendar.detailTitle') }}</span>
        </div>
        <div class="detail-metrics">
          <div class="detail-metric">
            <span>{{ t('home.orderCalendar.validOrders') }}</span>
            <strong>{{ selectedDay ? formatOrderCount(selectedDay.orderCount) : '—' }}</strong>
          </div>
          <div class="detail-metric sales">
            <span>{{ t('home.orderCalendar.salesAmount') }}</span>
            <strong>{{ selectedDay ? formatAmount(selectedDay.salesAmount, true) : '—' }}</strong>
          </div>
        </div>
      </div>

      <div class="order-list">
        <div v-if="detailLoading || (loading && calendar === null)" class="detail-state">
          <FaIcon name="i-lucide:loader-circle" class="size-4 animate-spin motion-reduce:animate-none" aria-hidden="true" />
          <span>{{ t('home.orderCalendar.loading') }}</span>
        </div>
        <div v-else-if="detailError !== null" class="detail-state">
          <FaIcon name="i-lucide:circle-alert" class="text-destructive size-5" aria-hidden="true" />
          <span>{{ detailError }}</span>
          <button type="button" class="retry-btn" @click="loadCalendar('detail')">
            {{ t('home.orderCalendar.retry') }}
          </button>
        </div>
        <template v-else-if="orders.length > 0">
          <div v-for="order in orders" :key="order.id" class="order-row">
            <div class="order-left">
              <FaAvatar
                :src="order.issuerAvatarUrl ?? ''"
                class="order-avatar"
              >
                <span class="order-avatar-fallback" :class="avatarTone(order.issuerName)">
                  {{ Array.from(order.issuerName)[0] ?? '?' }}
                </span>
              </FaAvatar>
              <div class="order-main">
                <div class="order-name-row">
                  <span class="order-name">{{ order.issuerName }}</span>
                </div>
                <div class="order-product">
                  {{ formatTime(order.occurredAt) }} · {{ truncateCustomerName(order.customerName) }}
                </div>
              </div>
            </div>
            <div class="order-right">
              <div class="order-amount">
                {{ formatAmount(order.amount) }}
              </div>
            </div>
          </div>
        </template>
        <div v-else class="empty-state">
          <div class="empty-icon">
            <FaIcon name="i-lucide:file-text" class="size-5" aria-hidden="true" />
          </div>
          <p class="empty-title">
            {{ t('home.orderCalendar.emptyTitle') }}
          </p>
          <p class="empty-hint">
            {{ t('home.orderCalendar.emptyHint') }}
          </p>
        </div>
      </div>

      <footer
        v-if="previousMonthSameDayComparison || previousDayComparison"
        class="detail-foot"
      >
        <div class="detail-trends">
          <FaTooltip v-if="previousMonthSameDayComparison" :text="previousMonthSameDayHint ?? ''">
            <span
              class="detail-trend"
              :class="`is-${previousMonthSameDayComparison.direction}`"
            >
              <span class="detail-trend-prefix">{{ t('home.orderCalendar.trendYearOverYear') }}</span>
              {{ previousMonthSameDayComparison.text }}
            </span>
          </FaTooltip>
          <FaTooltip v-if="previousDayComparison" :text="previousDayHint ?? ''">
            <span
              class="detail-trend"
              :class="`is-${previousDayComparison.direction}`"
            >
              <span class="detail-trend-prefix">{{ t('home.orderCalendar.trendMonthOverMonth') }}</span>
              {{ previousDayComparison.text }}
            </span>
          </FaTooltip>
        </div>
      </footer>
    </aside>

    <QsGenericModal
      v-model="detailModalOpen"
      size="lg"
      :title="t('home.orderCalendar.detailTitle')"
    >
      <div class="detail-sheet">
        <div class="detail-head">
          <div class="detail-title-row">
            <div class="detail-date">
              <h3>{{ selectedDate }}</h3>
              <span class="weekday">{{ selectedWeekday }}</span>
              <span v-if="isSelectedToday" class="today-badge">{{ t('home.orderCalendar.today') }}</span>
            </div>
          </div>
          <div class="detail-metrics">
            <div class="detail-metric">
              <span>{{ t('home.orderCalendar.validOrders') }}</span>
              <strong>{{ selectedDay ? formatOrderCount(selectedDay.orderCount) : '—' }}</strong>
            </div>
            <div class="detail-metric sales">
              <span>{{ t('home.orderCalendar.salesAmount') }}</span>
              <strong>{{ selectedDay ? formatAmount(selectedDay.salesAmount, true) : '—' }}</strong>
            </div>
          </div>
        </div>
        <div class="order-list">
          <div v-if="detailLoading || (loading && calendar === null)" class="detail-state">
            <FaIcon name="i-lucide:loader-circle" class="size-4 animate-spin motion-reduce:animate-none" aria-hidden="true" />
            <span>{{ t('home.orderCalendar.loading') }}</span>
          </div>
          <div v-else-if="detailError !== null" class="detail-state">
            <FaIcon name="i-lucide:circle-alert" class="text-destructive size-5" aria-hidden="true" />
            <span>{{ detailError }}</span>
            <button type="button" class="retry-btn" @click="loadCalendar('detail')">
              {{ t('home.orderCalendar.retry') }}
            </button>
          </div>
          <template v-else-if="orders.length > 0">
            <div v-for="order in orders" :key="order.id" class="order-row">
              <div class="order-left">
                <FaAvatar
                  :src="order.issuerAvatarUrl ?? ''"
                  class="order-avatar"
                >
                  <span class="order-avatar-fallback" :class="avatarTone(order.issuerName)">
                    {{ Array.from(order.issuerName)[0] ?? '?' }}
                  </span>
                </FaAvatar>
                <div class="order-main">
                  <div class="order-name-row">
                    <span class="order-name">{{ order.issuerName }}</span>
                  </div>
                  <div class="order-product">
                    {{ formatTime(order.occurredAt) }} · {{ truncateCustomerName(order.customerName) }}
                  </div>
                </div>
              </div>
              <div class="order-right">
                <div class="order-amount">
                  {{ formatAmount(order.amount) }}
                </div>
              </div>
            </div>
          </template>
          <div v-else class="empty-state">
            <div class="empty-icon">
              <FaIcon name="i-lucide:file-text" class="size-5" aria-hidden="true" />
            </div>
            <p class="empty-title">
              {{ t('home.orderCalendar.emptyTitle') }}
            </p>
            <p class="empty-hint">
              {{ t('home.orderCalendar.emptyHint') }}
            </p>
          </div>
        </div>
        <div
          v-if="previousMonthSameDayComparison || previousDayComparison"
          class="detail-trends modal-trends"
        >
          <FaTooltip v-if="previousMonthSameDayComparison" :text="previousMonthSameDayHint ?? ''">
            <span
              class="detail-trend"
              :class="`is-${previousMonthSameDayComparison.direction}`"
            >
              <span class="detail-trend-prefix">{{ t('home.orderCalendar.trendYearOverYear') }}</span>
              {{ previousMonthSameDayComparison.text }}
            </span>
          </FaTooltip>
          <FaTooltip v-if="previousDayComparison" :text="previousDayHint ?? ''">
            <span
              class="detail-trend"
              :class="`is-${previousDayComparison.direction}`"
            >
              <span class="detail-trend-prefix">{{ t('home.orderCalendar.trendMonthOverMonth') }}</span>
              {{ previousDayComparison.text }}
            </span>
          </FaTooltip>
        </div>
      </div>
    </QsGenericModal>
  </div>
</template>

<style scoped>
.order-calendar {
  --calendar-brand: #008236;
  --calendar-brand-deep: #045f2b;
  --calendar-brand-soft: #e9f6ef;
  --calendar-blue: #2f54eb;
  --calendar-ink: #111827;
  --calendar-muted: #6b7280;
  --calendar-muted-2: #9ca3af;
  --calendar-line: #e5e7eb;
  --calendar-surface: #fff;
  --calendar-panel: #fbfcfb;

  /* 金档星点：稀疏四角星 + 小星 + 光点，配合金属斜纹使用 */
  --calendar-gold-sparkle: url("data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 44 44'%3E%3Cpath fill='%23d97706' fill-opacity='.55' d='M10 4l1.4 4.6L16 10l-4.6 1.4L10 16l-1.4-4.6L4 10l4.6-1.4z'/%3E%3Cpath fill='%23b45309' fill-opacity='.36' d='M33 27l1 3.2 3.2 1-3.2 1-1 3.2-1-3.2-3.2-1 3.2-1z'/%3E%3Ccircle cx='31' cy='7' r='1.1' fill='%23d97706' fill-opacity='.6'/%3E%3C/svg%3E");

  display: flex;
  width: 100%;
  min-width: 0;
  height: 100%;
  min-height: 0;
  overflow: hidden;
  background: var(--calendar-surface);
  border: 1px solid var(--calendar-line);
  border-radius: 16px;
  box-shadow: 0 1px 2px rgb(16 24 40 / 4%), 0 18px 36px -30px rgb(16 24 40 / 40%);
}

.calendar-empty-card {
  display: flex;
  flex-direction: column;
  gap: 8px;
  align-items: center;
  justify-content: center;
  width: 100%;
  height: 100%;
  background: #fff;
  border: 1px solid var(--calendar-line, #e5e7eb);
  border-radius: 16px;
}

.calendar-panel {
  display: flex;
  flex: 0 0 68%;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
  padding: 16px 18px 12px;
  background: var(--calendar-surface);
  border-right: 1px solid var(--calendar-line);
}

.calendar-head {
  display: flex;
  flex: none;
  flex-wrap: wrap;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 10px;
}

.calendar-title {
  display: flex;
  gap: 9px;
  align-items: center;
  min-width: 0;
}

.title-icon {
  display: flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 30px;
  height: 30px;
  color: #fff;
  background: linear-gradient(145deg, #0a9d4d 0%, #008236 100%);
  border-radius: 9px;
  box-shadow: 0 5px 12px -9px rgb(4 95 43 / 65%);
}

.title-icon svg {
  width: 15px;
  height: 15px;
}

.calendar-title h2 {
  margin: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 17px;
  font-weight: 650;
  line-height: 1.25;
  color: var(--calendar-ink);
  letter-spacing: -0.02em;
  white-space: nowrap;
}

/*
 * 月级三组涨跌幅放在原图例位置（底部右侧）：左侧图例、右侧统计。
 * 窄屏时随 calendar-legend 换行，统计整体落到图例下方。
 */
.summary-trends {
  display: flex;
  flex: none;
  flex-wrap: wrap;
  gap: 10px;
  align-items: center;
}

.summary-trend {
  font-size: 10px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  line-height: 1.4;
  white-space: nowrap;
}

.summary-trend-prefix {
  margin-right: 1px;
  font-size: 9px;
  font-weight: 500;
  color: var(--calendar-muted-2);
}

.summary-trend.is-up {
  color: #047857;
}

.summary-trend.is-down {
  color: #b42318;
}

.summary-trend.is-flat,
.summary-trend.is-none {
  color: var(--calendar-muted-2);
}

.month-switcher {
  display: flex;
  flex: none;
  gap: 4px;
  align-items: center;
  margin-left: auto;
}

.icon-btn {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 26px;
  height: 26px;
  padding: 0;
  color: var(--calendar-muted);
  background: var(--calendar-surface);
  border: 1px solid var(--calendar-line);
  border-radius: 7px;
  transition: color 0.15s, background 0.15s, border-color 0.15s;
}

.icon-btn:hover {
  color: var(--calendar-ink);
  background: #f7f9f8;
  border-color: #d8ddda;
}

.month-label {
  min-width: 82px;
  font-size: 12px;
  font-weight: 600;
  font-variant-numeric: tabular-nums;
  color: var(--calendar-ink);
  text-align: center;
}

.today-btn {
  padding: 5px 8px;
  margin-left: 3px;
  font-size: 11px;
  font-weight: 600;
  color: var(--calendar-brand-deep);
  background: var(--calendar-brand-soft);
  border: 0;
  border-radius: 7px;
  transition: background 0.15s;
}

.today-btn:hover {
  background: #dff2e7;
}

.metrics {
  display: grid;
  flex: none;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  padding: 7px 10px;
  margin-bottom: 9px;
  background: #f7f9f8;
  border: 1px solid #edf0ee;
  border-radius: 10px;
}

.metric {
  min-width: 0;
  padding: 1px 0;
}

.metric + .metric {
  padding-left: 9px;
  border-left: 1px solid #e1e7e3;
}

.metric-label {
  display: block;
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 9.5px;
  line-height: 1.4;
  color: var(--calendar-muted);
  white-space: nowrap;
}

.metric-value {
  display: block;
  margin-top: 1px;
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 13.5px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  line-height: 1.3;
  color: var(--calendar-ink);
  letter-spacing: -0.01em;
  white-space: nowrap;
}

.metric-value.sales {
  color: var(--calendar-brand);
}

.metric-value.avg {
  color: var(--calendar-blue);
}

.weekdays {
  display: grid;
  flex: none;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  gap: 5px;
  margin-bottom: 4px;
  font-size: 9.5px;
  font-weight: 600;
  color: var(--calendar-muted-2);
  text-align: center;
}

.weekdays span {
  padding: 1px 0;
}

.weekdays .weekend {
  color: #c2410c;
  opacity: 0.82;
}

.calendar-grid {
  display: grid;
  flex: 1;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  grid-auto-rows: 1fr;
  gap: 5px;
  min-height: 0;
}

.calendar-cell-wrap {
  min-width: 0;
  min-height: 0;
}

.calendar-empty {
  width: 100%;
  height: 100%;
  min-height: 30px;
  background: #fafbfa;
  border: 1px dashed #ecefec;
  border-radius: 9px;
}

.calendar-cell {
  position: relative;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  width: 100%;
  min-width: 0;
  height: 100%;
  min-height: 30px;
  padding: 4px 5px 3px;
  overflow: hidden;
  color: var(--calendar-ink);
  text-align: left;
  background: var(--calendar-surface);
  border: 1px solid #e8ebe9;
  border-radius: 9px;
  isolation: isolate;
  transition: background-color 0.15s, border-color 0.15s, box-shadow 0.15s;
}

.calendar-cell:hover {
  background: #fbfdfc;
  border-color: #cfd8d2;
}

.calendar-cell.heat-none:hover {
  background: #f7f9f8;
  border-color: #d6ddd8;
}

.calendar-cell.heat-low {
  background: #fef2f2;
  border-color: #fecaca;
}

.calendar-cell.heat-low:hover {
  background: #fee2e2;
  border-color: #fca5a5;
}

.calendar-cell.heat-mid {
  background: #fffbeb;
  border-color: #fde68a;
}

.calendar-cell.heat-mid:hover {
  background: #fef3c7;
  border-color: #fcd34d;
}

.calendar-cell.heat-high {
  background: #d9f1e2;
  border-color: #a9d8bd;
}

.calendar-cell.heat-high:hover {
  background: #cdebda;
  border-color: #93cbaa;
}

/*
 * 金色档用金属斜纹 + 暖金光斑 + 稀疏星点。
 * 星点单独放在伪元素上，再用径向遮罩淡出底部，避免压在单量与金额文字下面。
 * hover 只能改 background-color：background 简写会连带清空 background-image，图案会闪掉。
 */
.calendar-cell.heat-gold {
  background-color: #fef3c7;
  background-image:
    linear-gradient(135deg, rgb(255 255 255 / 0%) 14%, rgb(255 255 255 / 28%) 36%, rgb(255 255 255 / 0%) 60%),
    radial-gradient(120% 110% at 100% 0%, rgb(255 247 205 / 95%) 0%, rgb(252 211 77 / 38%) 42%, rgb(252 211 77 / 0%) 70%),
    radial-gradient(90% 90% at 0% 100%, rgb(245 158 11 / 22%) 0%, rgb(245 158 11 / 0%) 58%),
    repeating-linear-gradient(135deg, rgb(255 255 255 / 40%) 0 1px, rgb(255 255 255 / 0%) 1px 3.5px, rgb(180 83 9 / 9%) 3.5px 5px, rgb(180 83 9 / 0%) 5px 7px);
  border-color: #fbbf24;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 80%);
}

/*
 * z-index: -1 配合 isolation: isolate，让星点位于格子背景之上、文字之下；
 * 遮罩只保留右上区域的星点，底部文字区域淡出。
 */
.calendar-cell.heat-gold::after {
  position: absolute;
  inset: 0;
  z-index: -1;
  pointer-events: none;
  content: "";
  background-image: var(--calendar-gold-sparkle);
  background-repeat: repeat;
  background-size: 44px 44px;
  mask-image: radial-gradient(150% 120% at 82% 12%, #000 0%, #000 30%, transparent 58%);
}

.calendar-cell.heat-gold:hover {
  background-color: #fde68a;
  border-color: #f59e0b;
}

/* 金档金额用深金色 + 流光高光；#a16207 在 #fef3c7 上仍有约 5:1 对比度 */
.calendar-cell.heat-gold .day-amount {
  --shimmer-contrast: rgb(255 255 255 / 90%);

  color: #a16207;
}

.calendar-cell.is-selected {
  z-index: 2;
  border-color: var(--calendar-brand);
  box-shadow: 0 0 0 2px rgb(0 130 54 / 18%), 0 7px 14px -12px rgb(4 95 43 / 55%);
}

.cell-top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  width: 100%;
  min-height: 18px;
}

.day-number {
  display: flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 17px;
  height: 17px;
  font-size: 10px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  line-height: 1;
  color: #374151;
  border-radius: 999px;
}

.calendar-cell.is-selected .day-number {
  color: var(--calendar-brand-deep);
}

.calendar-cell.is-today .day-number {
  color: #fff;
  background: var(--calendar-brand);
}

.today-meta {
  display: flex;
  flex-direction: column;
  gap: 1px;
  align-items: flex-end;
  min-width: 0;
}

.today-mark {
  font-size: 8px;
  font-weight: 700;
  line-height: 1;
  color: var(--calendar-brand);
}

.day-stats {
  width: 100%;
  margin-top: auto;
  line-height: 1.2;
}

.day-count {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 8.5px;
  font-weight: 500;
  color: var(--calendar-muted);
  white-space: nowrap;
}

/* 金档金额改为 FaTextShiny 后仍是行内元素，强制块级铺满格子才能触发省略号 */
.calendar-cell .day-amount {
  display: block;
  width: 100%;
}

.day-amount {
  margin-top: 1px;
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 9.5px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  color: var(--calendar-ink);
  letter-spacing: -0.01em;
  white-space: nowrap;
}

.day-none {
  margin-top: auto;
  font-size: 9px;
  line-height: 1.2;
  color: #c8cec9;
}

.grid-state {
  display: flex;
  flex-direction: column;
  grid-column: 1 / -1;
  gap: 6px;
  align-items: center;
  justify-content: center;
  font-size: 11px;
  color: var(--calendar-muted);
  background: #fafbfa;
  border: 1px dashed var(--calendar-line);
  border-radius: 10px;
}

.retry-btn {
  padding: 3px 8px;
  font-size: 10px;
  font-weight: 600;
  color: var(--calendar-brand-deep);
  background: var(--calendar-brand-soft);
  border: 1px solid #cfe8da;
  border-radius: 6px;
}

.calendar-legend {
  display: flex;
  flex: none;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
  padding-top: 7px;
  margin-top: 8px;
  font-size: 9.5px;
  color: var(--calendar-muted-2);
  border-top: 1px solid #edf0ee;
}

.legend-items {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  align-items: center;
}

.legend-item {
  display: inline-flex;
  gap: 3px;
  align-items: center;
  white-space: nowrap;
}

.swatch {
  display: inline-block;
  width: 9px;
  height: 9px;
  border: 1px solid transparent;
  border-radius: 3px;
}

.swatch.heat-none {
  background: #fff;
  border-color: #e2e6e3;
}

.swatch.heat-low {
  background: #fef2f2;
  border-color: #fca5a5;
}

.swatch.heat-mid {
  background: #fffbeb;
  border-color: #fcd34d;
}

.swatch.heat-high {
  background: #d9f1e2;
  border-color: #a1d2b7;
}

.swatch.heat-gold {
  background-color: #fde68a;
  background-image:
    radial-gradient(circle at 66% 30%, rgb(255 255 255 / 95%) 0 1.2px, rgb(255 255 255 / 0%) 1.6px),
    repeating-linear-gradient(135deg, rgb(180 83 9 / 35%) 0 1px, rgb(253 230 138 / 0%) 1px 2.6px);
  border-color: #f59e0b;
}

.detail-panel {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
  height: 100%;
  min-height: 0;
  background: var(--calendar-panel);
}

.detail-head {
  flex: none;
  padding: 13px 16px 11px;
  background: var(--calendar-surface);
  border-bottom: 1px solid var(--calendar-line);
}

.detail-title-row {
  display: flex;
  gap: 10px;
  align-items: center;
  justify-content: space-between;
}

.detail-date {
  display: flex;
  gap: 6px;
  align-items: center;
  min-width: 0;
}

.detail-date h3 {
  margin: 0;
  font-size: 13.5px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  line-height: 1.3;
  color: var(--calendar-ink);
  letter-spacing: -0.01em;
}

.weekday {
  font-size: 10px;
  font-weight: 500;
  color: var(--calendar-muted-2);
}

.today-badge {
  display: inline-flex;
  align-items: center;
  padding: 1px 5px;
  font-size: 9px;
  font-weight: 600;
  line-height: 1.3;
  color: var(--calendar-brand-deep);
  background: var(--calendar-brand-soft);
  border-radius: 5px;
}

.detail-kicker {
  flex: none;
  font-size: 9.5px;
  color: var(--calendar-muted-2);
}

.detail-metrics {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 7px;
  margin-top: 9px;
}

.detail-metric {
  display: flex;
  gap: 7px;
  align-items: center;
  justify-content: space-between;
  min-width: 0;
  padding: 6px 8px;
  background: #fafbfa;
  border: 1px solid var(--calendar-line);
  border-radius: 7px;
}

.detail-metric.sales {
  background: #eff9f3;
  border-color: #cfe8da;
}

.detail-metric span {
  font-size: 9.5px;
  color: var(--calendar-muted);
  white-space: nowrap;
}

.detail-metric strong {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 11.5px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  color: var(--calendar-ink);
  white-space: nowrap;
}
.detail-metric.sales span { color: #2f7a4f; }
.detail-metric.sales strong { color: var(--calendar-brand); }

.order-list {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 6px;
  min-height: 0;
  padding: 10px 13px;
  overflow-y: auto;
  scrollbar-width: none;
  -ms-overflow-style: none;
}

.order-list::-webkit-scrollbar {
  display: none;
}

.detail-state {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 6px;
  align-items: center;
  justify-content: center;
  font-size: 11px;
  color: var(--calendar-muted);
}

.order-row {
  display: flex;
  flex: none;
  gap: 9px;
  align-items: center;
  justify-content: space-between;
  padding: 9px 10px;
  background: var(--calendar-surface);
  border: 1px solid #e7eae8;
  border-radius: 10px;
  box-shadow: 0 1px 2px rgb(16 24 40 / 3%), 0 7px 14px -14px rgb(16 24 40 / 26%);
  transition: border-color 0.15s, box-shadow 0.15s;
}

.order-row:hover {
  border-color: #d2dad5;
  box-shadow: 0 1px 2px rgb(16 24 40 / 4%), 0 9px 18px -16px rgb(16 24 40 / 32%);
}

.order-left {
  display: flex;
  gap: 8px;
  align-items: center;
  min-width: 0;
}

.order-avatar {
  display: flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 32px;
  height: 32px;
  overflow: hidden;
  font-size: 11px;
  font-weight: 650;
  border-radius: 999px;
}

.order-avatar :deep([data-slot="avatar-image"]) {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.order-avatar-fallback {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100%;
  height: 100%;
  border-radius: inherit;
}

.avatar-tone-0 {
  color: #087443;
  background: #e8f5ee;
}

.avatar-tone-1 {
  color: #2f54eb;
  background: #eef2ff;
}

.avatar-tone-2 {
  color: #a16207;
  background: #fffbeb;
}

.avatar-tone-3 {
  color: #b42318;
  background: #fef3f2;
}

.order-main {
  min-width: 0;
}

.order-name-row {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
  align-items: center;
  min-width: 0;
}

.order-name {
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 12px;
  font-weight: 650;
  color: var(--calendar-ink);
  white-space: nowrap;
}

.order-product {
  margin-top: 2px;
  overflow: hidden;
  text-overflow: ellipsis;
  font-size: 10px;
  line-height: 1.35;
  color: var(--calendar-muted-2);
  white-space: nowrap;
}

.order-right {
  flex: none;
  text-align: right;
}

.order-amount {
  font-size: 12px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  color: var(--calendar-ink);
  letter-spacing: -0.01em;
  white-space: nowrap;
}

.empty-state {
  display: flex;
  flex: 1;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  padding: 20px 10px;
  text-align: center;
}

.empty-icon {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 40px;
  height: 40px;
  margin-bottom: 9px;
  color: #c3cbc5;
  background: var(--calendar-surface);
  border: 1px solid var(--calendar-line);
  border-radius: 999px;
}

.empty-title {
  margin: 0;
  font-size: 11.5px;
  font-weight: 500;
  color: var(--calendar-muted);
}

.empty-hint {
  margin: 3px 0 0;
  font-size: 9.5px;
  color: var(--calendar-muted-2);
}

.detail-foot {
  display: flex;
  flex: none;
  gap: 10px;
  align-items: center;
  justify-content: flex-end;
  min-height: 42px;
  padding: 8px 14px;
  background: var(--calendar-surface);
  border-top: 1px solid var(--calendar-line);
}

/*
 * 两行涨跌幅（较上月同日、较前一日）放在当日出单记录下方，任意选中日都可显示；
 * 行内用短前缀区分对比对象，悬停 title 补充具体对比日期。
 */
.detail-trends {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  align-items: center;
  min-width: 0;
}

.detail-trend {
  font-size: 10px;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  line-height: 1.3;
  white-space: nowrap;
}

.detail-trend-prefix {
  margin-right: 2px;
  font-size: 9px;
  font-weight: 500;
  color: var(--calendar-muted-2);
}

.detail-trend.is-up {
  color: #047857;
}

.detail-trend.is-down {
  color: #b42318;
}

.detail-trend.is-flat {
  color: var(--calendar-muted-2);
}

.detail-sheet {
  margin: -4px -4px 0;
}

.detail-sheet .detail-head {
  padding: 0 0 10px;
  background: transparent;
  border-bottom: 1px solid var(--calendar-line);
}

.detail-sheet .order-list {
  max-height: 52vh;
  padding: 10px 0;
}

.modal-trends {
  justify-content: flex-end;
  padding-top: 9px;
  border-top: 1px solid var(--calendar-line);
}

@media (width <= 1279px) {
  .calendar-panel {
    flex-basis: 100%;
    border-right: 0;
  }

  .detail-panel {
    display: none;
  }
}

@media (width <= 1023px) {
  .order-calendar {
    min-height: 520px;
  }

  .calendar-panel {
    padding: 14px 14px 10px;
  }

  .calendar-title h2 {
    font-size: 16px;
  }

  .calendar-legend {
    flex-direction: column;
    gap: 5px;
    align-items: flex-start;
  }

  .calendar-cell {
    min-height: 34px;
  }

  .day-count {
    font-size: 8px;
  }

  .day-amount {
    font-size: 9px;
  }
}

@media (width <= 640px) {
  .calendar-head {
    flex-wrap: wrap;
  }

  .month-switcher {
    justify-content: flex-end;
    width: 100%;
  }

  .metrics {
    padding: 6px 8px;
  }

  .metric + .metric {
    padding-left: 7px;
  }

  .metric-label {
    font-size: 8.5px;
  }

  .metric-value {
    font-size: 12px;
  }

  .summary-trend {
    font-size: 9px;
  }

  .summary-trend-prefix {
    font-size: 8.5px;
  }

  .weekdays {
    font-size: 8.5px;
  }

  .calendar-grid {
    gap: 4px;
  }

  .calendar-cell {
    padding: 3px 4px;
  }

  .day-number {
    width: 15px;
    height: 15px;
    font-size: 9px;
  }

  .today-meta {
    display: none;
  }

  .day-amount {
    font-size: 8.5px;
  }

  .calendar-legend {
    font-size: 8.5px;
  }
}
</style>
