export type ReportGranularity = 'day' | 'week' | 'month' | 'quarter' | 'year'
export type ReportPresetKey = 'thisMonth' | 'lastMonth' | 'last30Days' | 'thisQuarter' | 'lastQuarter' | 'thisYear' | 'custom'

export const REPORT_AXIS_GRID = {
  left: 8,
  right: 16,
  top: 24,
  bottom: 8,
  outerBoundsMode: 'same',
  outerBoundsContain: 'axisLabel',
} as const

const SHANGHAI_DATE_FORMATTER = new Intl.DateTimeFormat('en-US', {
  timeZone: 'Asia/Shanghai',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
})

const DATE_KEY_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/u

function parseDateKey(value: string): Date {
  const match = value.match(DATE_KEY_PATTERN)
  if (match === null) {
    throw new Error(`Invalid date key: ${value}`)
  }
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const date = new Date(Date.UTC(year, month - 1, day))
  if (
    date.getUTCFullYear() !== year
    || date.getUTCMonth() + 1 !== month
    || date.getUTCDate() !== day
  ) {
    throw new Error(`Invalid date key: ${value}`)
  }
  return date
}

function formatDateKey(date: Date): string {
  return date.toISOString().slice(0, 10)
}

export function addDateDays(dateKey: string, days: number): string {
  const date = parseDateKey(dateKey)
  return formatDateKey(new Date(Date.UTC(
    date.getUTCFullYear(),
    date.getUTCMonth(),
    date.getUTCDate() + days,
  )))
}

export function resolveShanghaiTodayKey(now: Date = new Date()): string {
  const parts = SHANGHAI_DATE_FORMATTER.formatToParts(now)
  const read = (type: Intl.DateTimeFormatPartTypes): string =>
    parts.find(part => part.type === type)?.value ?? ''
  return `${read('year')}-${read('month')}-${read('day')}`
}

export function resolvePresetRange(
  preset: Exclude<ReportPresetKey, 'custom'>,
  todayKey: string,
): { dateFrom: string, dateTo: string } {
  if (preset === 'thisMonth') {
    return { dateFrom: `${todayKey.slice(0, 7)}-01`, dateTo: todayKey }
  }
  if (preset === 'lastMonth') {
    const [year, month] = todayKey.split('-').map(Number)
    const previousStart = new Date(Date.UTC(year!, month! - 2, 1))
    const previousEnd = new Date(Date.UTC(year!, month! - 1, 0))
    return {
      dateFrom: formatDateKey(previousStart),
      dateTo: formatDateKey(previousEnd),
    }
  }
  if (preset === 'last30Days') {
    return { dateFrom: addDateDays(todayKey, -29), dateTo: todayKey }
  }
  if (preset === 'thisQuarter') {
    const [year, month] = todayKey.split('-').map(Number)
    const quarterStartMonth = Math.floor((month! - 1) / 3) * 3 + 1
    return {
      dateFrom: `${year}-${String(quarterStartMonth).padStart(2, '0')}-01`,
      dateTo: todayKey,
    }
  }
  if (preset === 'lastQuarter') {
    const [year, month] = todayKey.split('-').map(Number)
    const currentQuarterStartMonth = Math.floor((month! - 1) / 3) * 3 + 1
    let previousStartMonth = currentQuarterStartMonth - 3
    let previousYear = year!
    if (previousStartMonth <= 0) {
      previousStartMonth += 12
      previousYear -= 1
    }
    return {
      dateFrom: formatDateKey(new Date(Date.UTC(previousYear, previousStartMonth - 1, 1))),
      dateTo: formatDateKey(new Date(Date.UTC(previousYear, previousStartMonth + 2, 0))),
    }
  }
  return { dateFrom: `${todayKey.slice(0, 4)}-01-01`, dateTo: todayKey }
}

export function defaultGranularityForPreset(
  preset: Exclude<ReportPresetKey, 'custom'>,
): ReportGranularity {
  if (preset === 'thisYear' || preset === 'thisQuarter' || preset === 'lastQuarter') {
    return 'month'
  }
  return 'day'
}

function quarterLabelOf(bucketStart: string): string {
  const month = Number(bucketStart.slice(5, 7))
  return `${bucketStart.slice(0, 4)} Q${Math.floor((month - 1) / 3) + 1}`
}

export function formatBucketAxisLabel(
  bucketStart: string,
  granularity: ReportGranularity,
): string {
  if (granularity === 'year') {
    return bucketStart.slice(0, 4)
  }
  if (granularity === 'quarter') {
    return quarterLabelOf(bucketStart)
  }
  return granularity === 'month' ? bucketStart.slice(0, 7) : bucketStart.slice(5)
}

export function formatBucketRangeLabel(
  point: { readonly bucketStart: string, readonly bucketEnd: string },
  granularity: ReportGranularity,
): string {
  if (granularity === 'year') {
    return point.bucketStart.slice(0, 4)
  }
  if (granularity === 'quarter') {
    return quarterLabelOf(point.bucketStart)
  }
  if (granularity === 'month') {
    return point.bucketStart.slice(0, 7)
  }
  return point.bucketStart === point.bucketEnd
    ? point.bucketStart
    : `${point.bucketStart} ~ ${point.bucketEnd}`
}
