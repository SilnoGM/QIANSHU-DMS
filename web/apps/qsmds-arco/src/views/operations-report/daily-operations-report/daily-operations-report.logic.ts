import type { QsChartOption } from '../../../components/business/QsChart/echarts'
import type { ReportGranularity, ReportPresetKey } from '../shared/report-range'
import {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  REPORT_AXIS_GRID,
  resolvePresetRange,
  resolveShanghaiTodayKey,
} from '../shared/report-range'

export type DailyOperationsReportGranularity = ReportGranularity
export type DailyOperationsReportPresetKey = ReportPresetKey
export type DailyOperationsReportDomain = 'INVOICE' | 'ADVERTISING' | 'PROXY_NODE' | 'MISC'

export const DAILY_OPERATIONS_REPORT_DOMAINS: readonly DailyOperationsReportDomain[] = [
  'INVOICE',
  'ADVERTISING',
  'PROXY_NODE',
  'MISC',
]

export const DAILY_OPERATIONS_REPORT_MISC_CATEGORIES = [
  'AD_ACCOUNT_OPENING',
  'ACCOUNT_PAGE_BM_LINE',
  'UNBAN_CERTIFICATION',
  'REPAIR',
  'RENT_PROPERTY',
  'UTILITY_AIRCON_HEAT',
  'OFFICE_DRINKING_WATER',
  'PUBLIC_VPN',
  'TAIWAN_ACCOUNT_TRANSFER',
  'MACHINE_VIEWING_SHARED',
  'DMS_DEVELOPMENT_MAINTENANCE',
  'OTHER',
] as const
export type DailyOperationsReportMiscCategory = (typeof DAILY_OPERATIONS_REPORT_MISC_CATEGORIES)[number]

export const ALL_ISSUERS = '__ALL__'

export {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
}

export interface DailyOperationsReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly totalAmountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly invoiceAmountCny: string
  readonly advertisingAmountCny: string
  readonly proxyNodeAmountCny: string
  readonly miscAmountCny: string
  readonly invoiceCount: number
  readonly advertisingCount: number
  readonly proxyNodeCount: number
  readonly miscCount: number
}

export interface DailyOperationsReportCategorySummary {
  readonly domain: DailyOperationsReportDomain
  readonly amountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly count: number
}

export interface DailyOperationsReportMiscCategoryItem {
  readonly category: DailyOperationsReportMiscCategory
  readonly amountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly count: number
}

export interface DailyOperationsReportColors {
  readonly invoice: string
  readonly advertising: string
  readonly proxyNode: string
  readonly misc: string
  readonly company: string
  readonly user: string
  readonly total: string
}

export interface DailyOperationsReportCategoryLabels {
  readonly INVOICE: string
  readonly ADVERTISING: string
  readonly PROXY_NODE: string
  readonly MISC: string
}

export interface DailyOperationsReportChartLabels {
  readonly total: string
  readonly company: string
  readonly user: string
  readonly count: string
  readonly empty: string
}

export interface DailyOperationsReportQueryState {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: DailyOperationsReportGranularity
  readonly issuerSelectValue: string
  readonly canSelectIssuer: boolean
}

export interface DailyOperationsReportQuery {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: DailyOperationsReportGranularity
  readonly issuerUserId?: string
}

export interface IssuerSelectOption {
  readonly label: string
  readonly value: string
}

const DOMAIN_FIELD_KEYS = {
  INVOICE: { amount: 'invoiceAmountCny', count: 'invoiceCount' },
  ADVERTISING: { amount: 'advertisingAmountCny', count: 'advertisingCount' },
  PROXY_NODE: { amount: 'proxyNodeAmountCny', count: 'proxyNodeCount' },
  MISC: { amount: 'miscAmountCny', count: 'miscCount' },
} as const satisfies Record<DailyOperationsReportDomain, {
  readonly amount: keyof DailyOperationsReportTrendPoint
  readonly count: keyof DailyOperationsReportTrendPoint
}>

const AXIS_GRID = REPORT_AXIS_GRID

function readTooltipDataIndex(params: unknown): number {
  const first = Array.isArray(params) ? params[0] : params
  if (typeof first !== 'object' || first === null || !('dataIndex' in first)) {
    return -1
  }
  const dataIndex = (first as { dataIndex?: unknown }).dataIndex
  return typeof dataIndex === 'number' ? dataIndex : -1
}

/** 组装概览查询参数；非全量视图或未选具体运营时不传 issuerUserId。 */
export function buildDailyOperationsReportQuery(
  state: DailyOperationsReportQueryState,
): DailyOperationsReportQuery {
  const issuerUserId = state.canSelectIssuer
    && state.issuerSelectValue !== ''
    && state.issuerSelectValue !== ALL_ISSUERS
    ? state.issuerSelectValue
    : undefined
  return {
    dateFrom: state.dateFrom,
    dateTo: state.dateTo,
    granularity: state.granularity,
    ...(issuerUserId === undefined ? {} : { issuerUserId }),
  }
}

/** 组装运营下拉选项：本人范围不提供选项，全量范围固定首项为全部运营。 */
export function buildIssuerSelectOptions(
  items: readonly { userId: string, displayName: string, status: 'ACTIVE' | 'DISABLED' }[],
  labels: { readonly all: string, readonly disabled: string },
): IssuerSelectOption[] {
  return [
    { label: labels.all, value: ALL_ISSUERS },
    ...items.map(item => ({
      label: item.status === 'DISABLED'
        ? `${item.displayName}${labels.disabled}`
        : item.displayName,
      value: item.userId,
    })),
  ]
}

/** 从图表色板生成四类费用与公司/个人承担的稳定颜色映射。 */
export function resolveDailyOperationsReportColors(palette: readonly string[]): DailyOperationsReportColors {
  return {
    invoice: palette[0] ?? '#2f855a',
    advertising: palette[1] ?? '#2563eb',
    proxyNode: palette[2] ?? '#d97706',
    misc: palette[3] ?? '#7c3aed',
    company: palette[4] ?? '#dc2626',
    user: palette[5] ?? '#0891b2',
    total: palette[0] ?? '#2f855a',
  }
}

/** 紧凑人民币金额，≥1 万显示万，≥1 亿显示亿。 */
export function formatDailyOperationsAmount(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  const absolute = Math.abs(value)
  const roundedWan = Math.abs(Number((value / 10_000).toFixed(2)))
  if (absolute >= 100_000_000 || roundedWan >= 10_000) {
    return `¥${(value / 100_000_000).toLocaleString('zh-CN', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })}亿`
  }
  if (absolute >= 10_000) {
    return `¥${(value / 10_000).toLocaleString('zh-CN', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })}万`
  }
  return `¥${value.toLocaleString('zh-CN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`
}

/** 完整两位小数人民币金额。 */
export function formatDailyOperationsFull(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  return `¥${value.toLocaleString('zh-CN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`
}

/** 开发票票面 TWD 整数元金额。 */
export function formatInvoiceFaceAmountTwd(amount: string | null | undefined): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  return `NT$${value.toLocaleString('zh-CN', { maximumFractionDigits: 0 })}`
}

/** 笔数展示。 */
export function formatDailyOperationsCount(value: number | null | undefined): string {
  if (value === null || value === undefined || !Number.isFinite(value)) {
    return '—'
  }
  return value.toLocaleString('zh-CN')
}

/** 四类费用堆叠趋势 + 总费用折线。 */
export function buildDailyOperationsTrendOption(
  points: readonly DailyOperationsReportTrendPoint[],
  granularity: DailyOperationsReportGranularity,
  visibleDomains: readonly DailyOperationsReportDomain[],
  colors: DailyOperationsReportColors,
  labels: DailyOperationsReportCategoryLabels & DailyOperationsReportChartLabels,
): QsChartOption {
  const domains = DAILY_OPERATIONS_REPORT_DOMAINS.filter(domain => visibleDomains.includes(domain))
  const colorsByDomain: Record<DailyOperationsReportDomain, string> = {
    INVOICE: colors.invoice,
    ADVERTISING: colors.advertising,
    PROXY_NODE: colors.proxyNode,
    MISC: colors.misc,
  }
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return [
          formatBucketRangeLabel(point, granularity),
          ...domains.map(domain => `${labels[domain]}：${formatDailyOperationsFull(point[DOMAIN_FIELD_KEYS[domain].amount] as string)}`),
          `${labels.total}：${formatDailyOperationsFull(point.totalAmountCny)}`,
          `${labels.company}：${formatDailyOperationsFull(point.companyAmountCny)}`,
          `${labels.user}：${formatDailyOperationsFull(point.userAmountCny)}`,
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 16,
      data: domains.map(domain => labels[domain]),
    },
    grid: {
      ...AXIS_GRID,
      top: 36,
    },
    xAxis: {
      type: 'category',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      axisLabel: {
        formatter: (value: number) => formatDailyOperationsAmount(String(value)),
      },
    },
    series: [
      ...domains.map(domain => ({
        name: labels[domain],
        type: 'bar' as const,
        stack: 'expense',
        data: points.map(point => Number(point[DOMAIN_FIELD_KEYS[domain].amount] as string)),
        barMaxWidth: 26,
        itemStyle: { color: colorsByDomain[domain] },
      })),
      {
        name: labels.total,
        type: 'line' as const,
        data: points.map(point => Number(point.totalAmountCny)),
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2, color: colors.total },
        itemStyle: { color: colors.total },
      },
    ],
  }
}

/** 四类费用构成环形图。 */
export function buildDailyOperationsCompositionOption(
  categories: readonly DailyOperationsReportCategorySummary[],
  colors: DailyOperationsReportColors,
  labels: DailyOperationsReportCategoryLabels & DailyOperationsReportChartLabels,
  centerLabel: string,
  centerValue: string,
): QsChartOption {
  const colorsByDomain: Record<DailyOperationsReportDomain, string> = {
    INVOICE: colors.invoice,
    ADVERTISING: colors.advertising,
    PROXY_NODE: colors.proxyNode,
    MISC: colors.misc,
  }
  return {
    tooltip: {
      trigger: 'item',
      formatter: (params: unknown) => {
        const dataIndex = readTooltipDataIndex(params)
        const item = categories[dataIndex]
        if (item === undefined) {
          return ''
        }
        const total = categories.reduce((sum, entry) => sum + Number(entry.amountCny), 0)
        const share = total <= 0 ? 0 : (Number(item.amountCny) / total) * 100
        return [
          labels[item.domain],
          formatDailyOperationsFull(item.amountCny),
          `${labels.company}：${formatDailyOperationsFull(item.companyAmountCny)}`,
          `${labels.user}：${formatDailyOperationsFull(item.userAmountCny)}`,
          `${labels.count}：${item.count} · ${share.toFixed(2)}%`,
        ].join('<br/>')
      },
    },
    title: {
      text: centerValue,
      subtext: centerLabel,
      left: 'center',
      top: '34%',
      itemGap: 2,
      textStyle: { fontSize: 16, fontWeight: 700 },
      subtextStyle: { fontSize: 12 },
    },
    legend: {
      show: true,
      bottom: 0,
      icon: 'circle',
      itemWidth: 9,
      itemHeight: 9,
      itemGap: 14,
      data: categories.map(item => labels[item.domain]),
    },
    series: [{
      name: centerLabel,
      type: 'pie' as const,
      radius: ['56%', '76%'],
      center: ['50%', '42%'],
      avoidLabelOverlap: true,
      label: { show: false },
      labelLine: { show: false },
      emphasis: { scale: true, scaleSize: 4 },
      data: categories.map(item => ({
        name: labels[item.domain],
        value: Number(item.amountCny),
        itemStyle: { color: colorsByDomain[item.domain] },
      })),
    }],
  }
}

/** 各分类公司/个人承担横向堆叠条。 */
export function buildDailyOperationsCompanySplitOption(
  categories: readonly DailyOperationsReportCategorySummary[],
  colors: DailyOperationsReportColors,
  labels: DailyOperationsReportCategoryLabels & DailyOperationsReportChartLabels,
): QsChartOption {
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const item = categories[readTooltipDataIndex(params)]
        if (item === undefined) {
          return ''
        }
        return [
          labels[item.domain],
          `${labels.total}：${formatDailyOperationsFull(item.amountCny)}`,
          `${labels.company}：${formatDailyOperationsFull(item.companyAmountCny)}`,
          `${labels.user}：${formatDailyOperationsFull(item.userAmountCny)}`,
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 16,
      data: [labels.company, labels.user],
    },
    grid: {
      left: 8,
      right: 24,
      top: 32,
      bottom: 8,
      outerBoundsMode: 'same',
      outerBoundsContain: 'axisLabel',
    },
    xAxis: {
      type: 'value',
      min: 0,
      splitNumber: 3,
      axisLabel: {
        hideOverlap: true,
        formatter: (value: number) => formatDailyOperationsAmount(String(value)),
      },
    },
    yAxis: {
      type: 'category',
      inverse: true,
      data: categories.map(item => labels[item.domain]),
      axisLabel: { width: 120, overflow: 'truncate' },
    },
    series: [
      {
        name: labels.company,
        type: 'bar' as const,
        stack: 'share',
        barMaxWidth: 18,
        data: categories.map(item => Number(item.companyAmountCny)),
        itemStyle: { color: colors.company, borderRadius: [4, 0, 0, 4] },
      },
      {
        name: labels.user,
        type: 'bar' as const,
        stack: 'share',
        barMaxWidth: 18,
        data: categories.map(item => Number(item.userAmountCny)),
        itemStyle: { color: colors.user, borderRadius: [0, 4, 4, 0] },
      },
    ],
  }
}

/** 杂费 12 类别横向分布；固定按契约顺序展示。 */
export function buildDailyOperationsMiscCategoryOption(
  items: readonly DailyOperationsReportMiscCategoryItem[],
  colors: DailyOperationsReportColors,
  categoryLabels: Readonly<Record<DailyOperationsReportMiscCategory, string>>,
  labels: DailyOperationsReportChartLabels,
): QsChartOption {
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const item = items[readTooltipDataIndex(params)]
        if (item === undefined) {
          return ''
        }
        return [
          categoryLabels[item.category],
          `${labels.total}：${formatDailyOperationsFull(item.amountCny)}`,
          `${labels.company}：${formatDailyOperationsFull(item.companyAmountCny)}`,
          `${labels.user}：${formatDailyOperationsFull(item.userAmountCny)}`,
          `${labels.count}：${item.count}`,
        ].join('<br/>')
      },
    },
    grid: {
      left: 8,
      right: 24,
      top: 12,
      bottom: 8,
      outerBoundsMode: 'same',
      outerBoundsContain: 'axisLabel',
    },
    xAxis: {
      type: 'value',
      min: 0,
      splitNumber: 3,
      axisLabel: {
        hideOverlap: true,
        formatter: (value: number) => formatDailyOperationsAmount(String(value)),
      },
    },
    yAxis: {
      type: 'category',
      inverse: true,
      data: items.map(item => categoryLabels[item.category]),
      axisLabel: { width: 140, overflow: 'truncate' },
    },
    series: [{
      name: labels.total,
      type: 'bar' as const,
      barMaxWidth: 16,
      data: items.map(item => Number(item.amountCny)),
      itemStyle: { color: colors.misc, borderRadius: [0, 5, 5, 0] },
    }],
  }
}
