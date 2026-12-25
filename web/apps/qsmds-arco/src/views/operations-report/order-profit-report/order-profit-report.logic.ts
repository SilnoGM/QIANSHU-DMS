import type {
  OrderProfitReportCostStructureItemDto,
  OrderProfitReportIssuerRankingItemDto,
  OrderProfitReportMarginDistributionItemDto,
  OrderProfitReportOrderRowDto,
  OrderProfitReportTrendPointDto,
} from '../../../api/generated/types.gen'
import type { QsChartOption } from '../../../components/business/QsChart/echarts'
import type { ReportGranularity, ReportPresetKey } from '../shared/report-range'
import Decimal from 'decimal.js'
import {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  REPORT_AXIS_GRID,
  resolvePresetRange,
  resolveShanghaiTodayKey,
} from '../shared/report-range'

export type OrderProfitReportGranularity = ReportGranularity
export type OrderProfitReportPresetKey = ReportPresetKey
export type OrderProfitAccountingState = 'COMPLETE' | 'COST_INCOMPLETE' | 'RATE_MISSING'
export type OrderProfitListFlag = 'ALL' | 'ISSUES' | 'LOSS'
export type OrderProfitListSortBy = 'orderDate' | 'completedAt' | 'revenueCny' | 'grossProfitCny' | 'grossMarginPercent'
export type OrderProfitListSortOrder = 'asc' | 'desc'
export type OrderProfitRankingMetric = 'grossProfitCny' | 'revenueCny' | 'grossMarginPercent'

export const ALL_ISSUERS = '__ALL__'
export const ALL_SUPPLIERS = '__ALL__'
/** 供应商筛选中表示「订单不含任何带供应商的产品行」的哨兵值，需与后端保持一致。 */
export const NO_SUPPLIER = '__NO_SUPPLIER__'
export const ORDER_PROFIT_LIST_PAGE_SIZE = 20
export const ORDER_PROFIT_RANKING_METRICS: readonly OrderProfitRankingMetric[] = [
  'grossProfitCny',
  'revenueCny',
  'grossMarginPercent',
]
export const ORDER_PROFIT_COST_KEYS = [
  'PURCHASE',
  'PACKAGING',
  'FREIGHT',
  'NTD_SURCHARGE',
  'PAYMENT_FEE',
  'INVOICE_COST',
] as const
export type OrderProfitCostKey = (typeof ORDER_PROFIT_COST_KEYS)[number]
export const ORDER_PROFIT_MARGIN_BUCKETS = [
  'NEGATIVE',
  '0_10',
  '10_20',
  '20_30',
  '30_40',
  '40_PLUS',
] as const
export type OrderProfitMarginBucket = (typeof ORDER_PROFIT_MARGIN_BUCKETS)[number]

export interface OrderProfitListFilterState {
  readonly flag: OrderProfitListFlag
  readonly accountingState: OrderProfitAccountingState | null
  readonly packagingPending: boolean
}

export const DEFAULT_ORDER_PROFIT_LIST_FILTER: OrderProfitListFilterState = {
  flag: 'ALL',
  accountingState: null,
  packagingPending: false,
}

export interface OrderProfitColors {
  readonly purchase: string
  readonly packaging: string
  readonly freight: string
  readonly ntdSurcharge: string
  readonly paymentFee: string
  readonly invoiceCost: string
  readonly profit: string
  readonly loss: string
  readonly revenue: string
  readonly cost: string
  readonly margin: string
}

export interface OrderProfitSelectOption {
  readonly label: string
  readonly value: string
}

export interface OrderProfitReportQueryState {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: OrderProfitReportGranularity
  readonly issuerSelectValue?: string
  readonly canSelectIssuer?: boolean
  readonly supplierSelectValue?: string
}

export interface OrderProfitOrderListQueryState extends OrderProfitReportQueryState {
  readonly page: number
  readonly pageSize: number
  readonly sortBy: OrderProfitListSortBy
  readonly sortOrder: OrderProfitListSortOrder
  readonly filter: OrderProfitListFilterState
  readonly keyword?: string
}

export interface RankingOptionItem {
  readonly label: string
  readonly value: number
  readonly tooltip: string
}

export {
  addDateDays,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  resolvePresetRange,
  resolveShanghaiTodayKey,
}

/** 与结单核算成本卡保持同一语义色顺序；色值来自 QsChart 主题色板，不在页面硬编码。 */
export function resolveOrderProfitColors(palette: readonly string[]): OrderProfitColors {
  const pick = (index: number): string => palette[index] ?? palette[0] ?? ''
  return {
    purchase: pick(1),
    packaging: pick(3),
    freight: pick(2),
    ntdSurcharge: pick(5),
    paymentFee: pick(7),
    invoiceCost: pick(6),
    profit: pick(0),
    loss: pick(4),
    revenue: pick(0),
    cost: pick(2),
    margin: pick(1),
  }
}

/** 成本项到语义色的固定映射，供图表与列表色条共享。 */
export function orderProfitCostColor(
  key: OrderProfitCostKey,
  colors: OrderProfitColors,
): string {
  if (key === 'PURCHASE') {
    return colors.purchase
  }
  if (key === 'PACKAGING') {
    return colors.packaging
  }
  if (key === 'FREIGHT') {
    return colors.freight
  }
  if (key === 'NTD_SURCHARGE') {
    return colors.ntdSurcharge
  }
  if (key === 'INVOICE_COST') {
    return colors.invoiceCost
  }
  return colors.paymentFee
}

/** 构造概览查询参数；非全量角色或哨兵值不携带运营过滤。 */
export function buildOrderProfitReportQuery(
  state: OrderProfitReportQueryState,
): {
  dateFrom: string
  dateTo: string
  granularity: OrderProfitReportGranularity
  issuerUserId?: string
  supplierValue?: string
} {
  const issuerUserId = resolveIssuerFilterValue(
    state.issuerSelectValue ?? ALL_ISSUERS,
    state.canSelectIssuer ?? false,
  )
  const supplierValue = resolveSupplierFilterValue(state.supplierSelectValue ?? ALL_SUPPLIERS)
  return {
    dateFrom: state.dateFrom,
    dateTo: state.dateTo,
    granularity: state.granularity,
    ...(issuerUserId === undefined ? {} : { issuerUserId }),
    ...(supplierValue === undefined ? {} : { supplierValue }),
  }
}

/** 构造列表查询参数：省略默认筛选，避免把 ALL/false 发到服务端。 */
export function buildOrderProfitOrderListQuery(
  state: OrderProfitOrderListQueryState,
): {
  dateFrom: string
  dateTo: string
  granularity: OrderProfitReportGranularity
  issuerUserId?: string
  supplierValue?: string
  page: number
  pageSize: number
  sortBy: OrderProfitListSortBy
  sortOrder: OrderProfitListSortOrder
  accountingState?: OrderProfitAccountingState
  flag?: OrderProfitListFlag
  packagingPending?: true
  keyword?: string
} {
  const base = buildOrderProfitReportQuery(state)
  const { filter } = state
  const keyword = state.keyword?.trim() ?? ''
  return {
    ...base,
    page: state.page,
    pageSize: state.pageSize,
    sortBy: state.sortBy,
    sortOrder: state.sortOrder,
    ...(filter.flag === 'ALL' ? {} : { flag: filter.flag }),
    ...(filter.accountingState === null ? {} : { accountingState: filter.accountingState }),
    ...(filter.packagingPending ? { packagingPending: true as const } : {}),
    ...(keyword === '' ? {} : { keyword }),
  }
}

/** 解析运营筛选值：不可选择或选择全部时返回 undefined。 */
export function resolveIssuerFilterValue(
  selectedValue: string,
  canSelectIssuer: boolean,
): string | undefined {
  if (!canSelectIssuer || selectedValue === '' || selectedValue === ALL_ISSUERS) {
    return undefined
  }
  return selectedValue
}

/** 解析供应商筛选值：「全部供应商」不传参数，字典值与「无供应商」哨兵原样传递。 */
export function resolveSupplierFilterValue(selectedValue: string): string | undefined {
  if (selectedValue === '' || selectedValue === ALL_SUPPLIERS) {
    return undefined
  }
  return selectedValue
}

/** 构造供应商下拉：全部、无供应商、字典供应商；停用字典项附带状态提示。 */
export function buildOrderProfitSupplierSelectOptions(
  items: readonly { value: string, label: string, effectiveEnabled: boolean }[],
): OrderProfitSelectOption[] {
  return [
    { label: '全部供应商', value: ALL_SUPPLIERS },
    { label: '无供应商', value: NO_SUPPLIER },
    ...items.map(item => ({
      label: item.effectiveEnabled ? item.label : `${item.label}（已停用）`,
      value: item.value,
    })),
  ]
}

/** 构造运营下拉选项，禁用账号附带状态提示。 */
export function buildIssuerSelectOptions(
  items: readonly { userId: string, displayName: string, status: 'ACTIVE' | 'DISABLED' }[],
): OrderProfitSelectOption[] {
  return [
    { label: '全部运营', value: ALL_ISSUERS },
    ...items.map(item => ({
      label: item.status === 'DISABLED' ? `${item.displayName}（已禁用）` : item.displayName,
      value: item.userId,
    })),
  ]
}

/** 仅可核算且毛利为负的订单计为亏损。 */
export function isOrderProfitLoss(row: Pick<OrderProfitReportOrderRowDto, 'accountingState' | 'grossProfitCny'>): boolean {
  return row.accountingState === 'COMPLETE'
    && row.grossProfitCny !== null
    && new Decimal(row.grossProfitCny).lessThan(0)
}

/** 金额语义色调：正数、负数或中性（含空值）。 */
export function resolveOrderProfitAmountTone(
  value: string | null,
): 'positive' | 'negative' | 'neutral' {
  if (value === null) {
    return 'neutral'
  }
  const decimal = new Decimal(value)
  if (decimal.greaterThan(0)) {
    return 'positive'
  }
  if (decimal.lessThan(0)) {
    return 'negative'
  }
  return 'neutral'
}

/** 卡片与坐标轴用的紧凑人民币金额（万/亿）。 */
export function formatOrderProfitAmount(amount: string | null | undefined): string {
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

/** 完整两位小数人民币金额，空值显示破折号。 */
export function formatOrderProfitFull(amount: string | null | undefined): string {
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

/** 日期范围展示文案；起止相同只显示单日。 */
export function resolveOrderProfitDateRangeLabel(dateFrom: string, dateTo: string): string {
  return dateFrom === dateTo ? dateFrom : `${dateFrom} ~ ${dateTo}`
}

/** 按订单原币展示约定总额，不套用人民币符号。 */
export function formatOrderProfitOriginalAmount(
  amount: string | null | undefined,
  currencyCode: string,
): string {
  if (amount === null || amount === undefined || amount.trim() === '') {
    return '—'
  }
  const value = Number(amount)
  if (!Number.isFinite(value)) {
    return '—'
  }
  return `${currencyCode} ${value.toLocaleString('zh-CN', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`
}

/** 百分比展示：两位小数并附带百分号，空值返回破折号。 */
export function formatOrderProfitPercent(value: string | null | undefined): string {
  if (value === null || value === undefined || value.trim() === '') {
    return '—'
  }
  const numeric = Number(value)
  if (!Number.isFinite(numeric)) {
    return '—'
  }
  return `${numeric.toFixed(2)}%`
}

/** 订单数按中文千分位展示。 */
export function formatOrderProfitCount(value: number | null | undefined): string {
  if (value === null || value === undefined || !Number.isFinite(value)) {
    return '—'
  }
  return value.toLocaleString('zh-CN')
}

/** 按所选指标排序出单人排行并截取 Top N，空毛利率排在最后。 */
export function sortOrderProfitIssuerRanking<T extends OrderProfitReportIssuerRankingItemDto>(
  items: readonly T[],
  metric: OrderProfitRankingMetric,
  limit: number = 10,
): T[] {
  return [...items]
    .sort((left, right) => {
      const leftValue = metric === 'grossMarginPercent' ? left.grossMarginPercent : left[metric]
      const rightValue = metric === 'grossMarginPercent' ? right.grossMarginPercent : right[metric]
      if (leftValue === null && rightValue === null) {
        return left.displayName.localeCompare(right.displayName)
      }
      if (leftValue === null) {
        return 1
      }
      if (rightValue === null) {
        return -1
      }
      return new Decimal(rightValue).comparedTo(leftValue)
        || right.orderCount - left.orderCount
        || left.displayName.localeCompare(right.displayName)
    })
    .slice(0, limit)
}

function readTooltipDataIndex(params: unknown): number {
  const first = Array.isArray(params) ? params[0] : params
  if (typeof first !== 'object' || first === null || !('dataIndex' in first)) {
    return -1
  }
  const dataIndex = (first as { dataIndex?: unknown }).dataIndex
  return typeof dataIndex === 'number' ? dataIndex : -1
}

export interface OrderProfitTrendLabels {
  readonly revenue: string
  readonly cost: string
  readonly grossMargin: string
  readonly orderCount: string
  readonly grossProfit: string
}

/** 收入与成本柱状对比 + 毛利率折线（右轴百分比）。 */
export function buildOrderProfitTrendOption(
  points: readonly OrderProfitReportTrendPointDto[],
  granularity: OrderProfitReportGranularity,
  colors: OrderProfitColors,
  labels: OrderProfitTrendLabels,
): QsChartOption {
  const marginData = points.map(point =>
    point.grossMarginPercent === null ? null : Number(point.grossMarginPercent))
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
          `${labels.orderCount}：${point.orderCount}`,
          `${labels.revenue}：${formatOrderProfitFull(point.revenueCny)}`,
          `${labels.cost}：${formatOrderProfitFull(point.costCny)}`,
          `${labels.grossProfit}：${formatOrderProfitFull(point.grossProfitCny)}`,
          `${labels.grossMargin}：${formatOrderProfitPercent(point.grossMarginPercent)}`,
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
      data: [labels.revenue, labels.cost, labels.grossMargin],
    },
    grid: {
      ...REPORT_AXIS_GRID,
      top: 36,
      right: 48,
    },
    xAxis: {
      type: 'category',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: [
      {
        type: 'value',
        axisLabel: {
          formatter: (value: number) => formatOrderProfitAmount(String(value)),
        },
      },
      {
        type: 'value',
        splitLine: { show: false },
        axisLabel: {
          formatter: (value: number) => `${Number(value.toFixed(2))}%`,
        },
      },
    ],
    series: [
      {
        name: labels.revenue,
        type: 'bar' as const,
        barMaxWidth: 18,
        data: points.map(point => Number(point.revenueCny)),
        itemStyle: { color: colors.revenue, borderRadius: [4, 4, 0, 0] },
      },
      {
        name: labels.cost,
        type: 'bar' as const,
        barMaxWidth: 18,
        data: points.map(point => Number(point.costCny)),
        itemStyle: { color: colors.cost, borderRadius: [4, 4, 0, 0] },
      },
      {
        name: labels.grossMargin,
        type: 'line' as const,
        yAxisIndex: 1,
        data: marginData,
        connectNulls: false,
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2.5, color: colors.margin },
        itemStyle: { color: colors.margin },
        emphasis: { focus: 'series' as const },
      },
    ],
  }
}

export interface OrderProfitCostStructureLabels {
  readonly costLabels: Record<OrderProfitCostKey, string>
  readonly centerLabel: string
  readonly centerValue: string
  readonly costShareLabel: string
  readonly revenueShareLabel: string
}

/** 六项成本环形图；固定按成本项顺序着色，中心展示成本合计。 */
export function buildOrderProfitCostStructureOption(
  items: readonly OrderProfitReportCostStructureItemDto[],
  colors: OrderProfitColors,
  labels: OrderProfitCostStructureLabels,
): QsChartOption {
  const data = items.map(item => ({
    name: labels.costLabels[item.key],
    value: Number(item.amountCny),
    itemStyle: { color: orderProfitCostColor(item.key, colors) },
  }))
  return {
    tooltip: {
      trigger: 'item',
      formatter: (params: unknown) => {
        const dataIndex = readTooltipDataIndex(params)
        const item = items[dataIndex]
        if (item === undefined) {
          return ''
        }
        return [
          labels.costLabels[item.key],
          formatOrderProfitFull(item.amountCny),
          `${labels.costShareLabel}：${formatOrderProfitPercent(item.costSharePercent)}`,
          `${labels.revenueShareLabel}：${formatOrderProfitPercent(item.revenueSharePercent)}`,
        ].join('<br/>')
      },
    },
    title: {
      text: labels.centerValue,
      subtext: labels.centerLabel,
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
      data: items.map(item => labels.costLabels[item.key]),
    },
    series: [{
      name: labels.centerLabel,
      type: 'pie' as const,
      radius: ['56%', '76%'],
      center: ['50%', '42%'],
      avoidLabelOverlap: true,
      label: { show: false },
      labelLine: { show: false },
      emphasis: { scale: true, scaleSize: 4 },
      data,
    }],
  }
}

const COST_FIELD_BY_KEY: Record<OrderProfitCostKey, keyof OrderProfitReportTrendPointDto['costBreakdown']> = {
  PURCHASE: 'purchaseCostCny',
  PACKAGING: 'packagingCostCny',
  FREIGHT: 'freightPayableCny',
  NTD_SURCHARGE: 'ntdSurchargeCny',
  PAYMENT_FEE: 'paymentFeeCny',
  INVOICE_COST: 'invoiceCostCny',
}

export interface OrderProfitCostRateLabels {
  readonly costLabels: Record<OrderProfitCostKey, string>
  readonly costTotal: string
  readonly grossMargin: string
  readonly revenue: string
}

/** 成本费用率趋势：六项成本占收入比例堆叠柱 + 毛利率折线；不归一化，亏损桶可超过 100%。 */
export function buildOrderProfitCostRateTrendOption(
  points: readonly OrderProfitReportTrendPointDto[],
  granularity: OrderProfitReportGranularity,
  colors: OrderProfitColors,
  labels: OrderProfitCostRateLabels,
): QsChartOption {
  const costRate = (point: OrderProfitReportTrendPointDto, key: OrderProfitCostKey): number | null => {
    const revenue = Number(point.revenueCny)
    if (!Number.isFinite(revenue) || revenue <= 0) {
      return null
    }
    return Number(((Number(point.costBreakdown[COST_FIELD_BY_KEY[key]] ?? 0) / revenue) * 100).toFixed(2))
  }
  return {
    tooltip: {
      trigger: 'axis',
      formatter: (params: unknown) => {
        const point = points[readTooltipDataIndex(params)]
        if (point === undefined) {
          return ''
        }
        const lines = [
          formatBucketRangeLabel(point, granularity),
          `${labels.revenue}：${formatOrderProfitFull(point.revenueCny)}`,
          ...ORDER_PROFIT_COST_KEYS.map((key) => {
            const rate = costRate(point, key)
            return `${labels.costLabels[key]}：${rate === null ? '—' : `${rate.toFixed(2)}%`}`
          }),
        ]
        const revenue = Number(point.revenueCny)
        if (Number.isFinite(revenue) && revenue > 0) {
          lines.push(`${labels.costTotal}：${((Number(point.costCny) / revenue) * 100).toFixed(2)}%`)
        }
        lines.push(`${labels.grossMargin}：${formatOrderProfitPercent(point.grossMarginPercent)}`)
        return lines.join('<br/>')
      },
    },
    legend: {
      show: true,
      top: 0,
      icon: 'roundRect',
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 12,
      data: [
        ...ORDER_PROFIT_COST_KEYS.map(key => labels.costLabels[key]),
        labels.grossMargin,
      ],
    },
    grid: {
      ...REPORT_AXIS_GRID,
      top: 52,
    },
    xAxis: {
      type: 'category',
      data: points.map(point => formatBucketAxisLabel(point.bucketStart, granularity)),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      axisLabel: {
        formatter: (value: number) => `${Number(value.toFixed(2))}%`,
      },
    },
    series: [
      ...ORDER_PROFIT_COST_KEYS.map(key => ({
        name: labels.costLabels[key],
        type: 'bar' as const,
        stack: 'costRate',
        barMaxWidth: 26,
        itemStyle: { color: orderProfitCostColor(key, colors) },
        data: points.map(point => costRate(point, key)),
      })),
      {
        name: labels.grossMargin,
        type: 'line' as const,
        connectNulls: false,
        symbol: 'circle',
        symbolSize: 6,
        showSymbol: points.length <= 31,
        lineStyle: { width: 2.5, color: colors.profit },
        itemStyle: { color: colors.profit },
        data: points.map(point =>
          point.grossMarginPercent === null ? null : Number(point.grossMarginPercent)),
      },
    ],
  }
}

export interface OrderProfitMarginDistributionLabels {
  readonly bucketLabels: Record<OrderProfitMarginBucket, string>
  readonly orderCount: string
  readonly revenue: string
  readonly grossProfit: string
}

/** 毛利率区间分布：订单数柱状图，亏损桶用红色语义色突出。 */
export function buildOrderProfitMarginDistributionOption(
  items: readonly OrderProfitReportMarginDistributionItemDto[],
  colors: OrderProfitColors,
  labels: OrderProfitMarginDistributionLabels,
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
          labels.bucketLabels[item.bucket],
          `${labels.orderCount}：${item.orderCount}`,
          `${labels.revenue}：${formatOrderProfitFull(item.revenueCny)}`,
          `${labels.grossProfit}：${formatOrderProfitFull(item.grossProfitCny)}`,
        ].join('<br/>')
      },
    },
    grid: REPORT_AXIS_GRID,
    xAxis: {
      type: 'category',
      data: items.map(item => labels.bucketLabels[item.bucket]),
      axisLabel: { hideOverlap: true },
    },
    yAxis: {
      type: 'value',
      min: 0,
      minInterval: 1,
      splitNumber: 3,
      axisLabel: { formatter: (value: number) => String(value) },
    },
    series: [{
      name: labels.orderCount,
      type: 'bar' as const,
      barMaxWidth: 28,
      data: items.map(item => ({
        value: item.orderCount,
        itemStyle: {
          color: item.bucket === 'NEGATIVE' ? colors.loss : colors.profit,
          borderRadius: [4, 4, 0, 0],
        },
      })),
    }],
  }
}

export interface OrderProfitHorizontalRankingInput {
  readonly items: readonly RankingOptionItem[]
  readonly seriesName: string
  readonly valueType: 'amount' | 'percent'
}

/** 横向排行条：支持负毛利向左延伸，金额/百分比使用不同坐标轴格式。 */
export function buildOrderProfitHorizontalRankingOption(
  input: OrderProfitHorizontalRankingInput,
): QsChartOption {
  const axisLabelFormatter = input.valueType === 'amount'
    ? (value: number) => formatOrderProfitAmount(String(value))
    : (value: number) => `${Number(value.toFixed(2))}%`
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

export interface OrderProfitCostBarSegment {
  readonly key: string
  readonly label: string
  readonly color: string
  readonly amount: string
  readonly widthPercent: number
}

export interface OrderProfitCostBarModel {
  readonly segments: readonly OrderProfitCostBarSegment[]
  readonly costTotalCny: string | null
  readonly grossProfitCny: string | null
  readonly overrunAmountCny: string | null
  readonly rateMissing: boolean
}

/**
 * 列表行的收入拆解条：以「收入 / 成本合计」的较大值为 100% 基准，
 * 六项成本与毛利依次铺开；亏损时成本段铺满并在条外显示超支金额。
 */
export function buildOrderProfitCostBarModel(
  row: OrderProfitReportOrderRowDto,
  colors: OrderProfitColors,
  costLabels: Record<OrderProfitCostKey, string>,
  profitLabel: string,
): OrderProfitCostBarModel {
  if (row.accountingState === 'RATE_MISSING' || row.revenueCny === null || row.costTotalCny === null || row.grossProfitCny === null) {
    return {
      segments: [],
      costTotalCny: null,
      grossProfitCny: null,
      overrunAmountCny: null,
      rateMissing: true,
    }
  }
  const revenue = new Decimal(row.revenueCny)
  const cost = new Decimal(row.costTotalCny)
  const profit = new Decimal(row.grossProfitCny)
  const base = Decimal.max(revenue, cost, new Decimal(1))
  const components: { key: OrderProfitCostKey | 'PROFIT', label: string, color: string, amount: string }[] = [
    { key: 'PURCHASE', label: costLabels.PURCHASE, color: colors.purchase, amount: row.purchaseCostCny },
    { key: 'PACKAGING', label: costLabels.PACKAGING, color: colors.packaging, amount: row.packagingCostCny },
    { key: 'FREIGHT', label: costLabels.FREIGHT, color: colors.freight, amount: row.freightPayableCny },
    { key: 'NTD_SURCHARGE', label: costLabels.NTD_SURCHARGE, color: colors.ntdSurcharge, amount: row.ntdSurchargeCny ?? '0.00' },
    { key: 'PAYMENT_FEE', label: costLabels.PAYMENT_FEE, color: colors.paymentFee, amount: row.paymentFeeCny },
    { key: 'INVOICE_COST', label: costLabels.INVOICE_COST, color: colors.invoiceCost, amount: row.invoiceCostCny ?? '0.00' },
  ]
  const segments: OrderProfitCostBarSegment[] = components
    .filter(component => new Decimal(component.amount).greaterThan(0))
    .map(component => ({
      key: component.key,
      label: component.label,
      color: component.color,
      amount: component.amount,
      widthPercent: Number(new Decimal(component.amount).div(base).times(100).toFixed(4)),
    }))
  if (profit.greaterThan(0)) {
    segments.push({
      key: 'PROFIT',
      label: profitLabel,
      color: colors.profit,
      amount: row.grossProfitCny,
      widthPercent: Number(profit.div(base).times(100).toFixed(4)),
    })
  }
  return {
    segments,
    costTotalCny: row.costTotalCny,
    grossProfitCny: row.grossProfitCny,
    overrunAmountCny: profit.lessThan(0) ? cost.minus(revenue).toFixed(2) : null,
    rateMissing: false,
  }
}
