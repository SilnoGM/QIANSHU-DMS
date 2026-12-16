import type {
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentOrigin,
} from '../../generated/prisma/enums'
import { Prisma } from '../../generated/prisma/client'
import {
  REPORT_GRANULARITY_VALUES,
  REPORT_TIME_ZONE,
  ReportValidationError,
  bucketKeyForDate,
  enumerateReportBuckets,
  formatShanghaiDateKey,
  resolveReportDateRange,
  resolveShanghaiReportRangeUtc,
  type ReportBucket,
  type ReportDateRange,
  type ReportGranularity,
} from '../operations-reports/report-period'
import {
  formatSalesOrderAmountUnits,
  parseSalesOrderAmountUnits,
} from '../sales-orders/domain/sales-order-decimal'

export const SALES_REPORT_CURRENCY_CODE = 'TWD' as const
export const SALES_REPORT_TIME_ZONE = REPORT_TIME_ZONE
export const SALES_REPORT_GRANULARITY_VALUES = REPORT_GRANULARITY_VALUES
export type SalesReportGranularity = ReportGranularity
export const SALES_REPORT_RANKING_LIMIT = 10
export const SALES_REPORT_FULFILLMENT_STATUSES = [
  'PENDING',
  'PREPARING',
  'LAND_TRANSIT',
  'WAREHOUSE_ARRIVED',
  'SEA_TRANSIT',
  'SIGNED',
] as const satisfies readonly SalesOrderFulfillmentStatus[]

export { ReportValidationError as SalesReportValidationError }
export type SalesReportDateRange = ReportDateRange
export type SalesReportBucket = ReportBucket

export function resolveSalesReportDateRange(
  dateFrom: string,
  dateTo: string,
): SalesReportDateRange {
  return resolveReportDateRange(dateFrom, dateTo)
}

export function enumerateSalesReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: SalesReportGranularity,
): SalesReportBucket[] {
  return enumerateReportBuckets(dateFrom, dateTo, granularity)
}

export { bucketKeyForDate, formatShanghaiDateKey, resolveShanghaiReportRangeUtc }

export interface SalesTrendDayInput {
  readonly dateKey: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesCollectionPaymentInput {
  readonly receivedAt: Date
  readonly amount: string
  readonly origin: SalesOrderPaymentOrigin
}

export interface SalesCollectionTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly reviewedAmount: string
  readonly legacyAmount: string
  readonly codSettlementAmount: string
  readonly seaExpressCodSettlementAmount: string
  readonly totalAmount: string
}

export interface SalesIssuerRankingGroup {
  readonly issuerUserId: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesIssuerRankingItem {
  readonly userId: string
  readonly displayName: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesProductRankingGroup {
  readonly salesOrderId: string
  readonly productId: string | null
  readonly productNameSnapshot: string
  readonly salesAmount: string
}

export interface SalesProductRankingItem {
  readonly productId: string | null
  readonly productName: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesCityRankingGroup {
  readonly regionName: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesCityRankingItem {
  readonly regionName: string
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesFulfillmentGroup {
  readonly status: SalesOrderFulfillmentStatus
  readonly salesAmount: string
  readonly orderCount: number
}

export interface SalesFulfillmentDistributionItem {
  readonly status: SalesOrderFulfillmentStatus
  readonly salesAmount: string
  readonly orderCount: number
}

export function buildSalesTrendPoints(
  buckets: readonly SalesReportBucket[],
  days: readonly SalesTrendDayInput[],
  granularity: SalesReportGranularity,
): SalesTrendPoint[] {
  const totals = new Map(buckets.map(bucket => [
    bucket.key,
    { salesUnits: 0n, orderCount: 0 },
  ]))
  for (const day of days) {
    const entry = totals.get(bucketKeyForDate(day.dateKey, granularity))
    if (entry === undefined) continue
    entry.salesUnits += parseSalesOrderAmountUnits(day.salesAmount)
    entry.orderCount += day.orderCount
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      salesAmount: formatSalesOrderAmountUnits(entry.salesUnits),
      orderCount: entry.orderCount,
    }
  })
}

const ORIGIN_ACCUMULATOR_KEY = {
  REVIEWED: 'reviewedUnits',
  LEGACY: 'legacyUnits',
  COD_SETTLEMENT: 'codSettlementUnits',
  SEA_EXPRESS_COD_SETTLEMENT: 'seaExpressCodSettlementUnits',
} as const satisfies Record<SalesOrderPaymentOrigin, string>

type OriginAccumulatorKey = (typeof ORIGIN_ACCUMULATOR_KEY)[SalesOrderPaymentOrigin]

interface CollectionAccumulator {
  reviewedUnits: bigint
  legacyUnits: bigint
  codSettlementUnits: bigint
  seaExpressCodSettlementUnits: bigint
}

export function buildCollectionTrendPoints(
  buckets: readonly SalesReportBucket[],
  payments: readonly SalesCollectionPaymentInput[],
  granularity: SalesReportGranularity,
): SalesCollectionTrendPoint[] {
  const totals = new Map<string, CollectionAccumulator>(
    buckets.map(bucket => [
      bucket.key,
      {
        reviewedUnits: 0n,
        legacyUnits: 0n,
        codSettlementUnits: 0n,
        seaExpressCodSettlementUnits: 0n,
      },
    ]),
  )
  for (const payment of payments) {
    const bucketKey = bucketKeyForDate(
      formatShanghaiDateKey(payment.receivedAt),
      granularity,
    )
    const entry = totals.get(bucketKey)
    if (entry === undefined) continue
    const field: OriginAccumulatorKey = ORIGIN_ACCUMULATOR_KEY[payment.origin]
    entry[field] += parseSalesOrderAmountUnits(payment.amount)
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    const totalUnits = entry.reviewedUnits
      + entry.legacyUnits
      + entry.codSettlementUnits
      + entry.seaExpressCodSettlementUnits
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      reviewedAmount: formatSalesOrderAmountUnits(entry.reviewedUnits),
      legacyAmount: formatSalesOrderAmountUnits(entry.legacyUnits),
      codSettlementAmount: formatSalesOrderAmountUnits(entry.codSettlementUnits),
      seaExpressCodSettlementAmount: formatSalesOrderAmountUnits(entry.seaExpressCodSettlementUnits),
      totalAmount: formatSalesOrderAmountUnits(totalUnits),
    }
  })
}

export function averageOrderValue(
  salesAmount: string,
  orderCount: number,
): string | null {
  if (orderCount <= 0) return null
  return new Prisma.Decimal(salesAmount).div(orderCount).toFixed(2)
}

function compareAmountUnits(left: bigint, right: bigint): number {
  if (left === right) return 0
  return left > right ? -1 : 1
}

function selectUnionTop<T>(
  entries: readonly T[],
  keyOf: (entry: T) => string,
  compareSales: (left: T, right: T) => number,
  compareCount: (left: T, right: T) => number,
  compareDefault: (left: T, right: T) => number,
  limit: number,
): T[] {
  const selected = new Map<string, T>()
  for (const item of [...entries].sort(compareSales).slice(0, limit)) {
    selected.set(keyOf(item), item)
  }
  for (const item of [...entries].sort(compareCount).slice(0, limit)) {
    selected.set(keyOf(item), item)
  }
  return [...selected.values()].sort(compareDefault)
}

export function buildIssuerRanking(
  groups: readonly SalesIssuerRankingGroup[],
  names: ReadonlyMap<string, string>,
  limit: number = SALES_REPORT_RANKING_LIMIT,
): SalesIssuerRankingItem[] {
  const merged = new Map<string, { units: bigint; orderCount: number }>()
  for (const group of groups) {
    const entry = merged.get(group.issuerUserId) ?? { units: 0n, orderCount: 0 }
    entry.units += parseSalesOrderAmountUnits(group.salesAmount)
    entry.orderCount += group.orderCount
    merged.set(group.issuerUserId, entry)
  }
  const rows = [...merged.entries()].map(([userId, entry]) => ({
    userId,
    displayName: names.get(userId) ?? '未知用户',
    salesAmount: formatSalesOrderAmountUnits(entry.units),
    orderCount: entry.orderCount,
    salesUnits: entry.units,
  }))
  const compareSales = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.salesUnits, right.salesUnits)
    || right.orderCount - left.orderCount
    || left.displayName.localeCompare(right.displayName)
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.orderCount - left.orderCount
    || compareAmountUnits(left.salesUnits, right.salesUnits)
    || left.displayName.localeCompare(right.displayName)
  return selectUnionTop(
    rows,
    row => row.userId,
    compareSales,
    compareCount,
    compareSales,
    limit,
  ).map(({ userId, displayName, salesAmount, orderCount }) => ({
    userId,
    displayName,
    salesAmount,
    orderCount,
  }))
}

export function buildProductRanking(
  groups: readonly SalesProductRankingGroup[],
  limit: number = SALES_REPORT_RANKING_LIMIT,
): SalesProductRankingItem[] {
  const merged = new Map<string, {
    productId: string | null
    orderIds: Set<string>
    nameCounts: Map<string, number>
    fallbackName: string
    salesUnits: bigint
  }>()
  for (const group of groups) {
    const productName = group.productNameSnapshot.trim() || '未命名产品'
    const key = group.productId === null
      ? `custom:${productName}`
      : `product:${group.productId}`
    let entry = merged.get(key)
    if (entry === undefined) {
      entry = {
        productId: group.productId,
        orderIds: new Set(),
        nameCounts: new Map(),
        fallbackName: productName,
        salesUnits: 0n,
      }
      merged.set(key, entry)
    }
    entry.orderIds.add(group.salesOrderId)
    entry.nameCounts.set(productName, (entry.nameCounts.get(productName) ?? 0) + 1)
    entry.salesUnits += parseSalesOrderAmountUnits(group.salesAmount)
  }
  const rows = [...merged.entries()].map(([key, entry]) => {
    let productName = entry.fallbackName
    let bestCount = -1
    for (const [name, count] of entry.nameCounts) {
      if (count > bestCount || (count === bestCount && name.localeCompare(productName) < 0)) {
        productName = name
        bestCount = count
      }
    }
    return {
      key,
      productId: entry.productId,
      productName,
      salesAmount: formatSalesOrderAmountUnits(entry.salesUnits),
      orderCount: entry.orderIds.size,
      salesUnits: entry.salesUnits,
    }
  })
  const compareSales = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.salesUnits, right.salesUnits)
    || right.orderCount - left.orderCount
    || left.productName.localeCompare(right.productName)
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.orderCount - left.orderCount
    || compareAmountUnits(left.salesUnits, right.salesUnits)
    || left.productName.localeCompare(right.productName)
  return selectUnionTop(
    rows,
    row => row.key,
    compareSales,
    compareCount,
    compareCount,
    limit,
  ).map(({ productId, productName, salesAmount, orderCount }) => ({
    productId,
    productName,
    salesAmount,
    orderCount,
  }))
}

export function buildCityRanking(
  groups: readonly SalesCityRankingGroup[],
  limit: number = SALES_REPORT_RANKING_LIMIT,
): SalesCityRankingItem[] {
  const merged = new Map<string, { units: bigint; orderCount: number }>()
  for (const group of groups) {
    const regionName = group.regionName.trim() || '未填写'
    const entry = merged.get(regionName) ?? { units: 0n, orderCount: 0 }
    entry.units += parseSalesOrderAmountUnits(group.salesAmount)
    entry.orderCount += group.orderCount
    merged.set(regionName, entry)
  }
  const rows = [...merged.entries()].map(([regionName, entry]) => ({
    regionName,
    salesAmount: formatSalesOrderAmountUnits(entry.units),
    orderCount: entry.orderCount,
    salesUnits: entry.units,
  }))
  const compareSales = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.salesUnits, right.salesUnits)
    || right.orderCount - left.orderCount
    || left.regionName.localeCompare(right.regionName)
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.orderCount - left.orderCount
    || compareAmountUnits(left.salesUnits, right.salesUnits)
    || left.regionName.localeCompare(right.regionName)
  return selectUnionTop(
    rows,
    row => row.regionName,
    compareSales,
    compareCount,
    compareSales,
    limit,
  ).map(({ regionName, salesAmount, orderCount }) => ({
    regionName,
    salesAmount,
    orderCount,
  }))
}

export function buildFulfillmentDistribution(
  groups: readonly SalesFulfillmentGroup[],
): SalesFulfillmentDistributionItem[] {
  const totals = new Map<SalesOrderFulfillmentStatus, {
    units: bigint
    orderCount: number
  }>(
    SALES_REPORT_FULFILLMENT_STATUSES.map(status => [
      status,
      { units: 0n, orderCount: 0 },
    ]),
  )
  for (const group of groups) {
    const entry = totals.get(group.status)
    if (entry === undefined) continue
    entry.units += parseSalesOrderAmountUnits(group.salesAmount)
    entry.orderCount += group.orderCount
  }
  return SALES_REPORT_FULFILLMENT_STATUSES.map((status) => {
    const entry = totals.get(status)!
    return {
      status,
      salesAmount: formatSalesOrderAmountUnits(entry.units),
      orderCount: entry.orderCount,
    }
  })
}
