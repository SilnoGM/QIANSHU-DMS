export interface BusinessDateParts {
  readonly year: number
  readonly month: number
  readonly day: number
}

export interface MonthlyTargetLike {
  readonly month: number
  readonly targetAmount: string | null
}

export type TargetProgressTone = 'success' | 'warning' | 'danger' | 'neutral'

const TONE_CLASS: Record<TargetProgressTone, string> = {
  success: 'bg-primary',
  warning: 'bg-amber-500',
  danger: 'bg-destructive',
  neutral: 'bg-muted-foreground',
}

/** 目标看板统一按上海自然日判断月份、天数和年度节奏。 */
export function resolveShanghaiDateParts(now: Date = new Date()): BusinessDateParts {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone: 'Asia/Shanghai',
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

export function daysInMonth(year: number, month: number): number {
  return new Date(Date.UTC(year, month, 0)).getUTCDate()
}

/** 今日目标只按已经完整结束的天数计入，不把今天算作已完成的一天。 */
export function completedDays(day: number): number {
  return Math.max(0, Math.trunc(day) - 1)
}

function amountValue(value: string | null | undefined): number | null {
  if (value === null || value === undefined || value === '') {
    return null
  }
  const parsed = Number(value)
  return Number.isFinite(parsed) && parsed >= 0 ? parsed : null
}

/** 当前年按 年度/12 + 本月目标按已完成天数折算；上一年按完整年度目标，未来年份不判色。 */
export function resolveAnnualExpectedAmount(input: {
  readonly selectedYear: number
  readonly annualTargetAmount: string | null
  readonly monthlyTargets: readonly MonthlyTargetLike[]
  readonly businessDate: BusinessDateParts
}): number | null {
  const annualTarget = amountValue(input.annualTargetAmount)
  if (annualTarget === null || annualTarget <= 0) {
    return null
  }
  if (input.selectedYear < input.businessDate.year) {
    return annualTarget
  }
  if (input.selectedYear > input.businessDate.year) {
    return null
  }
  const currentMonthTarget = amountValue(
    input.monthlyTargets.find(month => month.month === input.businessDate.month)?.targetAmount,
  )
  const monthTarget = currentMonthTarget === null || currentMonthTarget <= 0
    ? annualTarget / 12
    : currentMonthTarget
  const elapsed = completedDays(input.businessDate.day)
  return annualTarget / 12 * (input.businessDate.month - 1)
    + monthTarget / daysInMonth(input.selectedYear, input.businessDate.month) * elapsed
}

/** 上一年月份按整月目标；当前年当前月按已完成天数折算；未来月份和目标为空不判色。 */
export function resolveMonthExpectedAmount(input: {
  readonly selectedYear: number
  readonly month: number
  readonly targetAmount: string | null
  readonly businessDate: BusinessDateParts
}): number | null {
  const target = amountValue(input.targetAmount)
  if (target === null || target <= 0) {
    return null
  }
  if (input.selectedYear < input.businessDate.year) {
    return target
  }
  if (input.selectedYear > input.businessDate.year || input.month > input.businessDate.month) {
    return null
  }
  if (input.month < input.businessDate.month) {
    return target
  }
  const elapsed = completedDays(input.businessDate.day)
  return target / daysInMonth(input.selectedYear, input.month) * elapsed
}

/**
 * 比例 > 90% 绿色，80%～90% 琥珀色，< 80% 红色。
 * 应完成额为 0 或缺失时返回中性色，避免除零制造假预警。
 */
export function resolveTargetProgressTone(
  achievedAmount: string,
  expectedAmount: number | null,
): TargetProgressTone {
  const achieved = amountValue(achievedAmount)
  if (expectedAmount === null || expectedAmount <= 0 || achieved === null) {
    return 'neutral'
  }
  // 用乘法比较避免 0.9 与 0.8 边界上的除法浮点误差；恰好 90% 归入琥珀色。
  if (achieved * 10 > expectedAmount * 9) {
    return 'success'
  }
  if (achieved * 5 >= expectedAmount * 4) {
    return 'warning'
  }
  return 'danger'
}

export function targetProgressToneClass(tone: TargetProgressTone): string {
  return TONE_CLASS[tone]
}
