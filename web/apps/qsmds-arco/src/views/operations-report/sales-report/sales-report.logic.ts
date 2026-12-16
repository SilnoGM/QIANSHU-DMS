import type { QsChartOption } from '../../../components/business/QsChart/echarts'
import type { ReportGranularity, ReportPresetKey } from '../shared/report-range'
import { formatTwdAmount, formatTwdFull } from '../personal-home/home.logic'
import {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  REPORT_AXIS_GRID,
  resolvePresetRange,
  resolveShanghaiTodayKey,
} from '../shared/report-range'

export type SalesReportGranularity = ReportGranularity
export type SalesReportRankingMetric = 'orderCount' | 'salesAmount'
export const SALES_REPORT_RANKING_METRICS = ['orderCount', 'salesAmount'] as const satisfies readonly SalesReportRankingMetric[]
export const SALES_REPORT_DEFAULT_METRICS = {
  trend: 'salesAmount',
  issuer: 'salesAmount',
  product: 'orderCount',
  city: 'orderCount',
  fulfillment: 'orderCount',
} as const satisfies Record<string, SalesReportRankingMetric>
export type SalesReportTrendSeriesType = 'line' | 'bar'
export type SalesReportPresetKey = ReportPresetKey
export const ALL_ISSUERS = '__ALL__'

export {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
}

export interface SalesReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesReportCollectionTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly reviewedAmount: string
  readonly legacyAmount: string
  readonly codSettlementAmount: string
  readonly seaExpressCodSettlementAmount: string
  readonly totalAmount: string
}

export interface SalesReportQueryState {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: SalesReportGranularity
  readonly issuerUserId?: string | null
}

export interface SalesReportQuery {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: SalesReportGranularity
  readonly issuerUserId?: string
}

export interface IssuerSelectOption {
  readonly label: string
  readonly value: string
}

export interface RankingOptionItem {
  readonly label: string
  readonly value: number
  readonly tooltip: string
}

export interface HorizontalRankingOptionInput {
  readonly items: readonly RankingOptionItem[]
  readonly seriesName: string
  readonly valueType: 'amount' | 'count'
}

export const COLLECTION_SERIES_DEFINITIONS = [
  { field: 'reviewedAmount', label: '常规收款' },
  { field: 'codSettlementAmount', label: '海运代收回填' },
  { field: 'seaExpressCodSettlementAmount', label: '海快代收回填' },
  { field: 'legacyAmount', label: '历史收款' },
] as const

export type CollectionSeriesField = (typeof COLLECTION_SERIES_DEFINITIONS)[number]['field']

export function buildSalesReportQuery(state: SalesReportQueryState): SalesReportQuery {
  const issuerUserId = state.issuerUserId?.trim()
  return {
    dateFrom: state.dateFrom,
    dateTo: state.dateTo,
    granularity: state.granularity,
    ...(issuerUserId === undefined || issuerUserId === '' ? {} : { issuerUserId }),
  }
}

export function resolveIssuerFilterValue(
  selectedValue: string,
  canSelectIssuer: boolean,
): string | undefined {
  if (!canSelectIssuer || selectedValue === '' || selectedValue === ALL_ISSUERS) {
    return undefined
  }
  return selectedValue
}

export function buildIssuerSelectOptions(
  items: readonly { userId: string, displayName: string, status: 'ACTIVE' | 'DISABLED' }[],
): IssuerSelectOption[] {
  return [
    { label: '全部运营', value: ALL_ISSUERS },
    ...items.map(item => ({
      label: item.status === 'DISABLED' ? `${item.displayName}（已禁用）` : item.displayName,
      value: item.userId,
    })),
  ]
}

function hasNonZeroAmount(value: string): boolean {
  const numeric = Number(value)
  return Number.isFinite(numeric) && numeric !== 0
}

export function resolveCollectionSeries(
  points: readonly SalesReportCollectionTrendPoint[],
): (typeof COLLECTION_SERIES_DEFINITIONS)[number][] {
  return COLLECTION_SERIES_DEFINITIONS.filter(definition =>
    points.some(point => hasNonZeroAmount(point[definition.field])))
}

function readTooltipDataIndex(params: unknown): number {
  const first = Array.isArray(params) ? params[0] : params
  if (typeof first !== 'object' || first === null || !('dataIndex' in first)) {
    return -1
  }
  const dataIndex = (first as { dataIndex?: unknown }).dataIndex
  return typeof dataIndex === 'number' ? dataIndex : -1
}

const AXIS_GRID = REPORT_AXIS_GRID

export function sortRankingByMetric<T extends { salesAmount: string, orderCount: number }>(
  items: readonly T[],
  metric: SalesReportRankingMetric,
  limit: number = 10,
): T[] {
  const bySales = (left: T, right: T): number =>
    Number(right.salesAmount) - Number(left.salesAmount)
    || right.orderCount - left.orderCount
  const byCount = (left: T, right: T): number =>
    right.orderCount - left.orderCount
    || Number(right.salesAmount) - Number(left.salesAmount)
  return [...items].sort(metric === 'salesAmount' ? bySales : byCount).slice(0, limit)
}

export function formatSalesReportAmount(amount: string | null | undefined): string {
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
    return `NT$${(value / 100_000_000).toLocaleString('zh-TW', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })}亿`
  }
  if (absolute >= 10_000) {
    return `NT$${(value / 10_000).toLocaleString('zh-TW', {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    })}万`
  }
  return `NT$${value.toLocaleString('zh-TW', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`
}

export function buildSalesTrendOption(
  points: readonly SalesReportTrendPoint[],
  granularity: SalesReportGranularity,
  seriesType: SalesReportTrendSeriesType = 'line',
): QsChartOption {
  const data = points.map(point => Number(point.salesAmount))
  const series = seriesType === 'line'
    ? {
        name: '销售额',
        type: 'line' as const,
        data,
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2.5 },
        areaStyle: { opacity: 0.1 },
        emphasis: { focus: 'series' as const },
      }
    : {
        name: '销售额',
        type: 'bar' as const,
        data,
        barMaxWidth: 22,
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      }
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return `${formatBucketRangeLabel(point, granularity)}<br/>销售额：${formatTwdFull(point.salesAmount)}`
      },
    },
    grid: AXIS_GRID,
    xAxis: {
      type: 'category',
      boundaryGap: seriesType === 'bar',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      axisLabel: {
        formatter: (value: number) => formatTwdAmount(String(value)),
      },
    },
    series: [series],
  }
}

export function buildOrderCountTrendOption(
  points: readonly SalesReportTrendPoint[],
  granularity: SalesReportGranularity,
  seriesType: SalesReportTrendSeriesType = 'bar',
): QsChartOption {
  const data = points.map(point => point.orderCount)
  const series = seriesType === 'bar'
    ? {
        name: '订单数',
        type: 'bar' as const,
        data,
        barMaxWidth: 22,
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      }
    : {
        name: '订单数',
        type: 'line' as const,
        data,
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2.5 },
        areaStyle: { opacity: 0.1 },
        emphasis: { focus: 'series' as const },
      }
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        return `${formatBucketRangeLabel(point, granularity)}<br/>订单数：${point.orderCount} 单`
      },
    },
    grid: AXIS_GRID,
    xAxis: {
      type: 'category',
      boundaryGap: seriesType === 'bar',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      minInterval: 1,
      splitNumber: 3,
      axisLabel: {
        formatter: (value: number) => String(value),
      },
    },
    series: [series],
  }
}

export function buildHorizontalRankingOption(
  input: HorizontalRankingOptionInput,
): QsChartOption {
  const axisLabelFormatter = input.valueType === 'amount'
    ? (value: number) => formatTwdAmount(String(value))
    : (value: number) => String(value)
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const item = input.items[readTooltipDataIndex(params)]
        if (item === undefined) {
          return ''
        }
        return `${item.label}<br/>${item.tooltip}`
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
        formatter: axisLabelFormatter,
      },
    },
    yAxis: {
      type: 'category',
      inverse: true,
      data: input.items.map(item => item.label),
      axisLabel: {
        width: 140,
        overflow: 'truncate',
      },
    },
    series: [{
      name: input.seriesName,
      type: 'bar',
      data: input.items.map(item => item.value),
      barMaxWidth: 16,
      itemStyle: { borderRadius: [0, 5, 5, 0] },
    }],
  }
}

export function buildCollectionTrendOption(
  points: readonly SalesReportCollectionTrendPoint[],
  granularity: SalesReportGranularity,
): QsChartOption {
  const seriesDefinitions = resolveCollectionSeries(points)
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
          ...seriesDefinitions.map(definition =>
            `${definition.label}：${formatTwdFull(point[definition.field])}`),
          `合计：${formatTwdFull(point.totalAmount)}`,
        ].join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      data: seriesDefinitions.map(definition => definition.label),
    },
    grid: {
      ...AXIS_GRID,
      top: 32,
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
        formatter: (value: number) => formatTwdAmount(String(value)),
      },
    },
    series: seriesDefinitions.map(definition => ({
      name: definition.label,
      type: 'bar' as const,
      stack: 'collection',
      data: points.map(point => Number(point[definition.field])),
      barMaxWidth: 26,
    })),
  }
}
