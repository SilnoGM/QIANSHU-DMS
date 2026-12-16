export const REPORT_TIME_ZONE = 'Asia/Shanghai' as const
export const REPORT_GRANULARITY_VALUES = ['day', 'week', 'month', 'quarter', 'year'] as const
export type ReportGranularity = (typeof REPORT_GRANULARITY_VALUES)[number]

export class ReportValidationError extends Error {
  constructor(message: string) {
    super(message)
    this.name = 'ReportValidationError'
  }
}

export interface ReportDateRange {
  readonly dateFrom: string
  readonly dateTo: string
  readonly startDate: Date
  readonly endDate: Date
}

export interface ReportBucket {
  /** 规范桶键：日=当天、周=周一、月=当月 1 日，用于把日聚合归入同一桶。 */
  readonly key: string
  /** 对外展示的桶起止日；首尾桶按查询范围裁剪。 */
  readonly bucketStart: string
  readonly bucketEnd: string
}

const SHANGHAI_DATE_FORMATTER = new Intl.DateTimeFormat('en-US', {
  timeZone: REPORT_TIME_ZONE,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
})

const DATE_ONLY_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/u

function parseDateOnly(value: string): Date {
  const match = value.match(DATE_ONLY_PATTERN)
  if (match === null) {
    throw new ReportValidationError('日期格式无效')
  }
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const parsed = new Date(Date.UTC(year, month - 1, day))
  if (
    parsed.getUTCFullYear() !== year
    || parsed.getUTCMonth() + 1 !== month
    || parsed.getUTCDate() !== day
  ) {
    throw new ReportValidationError('日期无效')
  }
  return parsed
}

function formatDateKey(date: Date): string {
  return date.toISOString().slice(0, 10)
}

function addDays(date: Date, days: number): Date {
  return new Date(Date.UTC(
    date.getUTCFullYear(),
    date.getUTCMonth(),
    date.getUTCDate() + days,
  ))
}

function mondayOf(date: Date): Date {
  const offset = (date.getUTCDay() + 6) % 7
  return addDays(date, -offset)
}

function monthStartOf(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), 1))
}

function monthEndOf(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth() + 1, 0))
}

function quarterStartOf(date: Date): Date {
  const quarterStartMonth = Math.floor(date.getUTCMonth() / 3) * 3
  return new Date(Date.UTC(date.getUTCFullYear(), quarterStartMonth, 1))
}

function quarterEndOf(date: Date): Date {
  const quarterStartMonth = Math.floor(date.getUTCMonth() / 3) * 3
  return new Date(Date.UTC(date.getUTCFullYear(), quarterStartMonth + 3, 0))
}

function yearStartOf(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), 0, 1))
}

function yearEndOf(date: Date): Date {
  return new Date(Date.UTC(date.getUTCFullYear(), 11, 31))
}

export function resolveReportDateRange(
  dateFrom: string,
  dateTo: string,
): ReportDateRange {
  const startDate = parseDateOnly(dateFrom)
  const endDate = parseDateOnly(dateTo)
  if (startDate.getTime() > endDate.getTime()) {
    throw new ReportValidationError('开始日期不能晚于结束日期')
  }
  return { dateFrom, dateTo, startDate, endDate }
}

export function bucketKeyForDate(
  dateKey: string,
  granularity: ReportGranularity,
): string {
  const date = parseDateOnly(dateKey)
  if (granularity === 'day') return dateKey
  if (granularity === 'week') return formatDateKey(mondayOf(date))
  if (granularity === 'month') return formatDateKey(monthStartOf(date))
  if (granularity === 'quarter') return formatDateKey(quarterStartOf(date))
  return formatDateKey(yearStartOf(date))
}

export function enumerateReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: ReportGranularity,
): ReportBucket[] {
  const { startDate, endDate } = resolveReportDateRange(dateFrom, dateTo)
  const buckets: ReportBucket[] = []
  let cursor = startDate
  while (cursor.getTime() <= endDate.getTime()) {
    const key = bucketKeyForDate(formatDateKey(cursor), granularity)
    const canonicalStart = parseDateOnly(key)
    const canonicalEnd = granularity === 'day'
      ? canonicalStart
      : granularity === 'week'
        ? addDays(canonicalStart, 6)
        : granularity === 'month'
          ? monthEndOf(canonicalStart)
          : granularity === 'quarter'
            ? quarterEndOf(canonicalStart)
            : yearEndOf(canonicalStart)
    buckets.push({
      key,
      bucketStart: formatDateKey(canonicalStart < startDate ? startDate : canonicalStart),
      bucketEnd: formatDateKey(canonicalEnd > endDate ? endDate : canonicalEnd),
    })
    cursor = addDays(canonicalEnd, 1)
  }
  return buckets
}

export function formatShanghaiDateKey(date: Date): string {
  const parts = SHANGHAI_DATE_FORMATTER.formatToParts(date)
  const read = (type: Intl.DateTimeFormatPartTypes): string =>
    parts.find(part => part.type === type)?.value ?? ''
  return `${read('year')}-${read('month')}-${read('day')}`
}

export function resolveShanghaiReportRangeUtc(
  dateFrom: string,
  dateTo: string,
): { start: Date; endExclusive: Date } {
  const range = resolveReportDateRange(dateFrom, dateTo)
  const nextDate = formatDateKey(addDays(range.endDate, 1))
  return {
    start: new Date(`${range.dateFrom}T00:00:00.000+08:00`),
    endExclusive: new Date(`${nextDate}T00:00:00.000+08:00`),
  }
}
