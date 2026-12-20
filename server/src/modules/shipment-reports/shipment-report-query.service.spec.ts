import type { DataScopeService } from '../access-control/data-scope.service'
import type { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { Prisma } from '../../generated/prisma/client'
import { ShipmentReportQueryService } from './shipment-report-query.service'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const OTHER_ID = '22222222-2222-4222-8222-222222222222'

function decimal(value: string) {
  return new Prisma.Decimal(value)
}

interface PartRowInput {
  id: string
  shippedAt: Date | null
  warehouseReceivedAt?: Date | null
  loadedAt?: Date | null
  seaExpressDispatchedAt?: Date | null
  deliveredAt?: Date | null
  seaExpressVendor?: 'SLH' | 'YOUJI' | null
  destinationWarehouseValue?: string | null
  ownerType?: 'SALES_ORDER' | 'STORAGE_POOL' | 'COMPANY'
  issuerUserId?: string | null
  loadingDate?: Date | null
  quantity?: number
}

function partRow(input: PartRowInput) {
  return {
    id: input.id,
    shippedAt: input.shippedAt,
    warehouseReceivedAt: input.warehouseReceivedAt ?? null,
    loadedAt: input.loadedAt ?? null,
    seaExpressDispatchedAt: input.seaExpressDispatchedAt ?? null,
    deliveredAt: input.deliveredAt ?? null,
    seaExpressVendor: input.seaExpressVendor ?? null,
    destinationWarehouseValue: input.destinationWarehouseValue ?? null,
    ownershipCurrent: {
      ownerType: input.ownerType ?? 'SALES_ORDER',
      ownerSalesOrder: {
        issuerUserId: input.issuerUserId === undefined ? ACTOR_ID : input.issuerUserId,
      },
    },
    items: [{ quantity: input.quantity ?? 1 }],
    containerLoadingItems: input.loadingDate === undefined || input.loadingDate === null
      ? []
      : [{ containerBatch: { loadingDate: input.loadingDate } }],
    loadGroupMemberships: [],
  }
}

function containerBatchRow(input: {
  id?: string
  loadingDate?: Date
  items: Array<{
    packageCount: number
    grossWeightKg?: string | null
    volumeCai?: string | null
    chargeableVolumeCai?: string | null
    issuerUserId?: string | null
    purchaseType?: 'SALES_LINKED' | 'STOCK'
    unbound?: boolean
  }>
}) {
  return {
    id: input.id ?? 'batch-1',
    loadingDate: input.loadingDate ?? new Date('2026-12-01T00:00:00.000Z'),
    items: input.items.map((item, index) => ({
      packageCount: item.packageCount,
      grossWeightKg: item.grossWeightKg === null ? null : decimal(item.grossWeightKg ?? '10.00'),
      volumeCai: item.volumeCai === null ? null : decimal(item.volumeCai ?? '1.00'),
      chargeableVolumeCai: item.chargeableVolumeCai === null
        ? null
        : decimal(item.chargeableVolumeCai ?? '2.00'),
      shipment: item.unbound === true
        ? null
        : {
            ownershipCurrent: {
              ownerSalesOrder: {
                issuerUserId: item.issuerUserId === undefined ? ACTOR_ID : item.issuerUserId,
              },
            },
            purchaseOrder: { purchaseType: item.purchaseType ?? 'SALES_LINKED' },
            itemIndex: index,
          },
    })),
  }
}

function storageRow(input: {
  id?: string
  status?: 'IN_STORAGE' | 'RESERVED' | 'CLAIMED' | 'VOIDED'
  locationScope?: 'MAINLAND' | 'OVERSEAS'
  warehouseValue?: string
  warehouseLabelSnapshot?: string | null
  originIssuerUserId?: string
  originPurchaseOrderId?: string
  quantity?: number
  createdAt?: Date
  claimedAt?: Date | null
}) {
  return {
    id: input.id ?? 'storage-1',
    status: input.status ?? 'IN_STORAGE',
    locationScope: input.locationScope ?? 'OVERSEAS',
    warehouseValue: input.warehouseValue ?? 'RF_TZ',
    warehouseLabelSnapshot: input.warehouseLabelSnapshot ?? null,
    originPurchaseOrderId: input.originPurchaseOrderId ?? 'po-1',
    originIssuerUserId: input.originIssuerUserId ?? ACTOR_ID,
    originAllocations: [{ purchaseOrderLineId: 'line-1', quantity: input.quantity ?? 2 }],
    createdAt: input.createdAt ?? new Date('2026-12-01T02:00:00.000Z'),
    claimedAt: input.claimedAt ?? null,
  }
}

function createFixture(scope: 'SELF' | 'ALL' = 'SELF') {
  const prisma: {
    $transaction: jest.Mock
    purchaseOrderPart: { findMany: jest.Mock }
    containerBatch: { findMany: jest.Mock }
    shipmentStorageRecord: { findMany: jest.Mock }
    purchaseOrder: { findMany: jest.Mock }
    user: { findFirst: jest.Mock; findMany: jest.Mock }
  } = {
    $transaction: jest.fn(async (callback: (transaction: unknown) => Promise<unknown>) => callback(prisma)),
    purchaseOrderPart: { findMany: jest.fn().mockResolvedValue([]) },
    containerBatch: { findMany: jest.fn().mockResolvedValue([]) },
    shipmentStorageRecord: { findMany: jest.fn().mockResolvedValue([]) },
    purchaseOrder: { findMany: jest.fn().mockResolvedValue([]) },
    user: {
      findFirst: jest.fn().mockResolvedValue(null),
      findMany: jest.fn().mockResolvedValue([]),
    },
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(scope),
  }
  const dictionaryLookup = {
    resolveStoredValues: jest.fn((input: {
      dictionaryCode: string
      values: readonly string[]
    }) => Promise.resolve(input.values.map(value => ({
      known: true,
      dictionaryCode: input.dictionaryCode,
      value,
      label: `${input.dictionaryCode}:${value}`,
      tone: 'DEFAULT',
      typeEnabled: true,
      itemEnabled: true,
      effectiveEnabled: true,
    })))),
  }
  return {
    service: new ShipmentReportQueryService(
      prisma as unknown as PrismaService,
      dictionaryLookup as unknown as DictionaryLookupService,
      dataScope as unknown as DataScopeService,
    ),
    prisma,
    dataScope,
    dictionaryLookup,
  }
}

describe('ShipmentReportQueryService overview', () => {
  it('keeps self scope and returns every shipment report block', async () => {
    const { service, prisma, dictionaryLookup } = createFixture('SELF')
    prisma.purchaseOrderPart.findMany.mockResolvedValue([
      partRow({
        id: 'fact-1',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-01T06:00:00.000Z'),
        loadedAt: new Date('2026-12-02T02:00:00.000Z'),
        loadingDate: new Date('2026-12-02T00:00:00.000Z'),
        deliveredAt: new Date('2026-12-03T02:00:00.000Z'),
        destinationWarehouseValue: 'WH_A',
        quantity: 2,
      }),
      partRow({
        id: 'fact-2',
        shippedAt: new Date('2026-12-02T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T06:00:00.000Z'),
        seaExpressDispatchedAt: new Date('2026-12-03T02:00:00.000Z'),
        seaExpressVendor: 'SLH',
        destinationWarehouseValue: 'WH_A',
        quantity: 3,
      }),
      // 发货早于范围起点但到仓在范围内：不计入 KPI cohort，但计入到仓事件趋势与时效样本。
      partRow({
        id: 'fact-outside',
        shippedAt: new Date('2026-11-30T15:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-01T02:00:00.000Z'),
        quantity: 4,
      }),
    ])
    prisma.containerBatch.findMany.mockResolvedValue([
      containerBatchRow({
        items: [
          { packageCount: 2, grossWeightKg: '10.00', volumeCai: '1.00', chargeableVolumeCai: '2.00' },
          // 他人明细在 SELF 下不得计入。
          { packageCount: 9, grossWeightKg: '99.00', volumeCai: '9.00', chargeableVolumeCai: '9.00', issuerUserId: OTHER_ID },
        ],
      }),
    ])
    prisma.shipmentStorageRecord.findMany.mockResolvedValue([
      storageRow({ id: 'storage-1', quantity: 2 }),
    ])
    prisma.user.findMany.mockResolvedValue([{ id: ACTOR_ID, displayName: '运营甲' }])

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-03',
      granularity: 'day',
    }, ACTOR_ID)

    expect(result.meta).toEqual({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-03',
      granularity: 'day',
      viewScope: 'SELF',
      canSelectIssuer: false,
      selectedIssuerUserId: ACTOR_ID,
      selectedIssuerName: '运营甲',
      includesStockPurchase: false,
      includesNonSalesOwned: false,
      effectiveStatuses: ['ACTIVE'],
      stageOrder: [
        'SHIPPED',
        'WAREHOUSE_RECEIVED',
        'CONTAINER_LOADED',
        'SEA_EXPRESS_DISPATCHED',
        'DELIVERED',
        'STORED',
      ],
      channelOrder: ['CONTAINER', 'SEA_EXPRESS_SLH', 'SEA_EXPRESS_YOUJI'],
      timeZone: 'Asia/Shanghai',
    })
    expect(result.kpis).toEqual({
      shippedShipmentCount: 2,
      shippedQuantity: 5,
      receivedShipmentCount: 2,
      receivedQuantity: 5,
      departedShipmentCount: 2,
      departedQuantity: 5,
      containerLoadedShipmentCount: 1,
      seaExpressShipmentCount: 1,
      deliveredShipmentCount: 1,
      deliveredQuantity: 2,
      averageDeliveryDays: '2.00',
      deliverySampleCount: 1,
    })
    expect(result.trend).toHaveLength(3)
    expect(result.trend[0]).toMatchObject({
      bucketStart: '2026-12-01',
      shippedCount: 1,
      shippedQuantity: 2,
      receivedCount: 2,
      receivedQuantity: 6,
      containerLoadedCount: 0,
      seaExpressCount: 0,
      deliveredCount: 0,
    })
    expect(result.trend[1]).toMatchObject({
      bucketStart: '2026-12-02',
      shippedCount: 1,
      shippedQuantity: 3,
      receivedCount: 1,
      receivedQuantity: 3,
      containerLoadedCount: 1,
      containerLoadedQuantity: 2,
      seaExpressCount: 0,
    })
    expect(result.trend[2]).toMatchObject({
      bucketStart: '2026-12-03',
      containerLoadedCount: 0,
      seaExpressCount: 1,
      seaExpressQuantity: 3,
      deliveredCount: 1,
      deliveredQuantity: 2,
    })
    expect(result.stageDistribution).toEqual([
      { stage: 'SHIPPED', shipmentCount: 0, quantity: 0 },
      { stage: 'WAREHOUSE_RECEIVED', shipmentCount: 0, quantity: 0 },
      { stage: 'CONTAINER_LOADED', shipmentCount: 0, quantity: 0 },
      { stage: 'SEA_EXPRESS_DISPATCHED', shipmentCount: 1, quantity: 3 },
      { stage: 'DELIVERED', shipmentCount: 1, quantity: 2 },
      { stage: 'STORED', shipmentCount: 0, quantity: 0 },
    ])
    expect(result.warehouseRanking).toEqual([
      {
        warehouseKey: 'VALUE:WH_A',
        warehouseValue: 'WH_A',
        warehouseLabel: 'mainland.warehouse:WH_A',
        known: true,
        shipmentCount: 2,
        quantity: 5,
      },
    ])
    expect(result.channelDistribution).toEqual([
      { channel: 'CONTAINER', shipmentCount: 1, quantity: 2 },
      { channel: 'SEA_EXPRESS_SLH', shipmentCount: 1, quantity: 3 },
      { channel: 'SEA_EXPRESS_YOUJI', shipmentCount: 0, quantity: 0 },
    ])
    expect(result.issuerRanking).toEqual([
      { userId: ACTOR_ID, displayName: '运营甲', shipmentCount: 2, quantity: 5 },
    ])
    expect(result.timelinessTrend).toHaveLength(3)
    expect(result.timelinessTrend[0]).toMatchObject({
      bucketStart: '2026-12-01',
      shipToReceiveSampleCount: 2,
      receiveToDepartSampleCount: 0,
    })
    expect(result.timelinessTrend[1]).toMatchObject({
      bucketStart: '2026-12-02',
      shipToReceiveSampleCount: 1,
      receiveToDepartSampleCount: 1,
      receiveToDepartAvgDays: '0.83',
    })
    expect(result.timelinessTrend[2]).toMatchObject({
      bucketStart: '2026-12-03',
      receiveToDepartSampleCount: 1,
      departToDeliverSampleCount: 1,
      departToDeliverAvgDays: '1.00',
    })
    expect(result.containerVolumeTrend[0]).toMatchObject({
      bucketStart: '2026-12-01',
      containerBatchCount: 1,
      packageCount: 2,
      grossWeightKg: '10.00',
      volumeCai: '1.00',
      chargeableVolumeCai: '2.00',
    })
    expect(result.containerVolumeSummary).toEqual({
      containerBatchCount: 1,
      packageCount: 2,
      grossWeightKg: '10.00',
      volumeCai: '1.00',
      chargeableVolumeCai: '2.00',
    })
    expect(result.containerVolumeTrend[1]).toMatchObject({
      bucketStart: '2026-12-02',
      containerBatchCount: 0,
      packageCount: 0,
    })
    expect(result.storageOverview).toMatchObject({
      totalShipmentCount: 1,
      totalQuantity: 2,
      items: [
        {
          locationScope: 'OVERSEAS',
          warehouseValue: 'RF_TZ',
          warehouseLabel: 'overseas.warehouse:RF_TZ',
          shipmentCount: 1,
          quantity: 2,
        },
      ],
    })
    expect(typeof result.storageOverview.asOf).toBe('string')
    expect(result.storageTrend[0]).toMatchObject({
      bucketStart: '2026-12-01',
      releasedShipmentCount: 1,
      releasedQuantity: 2,
      claimedShipmentCount: 0,
    })

    expect(dictionaryLookup.resolveStoredValues).toHaveBeenCalledWith({
      dictionaryCode: 'mainland.warehouse',
      values: ['WH_A'],
    })
    expect(dictionaryLookup.resolveStoredValues).toHaveBeenCalledWith({
      dictionaryCode: 'overseas.warehouse',
      values: ['RF_TZ'],
    })
    expect(prisma.user.findFirst).not.toHaveBeenCalled()
    const partFindCall = prisma.purchaseOrderPart.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(partFindCall[0].where).toEqual({
      status: 'ACTIVE',
      ownershipCurrent: { ownerSalesOrder: { is: { issuerUserId: ACTOR_ID } } },
    })
    const containerFindCall = prisma.containerBatch.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(containerFindCall[0].where).toEqual({
      loadingDate: {
        gte: new Date('2026-12-01T00:00:00.000Z'),
        lte: new Date('2026-12-03T00:00:00.000Z'),
      },
    })
    const storageFindCall = prisma.shipmentStorageRecord.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(storageFindCall[0].where).toEqual({
      status: { not: 'VOIDED' },
      originIssuerUserId: ACTOR_ID,
    })
  })

  it('rejects self-scope requests that try to filter by another issuer', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'FORBIDDEN',
      publicMessage: '运营人员只能查看本人货件数据',
    })
    expect(prisma.purchaseOrderPart.findMany).not.toHaveBeenCalled()
  })

  it('lets full-scope roles filter by an existing operations user across every block', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue({ id: OTHER_ID, displayName: '运营乙' })
    prisma.purchaseOrderPart.findMany.mockResolvedValue([
      partRow({
        id: 'other-fact',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        quantity: 2,
        issuerUserId: OTHER_ID,
        destinationWarehouseValue: 'WH_B',
      }),
    ])
    prisma.containerBatch.findMany.mockResolvedValue([
      containerBatchRow({
        items: [
          { packageCount: 5, issuerUserId: ACTOR_ID },
          { packageCount: 3, issuerUserId: OTHER_ID },
        ],
      }),
    ])
    prisma.shipmentStorageRecord.findMany.mockResolvedValue([
      storageRow({ id: 'other-storage', originIssuerUserId: OTHER_ID, quantity: 2 }),
    ])
    prisma.user.findMany.mockResolvedValue([
      { id: ACTOR_ID, displayName: '运营甲' },
      { id: OTHER_ID, displayName: '运营乙' },
    ])

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectIssuer: true,
      selectedIssuerUserId: OTHER_ID,
      selectedIssuerName: '运营乙',
      includesStockPurchase: true,
      includesNonSalesOwned: true,
    })
    expect(result.kpis.shippedShipmentCount).toBe(1)
    expect(result.containerVolumeTrend[0]).toMatchObject({
      containerBatchCount: 1,
      packageCount: 3,
    })
    expect(result.containerVolumeSummary).toMatchObject({
      containerBatchCount: 1,
      packageCount: 3,
    })
    expect(result.storageOverview.totalShipmentCount).toBe(1)

    expect(prisma.user.findFirst).toHaveBeenCalledWith({
      where: {
        id: OTHER_ID,
        roles: { some: { role: { code: 'operations_staff' } } },
      },
      select: { id: true, displayName: true },
    })
    const partFindCall = prisma.purchaseOrderPart.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(partFindCall[0].where).toEqual({
      status: 'ACTIVE',
      ownershipCurrent: { is: { ownerSalesOrder: { is: { issuerUserId: OTHER_ID } } } },
    })
    const storageFindCall = prisma.shipmentStorageRecord.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(storageFindCall[0].where).toEqual({
      status: { not: 'VOIDED' },
      originIssuerUserId: OTHER_ID,
    })
  })

  it('rejects a full-scope issuer filter when the user has no operations role', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue(null)

    await expect(service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '指定的运营人员不存在',
    })
    expect(prisma.purchaseOrderPart.findMany).not.toHaveBeenCalled()
  })

  it('applies purchase type filter to shipments, container items and storage origin orders', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findMany.mockResolvedValue([{ id: ACTOR_ID, displayName: '运营甲' }])
    prisma.purchaseOrderPart.findMany.mockResolvedValue([
      partRow({ id: 'stock-fact', shippedAt: new Date('2026-12-01T02:00:00.000Z'), issuerUserId: null, ownerType: 'COMPANY' }),
    ])
    prisma.containerBatch.findMany.mockResolvedValue([
      containerBatchRow({
        items: [
          { packageCount: 2, purchaseType: 'STOCK', issuerUserId: null },
          { packageCount: 9, purchaseType: 'SALES_LINKED', issuerUserId: ACTOR_ID },
          // 未绑定货件的孤行无法判断采购类型，带采购类型筛选时不计入。
          { packageCount: 7, unbound: true },
        ],
      }),
    ])
    prisma.shipmentStorageRecord.findMany.mockResolvedValue([
      storageRow({ id: 'stock-storage', originPurchaseOrderId: 'po-stock', originIssuerUserId: ACTOR_ID }),
      storageRow({ id: 'linked-storage', originPurchaseOrderId: 'po-linked', originIssuerUserId: ACTOR_ID, quantity: 5 }),
    ])
    prisma.purchaseOrder.findMany.mockResolvedValue([{ id: 'po-stock' }])

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      purchaseType: 'STOCK',
    }, ACTOR_ID)

    const partFindCall = prisma.purchaseOrderPart.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(partFindCall[0].where).toEqual({
      status: 'ACTIVE',
      purchaseOrder: { is: { purchaseType: 'STOCK' } },
    })
    expect(prisma.purchaseOrder.findMany).toHaveBeenCalledWith({
      where: { id: { in: ['po-stock', 'po-linked'] }, purchaseType: 'STOCK' },
      select: { id: true },
    })
    expect(result.containerVolumeTrend[0]).toMatchObject({
      containerBatchCount: 1,
      packageCount: 2,
    })
    expect(result.containerVolumeSummary).toMatchObject({
      containerBatchCount: 1,
      packageCount: 2,
    })
    expect(result.storageOverview.totalShipmentCount).toBe(1)
    expect(result.storageOverview.totalQuantity).toBe(2)
    // COMPANY 归属货件不进入运营排行。
    expect(result.issuerRanking).toEqual([])
  })

  it('returns issuer options only for full-scope roles', async () => {
    const selfFixture = createFixture('SELF')
    await expect(selfFixture.service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: false,
      items: [],
    })
    expect(selfFixture.prisma.user.findMany).not.toHaveBeenCalled()

    const allFixture = createFixture('ALL')
    allFixture.prisma.user.findMany.mockResolvedValue([
      { id: ACTOR_ID, displayName: '运营甲', status: 'ACTIVE' },
      { id: OTHER_ID, displayName: '运营乙', status: 'DISABLED' },
    ])
    await expect(allFixture.service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: true,
      items: [
        { userId: ACTOR_ID, displayName: '运营甲', status: 'ACTIVE' },
        { userId: OTHER_ID, displayName: '运营乙', status: 'DISABLED' },
      ],
    })
    expect(allFixture.prisma.user.findMany).toHaveBeenCalledWith({
      where: { roles: { some: { role: { code: 'operations_staff' } } } },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
  })

  it('rejects invalid date ranges with validation errors', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.overview({
      dateFrom: '2026-12-02',
      dateTo: '2026-12-01',
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '开始日期不能晚于结束日期',
    })
    expect(prisma.purchaseOrderPart.findMany).not.toHaveBeenCalled()
  })
})
