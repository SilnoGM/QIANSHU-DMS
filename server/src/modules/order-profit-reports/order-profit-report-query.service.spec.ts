import { HttpStatus } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { DataScopeService } from '../access-control/data-scope.service'
import { OrderProfitReportQueryService } from './order-profit-report-query.service'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const ISSUER_ID = '22222222-2222-4222-8222-222222222222'
const ORDER_A = '33333333-3333-4333-8333-333333333333'
const ORDER_B = '44444444-4444-4444-8444-444444444444'
const ORDER_REPLACEMENT = '55555555-5555-4555-8555-555555555555'
const PART_A = '66666666-6666-4666-8666-666666666666'
const PART_B = '77777777-7777-4777-8777-777777777777'

const D = (value: string) => new Prisma.Decimal(value)

function order(overrides: Record<string, unknown> = {}) {
  return {
    id: ORDER_A,
    orderNo: 'SO/20261201-00001',
    orderDate: new Date('2026-12-01T00:00:00.000Z'),
    currencyCode: 'TWD',
    customerName: '林测试',
    agreedTotalAmount: D('52000.00'),
    issuerUserId: ISSUER_ID,
    isReplacementParts: false,
    lines: [{ product: { supplierValue: 'FENGQIWANGONGCHANG' } }],
    issuer: {
      id: ISSUER_ID,
      displayName: '运营甲',
      profile: { avatarUrl: 'https://example.test/avatar.png' },
    },
    statusHistory: [{ changedAt: new Date('2026-12-05T02:00:00.000Z') }],
    ...overrides,
  }
}

function settlement(overrides: Record<string, unknown> = {}) {
  return {
    salesOrderId: ORDER_A,
    status: 'ACTIVE',
    codAmountTwd: D('52000.00'),
    ntdSurchargeAmountTwd: null,
    payableAmountCny: D('1000.00'),
    settlementAmountCny: D('9000.00'),
    paymentFeeAmountCny: D('100.00'),
    foreignUnitsPerCny: D('5.2000'),
    rateSource: 'SYSTEM',
    createdAt: new Date('2026-12-01T02:00:00.000Z'),
    ...overrides,
  }
}

function part(overrides: Record<string, unknown> = {}) {
  return {
    id: PART_A,
    ownershipCurrent: { ownerSalesOrderId: ORDER_A },
    items: [
      { quantity: 1, line: { actualPurchaseUnitPriceAmount: D('3000.00') } },
    ],
    ...overrides,
  }
}

function createFixture(options: {
  scope?: 'SELF' | 'ALL'
  orders?: unknown[]
  settlements?: unknown[]
  parts?: unknown[]
  packaging?: unknown[]
  selectedIssuer?: unknown
  actor?: unknown
  invoices?: unknown[]
} = {}) {
  const prisma = {
    salesOrder: {
      findMany: jest.fn().mockResolvedValue(options.orders ?? [
        order(),
        order({
          id: ORDER_B,
          orderNo: 'SO/20261202-00001',
          orderDate: new Date('2026-12-02T00:00:00.000Z'),
        }),
        order({
          id: ORDER_REPLACEMENT,
          orderNo: 'SO/20261203-00001',
          isReplacementParts: true,
        }),
      ]),
    },
    slhReconciliationSettlement: {
      findMany: jest.fn().mockResolvedValue(options.settlements ?? [
        settlement(),
        settlement({ salesOrderId: ORDER_B }),
      ]),
    },
    purchaseOrderPart: {
      findMany: jest.fn().mockResolvedValue(options.parts ?? [
        part(),
        part({
          id: PART_B,
          ownershipCurrent: { ownerSalesOrderId: ORDER_B },
          items: [],
        }),
      ]),
    },
    packagingCostRequest: {
      findMany: jest.fn().mockResolvedValue(options.packaging ?? [
        { shipmentId: PART_A, amount: D('500.00'), status: 'PENDING_PAYMENT' },
      ]),
    },
    invoiceRequest: {
      findMany: jest.fn().mockResolvedValue(options.invoices ?? []),
    },
    user: {
      findFirst: jest.fn().mockResolvedValue(options.selectedIssuer ?? { displayName: '运营甲' }),
      findMany: jest.fn().mockResolvedValue([]),
    },
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(options.scope ?? 'SELF'),
  }
  return {
    service: new OrderProfitReportQueryService(
      prisma as unknown as PrismaService,
      dataScope as unknown as DataScopeService,
    ),
    prisma,
    dataScope,
  }
}

const baseQuery = {
  dateFrom: '2026-12-01',
  dateTo: '2026-12-31',
  granularity: 'day' as const,
}

describe('OrderProfitReportQueryService', () => {
  it('loads completed orders in scope in bulk and excludes replacement parts orders', async () => {
    const { service, prisma } = createFixture()
    const overview = await service.overview(baseQuery, ACTOR_ID)

    const orderCall = prisma.salesOrder.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderCall[0].where).toMatchObject({
      orderStatus: 'COMPLETED',
      issuerUserId: ACTOR_ID,
      orderDate: {
        gte: new Date('2026-12-01T00:00:00.000Z'),
        lte: new Date('2026-12-31T00:00:00.000Z'),
      },
    })
    const settlementCall = prisma.slhReconciliationSettlement.findMany.mock.calls[0] as [{
      where: { salesOrderId: { in: string[] } }
    }]
    expect(settlementCall[0].where).toEqual({ salesOrderId: { in: [ORDER_A, ORDER_B] } })
    const partCall = prisma.purchaseOrderPart.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(partCall[0].where).toMatchObject({
      status: 'ACTIVE',
      ownershipCurrent: {
        is: {
          ownerType: 'SALES_ORDER',
          ownerSalesOrderId: { in: [ORDER_A, ORDER_B] },
          state: 'ACTIVE',
        },
      },
      purchaseOrder: { is: { orderStatus: { not: 'CANCELLED' } } },
    })
    const packagingCall = prisma.packagingCostRequest.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(packagingCall[0].where).toEqual({
      shipmentId: { in: [PART_A, PART_B] },
      status: { not: 'CANCELLED' },
    })

    expect(overview.meta).toMatchObject({
      currencyCode: 'CNY',
      timeBasis: 'ORDER_DATE',
      orderStatuses: ['COMPLETED'],
      granularity: 'day',
      viewScope: 'SELF',
      canSelectIssuer: false,
      selectedIssuerUserId: ACTOR_ID,
      selectedIssuerName: '运营甲',
      includesReplacementParts: false,
      excludedReplacementOrderCount: 1,
    })
    expect(overview.kpis).toMatchObject({
      orderCount: 1,
      totalCompletedOrderCount: 2,
      excludedOrderCount: 1,
      costIncompleteOrderCount: 1,
      rateMissingOrderCount: 0,
      revenueCny: '10000.00',
      costCny: '4600.00',
      grossProfitCny: '5400.00',
      grossMarginPercent: '54.00',
    })
    expect(overview.trend).toHaveLength(31)
    expect(overview.costStructure).toHaveLength(6)
    expect(overview.marginDistribution).toHaveLength(6)
    expect(overview.issuerRanking).toEqual([
      expect.objectContaining({
        userId: ISSUER_ID,
        displayName: '运营甲',
        orderCount: 1,
        grossProfitCny: '5400.00',
      }),
    ])
  })

  it('includes linked settled invoice cost in profit rows and overview', async () => {
    const { service, prisma } = createFixture({
      scope: 'ALL',
      invoices: [
        { salesOrderId: ORDER_A, status: 'SETTLED', settleAmountCny: D('100.40') },
        { salesOrderId: ORDER_A, status: 'SETTLED', settleAmountCny: D('30.00') },
        { salesOrderId: ORDER_B, status: 'SETTLED', settleAmountCny: D('12.00') },
      ],
    })
    const overview = await service.overview(baseQuery, ACTOR_ID)
    expect(overview.kpis.costBreakdown.invoiceCostCny).toBe('130.40')
    expect(overview.kpis.costCny).toBe('4730.40')
    expect(overview.kpis.grossProfitCny).toBe('5269.60')
    const page = await service.orders({ ...baseQuery, page: 1, pageSize: 20 }, ACTOR_ID)
    const orderA = page.items.find(item => item.salesOrderId === ORDER_A)
    const orderB = page.items.find(item => item.salesOrderId === ORDER_B)
    expect(orderA?.invoiceCostCny).toBe('130.40')
    expect(orderB?.invoiceCostCny).toBe('12.00')
    const invoiceCall = prisma.invoiceRequest.findMany.mock.calls[0] as [{ where: Record<string, unknown> }]
    expect(invoiceCall[0].where).toEqual({ salesOrderId: { in: [ORDER_A, ORDER_B] }, status: 'SETTLED' })
  })

  it('supports issuer selection for full-scope accounts and rejects invalid issuers', async () => {
    const { service, prisma } = createFixture({ scope: 'ALL' })
    prisma.user.findFirst.mockResolvedValueOnce({ id: ISSUER_ID, displayName: '运营甲' })
    const overview = await service.overview({ ...baseQuery, issuerUserId: ISSUER_ID }, ACTOR_ID)
    const orderCall = prisma.salesOrder.findMany.mock.calls[0] as [{
      where: Record<string, unknown>
    }]
    expect(orderCall[0].where).toMatchObject({ issuerUserId: ISSUER_ID })
    expect(overview.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectIssuer: true,
      selectedIssuerUserId: ISSUER_ID,
      selectedIssuerName: '运营甲',
    })

    prisma.user.findFirst.mockResolvedValueOnce(null)
    await expect(service.overview({ ...baseQuery, issuerUserId: ISSUER_ID }, ACTOR_ID))
      .rejects.toMatchObject({
        status: HttpStatus.UNPROCESSABLE_ENTITY,
        code: 'VALIDATION_FAILED',
      })
  })

  it('forbids self-scope accounts from requesting another issuer or viewing another issuer list', async () => {
    const { service } = createFixture({ scope: 'SELF' })
    await expect(service.overview({ ...baseQuery, issuerUserId: ISSUER_ID }, ACTOR_ID))
      .rejects.toMatchObject({
        status: HttpStatus.FORBIDDEN,
        code: 'FORBIDDEN',
      })
  })

  it('returns a filtered, sorted and paginated order page', async () => {
    const { service, prisma } = createFixture({ scope: 'ALL' })
    prisma.salesOrder.findMany.mockResolvedValue([
      order(),
      order({
        id: ORDER_B,
        orderNo: 'SO/20261202-00001',
        orderDate: new Date('2026-12-02T00:00:00.000Z'),
      }),
    ])

    const page = await service.orders({
      ...baseQuery,
      accountingState: 'COST_INCOMPLETE',
      sortBy: 'orderDate',
      sortOrder: 'asc',
      page: 1,
      pageSize: 10,
    } as never, ACTOR_ID)

    expect(page.total).toBe(1)
    expect(page.items).toHaveLength(1)
    expect(page.items[0]?.salesOrderId).toBe(ORDER_B)
    expect(page.items[0]).toMatchObject({
      accountingState: 'COST_INCOMPLETE',
      missingPurchaseCostShipmentCount: 1,
      completedAt: '2026-12-05T02:00:00.000Z',
      issuer: {
        id: ISSUER_ID,
        displayName: '运营甲',
        avatarUrl: 'https://example.test/avatar.png',
      },
    })
  })

  it('accepts documented list sorting fields and rejects unsupported ones', async () => {
    const { service } = createFixture({ scope: 'ALL' })
    await expect(service.orders({
      ...baseQuery,
      sortBy: 'grossProfitCny',
      sortOrder: 'desc',
      page: 1,
      pageSize: 10,
    } as never, ACTOR_ID)).resolves.toMatchObject({ page: 1, pageSize: 10 })
    await expect(service.orders({
      ...baseQuery,
      sortBy: 'orderNo',
    } as never, ACTOR_ID)).rejects.toMatchObject({
      status: HttpStatus.UNPROCESSABLE_ENTITY,
      code: 'VALIDATION_FAILED',
    })
  })

  it('searches list by order number and traditional/simplified customer names', async () => {
    const { service } = createFixture({
      scope: 'ALL',
      orders: [
        order({
          id: ORDER_A,
          orderNo: 'SO/20261201-00001',
          customerName: '安庭傢俱有限公司-林政賢',
        }),
        order({
          id: ORDER_B,
          orderNo: 'SO/20261202-00002',
          customerName: '张先生',
        }),
      ],
    })

    const byOrder = await service.orders({ ...baseQuery, keyword: 'so/20261202' }, ACTOR_ID)
    expect(byOrder.total).toBe(1)
    expect(byOrder.items[0]?.salesOrderId).toBe(ORDER_B)

    const bySimplified = await service.orders({
      ...baseQuery,
      keyword: '安庭家具有限公司',
    }, ACTOR_ID)
    expect(bySimplified.total).toBe(1)
    expect(bySimplified.items[0]?.salesOrderId).toBe(ORDER_A)

    const byTraditional = await service.orders({ ...baseQuery, keyword: '張先生' }, ACTOR_ID)
    expect(byTraditional.total).toBe(1)
    expect(byTraditional.items[0]?.salesOrderId).toBe(ORDER_B)
  })

  it('filters orders by supplier including multi-supplier and no-supplier scopes', async () => {
    const ORDER_C = '88888888-8888-4888-8888-888888888888'
    const { service } = createFixture({
      scope: 'ALL',
      orders: [
        order({
          id: ORDER_A,
          orderNo: 'SO/20261201-00001',
          lines: [{ product: { supplierValue: 'SUP_A' } }],
        }),
        order({
          id: ORDER_B,
          orderNo: 'SO/20261202-00002',
          lines: [
            { product: { supplierValue: 'SUP_A' } },
            { product: { supplierValue: 'SUP_B' } },
          ],
        }),
        order({
          id: ORDER_C,
          orderNo: 'SO/20261203-00003',
          lines: [{ product: null }],
        }),
      ],
    })

    const supplierA = await service.orders({ ...baseQuery, supplierValue: 'SUP_A' }, ACTOR_ID)
    expect(supplierA.total).toBe(2)
    expect(supplierA.items.map(item => item.salesOrderId).sort()).toEqual([ORDER_A, ORDER_B].sort())

    const supplierB = await service.orders({ ...baseQuery, supplierValue: 'SUP_B' }, ACTOR_ID)
    expect(supplierB.total).toBe(1)
    expect(supplierB.items[0]?.salesOrderId).toBe(ORDER_B)

    const noSupplier = await service.orders({
      ...baseQuery,
      supplierValue: '__NO_SUPPLIER__',
    }, ACTOR_ID)
    expect(noSupplier.total).toBe(1)
    expect(noSupplier.items[0]?.salesOrderId).toBe(ORDER_C)

    const unknown = await service.orders({ ...baseQuery, supplierValue: 'UNKNOWN' }, ACTOR_ID)
    expect(unknown.total).toBe(0)
  })

  it('applies supplier filter to overview metrics as well', async () => {
    const { service } = createFixture({
      scope: 'ALL',
      orders: [
        order({
          id: ORDER_A,
          orderNo: 'SO/20261201-00001',
          lines: [{ product: { supplierValue: 'SUP_A' } }],
        }),
        order({
          id: ORDER_B,
          orderNo: 'SO/20261202-00002',
          lines: [{ product: { supplierValue: 'SUP_B' } }],
        }),
      ],
    })
    const overview = await service.overview({ ...baseQuery, supplierValue: 'SUP_A' }, ACTOR_ID)
    expect(overview.kpis.totalCompletedOrderCount).toBe(1)
    expect(overview.kpis.orderCount).toBe(1)
    expect(overview.issuerRanking).toHaveLength(1)
  })

  it('ignores whitespace keyword and leaves overview unfiltered', async () => {
    const { service, prisma } = createFixture({ scope: 'ALL' })
    const all = await service.orders({ ...baseQuery, keyword: '   ' }, ACTOR_ID)
    expect(all.total).toBe(2)
    await service.orders({ ...baseQuery, keyword: 'no-such-order' }, ACTOR_ID)
    expect(await service.orders({ ...baseQuery, keyword: 'no-such-order' }, ACTOR_ID)).toMatchObject({
      total: 0,
      items: [],
    })
    const call = prisma.salesOrder.findMany.mock.calls[0] as [{ where: Record<string, unknown> }]
    expect(call[0].where).not.toHaveProperty('OR')
    await service.overview(baseQuery, ACTOR_ID)
    const overviewCall = prisma.salesOrder.findMany.mock.calls[3] as [{ where: Record<string, unknown> }]
    expect(overviewCall[0].where).not.toHaveProperty('OR')
  })

  it('returns issuer options only for full-scope accounts', async () => {
    const selfFixture = createFixture({ scope: 'SELF' })
    await expect(selfFixture.service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: false,
      items: [],
    })
    expect(selfFixture.prisma.user.findMany).not.toHaveBeenCalled()

    const allFixture = createFixture({ scope: 'ALL' })
    allFixture.prisma.user.findMany.mockResolvedValue([
      { id: ISSUER_ID, displayName: '运营甲', status: 'ACTIVE' },
    ])
    await expect(allFixture.service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: true,
      items: [{ userId: ISSUER_ID, displayName: '运营甲', status: 'ACTIVE' }],
    })
    expect(allFixture.prisma.user.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { roles: { some: { role: { code: 'operations_staff' } } } },
    }))
  })

  it('maps report validation errors to 422', async () => {
    const { service } = createFixture({ scope: 'ALL' })
    await expect(service.overview({
      dateFrom: '2026-12-31',
      dateTo: '2026-12-01',
    }, ACTOR_ID)).rejects.toMatchObject({
      status: HttpStatus.UNPROCESSABLE_ENTITY,
      code: 'VALIDATION_FAILED',
    })
  })

  it('returns empty aggregates and still reports actor display name when no rows match', async () => {
    const { service, prisma } = createFixture({
      scope: 'SELF',
      orders: [],
    })
    prisma.user.findFirst.mockResolvedValue({ displayName: '运营甲' })
    const overview = await service.overview(baseQuery, ACTOR_ID)
    expect(overview.kpis).toMatchObject({
      orderCount: 0,
      totalCompletedOrderCount: 0,
      revenueCny: '0.00',
      costCny: '0.00',
      grossProfitCny: '0.00',
      grossMarginPercent: null,
    })
    expect(overview.meta.selectedIssuerName).toBe('运营甲')
    expect(prisma.slhReconciliationSettlement.findMany).not.toHaveBeenCalled()
    expect(prisma.purchaseOrderPart.findMany).not.toHaveBeenCalled()
  })
})
