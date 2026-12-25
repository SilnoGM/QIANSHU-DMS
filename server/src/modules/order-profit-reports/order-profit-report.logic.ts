import { Prisma } from '../../generated/prisma/client'
import { normalizeKeyword } from '../../infrastructure/search/keyword-search'
import { toSimplified } from '../../infrastructure/search/search-dictionary'
import {
  REPORT_GRANULARITY_VALUES,
  REPORT_TIME_ZONE,
  ReportValidationError,
  bucketKeyForDate,
  enumerateReportBuckets,
  resolveReportDateRange,
  type ReportBucket,
  type ReportDateRange,
  type ReportGranularity,
} from '../operations-reports/report-period'
import {
  computeCloseoutProfit,
  computePartCost,
  resolveCloseoutRate,
  resolvePaymentFeeOnceCny,
  sumActiveSettlementTotals,
  sumSettledInvoiceCosts,
  type CloseoutRateNote,
  type CloseoutSettlementAmountSource,
} from '../sales-orders/sales-order-closeout.logic'

const Decimal = Prisma.Decimal

function money(value: Prisma.Decimal): string {
  return value.toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2)
}

function percent(value: Prisma.Decimal): string {
  return value.times(100).toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2)
}

export const ORDER_PROFIT_REPORT_CURRENCY_CODE = 'CNY'
export const ORDER_PROFIT_REPORT_TIME_ZONE = REPORT_TIME_ZONE
export const ORDER_PROFIT_REPORT_GRANULARITY_VALUES = REPORT_GRANULARITY_VALUES
/** 报表时间桶粒度，复用运营报表统一枚举。 */
export type OrderProfitReportGranularity = ReportGranularity
export const ORDER_PROFIT_REPORT_ORDER_STATUSES = ['COMPLETED'] as const

export const ORDER_PROFIT_ACCOUNTING_STATES = [
  'COMPLETE',
  'COST_INCOMPLETE',
  'RATE_MISSING',
] as const
/** 单笔订单的核算完整度：可核算、缺采购成本或缺结算汇率。 */
export type OrderProfitAccountingState = (typeof ORDER_PROFIT_ACCOUNTING_STATES)[number]

export const ORDER_PROFIT_LIST_FLAGS = ['ALL', 'ISSUES', 'LOSS'] as const
/** 列表快捷筛选视图：全部、仅异常、仅亏损。 */
export type OrderProfitListFlag = (typeof ORDER_PROFIT_LIST_FLAGS)[number]

/** 供应商筛选中表示「订单不含任何带供应商的产品行」的哨兵值。 */
export const ORDER_PROFIT_SUPPLIER_NONE = '__NO_SUPPLIER__'

export const ORDER_PROFIT_SORT_FIELDS = [
  'orderDate',
  'completedAt',
  'revenueCny',
  'grossProfitCny',
  'grossMarginPercent',
] as const
/** 列表可排序字段白名单。 */
export type OrderProfitSortField = (typeof ORDER_PROFIT_SORT_FIELDS)[number]

export const ORDER_PROFIT_SORT_ORDERS = ['asc', 'desc'] as const
/** 列表排序方向。 */
export type OrderProfitSortOrder = (typeof ORDER_PROFIT_SORT_ORDERS)[number]

export const ORDER_PROFIT_MARGIN_BUCKETS = [
  'NEGATIVE',
  '0_10',
  '10_20',
  '20_30',
  '30_40',
  '40_PLUS',
] as const
/** 毛利率区间分布桶。 */
export type OrderProfitMarginBucket = (typeof ORDER_PROFIT_MARGIN_BUCKETS)[number]

export const ORDER_PROFIT_COST_KEYS = [
  'PURCHASE',
  'PACKAGING',
  'FREIGHT',
  'NTD_SURCHARGE',
  'PAYMENT_FEE',
  'INVOICE_COST',
] as const
/** 六项全流程成本标识。 */
export type OrderProfitCostKey = (typeof ORDER_PROFIT_COST_KEYS)[number]

export const ORDER_PROFIT_RATE_NOTES = [
  'COD_WEIGHTED',
  'LATEST_SETTLEMENT',
  'MIXED_RATE_SOURCE',
  'NO_SETTLEMENT_RATE',
  'NON_TWD_ORDER',
] as const
/** 汇率说明或不可折算原因码。 */
export type OrderProfitRateNote = Exclude<CloseoutRateNote, never> | 'NON_TWD_ORDER'

export { ReportValidationError as OrderProfitReportValidationError }
/** 报表日期范围（含首尾）。 */
export type OrderProfitReportDateRange = ReportDateRange
/** 报表时间桶定义。 */
export type OrderProfitReportBucket = ReportBucket

/** 校验并解析报表日期范围，非法日历日期或倒置区间抛出校验错误。 */
export function resolveOrderProfitDateRange(
  dateFrom: string,
  dateTo: string,
): OrderProfitReportDateRange {
  return resolveReportDateRange(dateFrom, dateTo)
}

/** 按查询范围与粒度枚举时间桶，首尾桶按范围裁剪。 */
export function enumerateOrderProfitBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: OrderProfitReportGranularity,
): OrderProfitReportBucket[] {
  return enumerateReportBuckets(dateFrom, dateTo, granularity)
}

/** 归属货件的采购行成本输入。 */
export interface OrderProfitOwnedPartFact {
  readonly id: string
  readonly items: readonly { readonly quantity: number, readonly unitPriceAmount: string }[]
}

/** 单个归属货件的包装费申请快照。 */
export interface OrderProfitPackagingFact {
  readonly shipmentId: string
  readonly amount: string
  readonly status: 'PENDING_PAYMENT' | 'PAID' | 'CANCELLED'
}

/**
 * 单张已完成销售单的利润计算输入。
 * 所有枚举值、金额都已在查询服务转换成稳定字符串与 UTC 时间，
 * 便于纯函数在测试与实际请求中保持同一口径。
 */
export interface OrderProfitOrderFact {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly orderDate: string
  readonly completedAt: string | null
  readonly customerName: string
  readonly currencyCode: string
  readonly agreedTotalAmount: string
  readonly issuerUserId: string
  readonly issuerDisplayName: string
  readonly issuerAvatarUrl: string | null
  readonly settlements: readonly CloseoutSettlementAmountSource[]
  readonly parts: readonly OrderProfitOwnedPartFact[]
  readonly packaging: readonly OrderProfitPackagingFact[]
  readonly invoices: readonly { readonly status: string, readonly settleAmountCny: string | null }[]
}

/** 列表与图表共用的单张已完成订单利润行。 */
export interface OrderProfitReportRow {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly orderDate: string
  readonly completedAt: string | null
  readonly customerName: string
  readonly issuer: {
    readonly id: string
    readonly displayName: string
    readonly avatarUrl: string | null
  }
  readonly currencyCode: string
  readonly agreedTotalAmount: string
  readonly rate: string | null
  readonly rateSource: string | null
  readonly rateNote: OrderProfitRateNote | null
  readonly accountingState: OrderProfitAccountingState
  readonly revenueCny: string | null
  readonly purchaseCostCny: string
  readonly packagingCostCny: string
  readonly freightPayableCny: string
  readonly ntdSurchargeCny: string | null
  readonly paymentFeeCny: string
  readonly invoiceCostCny: string
  readonly costTotalCny: string | null
  readonly grossProfitCny: string | null
  readonly grossMarginPercent: string | null
  readonly purchaseCostIncomplete: boolean
  readonly missingPurchaseCostShipmentCount: number
  readonly ownedShipmentCount: number
  readonly packagingPendingAmountCny: string
  readonly settlementCount: number
}

/** 六项成本金额集合。 */
export interface OrderProfitCostBreakdown {
  readonly purchaseCostCny: string
  readonly packagingCostCny: string
  readonly freightPayableCny: string
  readonly ntdSurchargeCny: string
  readonly paymentFeeCny: string
  readonly invoiceCostCny: string
}

/** 顶部概览指标与数据质量计数。 */
export interface OrderProfitReportKpis {
  readonly orderCount: number
  readonly totalCompletedOrderCount: number
  readonly excludedOrderCount: number
  readonly costIncompleteOrderCount: number
  readonly rateMissingOrderCount: number
  readonly lossOrderCount: number
  readonly revenueCny: string
  readonly costCny: string
  readonly costBreakdown: OrderProfitCostBreakdown
  readonly grossProfitCny: string
  readonly grossMarginPercent: string | null
  readonly averageRevenueCny: string | null
  readonly averageOrderProfitCny: string | null
  readonly costRatePercent: string | null
  readonly packagingPendingOrderCount: number
  readonly packagingPendingAmountCny: string
}

/** 单个时间桶的收入、成本与毛利率。 */
export interface OrderProfitReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly orderCount: number
  readonly revenueCny: string
  readonly costCny: string
  readonly costBreakdown: OrderProfitCostBreakdown
  readonly grossProfitCny: string
  readonly grossMarginPercent: string | null
}

/** 成本结构图中的单项成本及占比。 */
export interface OrderProfitReportCostStructureItem {
  readonly key: OrderProfitCostKey
  readonly amountCny: string
  readonly costSharePercent: string | null
  readonly revenueSharePercent: string | null
}

/** 毛利率区间分布项。 */
export interface OrderProfitReportMarginDistributionItem {
  readonly bucket: OrderProfitMarginBucket
  readonly orderCount: number
  readonly revenueCny: string
  readonly grossProfitCny: string
}

/** 出单人利润排行项。 */
export interface OrderProfitReportIssuerRankingItem {
  readonly userId: string
  readonly displayName: string
  readonly orderCount: number
  readonly revenueCny: string
  readonly costCny: string
  readonly grossProfitCny: string
  readonly grossMarginPercent: string | null
}

/** 列表筛选条件；多个字段同时提供时按 AND 收窄。 */
export interface OrderProfitListFilter {
  readonly accountingState?: OrderProfitAccountingState
  readonly flag?: OrderProfitListFlag
  readonly packagingPending?: boolean
}

const COST_BREAKDOWN_FIELDS: Record<OrderProfitCostKey, keyof OrderProfitCostBreakdown> = {
  PURCHASE: 'purchaseCostCny',
  PACKAGING: 'packagingCostCny',
  FREIGHT: 'freightPayableCny',
  NTD_SURCHARGE: 'ntdSurchargeCny',
  PAYMENT_FEE: 'paymentFeeCny',
  INVOICE_COST: 'invoiceCostCny',
}

/**
 * 计算单张已完成订单的利润行。
 *
 * 口径与结单核算严格一致：收入按约定总额 ÷ 结算汇率；成本为采购、包装、
 * 海运应付、台币杂费折算、整单一次金流费与关联已结算发票的开发票成本；
 * 结算金额是净现金不参与成本。
 * 缺少结算汇率时收入与折算类字段返回 null，避免把不可核算订单伪装成 0 毛利。
 */
export function computeOrderProfitRow(fact: OrderProfitOrderFact): OrderProfitReportRow {
  const base = {
    salesOrderId: fact.salesOrderId,
    orderNo: fact.orderNo,
    orderDate: fact.orderDate,
    completedAt: fact.completedAt,
    customerName: fact.customerName,
    issuer: {
      id: fact.issuerUserId,
      displayName: fact.issuerDisplayName,
      avatarUrl: fact.issuerAvatarUrl,
    },
    currencyCode: fact.currencyCode,
    agreedTotalAmount: fact.agreedTotalAmount,
  }
  const settlementCount = fact.settlements.filter(row => row.status === 'ACTIVE').length
  const settlementTotals = sumActiveSettlementTotals(fact.settlements)
  const paymentFeeCny = resolvePaymentFeeOnceCny(fact.settlements)
  const invoiceCostCny = sumSettledInvoiceCosts(fact.invoices)

  let purchaseCost = new Decimal(0)
  let missingPurchaseCostShipmentCount = 0
  for (const part of fact.parts) {
    const cost = computePartCost(part.items)
    if (cost.costAmount === null) {
      missingPurchaseCostShipmentCount += 1
    }
    else {
      purchaseCost = purchaseCost.plus(cost.costAmount)
    }
  }
  const purchaseCostCny = money(purchaseCost)
  const purchaseCostIncomplete = fact.parts.length === 0 || missingPurchaseCostShipmentCount > 0

  let packagingCost = new Decimal(0)
  let packagingPendingAmount = new Decimal(0)
  for (const row of fact.packaging) {
    if (row.status === 'CANCELLED') {
      continue
    }
    packagingCost = packagingCost.plus(row.amount)
    if (row.status === 'PENDING_PAYMENT') {
      packagingPendingAmount = packagingPendingAmount.plus(row.amount)
    }
  }
  const packagingCostCny = money(packagingCost)
  const packagingPendingAmountCny = money(packagingPendingAmount)

  const baseMoney = {
    ...base,
    purchaseCostCny,
    packagingCostCny,
    freightPayableCny: settlementTotals.payableAmountCny,
    paymentFeeCny,
    invoiceCostCny,
    purchaseCostIncomplete,
    missingPurchaseCostShipmentCount,
    ownedShipmentCount: fact.parts.length,
    packagingPendingAmountCny,
    settlementCount,
  }

  if (fact.currencyCode !== 'TWD') {
    return {
      ...baseMoney,
      rate: null,
      rateSource: null,
      rateNote: 'NON_TWD_ORDER',
      accountingState: 'RATE_MISSING',
      revenueCny: null,
      ntdSurchargeCny: null,
      costTotalCny: null,
      grossProfitCny: null,
      grossMarginPercent: null,
    }
  }

  const rateResolution = resolveCloseoutRate(fact.settlements)
  if (!rateResolution.convertible || rateResolution.rate === null) {
    return {
      ...baseMoney,
      rate: null,
      rateSource: null,
      rateNote: rateResolution.note ?? 'NO_SETTLEMENT_RATE',
      accountingState: 'RATE_MISSING',
      revenueCny: null,
      ntdSurchargeCny: null,
      costTotalCny: null,
      grossProfitCny: null,
      grossMarginPercent: null,
    }
  }

  const profit = computeCloseoutProfit({
    agreedTotalAmount: fact.agreedTotalAmount,
    purchaseCostCny,
    packagingCostCny,
    freightPayableCny: settlementTotals.payableAmountCny,
    ntdSurchargeAmountTwd: settlementTotals.ntdSurchargeAmountTwd,
    paymentFeeCny,
    invoiceCostCny,
    rate: rateResolution.rate,
  })
  const costTotalCny = money(
    new Decimal(purchaseCostCny)
      .plus(packagingCostCny)
      .plus(settlementTotals.payableAmountCny)
      .plus(profit.ntdSurchargeCny)
      .plus(paymentFeeCny)
      .plus(invoiceCostCny),
  )
  return {
    ...baseMoney,
    rate: rateResolution.rate,
    rateSource: rateResolution.rateSource,
    rateNote: rateResolution.note,
    accountingState: purchaseCostIncomplete ? 'COST_INCOMPLETE' : 'COMPLETE',
    revenueCny: profit.revenueCny,
    ntdSurchargeCny: profit.ntdSurchargeCny,
    costTotalCny,
    grossProfitCny: profit.grossProfitCny,
    grossMarginPercent: profit.grossMarginPercent,
  }
}

/** 批量计算订单利润行，保持输入顺序。 */
export function buildOrderProfitReportRows(
  facts: readonly OrderProfitOrderFact[],
): OrderProfitReportRow[] {
  return facts.map(computeOrderProfitRow)
}

function isCompleteRow(row: OrderProfitReportRow): row is OrderProfitReportRow & {
  revenueCny: string
  costTotalCny: string
  grossProfitCny: string
} {
  return row.accountingState === 'COMPLETE'
    && row.revenueCny !== null
    && row.costTotalCny !== null
    && row.grossProfitCny !== null
}

function rowBreakdown(row: OrderProfitReportRow): OrderProfitCostBreakdown {
  return {
    purchaseCostCny: row.purchaseCostCny,
    packagingCostCny: row.packagingCostCny,
    freightPayableCny: row.freightPayableCny,
    ntdSurchargeCny: row.ntdSurchargeCny ?? '0.00',
    paymentFeeCny: row.paymentFeeCny,
    invoiceCostCny: row.invoiceCostCny,
  }
}

function sumBreakdowns(rows: readonly OrderProfitReportRow[]): OrderProfitCostBreakdown {
  const totals: Record<keyof OrderProfitCostBreakdown, Prisma.Decimal> = {
    purchaseCostCny: new Decimal(0),
    packagingCostCny: new Decimal(0),
    freightPayableCny: new Decimal(0),
    ntdSurchargeCny: new Decimal(0),
    paymentFeeCny: new Decimal(0),
    invoiceCostCny: new Decimal(0),
  }
  for (const row of rows) {
    const breakdown = rowBreakdown(row)
    for (const field of Object.keys(totals) as (keyof OrderProfitCostBreakdown)[]) {
      totals[field] = totals[field].plus(breakdown[field])
    }
  }
  return {
    purchaseCostCny: money(totals.purchaseCostCny),
    packagingCostCny: money(totals.packagingCostCny),
    freightPayableCny: money(totals.freightPayableCny),
    ntdSurchargeCny: money(totals.ntdSurchargeCny),
    paymentFeeCny: money(totals.paymentFeeCny),
    invoiceCostCny: money(totals.invoiceCostCny),
  }
}

/**
 * 汇总卡片口径：金额类指标只统计 `accountingState = COMPLETE` 的订单；
 * 缺采购成本或缺汇率订单保留在列表与数据质量计数中，但不混入汇总造成虚高利润。
 */
export function buildOrderProfitReportKpis(
  rows: readonly OrderProfitReportRow[],
): OrderProfitReportKpis {
  const completeRows = rows.filter(isCompleteRow)
  const orderCount = completeRows.length
  const costIncompleteOrderCount = rows.filter(row => row.accountingState === 'COST_INCOMPLETE').length
  const rateMissingOrderCount = rows.filter(row => row.accountingState === 'RATE_MISSING').length
  const lossOrderCount = completeRows.filter(row => new Decimal(row.grossProfitCny).lessThan(0)).length

  let revenue = new Decimal(0)
  let cost = new Decimal(0)
  let grossProfit = new Decimal(0)
  for (const row of completeRows) {
    revenue = revenue.plus(row.revenueCny)
    cost = cost.plus(row.costTotalCny)
    grossProfit = grossProfit.plus(row.grossProfitCny)
  }
  let packagingPendingAmount = new Decimal(0)
  let packagingPendingOrderCount = 0
  for (const row of rows) {
    const pending = new Decimal(row.packagingPendingAmountCny)
    packagingPendingAmount = packagingPendingAmount.plus(pending)
    if (pending.greaterThan(0)) {
      packagingPendingOrderCount += 1
    }
  }

  return {
    orderCount,
    totalCompletedOrderCount: rows.length,
    excludedOrderCount: costIncompleteOrderCount + rateMissingOrderCount,
    costIncompleteOrderCount,
    rateMissingOrderCount,
    lossOrderCount,
    revenueCny: money(revenue),
    costCny: money(cost),
    costBreakdown: sumBreakdowns(completeRows),
    grossProfitCny: money(grossProfit),
    grossMarginPercent: revenue.greaterThan(0) ? percent(grossProfit.div(revenue)) : null,
    averageRevenueCny: orderCount > 0 ? money(revenue.div(orderCount)) : null,
    averageOrderProfitCny: orderCount > 0 ? money(grossProfit.div(orderCount)) : null,
    costRatePercent: revenue.greaterThan(0) ? percent(cost.div(revenue)) : null,
    packagingPendingOrderCount,
    packagingPendingAmountCny: money(packagingPendingAmount),
  }
}

/** 按订单日期分桶并补齐空桶；非 COMPLETE 订单不进入趋势金额。 */
export function buildOrderProfitTrend(
  rows: readonly OrderProfitReportRow[],
  buckets: readonly OrderProfitReportBucket[],
  granularity: OrderProfitReportGranularity,
): OrderProfitReportTrendPoint[] {
  const bucketMap = new Map<string, {
    orderCount: number
    revenue: Prisma.Decimal
    cost: Prisma.Decimal
    grossProfit: Prisma.Decimal
    breakdown: Record<keyof OrderProfitCostBreakdown, Prisma.Decimal>
  }>()
  for (const bucket of buckets) {
    bucketMap.set(bucket.key, {
      orderCount: 0,
      revenue: new Decimal(0),
      cost: new Decimal(0),
      grossProfit: new Decimal(0),
      breakdown: {
        purchaseCostCny: new Decimal(0),
        packagingCostCny: new Decimal(0),
        freightPayableCny: new Decimal(0),
        ntdSurchargeCny: new Decimal(0),
        paymentFeeCny: new Decimal(0),
        invoiceCostCny: new Decimal(0),
      },
    })
  }
  for (const row of rows) {
    if (!isCompleteRow(row)) {
      continue
    }
    const entry = bucketMap.get(bucketKeyForDate(row.orderDate, granularity))
    if (entry === undefined) {
      continue
    }
    entry.orderCount += 1
    entry.revenue = entry.revenue.plus(row.revenueCny)
    entry.cost = entry.cost.plus(row.costTotalCny)
    entry.grossProfit = entry.grossProfit.plus(row.grossProfitCny)
    const breakdown = rowBreakdown(row)
    for (const field of Object.keys(entry.breakdown) as (keyof OrderProfitCostBreakdown)[]) {
      entry.breakdown[field] = entry.breakdown[field].plus(breakdown[field])
    }
  }
  return buckets.map((bucket) => {
    const entry = bucketMap.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      orderCount: entry.orderCount,
      revenueCny: money(entry.revenue),
      costCny: money(entry.cost),
      costBreakdown: {
        purchaseCostCny: money(entry.breakdown.purchaseCostCny),
        packagingCostCny: money(entry.breakdown.packagingCostCny),
        freightPayableCny: money(entry.breakdown.freightPayableCny),
        ntdSurchargeCny: money(entry.breakdown.ntdSurchargeCny),
        paymentFeeCny: money(entry.breakdown.paymentFeeCny),
        invoiceCostCny: money(entry.breakdown.invoiceCostCny),
      },
      grossProfitCny: money(entry.grossProfit),
      grossMarginPercent: entry.revenue.greaterThan(0)
        ? percent(entry.grossProfit.div(entry.revenue))
        : null,
    }
  })
}

/** 成本结构固定返回六项；零成本或零收入时占比返回 null，不伪造 0.00%。 */
export function buildOrderProfitCostStructure(
  rows: readonly OrderProfitReportRow[],
): OrderProfitReportCostStructureItem[] {
  const completeRows = rows.filter(isCompleteRow)
  const breakdown = sumBreakdowns(completeRows)
  const totalCost = (Object.keys(breakdown) as (keyof OrderProfitCostBreakdown)[])
    .reduce<Prisma.Decimal>((sum, field) => sum.plus(breakdown[field]), new Decimal(0))
  const totalRevenue = completeRows
    .reduce((sum, row) => sum.plus(row.revenueCny), new Decimal(0))
  return ORDER_PROFIT_COST_KEYS.map((key) => {
    const value = breakdown[COST_BREAKDOWN_FIELDS[key]]
    const decimalValue = new Decimal(value)
    return {
      key,
      amountCny: value,
      costSharePercent: totalCost.greaterThan(0)
        ? percent(decimalValue.div(totalCost))
        : null,
      revenueSharePercent: totalRevenue.greaterThan(0)
        ? percent(decimalValue.div(totalRevenue))
        : null,
    }
  })
}

/** 将毛利率归入固定区间；毛利率为空时返回 null。 */
export function resolveOrderProfitMarginBucket(
  grossMarginPercent: string | null,
): OrderProfitMarginBucket | null {
  if (grossMarginPercent === null) {
    return null
  }
  const value = new Decimal(grossMarginPercent)
  if (value.lessThan(0)) return 'NEGATIVE'
  if (value.lessThan(10)) return '0_10'
  if (value.lessThan(20)) return '10_20'
  if (value.lessThan(30)) return '20_30'
  if (value.lessThan(40)) return '30_40'
  return '40_PLUS'
}

/** 构造毛利率区间分布，固定返回六个区间。 */
export function buildOrderProfitMarginDistribution(
  rows: readonly OrderProfitReportRow[],
): OrderProfitReportMarginDistributionItem[] {
  const buckets = new Map<OrderProfitMarginBucket, {
    orderCount: number
    revenue: Prisma.Decimal
    grossProfit: Prisma.Decimal
  }>()
  for (const bucket of ORDER_PROFIT_MARGIN_BUCKETS) {
    buckets.set(bucket, {
      orderCount: 0,
      revenue: new Decimal(0),
      grossProfit: new Decimal(0),
    })
  }
  for (const row of rows) {
    if (!isCompleteRow(row)) {
      continue
    }
    const bucket = resolveOrderProfitMarginBucket(row.grossMarginPercent)
    if (bucket === null) {
      continue
    }
    const entry = buckets.get(bucket)!
    entry.orderCount += 1
    entry.revenue = entry.revenue.plus(row.revenueCny)
    entry.grossProfit = entry.grossProfit.plus(row.grossProfitCny)
  }
  return ORDER_PROFIT_MARGIN_BUCKETS.map((bucket) => {
    const entry = buckets.get(bucket)!
    return {
      bucket,
      orderCount: entry.orderCount,
      revenueCny: money(entry.revenue),
      grossProfitCny: money(entry.grossProfit),
    }
  })
}

/** 出单人排行返回完整分组，前端按所选指标排序截取 Top 10。 */
export function buildOrderProfitIssuerRanking(
  rows: readonly OrderProfitReportRow[],
): OrderProfitReportIssuerRankingItem[] {
  const groups = new Map<string, {
    userId: string
    displayName: string
    orderCount: number
    revenue: Prisma.Decimal
    cost: Prisma.Decimal
    grossProfit: Prisma.Decimal
  }>()
  for (const row of rows) {
    if (!isCompleteRow(row)) {
      continue
    }
    const entry = groups.get(row.issuer.id) ?? {
      userId: row.issuer.id,
      displayName: row.issuer.displayName,
      orderCount: 0,
      revenue: new Decimal(0),
      cost: new Decimal(0),
      grossProfit: new Decimal(0),
    }
    entry.orderCount += 1
    entry.revenue = entry.revenue.plus(row.revenueCny)
    entry.cost = entry.cost.plus(row.costTotalCny)
    entry.grossProfit = entry.grossProfit.plus(row.grossProfitCny)
    groups.set(row.issuer.id, entry)
  }
  return [...groups.values()]
    .map(entry => ({
      userId: entry.userId,
      displayName: entry.displayName,
      orderCount: entry.orderCount,
      revenueCny: money(entry.revenue),
      costCny: money(entry.cost),
      grossProfitCny: money(entry.grossProfit),
      grossMarginPercent: entry.revenue.greaterThan(0)
        ? percent(entry.grossProfit.div(entry.revenue))
        : null,
    }))
    .sort((left, right) =>
      new Decimal(right.grossProfitCny).comparedTo(left.grossProfitCny)
      || new Decimal(right.revenueCny).comparedTo(left.revenueCny)
      || left.displayName.localeCompare(right.displayName))
}

/**
 * 列表筛选：异常视图覆盖缺成本、缺汇率与包装费待付款；亏损视图只统计可核算且毛利为负的订单。
 * 各条件同时传入时按 AND 收窄，供数据质量条精确定位具体问题。
 */
export function filterOrderProfitRows(
  rows: readonly OrderProfitReportRow[],
  filter: OrderProfitListFilter,
): OrderProfitReportRow[] {
  const flag = filter.flag ?? 'ALL'
  return rows.filter((row) => {
    if (filter.accountingState !== undefined && row.accountingState !== filter.accountingState) {
      return false
    }
    if (filter.packagingPending === true && new Decimal(row.packagingPendingAmountCny).lessThanOrEqualTo(0)) {
      return false
    }
    if (flag === 'ISSUES') {
      const isIssue = row.accountingState !== 'COMPLETE'
        || new Decimal(row.packagingPendingAmountCny).greaterThan(0)
      if (!isIssue) {
        return false
      }
    }
    if (flag === 'LOSS') {
      if (
        row.accountingState !== 'COMPLETE'
        || row.grossProfitCny === null
        || !new Decimal(row.grossProfitCny).lessThan(0)
      ) {
        return false
      }
    }
    return true
  })
}

/**
 * 汇总订单有效销售行上的供应商集合；自定义产品行没有产品归属，不产生供应商值。
 * 空值、纯空白均忽略，保证「无供应商」判断不会被异常空串误判。
 */
export function resolveOrderSupplierValues(
  supplierValues: readonly (string | null | undefined)[],
): string[] {
  const values = new Set<string>()
  for (const value of supplierValues) {
    const normalized = typeof value === 'string' ? value.trim() : ''
    if (normalized !== '') {
      values.add(normalized)
    }
  }
  return [...values]
}

/**
 * 订单级供应商筛选：含任一匹配供应商产品的订单整单计入；
 * `__NO_SUPPLIER__` 只匹配完全不含供应商产品的订单，避免混单重复归入无供应商。
 */
export function matchesOrderSupplierFilter(
  supplierValues: readonly string[],
  supplierFilter: string | undefined,
): boolean {
  const filter = supplierFilter?.trim() ?? ''
  if (filter === '') {
    return true
  }
  if (filter === ORDER_PROFIT_SUPPLIER_NONE) {
    return supplierValues.length === 0
  }
  return supplierValues.includes(filter)
}

/**
 * 列表关键词过滤：按销售单号或客户名包含匹配，支持客户名简繁体互搜。
 *
 * 报表在计算前已加载区间内全部已完成订单，因此直接在内存中把查询词与字段
 * 都规范化为简体后比较，避免数据库变体展开无法覆盖「傢俱→家具」这类短语例外。
 * 仅过滤列表，不影响概览指标、图表与总单数统计。
 */
export function filterOrderProfitRowsByKeyword(
  rows: readonly OrderProfitReportRow[],
  keyword: string | undefined,
): OrderProfitReportRow[] {
  const normalized = normalizeKeyword(keyword ?? '').toLowerCase()
  if (normalized === '') {
    return [...rows]
  }
  const simplifiedKeyword = toSimplified(normalized)
  return rows.filter((row) => {
    const orderNo = toSimplified(normalizeKeyword(row.orderNo).toLowerCase())
    const customerName = toSimplified(normalizeKeyword(row.customerName).toLowerCase())
    return orderNo.includes(simplifiedKeyword) || customerName.includes(simplifiedKeyword)
  })
}

function compareNullable(
  left: string | null,
  right: string | null,
  direction: OrderProfitSortOrder,
  kind: 'text' | 'number',
): number {
  if (left === null && right === null) return 0
  // null 始终排在最后，避免不可核算订单在升序视图里挤占首屏。
  if (left === null) return 1
  if (right === null) return -1
  const compared = kind === 'number'
    ? new Decimal(left).comparedTo(new Decimal(right))
    : left.localeCompare(right)
  return direction === 'asc' ? compared : -compared
}

/** 按白名单字段与方向排序，空值始终排在最后。 */
export function sortOrderProfitRows(
  rows: readonly OrderProfitReportRow[],
  sortBy: OrderProfitSortField,
  sortOrder: OrderProfitSortOrder,
): OrderProfitReportRow[] {
  const fieldValue = (row: OrderProfitReportRow): string | null => {
    if (sortBy === 'orderDate') return row.orderDate
    if (sortBy === 'completedAt') return row.completedAt
    return row[sortBy]
  }
  const kind = sortBy === 'orderDate' || sortBy === 'completedAt' ? 'text' : 'number'
  return [...rows].sort((left, right) =>
    compareNullable(fieldValue(left), fieldValue(right), sortOrder, kind)
    || left.salesOrderId.localeCompare(right.salesOrderId))
}

/** 对排序后的利润行做页码切片，非法页码按第一页处理。 */
export function paginateOrderProfitRows(
  rows: readonly OrderProfitReportRow[],
  page: number,
  pageSize: number,
): OrderProfitReportRow[] {
  const safePage = Number.isFinite(page) ? Math.max(1, Math.floor(page)) : 1
  const safeSize = Number.isFinite(pageSize) ? Math.max(1, Math.floor(pageSize)) : 20
  const start = (safePage - 1) * safeSize
  return rows.slice(start, start + safeSize)
}
