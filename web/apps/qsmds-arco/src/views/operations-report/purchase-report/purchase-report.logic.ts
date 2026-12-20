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

export type PurchaseReportGranularity = ReportGranularity
export type PurchaseReportPresetKey = ReportPresetKey
export type PurchaseReportPurchaseType = 'SALES_LINKED' | 'STOCK'
export type PurchaseReportRankingMetric = 'orderCount' | 'purchaseAmount'
export type PurchaseReportProductMetric = 'purchaseAmount' | 'quantity'
export const PURCHASE_REPORT_RANKING_METRICS = [
  'purchaseAmount',
  'orderCount',
] as const satisfies readonly PurchaseReportRankingMetric[]
export const PURCHASE_REPORT_PRODUCT_METRICS = [
  'purchaseAmount',
  'quantity',
] as const satisfies readonly PurchaseReportProductMetric[]
export const PURCHASE_REPORT_DEFAULT_METRICS = {
  trend: 'purchaseAmount',
  supplier: 'orderCount',
  product: 'quantity',
  buyer: 'purchaseAmount',
  fulfillment: 'orderCount',
} as const satisfies Record<string, string>
export const PURCHASE_REPORT_PURCHASE_TYPES = ['SALES_LINKED', 'STOCK'] as const satisfies readonly PurchaseReportPurchaseType[]
export type PurchaseReportTrendSeriesType = 'line' | 'bar'
export const ALL_BUYERS = '__ALL__'
export const ALL_PURCHASE_TYPES = '__ALL__'

export {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
}

export interface PurchaseReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseReportPaymentTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly depositAmount: string
  readonly balanceAmount: string
  readonly otherAmount: string
  readonly totalAmount: string
}

export interface PurchaseSupplierDurationMetric {
  readonly supplierValue: string
  readonly supplierName: string
  readonly averageDays: string
  readonly sampleCount: number
}

export interface PurchaseReportQueryState {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: PurchaseReportGranularity
  readonly purchaseType?: string | null
  readonly buyerUserId?: string | null
}

export interface PurchaseReportQuery {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: PurchaseReportGranularity
  readonly purchaseType?: PurchaseReportPurchaseType
  readonly buyerUserId?: string
}

export interface PurchaseReportSelectOption {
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
  readonly valueType: 'amount' | 'count' | 'days'
}

export const PAYMENT_SERIES_DEFINITIONS = [
  { field: 'depositAmount', label: '定金' },
  { field: 'balanceAmount', label: '尾款' },
  { field: 'otherAmount', label: '其他' },
] as const

export type PaymentSeriesField = (typeof PAYMENT_SERIES_DEFINITIONS)[number]['field']

export function buildPurchaseReportQuery(state: PurchaseReportQueryState): PurchaseReportQuery {
  const buyerUserId = state.buyerUserId?.trim()
  const purchaseType = state.purchaseType?.trim()
  return {
    dateFrom: state.dateFrom,
    dateTo: state.dateTo,
    granularity: state.granularity,
    ...(buyerUserId === undefined || buyerUserId === '' || buyerUserId === ALL_BUYERS
      ? {}
      : { buyerUserId }),
    ...(purchaseType === undefined || purchaseType === '' || purchaseType === ALL_PURCHASE_TYPES
      ? {}
      : { purchaseType: purchaseType as PurchaseReportPurchaseType }),
  }
}

export function resolveBuyerFilterValue(
  selectedValue: string,
  canSelectBuyer: boolean,
): string | undefined {
  if (!canSelectBuyer || selectedValue === '' || selectedValue === ALL_BUYERS) {
    return undefined
  }
  return selectedValue
}

export function resolvePurchaseTypeFilterValue(
  selectedValue: string,
): PurchaseReportPurchaseType | undefined {
  if (selectedValue === '' || selectedValue === ALL_PURCHASE_TYPES) {
    return undefined
  }
  return PURCHASE_REPORT_PURCHASE_TYPES.includes(selectedValue as PurchaseReportPurchaseType)
    ? selectedValue as PurchaseReportPurchaseType
    : undefined
}

export function buildBuyerSelectOptions(
  items: readonly { userId: string, displayName: string, status: 'ACTIVE' | 'DISABLED' }[],
): PurchaseReportSelectOption[] {
  return [
    { label: '全部采购员', value: ALL_BUYERS },
    ...items.map(item => ({
      label: item.status === 'DISABLED' ? `${item.displayName}（已禁用）` : item.displayName,
      value: item.userId,
    })),
  ]
}

export function buildPurchaseTypeSelectOptions(
  includeStock: boolean,
): PurchaseReportSelectOption[] {
  return [
    { label: '全部采购类型', value: ALL_PURCHASE_TYPES },
    { label: '销售关联采购', value: 'SALES_LINKED' },
    ...(includeStock ? [{ label: '备货采购', value: 'STOCK' }] : []),
  ]
}

function hasNonZeroAmount(value: string): boolean {
  const numeric = Number(value)
  return Number.isFinite(numeric) && numeric !== 0
}

export function resolvePaymentSeries(
  points: readonly PurchaseReportPaymentTrendPoint[],
): (typeof PAYMENT_SERIES_DEFINITIONS)[number][] {
  return PAYMENT_SERIES_DEFINITIONS.filter(definition =>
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

export function sortPurchaseRankingByMetric<T extends { purchaseAmount: string, orderCount: number }>(
  items: readonly T[],
  metric: PurchaseReportRankingMetric,
  limit: number = 10,
): T[] {
  const byAmount = (left: T, right: T): number =>
    Number(right.purchaseAmount) - Number(left.purchaseAmount)
    || right.orderCount - left.orderCount
  const byCount = (left: T, right: T): number =>
    right.orderCount - left.orderCount
    || Number(right.purchaseAmount) - Number(left.purchaseAmount)
  return [...items].sort(metric === 'purchaseAmount' ? byAmount : byCount).slice(0, limit)
}

export function sortPurchaseProductRankingByMetric<
  T extends { purchaseAmount: string, quantity: number, orderCount: number },
>(
  items: readonly T[],
  metric: PurchaseReportProductMetric,
  limit: number = 10,
): T[] {
  const byAmount = (left: T, right: T): number =>
    Number(right.purchaseAmount) - Number(left.purchaseAmount)
    || right.quantity - left.quantity
    || right.orderCount - left.orderCount
  const byQuantity = (left: T, right: T): number =>
    right.quantity - left.quantity
    || Number(right.purchaseAmount) - Number(left.purchaseAmount)
    || right.orderCount - left.orderCount
  return [...items].sort(metric === 'purchaseAmount' ? byAmount : byQuantity).slice(0, limit)
}

export function formatPurchaseReportAmount(amount: string | null | undefined): string {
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

export function formatPurchaseReportFull(amount: string | null | undefined): string {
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

export function formatPurchaseReportDays(value: string | null | undefined): string {
  if (value === null || value === undefined || value.trim() === '') {
    return '—'
  }
  const numeric = Number(value)
  if (!Number.isFinite(numeric)) {
    return '—'
  }
  return `${numeric.toFixed(2)} 天`
}

export function buildPurchaseAmountTrendOption(
  points: readonly PurchaseReportTrendPoint[],
  granularity: PurchaseReportGranularity,
  seriesType: PurchaseReportTrendSeriesType = 'line',
): QsChartOption {
  const data = points.map(point => Number(point.purchaseAmount))
  const series = seriesType === 'line'
    ? {
        name: '采购金额',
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
        name: '采购金额',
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
        return `${formatBucketRangeLabel(point, granularity)}<br/>采购金额：${formatPurchaseReportFull(point.purchaseAmount)}`
      },
    },
    grid: REPORT_AXIS_GRID,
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
        formatter: (value: number) => formatPurchaseReportAmount(String(value)),
      },
    },
    series: [series],
  }
}

export function buildPurchaseOrderCountTrendOption(
  points: readonly PurchaseReportTrendPoint[],
  granularity: PurchaseReportGranularity,
  seriesType: PurchaseReportTrendSeriesType = 'bar',
): QsChartOption {
  const data = points.map(point => point.orderCount)
  const series = seriesType === 'bar'
    ? {
        name: '采购单数',
        type: 'bar' as const,
        data,
        barMaxWidth: 22,
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      }
    : {
        name: '采购单数',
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
        return `${formatBucketRangeLabel(point, granularity)}<br/>采购单数：${point.orderCount} 单`
      },
    },
    grid: REPORT_AXIS_GRID,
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
    ? (value: number) => formatPurchaseReportAmount(String(value))
    : input.valueType === 'days'
      ? (value: number) => `${Number(value.toFixed(2))} 天`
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

export function buildSupplierDurationOption(
  metrics: readonly PurchaseSupplierDurationMetric[],
): QsChartOption {
  const items = [...metrics]
    .filter(item => item.sampleCount > 0)
    .sort((left, right) =>
      Number(right.averageDays) - Number(left.averageDays)
      || left.supplierName.localeCompare(right.supplierName)
      || left.supplierValue.localeCompare(right.supplierValue))
    .map(item => ({
      label: item.supplierName,
      value: Number(item.averageDays),
      tooltip: `平均：${formatPurchaseReportDays(item.averageDays)}<br/>样本：${item.sampleCount} 单`,
    }))
  return buildHorizontalRankingOption({
    items,
    seriesName: '平均天数',
    valueType: 'days',
  })
}

export function buildPaymentTrendOption(
  points: readonly PurchaseReportPaymentTrendPoint[],
  granularity: PurchaseReportGranularity,
): QsChartOption {
  const seriesDefinitions = resolvePaymentSeries(points)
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
            `${definition.label}：${formatPurchaseReportFull(point[definition.field])}`),
          `合计：${formatPurchaseReportFull(point.totalAmount)}`,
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
      ...REPORT_AXIS_GRID,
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
        formatter: (value: number) => formatPurchaseReportAmount(String(value)),
      },
    },
    series: seriesDefinitions.map(definition => ({
      name: definition.label,
      type: 'bar' as const,
      stack: 'payment',
      data: points.map(point => Number(point[definition.field])),
      barMaxWidth: 26,
    })),
  }
}
