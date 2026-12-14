import type { ReleaseNotesVersion } from '../../release-notes/logic'
import { parseReleaseNoteItem } from '../../../components/business/QsReleaseNotesContent/logic'

const TWD_PREFIX = 'NT$'

/** 首页金额统一按台币展示；≥1 万使用「万」，≥1 亿使用「亿」，完整金额用于 tooltip/aria。 */
export function formatTwdAmount(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  const absolute = Math.abs(value)
  const roundedWan = Math.abs(Number((value / 10_000).toFixed(1)))
  if (absolute >= 100_000_000 || roundedWan >= 10_000) {
    const scaled = value / 100_000_000
    const text = scaled.toLocaleString('zh-TW', {
      minimumFractionDigits: 0,
      maximumFractionDigits: 3,
    })
    return `${TWD_PREFIX}${text}亿`
  }
  if (absolute >= 10_000) {
    const scaled = value / 10_000
    const text = scaled.toLocaleString('zh-TW', {
      minimumFractionDigits: 0,
      maximumFractionDigits: 1,
    })
    return `${TWD_PREFIX}${text}万`
  }
  return `${TWD_PREFIX}${value.toLocaleString('zh-TW', {
    minimumFractionDigits: 0,
    maximumFractionDigits: 2,
  })}`
}

/**
 * 排行榜专用金额：原型使用「万」并保留一位小数（含 .0），零值显示 NT$0。
 * 目标卡仍使用 formatTwdAmount 的「萬」缩写，避免两处口径互相影响。
 */
export function formatLeaderboardAmount(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return 'NT$0'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  if (value === 0) {
    return 'NT$0'
  }
  if (Math.abs(value) >= 10_000) {
    return `${TWD_PREFIX}${(value / 10_000).toFixed(1)} 万`
  }
  return `${TWD_PREFIX}${value.toLocaleString('zh-TW', {
    maximumFractionDigits: 0,
  })}`
}

export function formatTwdFull(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  return `${TWD_PREFIX}${value.toLocaleString('zh-TW', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`
}

export function formatPercent(value: string | null | undefined): string {
  if (value === null || value === undefined || value.trim() === '') {
    return '—'
  }
  return `${value}%`
}

export interface ComparisonPercent {
  readonly direction: 'up' | 'down' | 'flat'
  readonly text: string
}

/**
 * 涨跌幅统一按两位小数展示；四舍五入后为 0 的变化按持平处理，避免出现
 * ↓0.00% 这类方向与数值矛盾的文案。空值与不可解析值不下发 badge。
 */
export function formatComparisonPercent(
  value: string | null | undefined,
): ComparisonPercent | null {
  if (value === null || value === undefined || value.trim() === '') {
    return null
  }
  const parsed = Number(value)
  if (!Number.isFinite(parsed)) {
    return null
  }
  const magnitude = Math.abs(parsed).toFixed(2)
  if (Number(magnitude) === 0) {
    return { direction: 'flat', text: '→0.00%' }
  }
  return parsed > 0
    ? { direction: 'up', text: `↑${magnitude}%` }
    : { direction: 'down', text: `↓${magnitude}%` }
}

/**
 * 金额字符串按「分」解析，避免浮点误差影响涨跌幅的边界四舍五入。
 * 出单日历金额固定为两位小数；其余形态（空值、非法格式）返回 null。
 */
function parseAmountCents(value: string | null | undefined): bigint | null {
  if (value === null || value === undefined) {
    return null
  }
  const match = value.trim().match(/^(-?)(\d+)(?:\.(\d{1,2}))?$/u)
  if (match === null) {
    return null
  }
  const sign = match[1] === '-' ? -1n : 1n
  const whole = BigInt(match[2] ?? '0')
  const fraction = BigInt((match[3] ?? '').padEnd(2, '0'))
  return sign * (whole * 100n + fraction)
}

/**
 * 用整数分计算涨跌幅，按两位小数四舍五入（half-up），与服务端 Decimal
 * 的 ROUND_HALF_UP 口径一致；基期为 0 时无法定义比率，返回 null。
 */
export function computeComparisonPercent(
  current: string | null | undefined,
  base: string | null | undefined,
): string | null {
  const currentCents = parseAmountCents(current)
  const baseCents = parseAmountCents(base)
  if (currentCents === null || baseCents === null || baseCents <= 0n) {
    return null
  }
  // 百分比放大 10000 倍即为「百分比 × 100」的定点整数，便于精确 half-up。
  const numerator = (currentCents - baseCents) * 10_000n
  const negative = numerator < 0n
  const magnitude = negative ? -numerator : numerator
  let scaled = magnitude / baseCents
  if ((magnitude % baseCents) * 2n >= baseCents) {
    scaled += 1n
  }
  if (scaled === 0n) {
    return '0.00'
  }
  const text = `${scaled / 100n}.${String(scaled % 100n).padStart(2, '0')}`
  return negative ? `-${text}` : text
}

function shiftDateKey(dateKey: string, offset: number): string {
  const date = new Date(`${dateKey}T00:00:00.000Z`)
  date.setUTCDate(date.getUTCDate() + offset)
  return date.toISOString().slice(0, 10)
}

export interface DayOverDayComparison extends ComparisonPercent {
  readonly previousDate: string
}

/**
 * 今日比昨日：只有昨天与今天同月、且昨日销售额大于 0 时才给出比率。
 * 每月 1 号的昨天属于上个月，出单日历接口不返回上月最后一天，因此不展示，
 * 避免把「数据缺失」误报成 0% 或 -100%。
 */
export function resolveDayOverDayComparison(
  todayKey: string,
  currentMonth: string,
  daysByDate: ReadonlyMap<string, { readonly salesAmount: string }>,
): DayOverDayComparison | null {
  if (!todayKey.startsWith(currentMonth)) {
    return null
  }
  const previousDate = shiftDateKey(todayKey, -1)
  if (!previousDate.startsWith(currentMonth)) {
    return null
  }
  const comparison = formatComparisonPercent(computeComparisonPercent(
    daysByDate.get(todayKey)?.salesAmount ?? '0.00',
    daysByDate.get(previousDate)?.salesAmount ?? '0.00',
  ))
  return comparison === null ? null : { ...comparison, previousDate }
}

/** 进度环最多画满一圈，文字仍显示真实百分比。 */
export function clampProgressPercent(value: string | null | undefined): number {
  if (value === null || value === undefined) {
    return 0
  }
  const parsed = Number(value)
  if (!Number.isFinite(parsed)) {
    return 0
  }
  return Math.min(100, Math.max(0, parsed))
}

export function remainingAmount(achieved: string, target: string | null | undefined): string {
  if (target === null || target === undefined || target.trim() === '') {
    return '—'
  }
  const achievedValue = Number(achieved)
  const targetValue = Number(target)
  if (!Number.isFinite(achievedValue) || !Number.isFinite(targetValue)) {
    return '—'
  }
  return (targetValue - achievedValue).toFixed(2)
}

export function relativeTime(value: string, now: Date = new Date()): string {
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    return '—'
  }
  const diffMs = now.getTime() - date.getTime()
  if (diffMs < 60_000) {
    return '刚刚'
  }
  if (diffMs < 3_600_000) {
    return `${Math.floor(diffMs / 60_000)} 分钟前`
  }
  if (diffMs < 86_400_000) {
    return `${Math.floor(diffMs / 3_600_000)} 小时前`
  }
  const sameYear = date.getFullYear() === now.getFullYear()
  const month = String(date.getMonth() + 1).padStart(2, '0')
  const day = String(date.getDate()).padStart(2, '0')
  return sameYear ? `${month}-${day}` : `${date.getFullYear()}-${month}-${day}`
}

export type CommunityCategory = 'INDUSTRY_NEWS' | 'EXPERIENCE' | 'TIPS' | 'CHATTER'

export const COMMUNITY_CATEGORY_LABELS: Record<CommunityCategory, string> = {
  INDUSTRY_NEWS: '行业资讯',
  EXPERIENCE: '经验分享',
  TIPS: '使用技巧',
  CHATTER: '闲杂吐槽',
}

export function communityCategoryLabel(category: CommunityCategory): string {
  return COMMUNITY_CATEGORY_LABELS[category]
}

/** 版本分类标签只做短标签；历史分区标题按关键词回退。 */
export function versionCategoryLabel(title: string): string {
  if (title.includes('新增') || title.includes('新增') || title.includes('功能新增')) {
    return '功能'
  }
  if (title.includes('优化') || title.includes('体验改进')) {
    return '优化'
  }
  if (title.includes('修复') || title.includes('问题修复') || title.includes('缺陷')) {
    return '修复'
  }
  if (title.includes('已知问题')) {
    return '问题'
  }
  return '变更'
}

export function isMajorVersion(version: string): boolean {
  return version.endsWith('.0.0')
}

export function versionSummary(entry: ReleaseNotesVersion, maxItems = 2): string[] {
  const items: string[] = []
  for (const section of entry.sections) {
    for (const item of section.items) {
      const parsed = parseReleaseNoteItem(item)
      if (parsed.text !== '') {
        items.push(parsed.text)
      }
      if (items.length >= maxItems) {
        return items
      }
    }
  }
  return items
}

export function versionPrimaryCategory(entry: ReleaseNotesVersion): string {
  return versionCategoryLabel(entry.sections[0]?.title ?? '')
}
