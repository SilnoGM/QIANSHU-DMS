import type { DataScopeService } from '../access-control/data-scope.service'
import type { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { Prisma } from '../../generated/prisma/client'
import { PurchaseReportQueryService } from './purchase-report-query.service'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const OTHER_ID = '22222222-2222-4222-8222-222222222222'
const PRODUCT_ID = '33333333-3333-4333-8333-333333333333'
const SUPPLIER_RESOLUTION = {
  known: true,
  dictionaryCode: 'service_provider.supplier',
  value: 'SUP_A',
  label: '供应商甲',
  tone: 'DEFAULT',
  typeEnabled: true,
  itemEnabled: true,
  effectiveEnabled: true,
}

function decimal(value: string) {
  return new Prisma.Decimal(value)
}

function createFixture(scope: 'SELF' | 'ALL' = 'SELF') {
  const prisma: {
    $transaction: jest.Mock
    purchaseOrder: { aggregate: jest.Mock; groupBy: jest.Mock }
    purchaseOrderLine: { groupBy: jest.Mock }
    purchaseOrderPayment: { aggregate: jest.Mock; findMany: jest.Mock }
    purchaseOrderStatusHistory: { findMany: jest.Mock }
    purchaseOrderPart: { findMany: jest.Mock }
    user: { findFirst: jest.Mock; findMany: jest.Mock }
    product: { findMany: jest.Mock }
  } = {
    $transaction: jest.fn(async (callback: (transaction: unknown) => Promise<unknown>) => callback(prisma)),
    purchaseOrder: {
      aggregate: jest.fn(),
      groupBy: jest.fn(),
    },
    purchaseOrderLine: {
      groupBy: jest.fn(),
    },
    purchaseOrderPayment: {
      aggregate: jest.fn(),
      findMany: jest.fn(),
    },
    purchaseOrderStatusHistory: {
      findMany: jest.fn().mockResolvedValue([]),
    },
    purchaseOrderPart: {
      findMany: jest.fn().mockResolvedValue([]),
    },
    user: {
      findFirst: jest.fn(),
      findMany: jest.fn(),
    },
    product: {
      findMany: jest.fn().mockResolvedValue([]),
    },
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(scope),
  }
  const dictionaryLookup = {
    resolveStoredValues: jest.fn().mockResolvedValue([]),
  }
  return {
    service: new PurchaseReportQueryService(
      prisma as unknown as PrismaService,
      dictionaryLookup as unknown as DictionaryLookupService,
      dataScope as unknown as DataScopeService,
    ),
    prisma,
    dataScope,
    dictionaryLookup,
  }
}

function mockOverviewDefaults(
  prisma: ReturnType<typeof createFixture>['prisma'],
  buyerUserId = ACTOR_ID,
) {
  prisma.$transaction.mockImplementation(async (callback: (transaction: unknown) => Promise<unknown>) =>
    callback(prisma))
  prisma.purchaseOrder.aggregate.mockResolvedValue({
    _sum: { purchaseTotalAmount: decimal('300.00') },
    _count: { _all: 2 },
  })
  prisma.purchaseOrder.groupBy.mockImplementation((args: {
    by?: string[]
  }) => {
    const fields = args.by ?? []
    if (fields.includes('orderDate')) {
      return Promise.resolve([
        {
          orderDate: new Date('2026-12-01T00:00:00.000Z'),
          _sum: { purchaseTotalAmount: decimal('100.00') },
          _count: { _all: 1 },
        },
        {
          orderDate: new Date('2026-12-02T00:00:00.000Z'),
          _sum: { purchaseTotalAmount: decimal('200.00') },
          _count: { _all: 1 },
        },
      ])
    }
    if (fields.includes('supplierValue')) {
      return Promise.resolve([
        {
          supplierValue: 'SUP_A',
          customSupplierName: null,
          _sum: { purchaseTotalAmount: decimal('200.00') },
          _count: { _all: 1 },
        },
        {
          supplierValue: null,
          customSupplierName: '同名供应商',
          _sum: { purchaseTotalAmount: decimal('100.00') },
          _count: { _all: 1 },
        },
      ])
    }
    if (fields.includes('createdByUserId')) {
      return Promise.resolve([
        {
          createdByUserId: buyerUserId,
          _sum: { purchaseTotalAmount: decimal('300.00') },
          _count: { _all: 2 },
        },
      ])
    }
    if (fields.includes('fulfillmentStatus')) {
      return Promise.resolve([
        {
          fulfillmentStatus: 'PREPARING',
          _sum: { purchaseTotalAmount: decimal('100.00') },
          _count: { _all: 1 },
        },
        {
          fulfillmentStatus: 'SIGNED',
          _sum: { purchaseTotalAmount: decimal('200.00') },
          _count: { _all: 1 },
        },
      ])
    }
    return Promise.resolve([])
  })
  prisma.purchaseOrderLine.groupBy.mockResolvedValue([
    {
      purchaseOrderId: 'po-1',
      productId: PRODUCT_ID,
      productNameSnapshot: '设备A',
      _sum: { lineTotalAmount: decimal('100.00'), quantity: 2 },
    },
    {
      purchaseOrderId: 'po-2',
      productId: PRODUCT_ID,
      productNameSnapshot: '设备A',
      _sum: { lineTotalAmount: decimal('200.00'), quantity: 3 },
    },
    {
      purchaseOrderId: 'po-1',
      productId: null,
      productNameSnapshot: '定制件',
      _sum: { lineTotalAmount: decimal('50.00'), quantity: 1 },
    },
  ])
  prisma.purchaseOrderPayment.aggregate.mockResolvedValue({
    _sum: { amount: decimal('120.00') },
  })
  prisma.purchaseOrderPayment.findMany.mockResolvedValue([
    {
      amount: decimal('100.00'),
      paidAt: new Date('2026-11-30T16:00:00.000Z'),
      paymentType: 'DEPOSIT',
    },
    {
      amount: decimal('20.00'),
      paidAt: new Date('2026-12-01T16:00:00.000Z'),
      paymentType: 'BALANCE',
    },
  ])
  prisma.purchaseOrderStatusHistory.findMany.mockResolvedValue([
    {
      purchaseOrderId: 'po-1',
      dimension: 'FULFILLMENT',
      toStatus: 'SHIPPED',
      changedAt: new Date('2026-12-02T01:00:00.000Z'),
      purchaseOrder: {
        supplierValue: 'SUP_A',
        orderDate: new Date('2026-12-01T00:00:00.000Z'),
        orderStatus: 'COMPLETED',
      },
    },
    {
      purchaseOrderId: 'po-1',
      dimension: 'ORDER',
      toStatus: 'COMPLETED',
      changedAt: new Date('2026-12-03T01:00:00.000Z'),
      purchaseOrder: {
        supplierValue: 'SUP_A',
        orderDate: new Date('2026-12-01T00:00:00.000Z'),
        orderStatus: 'COMPLETED',
      },
    },
  ])
  prisma.purchaseOrderPart.findMany.mockResolvedValue([
    {
      purchaseOrderId: 'po-1',
      shippedAt: new Date('2026-12-01T02:00:00.000Z'),
      warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
      purchaseOrder: { supplierValue: 'SUP_A' },
    },
  ])
  prisma.user.findMany.mockResolvedValue([
    { id: buyerUserId, displayName: '采购甲', status: 'ACTIVE' },
  ])
}

describe('PurchaseReportQueryService overview', () => {
  it('keeps self scope, effective purchase statuses and returns every report block', async () => {
    const { service, prisma, dictionaryLookup } = createFixture('SELF')
    mockOverviewDefaults(prisma, ACTOR_ID)
    dictionaryLookup.resolveStoredValues.mockResolvedValue([SUPPLIER_RESOLUTION])

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
    }, ACTOR_ID)

    expect(result.meta).toEqual({
      currencyCode: 'CNY',
      purchaseStatuses: ['CONFIRMED', 'COMPLETED'],
      fulfillmentStatuses: ['PREPARING', 'PARTIALLY_SHIPPED', 'SHIPPED', 'SIGNED'],
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      viewScope: 'SELF',
      canSelectBuyer: false,
      selectedBuyerUserId: null,
      selectedBuyerName: null,
      includesStockPurchase: false,
      timeZone: 'Asia/Shanghai',
    })
    expect(result.kpis).toEqual({
      purchaseAmount: '300.00',
      orderCount: 2,
      averageOrderAmount: '150.00',
      paidAmount: '120.00',
      outstandingAmount: '180.00',
    })
    expect(result.trend).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        purchaseAmount: '100.00',
        orderCount: 1,
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        purchaseAmount: '200.00',
        orderCount: 1,
      },
    ])
    expect(result.supplierRanking).toEqual([
      {
        supplierKey: 'DICTIONARY:SUP_A',
        supplierSource: 'DICTIONARY',
        supplierName: '供应商甲',
        purchaseAmount: '200.00',
        orderCount: 1,
      },
      {
        supplierKey: 'CUSTOM:同名供应商',
        supplierSource: 'CUSTOM',
        supplierName: '同名供应商',
        purchaseAmount: '100.00',
        orderCount: 1,
      },
    ])
    expect(result.productRanking).toEqual([
      {
        productId: PRODUCT_ID,
        productName: '设备A',
        purchaseAmount: '300.00',
        quantity: 5,
        orderCount: 2,
      },
      {
        productId: null,
        productName: '定制件',
        purchaseAmount: '50.00',
        quantity: 1,
        orderCount: 1,
      },
    ])
    expect(result.buyerRanking).toEqual([
      {
        userId: ACTOR_ID,
        displayName: '采购甲',
        purchaseAmount: '300.00',
        orderCount: 2,
      },
    ])
    expect(result.supplierDeliveryMetrics).toEqual([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '1.00',
        sampleCount: 1,
      },
    ])
    expect(result.supplierCompletionMetrics).toEqual([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '2.00',
        sampleCount: 1,
      },
    ])
    expect(result.supplierTransitMetrics).toEqual([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '1.00',
        sampleCount: 1,
      },
    ])
    expect(result.fulfillmentStatusDistribution).toEqual([
      { status: 'PREPARING', purchaseAmount: '100.00', orderCount: 1 },
      { status: 'PARTIALLY_SHIPPED', purchaseAmount: '0.00', orderCount: 0 },
      { status: 'SHIPPED', purchaseAmount: '0.00', orderCount: 0 },
      { status: 'SIGNED', purchaseAmount: '200.00', orderCount: 1 },
    ])
    expect(result.paymentTrend).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        depositAmount: '100.00',
        balanceAmount: '0.00',
        otherAmount: '0.00',
        totalAmount: '100.00',
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        depositAmount: '0.00',
        balanceAmount: '20.00',
        otherAmount: '0.00',
        totalAmount: '20.00',
      },
    ])

    expect(dictionaryLookup.resolveStoredValues).toHaveBeenCalledWith({
      dictionaryCode: 'service_provider.supplier',
      values: ['SUP_A'],
    })
    expect(prisma.user.findFirst).not.toHaveBeenCalled()
    const orderAggregateCall = prisma.purchaseOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where).toEqual({
      orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
      salesOrder: { is: { issuerUserId: ACTOR_ID } },
      orderDate: {
        gte: new Date('2026-12-01T00:00:00.000Z'),
        lte: new Date('2026-12-02T00:00:00.000Z'),
      },
    })

    const paymentFindCall = prisma.purchaseOrderPayment.findMany.mock.calls[0] as [{
      where: {
        voidedAt: unknown
        paidAt: { gte: Date; lt: Date }
        purchaseOrder: { is: Record<string, unknown> }
      }
    }]
    expect(paymentFindCall[0].where.voidedAt).toBeNull()
    expect(paymentFindCall[0].where.paidAt).toEqual({
      gte: new Date('2026-11-30T16:00:00.000Z'),
      lt: new Date('2026-12-02T16:00:00.000Z'),
    })
    expect(paymentFindCall[0].where.purchaseOrder.is).toEqual({
      orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
      salesOrder: { is: { issuerUserId: ACTOR_ID } },
    })

    const productGroupCall = prisma.purchaseOrderLine.groupBy.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(productGroupCall[0].where).toEqual({
      purchaseOrder: {
        is: {
          orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
          salesOrder: { is: { issuerUserId: ACTOR_ID } },
          orderDate: {
            gte: new Date('2026-12-01T00:00:00.000Z'),
            lte: new Date('2026-12-02T00:00:00.000Z'),
          },
        },
      },
    })

    const statusHistoryCall = prisma.purchaseOrderStatusHistory.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(statusHistoryCall[0].where).toEqual({
      purchaseOrder: {
        is: {
          orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
          salesOrder: { is: { issuerUserId: ACTOR_ID } },
          orderDate: {
            gte: new Date('2026-12-01T00:00:00.000Z'),
            lte: new Date('2026-12-02T00:00:00.000Z'),
          },
          supplierValue: { not: null },
        },
      },
      OR: [
        { dimension: 'FULFILLMENT', toStatus: 'SHIPPED' },
        { dimension: 'ORDER', toStatus: 'COMPLETED' },
      ],
    })
    const partCall = prisma.purchaseOrderPart.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(partCall[0].where).toEqual({
      status: 'ACTIVE',
      purchaseOrder: {
        is: {
          orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
          salesOrder: { is: { issuerUserId: ACTOR_ID } },
          orderDate: {
            gte: new Date('2026-12-01T00:00:00.000Z'),
            lte: new Date('2026-12-02T00:00:00.000Z'),
          },
          supplierValue: { not: null },
        },
      },
    })
  })

  it('按最新完成事件与完整入仓货件计算字典供应商时长，忽略临时供应商与未入仓单', async () => {
    const { service, prisma, dictionaryLookup } = createFixture('ALL')
    mockOverviewDefaults(prisma, ACTOR_ID)
    const orderA = {
      supplierValue: 'SUP_A',
      orderDate: new Date('2026-12-01T00:00:00.000Z'),
      orderStatus: 'COMPLETED',
    }
    const orderB = {
      supplierValue: 'SUP_B',
      orderDate: new Date('2026-12-01T00:00:00.000Z'),
      orderStatus: 'CONFIRMED',
    }
    prisma.purchaseOrder.groupBy.mockImplementation((args: { by?: string[] }) => {
      if (args.by?.includes('supplierValue')) {
        return Promise.resolve([
          {
            supplierValue: 'SUP_A',
            customSupplierName: null,
            _sum: { purchaseTotalAmount: decimal('200.00') },
            _count: { _all: 2 },
          },
          {
            supplierValue: 'SUP_B',
            customSupplierName: null,
            _sum: { purchaseTotalAmount: decimal('100.00') },
            _count: { _all: 1 },
          },
          {
            supplierValue: null,
            customSupplierName: '临时供应商',
            _sum: { purchaseTotalAmount: decimal('50.00') },
            _count: { _all: 1 },
          },
        ])
      }
      return Promise.resolve([])
    })
    dictionaryLookup.resolveStoredValues.mockResolvedValue([
      SUPPLIER_RESOLUTION,
      {
        ...SUPPLIER_RESOLUTION,
        value: 'SUP_B',
        label: '供应商乙',
      },
    ])
    prisma.purchaseOrderStatusHistory.findMany.mockResolvedValue([
      // po-a：采购日期 12-01，12-02 发货、12-03 完成 → 交货 1 天、完成 2 天。
      {
        purchaseOrderId: 'po-a',
        dimension: 'FULFILLMENT',
        toStatus: 'SHIPPED',
        changedAt: new Date('2026-12-02T01:00:00.000Z'),
        purchaseOrder: orderA,
      },
      {
        purchaseOrderId: 'po-a',
        dimension: 'ORDER',
        toStatus: 'COMPLETED',
        changedAt: new Date('2026-12-03T01:00:00.000Z'),
        purchaseOrder: orderA,
      },
      // po-b：当前 COMPLETED，两次完成记录取最新（12-03）→ 完成 2 天。
      {
        purchaseOrderId: 'po-b',
        dimension: 'FULFILLMENT',
        toStatus: 'SHIPPED',
        changedAt: new Date('2026-12-02T01:00:00.000Z'),
        purchaseOrder: orderA,
      },
      {
        purchaseOrderId: 'po-b',
        dimension: 'ORDER',
        toStatus: 'COMPLETED',
        changedAt: new Date('2026-12-02T02:00:00.000Z'),
        purchaseOrder: orderA,
      },
      {
        purchaseOrderId: 'po-b',
        dimension: 'ORDER',
        toStatus: 'COMPLETED',
        changedAt: new Date('2026-12-03T02:00:00.000Z'),
        purchaseOrder: orderA,
      },
      // po-c：当前 CONFIRMED 但留有历史完成记录 → 不计完成；交货样本 2 天。
      {
        purchaseOrderId: 'po-c',
        dimension: 'FULFILLMENT',
        toStatus: 'SHIPPED',
        changedAt: new Date('2026-12-03T01:00:00.000Z'),
        purchaseOrder: orderB,
      },
      {
        purchaseOrderId: 'po-c',
        dimension: 'ORDER',
        toStatus: 'COMPLETED',
        changedAt: new Date('2026-12-04T01:00:00.000Z'),
        purchaseOrder: orderB,
      },
      // 临时产品供应商（supplierValue 为空）不参与统计。
      {
        purchaseOrderId: 'po-custom',
        dimension: 'ORDER',
        toStatus: 'COMPLETED',
        changedAt: new Date('2026-12-04T01:00:00.000Z'),
        purchaseOrder: {
          supplierValue: null,
          orderDate: new Date('2026-12-01T00:00:00.000Z'),
          orderStatus: 'COMPLETED',
        },
      },
    ])
    prisma.purchaseOrderPart.findMany.mockResolvedValue([
      // po-a 多货件分别入仓：取最晚发货到最晚入仓，12-01 → 12-03 共 2 天。
      {
        purchaseOrderId: 'po-a',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
        purchaseOrder: { supplierValue: 'SUP_A' },
      },
      {
        purchaseOrderId: 'po-a',
        shippedAt: new Date('2026-12-01T03:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-03T02:00:00.000Z'),
        purchaseOrder: { supplierValue: 'SUP_A' },
      },
      // po-b 同日发货入仓 → 0 天。
      {
        purchaseOrderId: 'po-b',
        shippedAt: new Date('2026-12-02T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T10:00:00.000Z'),
        purchaseOrder: { supplierValue: 'SUP_A' },
      },
      // po-c 还有一个货件未入仓 → 整单不计物流时长。
      {
        purchaseOrderId: 'po-c',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
        purchaseOrder: { supplierValue: 'SUP_B' },
      },
      {
        purchaseOrderId: 'po-c',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        warehouseReceivedAt: null,
        purchaseOrder: { supplierValue: 'SUP_B' },
      },
      {
        purchaseOrderId: 'po-custom',
        shippedAt: new Date('2026-12-01T02:00:00.000Z'),
        warehouseReceivedAt: new Date('2026-12-02T02:00:00.000Z'),
        purchaseOrder: { supplierValue: null },
      },
    ])

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-07',
      granularity: 'day',
    }, ACTOR_ID)

    expect(result.supplierDeliveryMetrics).toEqual([
      {
        supplierValue: 'SUP_B',
        supplierName: '供应商乙',
        averageDays: '2.00',
        sampleCount: 1,
      },
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '1.00',
        sampleCount: 2,
      },
    ])
    expect(result.supplierCompletionMetrics).toEqual([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '2.00',
        sampleCount: 2,
      },
    ])
    expect(result.supplierTransitMetrics).toEqual([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '1.00',
        sampleCount: 2,
      },
    ])
  })

  it('rejects self-scope requests that try to filter by buyer', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      buyerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'FORBIDDEN',
      publicMessage: '本人数据范围不支持采购经办人筛选',
    })
    expect(prisma.purchaseOrder.aggregate).not.toHaveBeenCalled()
  })

  it('lets full-scope roles filter by an existing buyer and applies the filter everywhere', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue({ id: OTHER_ID, displayName: '采购乙' })
    mockOverviewDefaults(prisma, OTHER_ID)

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      buyerUserId: OTHER_ID,
      purchaseType: 'STOCK',
    }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectBuyer: true,
      selectedBuyerUserId: OTHER_ID,
      selectedBuyerName: '采购乙',
      includesStockPurchase: true,
    })
    expect(prisma.user.findFirst).toHaveBeenCalledWith({
      where: { id: OTHER_ID },
      select: { id: true, displayName: true },
    })
    const orderAggregateCall = prisma.purchaseOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where).toMatchObject({
      purchaseType: 'STOCK',
      createdByUserId: OTHER_ID,
      orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
    })
    expect(orderAggregateCall[0].where).not.toHaveProperty('salesOrder')
    const paymentFindCall = prisma.purchaseOrderPayment.findMany.mock.calls[0] as [{
      where: { purchaseOrder: { is: Record<string, unknown> } }
    }]
    expect(paymentFindCall[0].where.purchaseOrder.is).toEqual({
      purchaseType: 'STOCK',
      createdByUserId: OTHER_ID,
      orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
    })
  })

  it('rejects a buyer that does not exist', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue(null)

    await expect(service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      buyerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '指定的采购经办人不存在',
    })
    expect(prisma.purchaseOrder.aggregate).not.toHaveBeenCalled()
  })

  it('treats missing buyer on full scope as all buyers', async () => {
    const { service, prisma } = createFixture('ALL')
    mockOverviewDefaults(prisma, ACTOR_ID)

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
    }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectBuyer: true,
      selectedBuyerUserId: null,
      selectedBuyerName: null,
      includesStockPurchase: true,
    })
    const orderAggregateCall = prisma.purchaseOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where).not.toHaveProperty('createdByUserId')
    expect(prisma.user.findFirst).not.toHaveBeenCalled()
  })

  it('excludes products flagged out of report statistics while keeping custom lines', async () => {
    const { service, prisma, dictionaryLookup } = createFixture('SELF')
    mockOverviewDefaults(prisma, ACTOR_ID)
    dictionaryLookup.resolveStoredValues.mockResolvedValue([SUPPLIER_RESOLUTION])
    prisma.product.findMany.mockResolvedValue([{ id: PRODUCT_ID }])
    prisma.purchaseOrderLine.groupBy.mockImplementation((args: {
      where?: Record<string, unknown>
    }) => {
      // 模拟数据库过滤：被排除的产品行被剔除，productId 为空的自定义行保留。
      if (args.where?.OR === undefined) {
        return Promise.resolve([])
      }
      return Promise.resolve([
        {
          purchaseOrderId: 'po-1',
          productId: null,
          productNameSnapshot: '定制件',
          _sum: { lineTotalAmount: decimal('50.00'), quantity: 1 },
        },
      ])
    })

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
    }, ACTOR_ID)

    expect(prisma.product.findMany).toHaveBeenCalledWith({
      where: { excludeFromSalesReport: true },
      select: { id: true },
    })
    const lineGroupCall = prisma.purchaseOrderLine.groupBy.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(lineGroupCall[0].where).toMatchObject({
      purchaseOrder: {
        is: {
          orderStatus: { in: ['CONFIRMED', 'COMPLETED'] },
          salesOrder: { is: { issuerUserId: ACTOR_ID } },
        },
      },
      OR: [
        { productId: null },
        { productId: { notIn: [PRODUCT_ID] } },
      ],
    })
    expect(result.productRanking).toEqual([
      {
        productId: null,
        productName: '定制件',
        purchaseAmount: '50.00',
        quantity: 1,
        orderCount: 1,
      },
    ])
    expect(result.kpis).toEqual({
      purchaseAmount: '300.00',
      orderCount: 2,
      averageOrderAmount: '150.00',
      paidAmount: '120.00',
      outstandingAmount: '180.00',
    })
  })

  it('keeps the line aggregation unfiltered when no products are excluded', async () => {
    const { service, prisma } = createFixture('SELF')
    mockOverviewDefaults(prisma, ACTOR_ID)

    await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
    }, ACTOR_ID)

    expect(prisma.product.findMany).toHaveBeenCalledWith({
      where: { excludeFromSalesReport: true },
      select: { id: true },
    })
    const lineGroupCall = prisma.purchaseOrderLine.groupBy.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(lineGroupCall[0].where).not.toHaveProperty('OR')
  })

  it('rejects inverted date ranges before querying', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.overview({
      dateFrom: '2026-12-02',
      dateTo: '2026-12-01',
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '开始日期不能晚于结束日期',
    })
    expect(prisma.purchaseOrder.aggregate).not.toHaveBeenCalled()
  })
})

describe('PurchaseReportQueryService buyer options', () => {
  it('returns no selectable options for self scope', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.buyerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectBuyer: false,
      items: [],
    })
    expect(prisma.purchaseOrder.groupBy).not.toHaveBeenCalled()
    expect(prisma.user.findMany).not.toHaveBeenCalled()
  })

  it('lists distinct buyers of effective orders including disabled users', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.purchaseOrder.groupBy.mockResolvedValue([
      { createdByUserId: ACTOR_ID },
      { createdByUserId: OTHER_ID },
    ])
    prisma.user.findMany.mockResolvedValue([
      { id: ACTOR_ID, displayName: '采购甲', status: 'ACTIVE' },
      { id: OTHER_ID, displayName: '采购乙', status: 'DISABLED' },
    ])

    await expect(service.buyerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectBuyer: true,
      items: [
        { userId: ACTOR_ID, displayName: '采购甲', status: 'ACTIVE' },
        { userId: OTHER_ID, displayName: '采购乙', status: 'DISABLED' },
      ],
    })
    expect(prisma.purchaseOrder.groupBy).toHaveBeenCalledWith({
      by: ['createdByUserId'],
      where: { orderStatus: { in: ['CONFIRMED', 'COMPLETED'] } },
    })
    expect(prisma.user.findMany).toHaveBeenCalledWith({
      where: { id: { in: [ACTOR_ID, OTHER_ID] } },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
  })
})
