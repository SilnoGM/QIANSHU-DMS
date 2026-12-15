import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { DataScopeService } from '../access-control/data-scope.service'
import { Prisma } from '../../generated/prisma/client'
import { SalesReportQueryService } from './sales-report-query.service'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const OTHER_ID = '22222222-2222-4222-8222-222222222222'
const PRODUCT_ID = '33333333-3333-4333-8333-333333333333'

function decimal(value: string) {
  return new Prisma.Decimal(value)
}

function createFixture(scope: 'SELF' | 'ALL' = 'SELF') {
  const prisma = {
    salesOrder: {
      aggregate: jest.fn(),
      groupBy: jest.fn(),
    },
    salesOrderPayment: {
      aggregate: jest.fn(),
      findMany: jest.fn(),
    },
    salesOrderLine: {
      groupBy: jest.fn(),
    },
    user: {
      findFirst: jest.fn(),
      findMany: jest.fn(),
    },
    product: {
      findMany: jest.fn(),
    },
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(scope),
  }
  return {
    service: new SalesReportQueryService(
      prisma as unknown as PrismaService,
      dataScope as unknown as DataScopeService,
    ),
    prisma,
    dataScope,
  }
}

function mockOverviewDefaults(
  prisma: ReturnType<typeof createFixture>['prisma'],
  issuerUserId = ACTOR_ID,
) {
  prisma.salesOrder.aggregate.mockResolvedValue({
    _sum: { agreedTotalAmount: decimal('300.00') },
    _count: { _all: 2 },
  })
  prisma.salesOrder.groupBy.mockImplementation((args: {
    by?: string[]
    where?: Record<string, unknown>
  }) => {
    const field = args.by?.[0]
    if (field === 'orderDate') {
      return Promise.resolve([
        {
          orderDate: new Date('2026-12-01T00:00:00.000Z'),
          _sum: { agreedTotalAmount: decimal('100.00') },
          _count: { _all: 1 },
        },
        {
          orderDate: new Date('2026-12-02T00:00:00.000Z'),
          _sum: { agreedTotalAmount: decimal('200.00') },
          _count: { _all: 1 },
        },
      ])
    }
    if (field === 'issuerUserId') {
      return Promise.resolve([
        {
          issuerUserId,
          _sum: { agreedTotalAmount: decimal('300.00') },
          _count: { _all: 2 },
        },
      ])
    }
    if (field === 'customerCityNameSnapshot') {
      return Promise.resolve([
        {
          customerCityNameSnapshot: '新北市',
          _sum: { agreedTotalAmount: decimal('300.00') },
          _count: { _all: 2 },
        },
      ])
    }
    if (field === 'fulfillmentStatus') {
      return Promise.resolve([
        {
          fulfillmentStatus: 'PREPARING',
          _sum: { agreedTotalAmount: decimal('100.00') },
          _count: { _all: 1 },
        },
        {
          fulfillmentStatus: 'SIGNED',
          _sum: { agreedTotalAmount: decimal('200.00') },
          _count: { _all: 1 },
        },
      ])
    }
    return Promise.resolve([])
  })
  prisma.salesOrderPayment.aggregate.mockResolvedValue({
    _sum: { amount: decimal('120.00') },
  })
  prisma.salesOrderPayment.findMany.mockResolvedValue([
    {
      amount: decimal('100.00'),
      receivedAt: new Date('2026-11-30T16:00:00.000Z'),
      origin: 'REVIEWED',
    },
    {
      amount: decimal('20.00'),
      receivedAt: new Date('2026-12-01T16:00:00.000Z'),
      origin: 'COD_SETTLEMENT',
    },
  ])
  prisma.salesOrderLine.groupBy.mockResolvedValue([
    {
      salesOrderId: 'order-1',
      productId: PRODUCT_ID,
      productNameSnapshot: '城市旅行收纳包',
      _sum: { lineTotalAmount: decimal('100.00') },
    },
    {
      salesOrderId: 'order-2',
      productId: PRODUCT_ID,
      productNameSnapshot: '城市旅行收纳包',
      _sum: { lineTotalAmount: decimal('200.00') },
    },
    {
      salesOrderId: 'order-1',
      productId: null,
      productNameSnapshot: '定制礼盒',
      _sum: { lineTotalAmount: decimal('50.00') },
    },
  ])
  prisma.user.findMany.mockResolvedValue([
    { id: issuerUserId, displayName: '运营甲', status: 'ACTIVE' },
  ])
  prisma.product.findMany.mockResolvedValue([])
}

describe('SalesReportQueryService overview', () => {
  it('forces the operations self scope, keeps TWD effective statuses and returns all report blocks', async () => {
    const { service, prisma } = createFixture('SELF')
    mockOverviewDefaults(prisma, ACTOR_ID)

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
    }, ACTOR_ID)

    expect(result.meta).toEqual({
      currencyCode: 'TWD',
      orderStatuses: ['CONFIRMED', 'PENDING_RECONCILIATION', 'COMPLETED'],
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      viewScope: 'SELF',
      canSelectIssuer: false,
      selectedIssuerUserId: ACTOR_ID,
      selectedIssuerName: '运营甲',
      includesReplacementParts: true,
      timeZone: 'Asia/Shanghai',
    })
    expect(result.kpis).toEqual({
      salesAmount: '300.00',
      orderCount: 2,
      averageOrderValue: '150.00',
      receivedAmount: '120.00',
      outstandingAmount: '180.00',
    })
    expect(result.trend).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        salesAmount: '100.00',
        orderCount: 1,
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        salesAmount: '200.00',
        orderCount: 1,
      },
    ])
    expect(result.issuerRanking).toEqual([
      {
        userId: ACTOR_ID,
        displayName: '运营甲',
        salesAmount: '300.00',
        orderCount: 2,
      },
    ])
    expect(result.productRanking).toEqual([
      {
        productId: PRODUCT_ID,
        productName: '城市旅行收纳包',
        salesAmount: '300.00',
        orderCount: 2,
      },
      {
        productId: null,
        productName: '定制礼盒',
        salesAmount: '50.00',
        orderCount: 1,
      },
    ])
    expect(result.cityRanking).toEqual([
      { regionName: '新北市', salesAmount: '300.00', orderCount: 2 },
    ])
    expect(result.fulfillmentStatusDistribution).toHaveLength(6)
    expect(result.fulfillmentStatusDistribution.find(item => item.status === 'PREPARING')).toEqual({
      status: 'PREPARING',
      salesAmount: '100.00',
      orderCount: 1,
    })
    expect(result.collectionTrend).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        reviewedAmount: '100.00',
        legacyAmount: '0.00',
        codSettlementAmount: '0.00',
        seaExpressCodSettlementAmount: '0.00',
        totalAmount: '100.00',
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        reviewedAmount: '0.00',
        legacyAmount: '0.00',
        codSettlementAmount: '20.00',
        seaExpressCodSettlementAmount: '0.00',
        totalAmount: '20.00',
      },
    ])

    expect(prisma.user.findFirst).not.toHaveBeenCalled()
    const orderAggregateCall = prisma.salesOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where).toEqual({
      currencyCode: 'TWD',
      orderStatus: { in: ['CONFIRMED', 'PENDING_RECONCILIATION', 'COMPLETED'] },
      issuerUserId: ACTOR_ID,
      orderDate: {
        gte: new Date('2026-12-01T00:00:00.000Z'),
        lte: new Date('2026-12-02T00:00:00.000Z'),
      },
    })

    const groupByFields = prisma.salesOrder.groupBy.mock.calls.map((call: [{
      by?: string[]
    }]) => call[0].by?.[0])
    expect(groupByFields).toContain('customerCityNameSnapshot')
    expect(groupByFields).not.toContain('customerCountryRegionNameSnapshot')
    expect(groupByFields).not.toContain('customerProvinceStateNameSnapshot')

    const paymentFindCall = prisma.salesOrderPayment.findMany.mock.calls[0] as [{
      where: {
        voidedAt: unknown
        receivedAt: { gte: Date; lt: Date }
        salesOrder: { is: Record<string, unknown> }
      }
    }]
    expect(paymentFindCall[0].where.voidedAt).toBeNull()
    expect(paymentFindCall[0].where.receivedAt).toEqual({
      gte: new Date('2026-11-30T16:00:00.000Z'),
      lt: new Date('2026-12-02T16:00:00.000Z'),
    })
    expect(paymentFindCall[0].where.salesOrder.is).toEqual({
      currencyCode: 'TWD',
      orderStatus: { in: ['CONFIRMED', 'PENDING_RECONCILIATION', 'COMPLETED'] },
      issuerUserId: ACTOR_ID,
    })
  })

  it('rejects operations requests for another issuer', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'FORBIDDEN',
      publicMessage: '运营人员只能查看本人销售数据',
    })
    expect(prisma.salesOrder.aggregate).not.toHaveBeenCalled()
  })

  it('allows full-scope roles to switch to a specific operations staff user', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue({
      id: OTHER_ID,
      displayName: '运营乙',
    })
    mockOverviewDefaults(prisma, OTHER_ID)

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectIssuer: true,
      selectedIssuerUserId: OTHER_ID,
      selectedIssuerName: '运营乙',
    })
    expect(prisma.user.findFirst).toHaveBeenCalledWith({
      where: {
        id: OTHER_ID,
        roles: { some: { role: { code: 'operations_staff' } } },
      },
      select: { id: true, displayName: true },
    })
    const orderAggregateCall = prisma.salesOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where.issuerUserId).toBe(OTHER_ID)
  })

  it('treats missing issuerUserId on full scope as all operations staff', async () => {
    const { service, prisma } = createFixture('ALL')
    mockOverviewDefaults(prisma, ACTOR_ID)

    const result = await service.overview({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
    }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectIssuer: true,
      selectedIssuerUserId: null,
      selectedIssuerName: null,
    })
    const orderAggregateCall = prisma.salesOrder.aggregate.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderAggregateCall[0].where).not.toHaveProperty('issuerUserId')
    expect(prisma.user.findFirst).not.toHaveBeenCalled()
  })

  it('rejects an issuer that is not an operations staff user', async () => {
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
    expect(prisma.salesOrder.aggregate).not.toHaveBeenCalled()
  })

  it('excludes products flagged out of report statistics while keeping custom lines', async () => {
    const { service, prisma } = createFixture('SELF')
    mockOverviewDefaults(prisma, ACTOR_ID)
    prisma.product.findMany.mockResolvedValue([{ id: PRODUCT_ID }])
    prisma.salesOrderLine.groupBy.mockImplementation((args: {
      where?: Record<string, unknown>
    }) => {
      // 模拟数据库过滤：被排除的产品行被剔除，productId 为空的自定义行保留。
      if (args.where?.OR === undefined) {
        return Promise.resolve([])
      }
      return Promise.resolve([
        {
          salesOrderId: 'order-1',
          productId: null,
          productNameSnapshot: '定制礼盒',
          _sum: { lineTotalAmount: decimal('50.00') },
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
    const lineGroupCall = prisma.salesOrderLine.groupBy.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(lineGroupCall[0].where).toMatchObject({
      removedAt: null,
      OR: [
        { productId: null },
        { productId: { notIn: [PRODUCT_ID] } },
      ],
    })
    expect(result.productRanking).toEqual([
      {
        productId: null,
        productName: '定制礼盒',
        salesAmount: '50.00',
        orderCount: 1,
      },
    ])
    expect(result.kpis).toEqual({
      salesAmount: '300.00',
      orderCount: 2,
      averageOrderValue: '150.00',
      receivedAmount: '120.00',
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

    const lineGroupCall = prisma.salesOrderLine.groupBy.mock.calls[0] as [{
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
    expect(prisma.salesOrder.aggregate).not.toHaveBeenCalled()
  })
})

describe('SalesReportQueryService issuer options', () => {
  it('returns no switchable options for operations self scope', async () => {
    const { service, prisma } = createFixture('SELF')

    await expect(service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: false,
      items: [],
    })
    expect(prisma.user.findMany).not.toHaveBeenCalled()
  })

  it('lists operations staff including disabled users for full-scope roles', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findMany.mockResolvedValue([
      { id: ACTOR_ID, displayName: '运营甲', status: 'ACTIVE' },
      { id: OTHER_ID, displayName: '运营乙', status: 'DISABLED' },
    ])

    await expect(service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: true,
      items: [
        { userId: ACTOR_ID, displayName: '运营甲', status: 'ACTIVE' },
        { userId: OTHER_ID, displayName: '运营乙', status: 'DISABLED' },
      ],
    })
    expect(prisma.user.findMany).toHaveBeenCalledWith({
      where: { roles: { some: { role: { code: 'operations_staff' } } } },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
  })
})
