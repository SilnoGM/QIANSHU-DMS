import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { UserStatus } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { OPERATIONS_STAFF_ROLE_CODE } from '../access-control/data-scope'
import { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import { purchaseOrderPartScopeWhere } from '../purchase-orders/purchase-order-access'
import { readShipmentStorageAllocations } from '../shipment-storage/shipment-storage-allocation'
import {
  buildShipmentReportChannelDistribution,
  buildShipmentReportContainerVolumeSummary,
  buildShipmentReportContainerVolumeTrendPoints,
  buildShipmentReportIssuerRanking,
  buildShipmentReportKpis,
  buildShipmentReportStageDistribution,
  buildShipmentReportStorageOverview,
  buildShipmentReportStorageTrendPoints,
  buildShipmentReportTimelinessTrendPoints,
  buildShipmentReportTrendPoints,
  buildShipmentReportWarehouseRanking,
  enumerateShipmentReportBuckets,
  resolveShipmentReportDateRange,
  resolveShanghaiReportRangeUtc,
  ShipmentReportValidationError,
  SHIPMENT_REPORT_CHANNEL_ORDER,
  SHIPMENT_REPORT_EFFECTIVE_STATUSES,
  SHIPMENT_REPORT_STAGE_ORDER,
  SHIPMENT_REPORT_TIME_ZONE,
  type ShipmentReportChannelDistributionItem,
  type ShipmentReportChannel,
  type ShipmentReportContainerVolumeFact,
  type ShipmentReportContainerVolumePoint,
  type ShipmentReportContainerVolumeSummary,
  type ShipmentReportGranularity,
  type ShipmentReportIssuerRankingItem,
  type ShipmentReportKpis,
  type ShipmentReportStage,
  type ShipmentReportStageDistributionItem,
  type ShipmentReportStorageFact,
  type ShipmentReportStorageOverview,
  type ShipmentReportStorageTrendPoint,
  type ShipmentReportTimelinessPoint,
  type ShipmentReportTrendPoint,
  type ShipmentReportWarehouseLabel,
  type ShipmentReportWarehouseRankingItem,
  type ShipmentTimelineFact,
} from './shipment-report.logic'

export interface ShipmentReportOverviewInput {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity?: ShipmentReportGranularity
  readonly purchaseType?: 'SALES_LINKED' | 'STOCK'
  readonly issuerUserId?: string
}

export interface ShipmentReportIssuerOptions {
  readonly canSelectIssuer: boolean
  readonly items: readonly {
    readonly userId: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

export interface ShipmentReportOverview {
  readonly meta: {
    readonly dateFrom: string
    readonly dateTo: string
    readonly granularity: ShipmentReportGranularity
    readonly viewScope: 'ALL' | 'SELF'
    readonly canSelectIssuer: boolean
    readonly selectedIssuerUserId: string | null
    readonly selectedIssuerName: string | null
    readonly includesStockPurchase: boolean
    readonly includesNonSalesOwned: boolean
    readonly effectiveStatuses: readonly string[]
    readonly stageOrder: readonly ShipmentReportStage[]
    readonly channelOrder: readonly ShipmentReportChannel[]
    readonly timeZone: typeof SHIPMENT_REPORT_TIME_ZONE
  }
  readonly kpis: ShipmentReportKpis
  readonly trend: readonly ShipmentReportTrendPoint[]
  readonly stageDistribution: readonly ShipmentReportStageDistributionItem[]
  readonly warehouseRanking: readonly ShipmentReportWarehouseRankingItem[]
  readonly channelDistribution: readonly ShipmentReportChannelDistributionItem[]
  readonly issuerRanking: readonly ShipmentReportIssuerRankingItem[]
  readonly containerVolumeTrend: readonly ShipmentReportContainerVolumePoint[]
  readonly containerVolumeSummary: ShipmentReportContainerVolumeSummary
  readonly storageOverview: ShipmentReportStorageOverview & { readonly asOf: string }
  readonly storageTrend: readonly ShipmentReportStorageTrendPoint[]
  readonly timelinessTrend: readonly ShipmentReportTimelinessPoint[]
}

const CONTAINER_LOADING_DATE_SELECT = {
  containerBatch: { select: { loadingDate: true } },
} as const

const SHIPMENT_FACT_SELECT = {
  id: true,
  shippedAt: true,
  warehouseReceivedAt: true,
  loadedAt: true,
  seaExpressDispatchedAt: true,
  deliveredAt: true,
  seaExpressVendor: true,
  destinationWarehouseValue: true,
  ownershipCurrent: { select: {
    ownerType: true,
    ownerSalesOrder: { select: { issuerUserId: true } },
  } },
  items: { select: { quantity: true } },
  containerLoadingItems: {
    orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
    take: 1,
    select: CONTAINER_LOADING_DATE_SELECT,
  },
  // 同票合并组成员没有自己的装柜行，柜次日期从组主货件解析，与货件列表保持一致。
  loadGroupMemberships: {
    where: { active: true, group: { status: 'ACTIVE' } },
    take: 1,
    select: {
      group: {
        select: {
          primaryShipment: {
            select: {
              containerLoadingItems: {
                orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
                take: 1,
                select: CONTAINER_LOADING_DATE_SELECT,
              },
            },
          },
        },
      },
    },
  },
} as const satisfies Prisma.PurchaseOrderPartSelect

const CONTAINER_BATCH_SELECT = {
  id: true,
  loadingDate: true,
  items: {
    select: {
      packageCount: true,
      grossWeightKg: true,
      volumeCai: true,
      chargeableVolumeCai: true,
      shipment: {
        select: {
          ownershipCurrent: { select: { ownerSalesOrder: { select: { issuerUserId: true } } } },
          purchaseOrder: { select: { purchaseType: true } },
        },
      },
    },
  },
} as const satisfies Prisma.ContainerBatchSelect

const STORAGE_RECORD_SELECT = {
  id: true,
  status: true,
  locationScope: true,
  warehouseValue: true,
  warehouseLabelSnapshot: true,
  originPurchaseOrderId: true,
  originAllocations: true,
  createdAt: true,
  claimedAt: true,
} as const satisfies Prisma.ShipmentStorageRecordSelect

type ShipmentFactRow = Prisma.PurchaseOrderPartGetPayload<{ select: typeof SHIPMENT_FACT_SELECT }>
type StorageRecordRow = Prisma.ShipmentStorageRecordGetPayload<{ select: typeof STORAGE_RECORD_SELECT }>

function mapShipmentFact(row: ShipmentFactRow): ShipmentTimelineFact {
  const ownLoadingDate = row.containerLoadingItems[0]?.containerBatch.loadingDate
  const groupLoadingDate = row.loadGroupMemberships[0]
    ?.group.primaryShipment.containerLoadingItems[0]?.containerBatch.loadingDate
  const loadingDate = ownLoadingDate ?? groupLoadingDate
  return {
    id: row.id,
    shippedAt: row.shippedAt,
    warehouseReceivedAt: row.warehouseReceivedAt,
    loadedAt: row.loadedAt,
    seaExpressDispatchedAt: row.seaExpressDispatchedAt,
    deliveredAt: row.deliveredAt,
    seaExpressVendor: row.seaExpressVendor,
    destinationWarehouseValue: row.destinationWarehouseValue,
    ownerType: row.ownershipCurrent?.ownerType ?? null,
    issuerUserId: row.ownershipCurrent?.ownerSalesOrder?.issuerUserId ?? null,
    containerLoadingDate: loadingDate === undefined || loadingDate === null
      ? null
      : loadingDate.toISOString().slice(0, 10),
    quantity: row.items.reduce((sum, item) => sum + item.quantity, 0),
  }
}

function mapStorageFact(row: StorageRecordRow): ShipmentReportStorageFact {
  return {
    id: row.id,
    status: row.status,
    locationScope: row.locationScope,
    warehouseValue: row.warehouseValue,
    warehouseLabel: row.warehouseLabelSnapshot,
    quantity: readShipmentStorageAllocations(row.originAllocations)
      .reduce((sum, allocation) => sum + allocation.quantity, 0),
    createdAt: row.createdAt,
    claimedAt: row.claimedAt,
  }
}

@Injectable()
export class ShipmentReportQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dictionaryLookup: DictionaryLookupService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  async issuerOptions(actorUserId: string): Promise<ShipmentReportIssuerOptions> {
    const scope = await this.dataScope.resolve(actorUserId)
    if (scope === 'SELF') {
      return { canSelectIssuer: false, items: [] }
    }
    const users = await this.prisma.user.findMany({
      where: {
        roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
      },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
    return {
      canSelectIssuer: true,
      items: users.map(user => ({
        userId: user.id,
        displayName: user.displayName,
        status: user.status,
      })),
    }
  }

  async overview(
    input: ShipmentReportOverviewInput,
    actorUserId: string,
  ): Promise<ShipmentReportOverview> {
    let range: ReturnType<typeof resolveShipmentReportDateRange>
    try {
      range = resolveShipmentReportDateRange(input.dateFrom, input.dateTo)
    }
    catch (error) {
      if (error instanceof ShipmentReportValidationError) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          error.message,
        )
      }
      throw error
    }
    const granularity = input.granularity ?? 'day'
    const scope = await this.dataScope.resolve(actorUserId)

    let selectedIssuer: { id: string; displayName: string } | null = null
    let effectiveIssuerUserId: string | null
    if (scope === 'SELF') {
      if (input.issuerUserId !== undefined && input.issuerUserId !== actorUserId) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          'FORBIDDEN',
          '运营人员只能查看本人货件数据',
        )
      }
      effectiveIssuerUserId = actorUserId
    }
    else if (input.issuerUserId !== undefined) {
      selectedIssuer = await this.prisma.user.findFirst({
        where: {
          id: input.issuerUserId,
          roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
        },
        select: { id: true, displayName: true },
      })
      if (selectedIssuer === null) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          '指定的运营人员不存在',
          { issuerUserId: ['指定的运营人员不存在'] },
        )
      }
      effectiveIssuerUserId = selectedIssuer.id
    }
    else {
      effectiveIssuerUserId = null
    }

    const scopeWhere = scope === 'SELF'
      ? purchaseOrderPartScopeWhere(scope, actorUserId)
      : effectiveIssuerUserId === null
        ? null
        : { ownershipCurrent: { is: { ownerSalesOrder: { is: { issuerUserId: effectiveIssuerUserId } } } } } satisfies Prisma.PurchaseOrderPartWhereInput
    const filters: Prisma.PurchaseOrderPartWhereInput[] = []
    if (scopeWhere !== null) filters.push(scopeWhere)
    if (input.purchaseType !== undefined) {
      filters.push({ purchaseOrder: { is: { purchaseType: input.purchaseType } } })
    }
    const baseWhere: Prisma.PurchaseOrderPartWhereInput = {
      status: 'ACTIVE',
      ...(filters.length === 1 ? filters[0] : {}),
      ...(filters.length > 1 ? { AND: filters } : {}),
    }

    const periodBoundary = resolveShanghaiReportRangeUtc(input.dateFrom, input.dateTo)
    const buckets = enumerateShipmentReportBuckets(input.dateFrom, input.dateTo, granularity)

    const { factRows, containerBatchRows, storageRows } = await this.prisma.$transaction(async (transaction) => {
      // 交互式事务只持有一条连接，顺序执行避免同连接并发查询的驱动弃用告警。
      const partRows = await transaction.purchaseOrderPart.findMany({
        where: baseWhere,
        select: SHIPMENT_FACT_SELECT,
      })
      const containerRows = await transaction.containerBatch.findMany({
        where: { loadingDate: { gte: range.startDate, lte: range.endDate } },
        select: CONTAINER_BATCH_SELECT,
      })
      const rawStorageRows = await transaction.shipmentStorageRecord.findMany({
        where: {
          status: { not: 'VOIDED' },
          ...(effectiveIssuerUserId === null ? {} : { originIssuerUserId: effectiveIssuerUserId }),
        },
        select: STORAGE_RECORD_SELECT,
      })
      let filteredStorageRows = rawStorageRows
      if (input.purchaseType !== undefined && rawStorageRows.length > 0) {
        const originPurchaseOrderIds = [...new Set(rawStorageRows.map(row => row.originPurchaseOrderId))]
        const matchingOrders = await transaction.purchaseOrder.findMany({
          where: { id: { in: originPurchaseOrderIds }, purchaseType: input.purchaseType },
          select: { id: true },
        })
        const allowedIds = new Set(matchingOrders.map(row => row.id))
        filteredStorageRows = rawStorageRows.filter(row => allowedIds.has(row.originPurchaseOrderId))
      }
      return {
        factRows: partRows,
        containerBatchRows: containerRows,
        storageRows: filteredStorageRows,
      }
    }, {
      isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead,
      timeout: 15_000,
    })

    const facts = factRows.map(mapShipmentFact)
    const cohortFacts = facts.filter(fact =>
      fact.shippedAt !== null
      && fact.shippedAt.getTime() >= periodBoundary.start.getTime()
      && fact.shippedAt.getTime() < periodBoundary.endExclusive.getTime())

    const warehouseValues = [...new Set(cohortFacts.flatMap(fact =>
      fact.destinationWarehouseValue === null ? [] : [fact.destinationWarehouseValue]))]
    const warehouseResolutions = warehouseValues.length === 0
      ? []
      : await this.dictionaryLookup.resolveStoredValues({
          dictionaryCode: 'mainland.warehouse',
          values: warehouseValues,
        })
    const warehouseLabels = new Map<string, ShipmentReportWarehouseLabel>()
    warehouseValues.forEach((value, index) => {
      const resolution = warehouseResolutions[index]
      warehouseLabels.set(value, resolution === undefined
        ? { label: value, known: false }
        : { label: resolution.known ? resolution.label : value, known: resolution.known })
    })

    const storageLabels = new Map<string, string>()
    const missingLabelRows = storageRows.filter(row => (row.warehouseLabelSnapshot?.trim() ?? '') === '')
    for (const locationScope of ['MAINLAND', 'OVERSEAS'] as const) {
      const values = [...new Set(missingLabelRows
        .filter(row => row.locationScope === locationScope)
        .map(row => row.warehouseValue))]
      if (values.length === 0) {
        continue
      }
      const dictionaryCode = locationScope === 'MAINLAND' ? 'mainland.warehouse' : 'overseas.warehouse'
      const resolutions = await this.dictionaryLookup.resolveStoredValues({
        dictionaryCode,
        values,
      })
      values.forEach((value, index) => {
        const resolution = resolutions[index]
        if (resolution?.known === true) {
          storageLabels.set(`${locationScope}:${value}`, resolution.label)
        }
      })
    }

    const issuerIds = new Set<string>()
    for (const fact of cohortFacts) {
      if (fact.issuerUserId !== null) issuerIds.add(fact.issuerUserId)
    }
    if (effectiveIssuerUserId !== null) issuerIds.add(effectiveIssuerUserId)
    if (selectedIssuer !== null) issuerIds.add(selectedIssuer.id)
    const users = issuerIds.size === 0
      ? []
      : await this.prisma.user.findMany({
          where: { id: { in: [...issuerIds] } },
          select: { id: true, displayName: true },
        })
    const displayNameById = new Map(users.map(user => [user.id, user.displayName]))
    const selectedIssuerName = selectedIssuer?.displayName
      ?? (scope === 'SELF' ? displayNameById.get(actorUserId) ?? null : null)

    const containerFacts: ShipmentReportContainerVolumeFact[] = []
    for (const batch of containerBatchRows) {
      const loadingDate = batch.loadingDate.toISOString().slice(0, 10)
      for (const item of batch.items) {
        if (
          effectiveIssuerUserId !== null
          && item.shipment?.ownershipCurrent?.ownerSalesOrder?.issuerUserId !== effectiveIssuerUserId
        ) {
          continue
        }
        if (
          input.purchaseType !== undefined
          && item.shipment?.purchaseOrder.purchaseType !== input.purchaseType
        ) {
          continue
        }
        containerFacts.push({
          containerBatchId: batch.id,
          loadingDate,
          packageCount: item.packageCount,
          grossWeightKg: item.grossWeightKg?.toFixed(2) ?? null,
          volumeCai: item.volumeCai?.toFixed(2) ?? null,
          chargeableVolumeCai: item.chargeableVolumeCai?.toFixed(2) ?? null,
        })
      }
    }

    const storageFacts = storageRows.map(mapStorageFact)
    const storageOverview = buildShipmentReportStorageOverview(storageFacts, storageLabels)

    return {
      meta: {
        dateFrom: input.dateFrom,
        dateTo: input.dateTo,
        granularity,
        viewScope: scope,
        canSelectIssuer: scope === 'ALL',
        selectedIssuerUserId: effectiveIssuerUserId,
        selectedIssuerName,
        includesStockPurchase: scope === 'ALL',
        includesNonSalesOwned: scope === 'ALL',
        effectiveStatuses: [...SHIPMENT_REPORT_EFFECTIVE_STATUSES],
        stageOrder: [...SHIPMENT_REPORT_STAGE_ORDER],
        channelOrder: [...SHIPMENT_REPORT_CHANNEL_ORDER],
        timeZone: SHIPMENT_REPORT_TIME_ZONE,
      },
      kpis: buildShipmentReportKpis(cohortFacts),
      trend: buildShipmentReportTrendPoints(buckets, facts, granularity),
      stageDistribution: buildShipmentReportStageDistribution(cohortFacts),
      warehouseRanking: buildShipmentReportWarehouseRanking(cohortFacts, warehouseLabels),
      channelDistribution: buildShipmentReportChannelDistribution(facts, input.dateFrom, input.dateTo),
      issuerRanking: buildShipmentReportIssuerRanking(cohortFacts, displayNameById),
      containerVolumeTrend: buildShipmentReportContainerVolumeTrendPoints(
        buckets,
        containerFacts,
        granularity,
      ),
      containerVolumeSummary: buildShipmentReportContainerVolumeSummary(containerFacts),
      storageOverview: {
        asOf: new Date().toISOString(),
        ...storageOverview,
      },
      storageTrend: buildShipmentReportStorageTrendPoints(buckets, storageFacts, granularity),
      timelinessTrend: buildShipmentReportTimelinessTrendPoints(buckets, facts, granularity),
    }
  }
}
