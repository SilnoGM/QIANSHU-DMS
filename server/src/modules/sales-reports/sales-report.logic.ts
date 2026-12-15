import type {
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentOrigin,
} from '../../generated/prisma/enums'
import { Prisma } from '../../generated/prisma/client'
import {
  formatSalesOrderAmountUnits,
  parseSalesOrderAmountUnits,
} from '../sales-orders/domain/sales-order-decimal'

export const SALES_REPORT_CURRENCY_CODE = 'TWD' as const
export const SALES_REPORT_TIME_ZONE = 'Asia/Shanghai' as const
export const SALES_REPORT_GRANULARITY_VALUES = ['day', 'week', 'month', 'quarter', 'year'] as const
export type SalesReportGranularity = (typeof SALES_REPORT_GRANULARITY_VALUES)[number]
export const SALES_REPORT_RANKING_LIMIT = 10
export const SALES_REPORT_FULFILLMENT_STATUSES = [
  'PENDING',
  'PREPARING',
  'LAND_TRANSIT',
  'WAREHOUSE_ARRIVED',
  'SEA_TRANSIT',
  'SIGNED',
] as const satisfies readonly SalesOrderFulfillmentStatus[]

export class SalesReportValidationError extends Error {
  constructor(message: string) {
    super(message)
    this.name = 'SalesReportValidationError'
  }
}

export interface SalesReportDateRange {
  readonly dateFrom: string
  readonly dateTo: string
  readonly startDate: Date
  readonly endDate: Date
}

export interface SalesReportBucket {
  /** 规范桶键：日=当天、周=周一、月=当月 1 日，用于把日聚合归入同一桶。 */
  readonly key: string
  /** 对外展示的桶起止日；首尾桶按查询范围裁剪。 */
  readonly bucketStart: string
  readonly bucketEnd: string
}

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

const SHANGHAI_DATE_FORMATTER = new Intl.DateTimeFormat('en-US', {
  timeZone: SALES_REPORT_TIME_ZONE,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
})

const DATE_ONLY_PATTERN = /^(\d{4})-(\d{2})-(\d{2})$/u

function parseDateOnly(value: string): Date {
  const match = value.match(DATE_ONLY_PATTERN)
  if (match === null) {
    throw new SalesReportValidationError('日期格式无效')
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
    throw new SalesReportValidationError('日期无效')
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

export function resolveSalesReportDateRange(
  dateFrom: string,
  dateTo: string,
): SalesReportDateRange {
  const startDate = parseDateOnly(dateFrom)
  const endDate = parseDateOnly(dateTo)
  if (startDate.getTime() > endDate.getTime()) {
    throw new SalesReportValidationError('开始日期不能晚于结束日期')
  }
  return { dateFrom, dateTo, startDate, endDate }
}

export function bucketKeyForDate(
  dateKey: string,
  granularity: SalesReportGranularity,
): string {
  const date = parseDateOnly(dateKey)
  if (granularity === 'day') return dateKey
  if (granularity === 'week') return formatDateKey(mondayOf(date))
  if (granularity === 'month') return formatDateKey(monthStartOf(date))
  if (granularity === 'quarter') return formatDateKey(quarterStartOf(date))
  return formatDateKey(yearStartOf(date))
}

export function enumerateSalesReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: SalesReportGranularity,
): SalesReportBucket[] {
  const { startDate, endDate } = resolveSalesReportDateRange(dateFrom, dateTo)
  const buckets: SalesReportBucket[] = []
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

export function formatShanghaiDateKey(date: Date): string {
  const parts = SHANGHAI_DATE_FORMATTER.formatToParts(date)
  const read = (type: Intl.DateTimeFormatPartTypes): string =>
    parts.find(part => part.type === type)?.value ?? ''
  return `${read('year')}-${read('month')}-${read('day')}`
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

export function resolveShanghaiReportRangeUtc(
  dateFrom: string,
  dateTo: string,
): { start: Date; endExclusive: Date } {
  const range = resolveSalesReportDateRange(dateFrom, dateTo)
  const nextDate = formatDateKey(addDays(range.endDate, 1))
  return {
    start: new Date(`${range.dateFrom}T00:00:00.000+08:00`),
    endExclusive: new Date(`${nextDate}T00:00:00.000+08:00`),
  }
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
