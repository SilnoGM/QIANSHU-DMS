import {
  SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN,
  SALES_PERFORMANCE_TIME_ZONE,
  type SalesPerformancePeriod,
} from './sales-performance.contract'

const DATE_ONLY_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/u
const AMOUNT_VALUE_PATTERN = /^(-?)(\d+)(?:\.(\d{1,2}))?$/u

export class SalesPerformanceValidationError extends Error {
  readonly code = 'SALES_PERFORMANCE_TARGET_INVALID'

  constructor(message: string) {
    super(message)
    this.name = 'SalesPerformanceValidationError'
  }
}

export interface BusinessDateParts {
  readonly year: number
  readonly month: number
  readonly day: number
}

export interface SalesPerformancePeriodRange {
  readonly periodStart: string
  readonly periodEnd: string
  readonly nextPeriodStart: string
}

/** 业务日期统一按上海自然日计算，客户端时区不参与目标周期与排行周期。 */
export function resolveBusinessDateParts(now: Date = new Date()): BusinessDateParts {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: SALES_PERFORMANCE_TIME_ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(now)

  const read = (type: 'year' | 'month' | 'day'): number => {
    const value = parts.find(part => part.type === type)?.value
    if (value === undefined) {
      throw new Error(`Missing ${type} in business date`)
    }
    return Number(value)
  }

  return { year: read('year'), month: read('month'), day: read('day') }
}

export function formatDateOnly(parts: BusinessDateParts): string {
  return `${String(parts.year).padStart(4, '0')}-${String(parts.month).padStart(2, '0')}-${String(parts.day).padStart(2, '0')}`
}

export function currentPeriodStart(
  period: SalesPerformancePeriod,
  now: Date = new Date(),
): string {
  const parts = resolveBusinessDateParts(now)
  return period === 'YEAR'
    ? `${String(parts.year).padStart(4, '0')}-01-01`
    : `${String(parts.year).padStart(4, '0')}-${String(parts.month).padStart(2, '0')}-01`
}

export function periodRange(
  period: SalesPerformancePeriod,
  now: Date = new Date(),
): SalesPerformancePeriodRange {
  const periodStart = currentPeriodStart(period, now)
  const startParts = parseDateOnly(periodStart)
  const nextPeriodStart = period === 'YEAR'
    ? `${String(startParts.year + 1).padStart(4, '0')}-01-01`
    : (() => {
        const month = startParts.month === 12 ? 1 : startParts.month + 1
        const year = startParts.month === 12 ? startParts.year + 1 : startParts.year
        return `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-01`
      })()
  return {
    periodStart,
    periodEnd: addDays(nextPeriodStart, -1),
    nextPeriodStart,
  }
}

export function periodStartForYearMonth(year: number, month: number): string {
  return `${String(year).padStart(4, '0')}-${String(month).padStart(2, '0')}-01`
}

export function periodStartForYear(year: number): string {
  return `${String(year).padStart(4, '0')}-01-01`
}

export function parseDateOnly(value: string): BusinessDateParts {
  const match = value.match(DATE_ONLY_PATTERN)
  if (match === null) {
    throw new SalesPerformanceValidationError('日期格式无效')
  }
  return {
    year: Number(match[1]),
    month: Number(match[2]),
    day: Number(match[3]),
  }
}

export function addDays(value: string, days: number): string {
  const parts = parseDateOnly(value)
  const date = new Date(Date.UTC(parts.year, parts.month - 1, parts.day + days))
  return date.toISOString().slice(0, 10)
}

/** 只接受正数、最多两位小数；拒绝空白、符号、科学计数法和超出列宽的整数。 */
export function normalizeTargetAmount(input: unknown): string {
  if (typeof input !== 'string') {
    throw new SalesPerformanceValidationError('目标金额必须是字符串')
  }
  const value = input.trim()
  if (!SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN.test(value)) {
    throw new SalesPerformanceValidationError('目标金额必须是最多 12 位整数、2 位小数的正数')
  }
  const [whole, fraction = ''] = value.split('.')
  const units = BigInt(whole) * 100n + BigInt(fraction.padEnd(2, '0'))
  if (units <= 0n) {
    throw new SalesPerformanceValidationError('目标金额必须大于 0')
  }
  return formatAmountUnits(units)
}

/** 解析数据库 Decimal 字符串为分单位整数，避免浮点误差。 */
export function parseAmountUnits(value: string | null | undefined): bigint {
  if (value === null || value === undefined) {
    return 0n
  }
  const match = value.trim().match(AMOUNT_VALUE_PATTERN)
  if (match === null) {
    throw new Error('Invalid amount value')
  }
  const sign = match[1] === '-' ? -1n : 1n
  const fraction = (match[3] ?? '').padEnd(2, '0')
  return sign * (BigInt(match[2]) * 100n + BigInt(fraction))
}

export interface SalesPerformanceTargetChange {
  readonly periodType: SalesPerformancePeriod
  readonly periodStart: string
  readonly previousAmount: string | null
  readonly newAmount: string | null
}

const TARGET_NOTICE_AMOUNT_PATTERN = /^\d{1,12}\.\d{2}$/u

/**
 * notice.changes 是业务写入的 JSONB；读取时仍按契约逐项验证，
 * 单条损坏只丢弃该条，避免历史脏数据拖垮整个首页目标接口。
 */
export function parseTargetNoticeChanges(value: unknown): SalesPerformanceTargetChange[] {
  if (!Array.isArray(value)) {
    return []
  }
  return value.flatMap((item) => {
    if (typeof item !== 'object' || item === null || Array.isArray(item)) {
      return []
    }
    const record = item as Record<string, unknown>
    const periodType = record.periodType
    const periodStart = record.periodStart
    const previousAmount = record.previousAmount
    const newAmount = record.newAmount
    if (
      (periodType !== 'MONTH' && periodType !== 'YEAR')
      || typeof periodStart !== 'string'
      || !DATE_ONLY_PATTERN.test(periodStart)
      || (previousAmount !== null && (typeof previousAmount !== 'string' || !TARGET_NOTICE_AMOUNT_PATTERN.test(previousAmount)))
      || (newAmount !== null && (typeof newAmount !== 'string' || !TARGET_NOTICE_AMOUNT_PATTERN.test(newAmount)))
    ) {
      return []
    }
    return [{
      periodType,
      periodStart,
      previousAmount,
      newAmount,
    }]
  })
}

export function formatAmountUnits(units: bigint): string {
  const sign = units < 0n ? '-' : ''
  const absolute = units < 0n ? -units : units
  return `${sign}${absolute / 100n}.${String(absolute % 100n).padStart(2, '0')}`
}

export function compareAmountUnits(left: bigint, right: bigint): number {
  return left === right ? 0 : left > right ? 1 : -1
}

/** 进度按 0.1% 四舍五入；目标为 0 时返回 null，前台显示占位符。 */
export function progressPercent(
  achievedAmount: string,
  targetAmount: string | null | undefined,
): string | null {
  const targetUnits = parseAmountUnits(targetAmount)
  if (targetUnits <= 0n) {
    return null
  }
  const achievedUnits = parseAmountUnits(achievedAmount)
  const tenths = (achievedUnits * 1000n + targetUnits / 2n) / targetUnits
  return `${tenths / 10n}.${tenths % 10n}`
}
