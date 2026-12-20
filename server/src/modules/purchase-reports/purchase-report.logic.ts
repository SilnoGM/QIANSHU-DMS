import type {
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderPaymentType,
  PurchaseOrderStatus,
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
  formatPurchaseOrderAmountUnits,
  parsePurchaseOrderAmountUnits,
} from '../purchase-orders/domain/purchase-order-decimal'

export const PURCHASE_REPORT_CURRENCY_CODE = 'CNY' as const
export const PURCHASE_REPORT_TIME_ZONE = REPORT_TIME_ZONE
export const PURCHASE_REPORT_GRANULARITY_VALUES = REPORT_GRANULARITY_VALUES
export type PurchaseReportGranularity = ReportGranularity
export const PURCHASE_REPORT_RANKING_LIMIT = 10
export const PURCHASE_REPORT_EFFECTIVE_STATUSES = [
  'CONFIRMED',
  'COMPLETED',
] as const satisfies readonly PurchaseOrderStatus[]
export const PURCHASE_REPORT_FULFILLMENT_STATUSES = [
  'PREPARING',
  'PARTIALLY_SHIPPED',
  'SHIPPED',
  'SIGNED',
] as const satisfies readonly PurchaseOrderFulfillmentStatus[]
export const PURCHASE_REPORT_PAYMENT_TYPES = [
  'DEPOSIT',
  'BALANCE',
  'OTHER',
] as const satisfies readonly PurchaseOrderPaymentType[]

export { ReportValidationError as PurchaseReportValidationError }
export type PurchaseReportDateRange = ReportDateRange
export type PurchaseReportBucket = ReportBucket

export function resolvePurchaseReportDateRange(
  dateFrom: string,
  dateTo: string,
): PurchaseReportDateRange {
  return resolveReportDateRange(dateFrom, dateTo)
}

export function enumeratePurchaseReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: PurchaseReportGranularity,
): PurchaseReportBucket[] {
  return enumerateReportBuckets(dateFrom, dateTo, granularity)
}

export { formatShanghaiDateKey, resolveShanghaiReportRangeUtc }

export interface PurchaseTrendDayInput {
  readonly dateKey: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseSupplierRankingGroup {
  readonly supplierValue: string | null
  readonly customSupplierName: string | null
  readonly supplierName: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseSupplierRankingItem {
  readonly supplierKey: string
  readonly supplierSource: 'DICTIONARY' | 'CUSTOM'
  readonly supplierName: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseSupplierDurationSample {
  readonly supplierValue: string
  readonly supplierName: string
  readonly startAt: Date
  readonly endAt: Date
}

export interface PurchaseSupplierDurationMetricItem {
  readonly supplierValue: string
  readonly supplierName: string
  readonly averageDays: string
  readonly sampleCount: number
}

export interface PurchaseProductRankingGroup {
  readonly purchaseOrderId: string
  readonly productId: string | null
  readonly productNameSnapshot: string
  readonly purchaseAmount: string
  readonly quantity: number
}

export interface PurchaseProductRankingItem {
  readonly productId: string | null
  readonly productName: string
  readonly purchaseAmount: string
  readonly quantity: number
  readonly orderCount: number
}

export interface PurchaseBuyerRankingGroup {
  readonly buyerUserId: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseBuyerRankingItem {
  readonly userId: string
  readonly displayName: string
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchaseFulfillmentGroup {
  readonly status: PurchaseOrderFulfillmentStatus
  readonly purchaseAmount: string
  readonly orderCount: number
}

export type PurchaseReportFulfillmentStatus = (typeof PURCHASE_REPORT_FULFILLMENT_STATUSES)[number]

export interface PurchaseFulfillmentDistributionItem {
  readonly status: PurchaseReportFulfillmentStatus
  readonly purchaseAmount: string
  readonly orderCount: number
}

export interface PurchasePaymentTrendInput {
  readonly paidAt: Date
  readonly amount: string
  readonly paymentType: PurchaseOrderPaymentType
}

export interface PurchasePaymentTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly depositAmount: string
  readonly balanceAmount: string
  readonly otherAmount: string
  readonly totalAmount: string
}

function compareAmountUnits(left: bigint, right: bigint): number {
  if (left === right) return 0
  return left > right ? -1 : 1
}

function selectUnionTop<T>(
  entries: readonly T[],
  keyOf: (entry: T) => string,
  compareFirst: (left: T, right: T) => number,
  compareSecond: (left: T, right: T) => number,
  compareDefault: (left: T, right: T) => number,
  limit: number,
): T[] {
  const selected = new Map<string, T>()
  for (const item of [...entries].sort(compareFirst).slice(0, limit)) {
    selected.set(keyOf(item), item)
  }
  for (const item of [...entries].sort(compareSecond).slice(0, limit)) {
    selected.set(keyOf(item), item)
  }
  return [...selected.values()].sort(compareDefault)
}

export function buildPurchaseTrendPoints(
  buckets: readonly PurchaseReportBucket[],
  days: readonly PurchaseTrendDayInput[],
  granularity: PurchaseReportGranularity,
): PurchaseTrendPoint[] {
  const totals = new Map(buckets.map(bucket => [
    bucket.key,
    { purchaseUnits: 0n, orderCount: 0 },
  ]))
  for (const day of days) {
    const entry = totals.get(bucketKeyForDate(day.dateKey, granularity))
    if (entry === undefined) continue
    entry.purchaseUnits += parsePurchaseOrderAmountUnits(day.purchaseAmount)
    entry.orderCount += day.orderCount
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      purchaseAmount: formatPurchaseOrderAmountUnits(entry.purchaseUnits),
      orderCount: entry.orderCount,
    }
  })
}

const PAYMENT_TYPE_ACCUMULATOR_KEY = {
  DEPOSIT: 'depositUnits',
  BALANCE: 'balanceUnits',
  OTHER: 'otherUnits',
} as const satisfies Record<PurchaseOrderPaymentType, string>

type PaymentTypeAccumulatorKey =
  (typeof PAYMENT_TYPE_ACCUMULATOR_KEY)[PurchaseOrderPaymentType]

interface PaymentAccumulator {
  depositUnits: bigint
  balanceUnits: bigint
  otherUnits: bigint
}

export function buildPaymentTrendPoints(
  buckets: readonly PurchaseReportBucket[],
  payments: readonly PurchasePaymentTrendInput[],
  granularity: PurchaseReportGranularity,
): PurchasePaymentTrendPoint[] {
  const totals = new Map<string, PaymentAccumulator>(
    buckets.map(bucket => [
      bucket.key,
      { depositUnits: 0n, balanceUnits: 0n, otherUnits: 0n },
    ]),
  )
  for (const payment of payments) {
    const bucketKey = bucketKeyForDate(
      formatShanghaiDateKey(payment.paidAt),
      granularity,
    )
    const entry = totals.get(bucketKey)
    if (entry === undefined) continue
    const field: PaymentTypeAccumulatorKey =
      PAYMENT_TYPE_ACCUMULATOR_KEY[payment.paymentType]
    entry[field] += parsePurchaseOrderAmountUnits(payment.amount)
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    const totalUnits = entry.depositUnits + entry.balanceUnits + entry.otherUnits
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      depositAmount: formatPurchaseOrderAmountUnits(entry.depositUnits),
      balanceAmount: formatPurchaseOrderAmountUnits(entry.balanceUnits),
      otherAmount: formatPurchaseOrderAmountUnits(entry.otherUnits),
      totalAmount: formatPurchaseOrderAmountUnits(totalUnits),
    }
  })
}

export function averageOrderAmount(
  purchaseAmount: string,
  orderCount: number,
): string | null {
  if (orderCount <= 0) return null
  return new Prisma.Decimal(purchaseAmount).div(orderCount).toFixed(2)
}

const MS_PER_DAY = 86_400_000

function dateKeyToUtcMs(dateKey: string): number {
  const [year, month, day] = dateKey.split('-').map(Number)
  return Date.UTC(year, month - 1, day)
}

/**
 * 采购日期只有日期没有时刻；时长统一按 Asia/Shanghai 自然日差计算，
 * 避免把同日完成算成零点到事件时刻的小数天。
 */
export function shanghaiCalendarDaysBetween(startAt: Date, endAt: Date): number {
  return Math.round(
    (dateKeyToUtcMs(formatShanghaiDateKey(endAt))
      - dateKeyToUtcMs(formatShanghaiDateKey(startAt))) / MS_PER_DAY,
  )
}

/**
 * 时长图只统计供应商字典值（调用方已排除临时产品供应商），
 * 并按每单等权取平均；结束早于开始的异常样本不参与统计。
 */
export function buildSupplierDurationMetrics(
  samples: readonly PurchaseSupplierDurationSample[],
): PurchaseSupplierDurationMetricItem[] {
  const grouped = new Map<string, {
    supplierName: string
    totalDays: number
    sampleCount: number
  }>()
  for (const sample of samples) {
    const days = shanghaiCalendarDaysBetween(sample.startAt, sample.endAt)
    if (days < 0) continue
    const entry = grouped.get(sample.supplierValue) ?? {
      supplierName: sample.supplierName.trim() || sample.supplierValue,
      totalDays: 0,
      sampleCount: 0,
    }
    entry.totalDays += days
    entry.sampleCount += 1
    grouped.set(sample.supplierValue, entry)
  }
  return [...grouped.entries()]
    .map(([supplierValue, entry]) => ({
      supplierValue,
      supplierName: entry.supplierName,
      average: entry.totalDays / entry.sampleCount,
      sampleCount: entry.sampleCount,
    }))
    .sort((left, right) =>
      right.average - left.average
      || left.supplierName.localeCompare(right.supplierName)
      || left.supplierValue.localeCompare(right.supplierValue))
    .map(({ supplierValue, supplierName, average, sampleCount }) => ({
      supplierValue,
      supplierName,
      averageDays: average.toFixed(2),
      sampleCount,
    }))
}

export function buildSupplierRanking(
  groups: readonly PurchaseSupplierRankingGroup[],
  limit: number = PURCHASE_REPORT_RANKING_LIMIT,
): PurchaseSupplierRankingItem[] {
  const merged = new Map<string, {
    supplierSource: 'DICTIONARY' | 'CUSTOM'
    supplierName: string
    units: bigint
    orderCount: number
  }>()
  for (const group of groups) {
    const supplierName = group.supplierName.trim() || '未填写'
    const isDictionary = group.supplierValue !== null
    const supplierSource = isDictionary ? 'DICTIONARY' as const : 'CUSTOM' as const
    // 字典供应商与自定义供应商即使展示名相同也保持独立行，按来源 + 稳定值分组。
    const supplierKey = isDictionary
      ? `DICTIONARY:${group.supplierValue}`
      : `CUSTOM:${group.customSupplierName?.trim() || supplierName}`
    const entry = merged.get(supplierKey) ?? {
      supplierSource,
      supplierName,
      units: 0n,
      orderCount: 0,
    }
    entry.units += parsePurchaseOrderAmountUnits(group.purchaseAmount)
    entry.orderCount += group.orderCount
    merged.set(supplierKey, entry)
  }
  const rows = [...merged.entries()].map(([supplierKey, entry]) => ({
    supplierKey,
    supplierSource: entry.supplierSource,
    supplierName: entry.supplierName,
    purchaseAmount: formatPurchaseOrderAmountUnits(entry.units),
    orderCount: entry.orderCount,
    purchaseUnits: entry.units,
  }))
  const compareAmount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || right.orderCount - left.orderCount
    || left.supplierName.localeCompare(right.supplierName)
    || left.supplierKey.localeCompare(right.supplierKey)
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.orderCount - left.orderCount
    || compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || left.supplierName.localeCompare(right.supplierName)
    || left.supplierKey.localeCompare(right.supplierKey)
  return selectUnionTop(
    rows,
    row => row.supplierKey,
    compareAmount,
    compareCount,
    compareAmount,
    limit,
  ).map(({ supplierKey, supplierSource, supplierName, purchaseAmount, orderCount }) => ({
    supplierKey,
    supplierSource,
    supplierName,
    purchaseAmount,
    orderCount,
  }))
}

export function buildProductRanking(
  groups: readonly PurchaseProductRankingGroup[],
  limit: number = PURCHASE_REPORT_RANKING_LIMIT,
): PurchaseProductRankingItem[] {
  const merged = new Map<string, {
    productId: string | null
    orderIds: Set<string>
    nameCounts: Map<string, number>
    fallbackName: string
    purchaseUnits: bigint
    quantity: number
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
        purchaseUnits: 0n,
        quantity: 0,
      }
      merged.set(key, entry)
    }
    entry.orderIds.add(group.purchaseOrderId)
    entry.nameCounts.set(productName, (entry.nameCounts.get(productName) ?? 0) + 1)
    entry.purchaseUnits += parsePurchaseOrderAmountUnits(group.purchaseAmount)
    entry.quantity += group.quantity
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
      purchaseAmount: formatPurchaseOrderAmountUnits(entry.purchaseUnits),
      quantity: entry.quantity,
      orderCount: entry.orderIds.size,
      purchaseUnits: entry.purchaseUnits,
    }
  })
  const compareAmount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || right.quantity - left.quantity
    || right.orderCount - left.orderCount
    || left.productName.localeCompare(right.productName)
  const compareQuantity = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.quantity - left.quantity
    || compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || right.orderCount - left.orderCount
    || left.productName.localeCompare(right.productName)
  return selectUnionTop(
    rows,
    row => row.key,
    compareAmount,
    compareQuantity,
    compareQuantity,
    limit,
  ).map(({ productId, productName, purchaseAmount, quantity, orderCount }) => ({
    productId,
    productName,
    purchaseAmount,
    quantity,
    orderCount,
  }))
}

export function buildBuyerRanking(
  groups: readonly PurchaseBuyerRankingGroup[],
  names: ReadonlyMap<string, string>,
  limit: number = PURCHASE_REPORT_RANKING_LIMIT,
): PurchaseBuyerRankingItem[] {
  const merged = new Map<string, { units: bigint; orderCount: number }>()
  for (const group of groups) {
    const entry = merged.get(group.buyerUserId) ?? { units: 0n, orderCount: 0 }
    entry.units += parsePurchaseOrderAmountUnits(group.purchaseAmount)
    entry.orderCount += group.orderCount
    merged.set(group.buyerUserId, entry)
  }
  const rows = [...merged.entries()].map(([userId, entry]) => ({
    userId,
    displayName: names.get(userId) ?? '未知用户',
    purchaseAmount: formatPurchaseOrderAmountUnits(entry.units),
    orderCount: entry.orderCount,
    purchaseUnits: entry.units,
  }))
  const compareAmount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || right.orderCount - left.orderCount
    || left.displayName.localeCompare(right.displayName)
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.orderCount - left.orderCount
    || compareAmountUnits(left.purchaseUnits, right.purchaseUnits)
    || left.displayName.localeCompare(right.displayName)
  return selectUnionTop(
    rows,
    row => row.userId,
    compareAmount,
    compareCount,
    compareAmount,
    limit,
  ).map(({ userId, displayName, purchaseAmount, orderCount }) => ({
    userId,
    displayName,
    purchaseAmount,
    orderCount,
  }))
}

export function buildFulfillmentDistribution(
  groups: readonly PurchaseFulfillmentGroup[],
): PurchaseFulfillmentDistributionItem[] {
  const totals = new Map<PurchaseOrderFulfillmentStatus, {
    units: bigint
    orderCount: number
  }>(
    PURCHASE_REPORT_FULFILLMENT_STATUSES.map(status => [
      status,
      { units: 0n, orderCount: 0 },
    ]),
  )
  for (const group of groups) {
    const entry = totals.get(group.status)
    if (entry === undefined) continue
    entry.units += parsePurchaseOrderAmountUnits(group.purchaseAmount)
    entry.orderCount += group.orderCount
  }
  return PURCHASE_REPORT_FULFILLMENT_STATUSES.map((status) => {
    const entry = totals.get(status)!
    return {
      status,
      purchaseAmount: formatPurchaseOrderAmountUnits(entry.units),
      orderCount: entry.orderCount,
    }
  })
}
