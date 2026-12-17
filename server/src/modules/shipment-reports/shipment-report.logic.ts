import type {
  PurchaseOrderPartStatus,
  SeaExpressVendor,
  ShipmentOwnerType,
  ShipmentStorageLocationScope,
  ShipmentStorageStatus,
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
import { resolvePurchaseShipmentViewStatus } from '../purchase-orders/shipments/purchase-shipment-view'

export const SHIPMENT_REPORT_TIME_ZONE = REPORT_TIME_ZONE
export const SHIPMENT_REPORT_GRANULARITY_VALUES = REPORT_GRANULARITY_VALUES
export type ShipmentReportGranularity = ReportGranularity
export const SHIPMENT_REPORT_RANKING_LIMIT = 10
export const SHIPMENT_REPORT_EFFECTIVE_STATUSES = [
  'ACTIVE',
] as const satisfies readonly PurchaseOrderPartStatus[]
export const SHIPMENT_REPORT_STAGE_ORDER = [
  'SHIPPED',
  'WAREHOUSE_RECEIVED',
  'CONTAINER_LOADED',
  'SEA_EXPRESS_DISPATCHED',
  'DELIVERED',
  'STORED',
] as const
export type ShipmentReportStage = (typeof SHIPMENT_REPORT_STAGE_ORDER)[number]
export const SHIPMENT_REPORT_CHANNEL_ORDER = [
  'CONTAINER',
  'SEA_EXPRESS_SLH',
  'SEA_EXPRESS_YOUJI',
] as const
export type ShipmentReportChannel = (typeof SHIPMENT_REPORT_CHANNEL_ORDER)[number]

export { ReportValidationError as ShipmentReportValidationError }
export type ShipmentReportDateRange = ReportDateRange
export type ShipmentReportBucket = ReportBucket

export function resolveShipmentReportDateRange(
  dateFrom: string,
  dateTo: string,
): ShipmentReportDateRange {
  return resolveReportDateRange(dateFrom, dateTo)
}

export function enumerateShipmentReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: ShipmentReportGranularity,
): ShipmentReportBucket[] {
  return enumerateReportBuckets(dateFrom, dateTo, granularity)
}

export { bucketKeyForDate, formatShanghaiDateKey, resolveShanghaiReportRangeUtc }

export interface ShipmentTimelineFact {
  readonly id: string
  readonly shippedAt: Date | null
  readonly warehouseReceivedAt: Date | null
  readonly loadedAt: Date | null
  readonly seaExpressDispatchedAt: Date | null
  readonly deliveredAt: Date | null
  readonly seaExpressVendor: SeaExpressVendor | null
  readonly destinationWarehouseValue: string | null
  readonly ownerType: ShipmentOwnerType | null
  readonly issuerUserId: string | null
  readonly containerLoadingDate: string | null
  readonly quantity: number
}

export interface ShipmentDeparture {
  readonly type: 'CONTAINER' | 'SEA_EXPRESS'
  readonly dateKey: string
  readonly channel: ShipmentReportChannel | null
}

export interface ShipmentReportKpis {
  readonly shippedShipmentCount: number
  readonly shippedQuantity: number
  readonly receivedShipmentCount: number
  readonly receivedQuantity: number
  readonly departedShipmentCount: number
  readonly departedQuantity: number
  readonly containerLoadedShipmentCount: number
  readonly seaExpressShipmentCount: number
  readonly deliveredShipmentCount: number
  readonly deliveredQuantity: number
  readonly averageDeliveryDays: string | null
  readonly deliverySampleCount: number
}

export interface ShipmentReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly shippedCount: number
  readonly shippedQuantity: number
  readonly receivedCount: number
  readonly receivedQuantity: number
  readonly containerLoadedCount: number
  readonly containerLoadedQuantity: number
  readonly seaExpressCount: number
  readonly seaExpressQuantity: number
  readonly deliveredCount: number
  readonly deliveredQuantity: number
}

export interface ShipmentReportStageDistributionItem {
  readonly stage: ShipmentReportStage
  readonly shipmentCount: number
  readonly quantity: number
}

export interface ShipmentReportWarehouseLabel {
  readonly label: string
  readonly known: boolean
}

export interface ShipmentReportWarehouseRankingItem {
  readonly warehouseKey: string
  readonly warehouseValue: string | null
  readonly warehouseLabel: string
  readonly known: boolean
  readonly shipmentCount: number
  readonly quantity: number
}

export interface ShipmentReportChannelDistributionItem {
  readonly channel: ShipmentReportChannel
  readonly shipmentCount: number
  readonly quantity: number
}

export interface ShipmentReportIssuerRankingItem {
  readonly userId: string
  readonly displayName: string
  readonly shipmentCount: number
  readonly quantity: number
}

export interface ShipmentReportContainerVolumeFact {
  readonly containerBatchId: string
  readonly loadingDate: string
  readonly packageCount: number
  readonly grossWeightKg: string | null
  readonly volumeCai: string | null
  readonly chargeableVolumeCai: string | null
}

export interface ShipmentReportContainerVolumePoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly containerBatchCount: number
  readonly packageCount: number
  readonly grossWeightKg: string | null
  readonly volumeCai: string | null
  readonly chargeableVolumeCai: string | null
}

export interface ShipmentReportContainerVolumeSummary {
  readonly containerBatchCount: number
  readonly packageCount: number
  readonly grossWeightKg: string | null
  readonly volumeCai: string | null
  readonly chargeableVolumeCai: string | null
}

export interface ShipmentReportStorageFact {
  readonly id: string
  readonly status: ShipmentStorageStatus
  readonly locationScope: ShipmentStorageLocationScope
  readonly warehouseValue: string
  readonly warehouseLabel: string | null
  readonly quantity: number
  readonly createdAt: Date
  readonly claimedAt: Date | null
}

export interface ShipmentReportStorageOverviewItem {
  readonly locationScope: ShipmentStorageLocationScope
  readonly warehouseValue: string
  readonly warehouseLabel: string
  readonly shipmentCount: number
  readonly quantity: number
}

export interface ShipmentReportStorageOverview {
  readonly totalShipmentCount: number
  readonly totalQuantity: number
  readonly items: ShipmentReportStorageOverviewItem[]
}

export interface ShipmentReportStorageTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly releasedShipmentCount: number
  readonly releasedQuantity: number
  readonly claimedShipmentCount: number
  readonly claimedQuantity: number
}

export interface ShipmentReportTimelinessPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly shipToReceiveAvgDays: string | null
  readonly shipToReceiveP50Days: string | null
  readonly shipToReceiveP90Days: string | null
  readonly shipToReceiveSampleCount: number
  readonly receiveToDepartAvgDays: string | null
  readonly receiveToDepartP50Days: string | null
  readonly receiveToDepartP90Days: string | null
  readonly receiveToDepartSampleCount: number
  readonly departToDeliverAvgDays: string | null
  readonly departToDeliverP50Days: string | null
  readonly departToDeliverP90Days: string | null
  readonly departToDeliverSampleCount: number
}

const MS_PER_DAY = 86_400_000
const STORAGE_ACTIVE_STATUSES: readonly ShipmentStorageStatus[] = ['IN_STORAGE', 'RESERVED']

/**
 * 装柜/海快业务日期与渠道：装柜优先于海快（与货件状态派生同序），
 * 海运优先使用柜次装柜日期，找不到柜次时才回退到装柜事实的上海日期。
 */
export function resolveShipmentDeparture(fact: ShipmentTimelineFact): ShipmentDeparture | null {
  if (fact.loadedAt !== null) {
    return {
      type: 'CONTAINER',
      dateKey: fact.containerLoadingDate ?? formatShanghaiDateKey(fact.loadedAt),
      channel: 'CONTAINER',
    }
  }
  if (fact.seaExpressDispatchedAt !== null) {
    const channel: ShipmentReportChannel | null = fact.seaExpressVendor === 'SLH'
      ? 'SEA_EXPRESS_SLH'
      : fact.seaExpressVendor === 'YOUJI'
        ? 'SEA_EXPRESS_YOUJI'
        : null
    return {
      type: 'SEA_EXPRESS',
      dateKey: formatShanghaiDateKey(fact.seaExpressDispatchedAt),
      channel,
    }
  }
  return null
}

export function resolveShipmentReportStage(
  fact: ShipmentTimelineFact,
): ShipmentReportStage | null {
  if (fact.ownerType === 'STORAGE_POOL') {
    return 'STORED'
  }
  const view = resolvePurchaseShipmentViewStatus({
    status: 'ACTIVE',
    shippedAt: fact.shippedAt,
    warehouseReceivedAt: fact.warehouseReceivedAt,
    loadedAt: fact.loadedAt,
    seaExpressDispatchedAt: fact.seaExpressDispatchedAt,
    deliveredAt: fact.deliveredAt,
  })
  switch (view) {
    case 'SHIPPED':
      return 'SHIPPED'
    case 'WAREHOUSE_RECEIVED':
      return 'WAREHOUSE_RECEIVED'
    case 'CONTAINER_LOADED':
      return 'CONTAINER_LOADED'
    case 'SEA_EXPRESS_DISPATCHED':
      return 'SEA_EXPRESS_DISPATCHED'
    case 'DELIVERED':
      return 'DELIVERED'
    default:
      return null
  }
}

export function buildShipmentReportKpis(
  facts: readonly ShipmentTimelineFact[],
): ShipmentReportKpis {
  let shippedQuantity = 0
  let receivedShipmentCount = 0
  let receivedQuantity = 0
  let departedShipmentCount = 0
  let departedQuantity = 0
  let containerLoadedShipmentCount = 0
  let seaExpressShipmentCount = 0
  let deliveredShipmentCount = 0
  let deliveredQuantity = 0
  let deliverySampleCount = 0
  let deliveryTotalMs = 0
  for (const fact of facts) {
    shippedQuantity += fact.quantity
    if (fact.warehouseReceivedAt !== null) {
      receivedShipmentCount += 1
      receivedQuantity += fact.quantity
    }
    if (fact.loadedAt !== null || fact.seaExpressDispatchedAt !== null) {
      departedShipmentCount += 1
      departedQuantity += fact.quantity
      if (fact.loadedAt !== null) {
        containerLoadedShipmentCount += 1
      }
      else {
        seaExpressShipmentCount += 1
      }
    }
    if (fact.deliveredAt !== null) {
      deliveredShipmentCount += 1
      deliveredQuantity += fact.quantity
      if (fact.shippedAt !== null) {
        const durationMs = fact.deliveredAt.getTime() - fact.shippedAt.getTime()
        if (durationMs >= 0) {
          deliverySampleCount += 1
          deliveryTotalMs += durationMs
        }
      }
    }
  }
  return {
    shippedShipmentCount: facts.length,
    shippedQuantity,
    receivedShipmentCount,
    receivedQuantity,
    departedShipmentCount,
    departedQuantity,
    containerLoadedShipmentCount,
    seaExpressShipmentCount,
    deliveredShipmentCount,
    deliveredQuantity,
    averageDeliveryDays: deliverySampleCount === 0
      ? null
      : (deliveryTotalMs / deliverySampleCount / MS_PER_DAY).toFixed(2),
    deliverySampleCount,
  }
}

function buildBucketLookup(
  buckets: readonly ShipmentReportBucket[],
): ReadonlyMap<string, ShipmentReportBucket> {
  return new Map(buckets.map(bucket => [bucket.key, bucket]))
}

/**
 * 事件日期必须真正落在裁剪后的桶起止日内；仅匹配规范桶键会把同月但早于范围起点的
 * 事件错误计入首桶（事件分桶都在 Node 侧完成，查询阶段不按日期预筛）。
 */
function resolveBucketForDateKey(
  bucketsByKey: ReadonlyMap<string, ShipmentReportBucket>,
  dateKey: string,
  granularity: ShipmentReportGranularity,
): ShipmentReportBucket | undefined {
  let bucketKey: string
  try {
    bucketKey = bucketKeyForDate(dateKey, granularity)
  }
  catch {
    return undefined
  }
  const bucket = bucketsByKey.get(bucketKey)
  if (bucket === undefined) {
    return undefined
  }
  if (dateKey < bucket.bucketStart || dateKey > bucket.bucketEnd) {
    return undefined
  }
  return bucket
}

interface TrendAccumulator {
  shippedCount: number
  shippedQuantity: number
  receivedCount: number
  receivedQuantity: number
  containerLoadedCount: number
  containerLoadedQuantity: number
  seaExpressCount: number
  seaExpressQuantity: number
  deliveredCount: number
  deliveredQuantity: number
}

export function buildShipmentReportTrendPoints(
  buckets: readonly ShipmentReportBucket[],
  facts: readonly ShipmentTimelineFact[],
  granularity: ShipmentReportGranularity,
): ShipmentReportTrendPoint[] {
  const bucketsByKey = buildBucketLookup(buckets)
  const totals = new Map<string, TrendAccumulator>(buckets.map(bucket => [
    bucket.key,
    {
      shippedCount: 0,
      shippedQuantity: 0,
      receivedCount: 0,
      receivedQuantity: 0,
      containerLoadedCount: 0,
      containerLoadedQuantity: 0,
      seaExpressCount: 0,
      seaExpressQuantity: 0,
      deliveredCount: 0,
      deliveredQuantity: 0,
    },
  ]))

  function addTimestampEvent(
    timestamp: Date | null,
    countField: 'shippedCount' | 'receivedCount' | 'deliveredCount',
    quantityField: 'shippedQuantity' | 'receivedQuantity' | 'deliveredQuantity',
    quantity: number,
  ): void {
    if (timestamp === null) {
      return
    }
    const bucket = resolveBucketForDateKey(bucketsByKey, formatShanghaiDateKey(timestamp), granularity)
    if (bucket === undefined) {
      return
    }
    const entry = totals.get(bucket.key)!
    entry[countField] += 1
    entry[quantityField] += quantity
  }

  for (const fact of facts) {
    addTimestampEvent(fact.shippedAt, 'shippedCount', 'shippedQuantity', fact.quantity)
    addTimestampEvent(fact.warehouseReceivedAt, 'receivedCount', 'receivedQuantity', fact.quantity)
    addTimestampEvent(fact.deliveredAt, 'deliveredCount', 'deliveredQuantity', fact.quantity)
    const departure = resolveShipmentDeparture(fact)
    if (departure !== null) {
      const bucket = resolveBucketForDateKey(bucketsByKey, departure.dateKey, granularity)
      if (bucket !== undefined) {
        const entry = totals.get(bucket.key)!
        if (departure.type === 'CONTAINER') {
          entry.containerLoadedCount += 1
          entry.containerLoadedQuantity += fact.quantity
        }
        else {
          entry.seaExpressCount += 1
          entry.seaExpressQuantity += fact.quantity
        }
      }
    }
  }

  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      ...entry,
    }
  })
}

export function buildShipmentReportStageDistribution(
  facts: readonly ShipmentTimelineFact[],
): ShipmentReportStageDistributionItem[] {
  const totals = new Map<ShipmentReportStage, { shipmentCount: number, quantity: number }>(
    SHIPMENT_REPORT_STAGE_ORDER.map(stage => [stage, { shipmentCount: 0, quantity: 0 }]),
  )
  for (const fact of facts) {
    const stage = resolveShipmentReportStage(fact)
    if (stage === null) {
      continue
    }
    const entry = totals.get(stage)!
    entry.shipmentCount += 1
    entry.quantity += fact.quantity
  }
  return SHIPMENT_REPORT_STAGE_ORDER.map((stage) => {
    const entry = totals.get(stage)!
    return { stage, shipmentCount: entry.shipmentCount, quantity: entry.quantity }
  })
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

export function buildShipmentReportWarehouseRanking(
  facts: readonly ShipmentTimelineFact[],
  labels: ReadonlyMap<string, ShipmentReportWarehouseLabel>,
  limit: number = SHIPMENT_REPORT_RANKING_LIMIT,
): ShipmentReportWarehouseRankingItem[] {
  const merged = new Map<string, {
    warehouseValue: string | null
    warehouseLabel: string
    known: boolean
    shipmentCount: number
    quantity: number
  }>()
  for (const fact of facts) {
    const value = fact.destinationWarehouseValue
    const key = value === null ? 'MISSING' : `VALUE:${value}`
    const resolution = value === null ? undefined : labels.get(value)
    const entry = merged.get(key) ?? {
      warehouseValue: value,
      warehouseLabel: value === null ? '未记录' : resolution?.label ?? value,
      known: value !== null && (resolution?.known ?? false),
      shipmentCount: 0,
      quantity: 0,
    }
    entry.shipmentCount += 1
    entry.quantity += fact.quantity
    merged.set(key, entry)
  }
  const rows = [...merged.entries()].map(([key, entry]) => ({ key, ...entry }))
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.shipmentCount - left.shipmentCount
    || right.quantity - left.quantity
    || left.warehouseLabel.localeCompare(right.warehouseLabel)
    || left.key.localeCompare(right.key)
  const compareQuantity = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.quantity - left.quantity
    || right.shipmentCount - left.shipmentCount
    || left.warehouseLabel.localeCompare(right.warehouseLabel)
    || left.key.localeCompare(right.key)
  return selectUnionTop(
    rows,
    row => row.key,
    compareCount,
    compareQuantity,
    compareCount,
    limit,
  ).map(({
    warehouseValue,
    warehouseLabel,
    known,
    shipmentCount,
    quantity,
    key,
  }) => ({
    warehouseKey: key,
    warehouseValue,
    warehouseLabel,
    known,
    shipmentCount,
    quantity,
  }))
}

export function buildShipmentReportChannelDistribution(
  facts: readonly ShipmentTimelineFact[],
  dateFrom: string,
  dateTo: string,
): ShipmentReportChannelDistributionItem[] {
  const totals = new Map<ShipmentReportChannel, { shipmentCount: number, quantity: number }>(
    SHIPMENT_REPORT_CHANNEL_ORDER.map(channel => [channel, { shipmentCount: 0, quantity: 0 }]),
  )
  for (const fact of facts) {
    const departure = resolveShipmentDeparture(fact)
    if (departure === null || departure.channel === null) {
      continue
    }
    if (departure.dateKey < dateFrom || departure.dateKey > dateTo) {
      continue
    }
    const entry = totals.get(departure.channel)!
    entry.shipmentCount += 1
    entry.quantity += fact.quantity
  }
  return SHIPMENT_REPORT_CHANNEL_ORDER.map((channel) => {
    const entry = totals.get(channel)!
    return { channel, shipmentCount: entry.shipmentCount, quantity: entry.quantity }
  })
}

export function buildShipmentReportIssuerRanking(
  facts: readonly ShipmentTimelineFact[],
  names: ReadonlyMap<string, string>,
  limit: number = SHIPMENT_REPORT_RANKING_LIMIT,
): ShipmentReportIssuerRankingItem[] {
  const merged = new Map<string, { shipmentCount: number, quantity: number }>()
  for (const fact of facts) {
    if (fact.ownerType !== 'SALES_ORDER' || fact.issuerUserId === null) {
      continue
    }
    const entry = merged.get(fact.issuerUserId) ?? { shipmentCount: 0, quantity: 0 }
    entry.shipmentCount += 1
    entry.quantity += fact.quantity
    merged.set(fact.issuerUserId, entry)
  }
  const rows = [...merged.entries()].map(([userId, entry]) => ({
    userId,
    displayName: names.get(userId) ?? '未知用户',
    shipmentCount: entry.shipmentCount,
    quantity: entry.quantity,
  }))
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.shipmentCount - left.shipmentCount
    || right.quantity - left.quantity
    || left.displayName.localeCompare(right.displayName)
    || left.userId.localeCompare(right.userId)
  const compareQuantity = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.quantity - left.quantity
    || right.shipmentCount - left.shipmentCount
    || left.displayName.localeCompare(right.displayName)
    || left.userId.localeCompare(right.userId)
  return selectUnionTop(
    rows,
    row => row.userId,
    compareCount,
    compareQuantity,
    compareCount,
    limit,
  )
}

export function buildShipmentReportContainerVolumeSummary(
  facts: readonly ShipmentReportContainerVolumeFact[],
): ShipmentReportContainerVolumeSummary {
  const batchIds = new Set<string>()
  let packageCount = 0
  let grossWeight = new Prisma.Decimal(0)
  let grossWeightMissing = false
  let volumeCai = new Prisma.Decimal(0)
  let volumeCaiMissing = false
  let chargeableVolumeCai = new Prisma.Decimal(0)
  let chargeableVolumeMissing = false
  for (const fact of facts) {
    batchIds.add(fact.containerBatchId)
    packageCount += fact.packageCount
    if (fact.grossWeightKg === null) {
      grossWeightMissing = true
    }
    else {
      grossWeight = grossWeight.plus(fact.grossWeightKg)
    }
    if (fact.volumeCai === null) {
      volumeCaiMissing = true
    }
    else {
      volumeCai = volumeCai.plus(fact.volumeCai)
    }
    if (fact.chargeableVolumeCai === null) {
      chargeableVolumeMissing = true
    }
    else {
      chargeableVolumeCai = chargeableVolumeCai.plus(fact.chargeableVolumeCai)
    }
  }
  return {
    containerBatchCount: batchIds.size,
    packageCount,
    grossWeightKg: grossWeightMissing ? null : grossWeight.toFixed(2),
    volumeCai: volumeCaiMissing ? null : volumeCai.toFixed(2),
    chargeableVolumeCai: chargeableVolumeMissing ? null : chargeableVolumeCai.toFixed(2),
  }
}

export function buildShipmentReportContainerVolumeTrendPoints(
  buckets: readonly ShipmentReportBucket[],
  facts: readonly ShipmentReportContainerVolumeFact[],
  granularity: ShipmentReportGranularity,
): ShipmentReportContainerVolumePoint[] {
  const bucketsByKey = buildBucketLookup(buckets)
  const totals = new Map<string, {
    batchIds: Set<string>
    packageCount: number
    grossWeight: Prisma.Decimal
    grossWeightMissing: boolean
    volumeCai: Prisma.Decimal
    volumeCaiMissing: boolean
    chargeableVolumeCai: Prisma.Decimal
    chargeableVolumeMissing: boolean
  }>(buckets.map(bucket => [
    bucket.key,
    {
      batchIds: new Set<string>(),
      packageCount: 0,
      grossWeight: new Prisma.Decimal(0),
      grossWeightMissing: false,
      volumeCai: new Prisma.Decimal(0),
      volumeCaiMissing: false,
      chargeableVolumeCai: new Prisma.Decimal(0),
      chargeableVolumeMissing: false,
    },
  ]))
  for (const fact of facts) {
    const bucket = resolveBucketForDateKey(bucketsByKey, fact.loadingDate, granularity)
    if (bucket === undefined) {
      continue
    }
    const entry = totals.get(bucket.key)!
    entry.batchIds.add(fact.containerBatchId)
    entry.packageCount += fact.packageCount
    if (fact.grossWeightKg === null) {
      entry.grossWeightMissing = true
    }
    else {
      entry.grossWeight = entry.grossWeight.plus(fact.grossWeightKg)
    }
    if (fact.volumeCai === null) {
      entry.volumeCaiMissing = true
    }
    else {
      entry.volumeCai = entry.volumeCai.plus(fact.volumeCai)
    }
    if (fact.chargeableVolumeCai === null) {
      entry.chargeableVolumeMissing = true
    }
    else {
      entry.chargeableVolumeCai = entry.chargeableVolumeCai.plus(fact.chargeableVolumeCai)
    }
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      containerBatchCount: entry.batchIds.size,
      packageCount: entry.packageCount,
      grossWeightKg: entry.grossWeightMissing ? null : entry.grossWeight.toFixed(2),
      volumeCai: entry.volumeCaiMissing ? null : entry.volumeCai.toFixed(2),
      chargeableVolumeCai: entry.chargeableVolumeMissing ? null : entry.chargeableVolumeCai.toFixed(2),
    }
  })
}

export function buildShipmentReportStorageOverview(
  facts: readonly ShipmentReportStorageFact[],
  labels: ReadonlyMap<string, string>,
  limit: number = SHIPMENT_REPORT_RANKING_LIMIT,
): ShipmentReportStorageOverview {
  const merged = new Map<string, {
    locationScope: ShipmentStorageLocationScope
    warehouseValue: string
    snapshotLabel: string | null
    shipmentCount: number
    quantity: number
  }>()
  let totalShipmentCount = 0
  let totalQuantity = 0
  for (const fact of facts) {
    if (!STORAGE_ACTIVE_STATUSES.includes(fact.status)) {
      continue
    }
    totalShipmentCount += 1
    totalQuantity += fact.quantity
    const key = `${fact.locationScope}:${fact.warehouseValue}`
    const snapshotLabel = fact.warehouseLabel?.trim() || null
    const entry = merged.get(key) ?? {
      locationScope: fact.locationScope,
      warehouseValue: fact.warehouseValue,
      snapshotLabel: null,
      shipmentCount: 0,
      quantity: 0,
    }
    if (entry.snapshotLabel === null && snapshotLabel !== null) {
      entry.snapshotLabel = snapshotLabel
    }
    entry.shipmentCount += 1
    entry.quantity += fact.quantity
    merged.set(key, entry)
  }
  const rows = [...merged.entries()].map(([key, entry]) => ({
    key,
    locationScope: entry.locationScope,
    warehouseValue: entry.warehouseValue,
    warehouseLabel: entry.snapshotLabel ?? labels.get(key) ?? entry.warehouseValue,
    shipmentCount: entry.shipmentCount,
    quantity: entry.quantity,
  }))
  const compareCount = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.shipmentCount - left.shipmentCount
    || right.quantity - left.quantity
    || left.warehouseLabel.localeCompare(right.warehouseLabel)
    || left.key.localeCompare(right.key)
  const compareQuantity = (
    left: (typeof rows)[number],
    right: (typeof rows)[number],
  ): number => right.quantity - left.quantity
    || right.shipmentCount - left.shipmentCount
    || left.warehouseLabel.localeCompare(right.warehouseLabel)
    || left.key.localeCompare(right.key)
  return {
    totalShipmentCount,
    totalQuantity,
    items: selectUnionTop(
      rows,
      row => row.key,
      compareCount,
      compareQuantity,
      compareCount,
      limit,
    ).map(({
      locationScope,
      warehouseValue,
      warehouseLabel,
      shipmentCount,
      quantity,
    }) => ({
      locationScope,
      warehouseValue,
      warehouseLabel,
      shipmentCount,
      quantity,
    })),
  }
}

export function buildShipmentReportStorageTrendPoints(
  buckets: readonly ShipmentReportBucket[],
  facts: readonly ShipmentReportStorageFact[],
  granularity: ShipmentReportGranularity,
): ShipmentReportStorageTrendPoint[] {
  const bucketsByKey = buildBucketLookup(buckets)
  const totals = new Map<string, {
    releasedShipmentCount: number
    releasedQuantity: number
    claimedShipmentCount: number
    claimedQuantity: number
  }>(buckets.map(bucket => [
    bucket.key,
    {
      releasedShipmentCount: 0,
      releasedQuantity: 0,
      claimedShipmentCount: 0,
      claimedQuantity: 0,
    },
  ]))
  for (const fact of facts) {
    if (fact.status === 'VOIDED') {
      continue
    }
    const releaseDateKey = formatShanghaiDateKey(fact.createdAt)
    const releaseBucket = resolveBucketForDateKey(bucketsByKey, releaseDateKey, granularity)
    if (releaseBucket !== undefined) {
      const entry = totals.get(releaseBucket.key)!
      entry.releasedShipmentCount += 1
      entry.releasedQuantity += fact.quantity
    }
    if (fact.status === 'CLAIMED' && fact.claimedAt !== null) {
      const claimBucket = resolveBucketForDateKey(
        bucketsByKey,
        formatShanghaiDateKey(fact.claimedAt),
        granularity,
      )
      if (claimBucket !== undefined) {
        const entry = totals.get(claimBucket.key)!
        entry.claimedShipmentCount += 1
        entry.claimedQuantity += fact.quantity
      }
    }
  }
  return buckets.map((bucket) => {
    const entry = totals.get(bucket.key)!
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      ...entry,
    }
  })
}

interface DurationStats {
  readonly avgDays: string | null
  readonly p50Days: string | null
  readonly p90Days: string | null
  readonly sampleCount: number
}

function percentileMs(sortedMs: readonly number[], fraction: number): number {
  if (sortedMs.length === 1) {
    return sortedMs[0]
  }
  const rank = (sortedMs.length - 1) * fraction
  const lower = Math.floor(rank)
  const upper = Math.ceil(rank)
  const lowValue = sortedMs[lower]
  const highValue = sortedMs[upper]
  return lowValue + (highValue - lowValue) * (rank - lower)
}

function buildDurationStats(samplesMs: readonly number[]): DurationStats {
  if (samplesMs.length === 0) {
    return { avgDays: null, p50Days: null, p90Days: null, sampleCount: 0 }
  }
  const sorted = [...samplesMs].sort((left, right) => left - right)
  const total = sorted.reduce((sum, value) => sum + value, 0)
  return {
    avgDays: (total / sorted.length / MS_PER_DAY).toFixed(2),
    p50Days: (percentileMs(sorted, 0.5) / MS_PER_DAY).toFixed(2),
    p90Days: (percentileMs(sorted, 0.9) / MS_PER_DAY).toFixed(2),
    sampleCount: sorted.length,
  }
}

export function buildShipmentReportTimelinessTrendPoints(
  buckets: readonly ShipmentReportBucket[],
  facts: readonly ShipmentTimelineFact[],
  granularity: ShipmentReportGranularity,
): ShipmentReportTimelinessPoint[] {
  const bucketsByKey = buildBucketLookup(buckets)
  const samples = new Map<string, {
    shipToReceive: number[]
    receiveToDepart: number[]
    departToDeliver: number[]
  }>(buckets.map(bucket => [
    bucket.key,
    { shipToReceive: [], receiveToDepart: [], departToDeliver: [] },
  ]))

  function addSample(
    timestamp: Date,
    field: 'shipToReceive' | 'receiveToDepart' | 'departToDeliver',
    durationMs: number,
  ): void {
    const bucket = resolveBucketForDateKey(bucketsByKey, formatShanghaiDateKey(timestamp), granularity)
    if (bucket === undefined) {
      return
    }
    samples.get(bucket.key)![field].push(durationMs)
  }

  for (const fact of facts) {
    if (
      fact.shippedAt !== null
      && fact.warehouseReceivedAt !== null
      && fact.warehouseReceivedAt.getTime() >= fact.shippedAt.getTime()
    ) {
      addSample(
        fact.warehouseReceivedAt,
        'shipToReceive',
        fact.warehouseReceivedAt.getTime() - fact.shippedAt.getTime(),
      )
    }
    const departedAt = fact.loadedAt ?? fact.seaExpressDispatchedAt
    if (
      departedAt !== null
      && fact.warehouseReceivedAt !== null
      && departedAt.getTime() >= fact.warehouseReceivedAt.getTime()
    ) {
      addSample(
        departedAt,
        'receiveToDepart',
        departedAt.getTime() - fact.warehouseReceivedAt.getTime(),
      )
    }
    if (
      departedAt !== null
      && fact.deliveredAt !== null
      && fact.deliveredAt.getTime() >= departedAt.getTime()
    ) {
      addSample(
        fact.deliveredAt,
        'departToDeliver',
        fact.deliveredAt.getTime() - departedAt.getTime(),
      )
    }
  }

  return buckets.map((bucket) => {
    const entry = samples.get(bucket.key)!
    const shipToReceive = buildDurationStats(entry.shipToReceive)
    const receiveToDepart = buildDurationStats(entry.receiveToDepart)
    const departToDeliver = buildDurationStats(entry.departToDeliver)
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      shipToReceiveAvgDays: shipToReceive.avgDays,
      shipToReceiveP50Days: shipToReceive.p50Days,
      shipToReceiveP90Days: shipToReceive.p90Days,
      shipToReceiveSampleCount: shipToReceive.sampleCount,
      receiveToDepartAvgDays: receiveToDepart.avgDays,
      receiveToDepartP50Days: receiveToDepart.p50Days,
      receiveToDepartP90Days: receiveToDepart.p90Days,
      receiveToDepartSampleCount: receiveToDepart.sampleCount,
      departToDeliverAvgDays: departToDeliver.avgDays,
      departToDeliverP50Days: departToDeliver.p50Days,
      departToDeliverP90Days: departToDeliver.p90Days,
      departToDeliverSampleCount: departToDeliver.sampleCount,
    }
  })
}
