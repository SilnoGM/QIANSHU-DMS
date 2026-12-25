import { HttpStatus } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AccessControlService } from '../access-control/access-control.service'
import type { DataScopeService } from '../access-control/data-scope.service'
import { SalesOrderCloseoutQueryService } from './sales-order-closeout-query.service'

const SALES_ORDER_ID = '11111111-1111-4111-8111-111111111111'
const ACTOR_ID = '22222222-2222-4222-8222-222222222222'
const ISSUER_ID = '33333333-3333-4333-8333-333333333333'

const D = (value: string) => new Prisma.Decimal(value)

function createOrder(overrides: Record<string, unknown> = {}) {
  return {
    id: SALES_ORDER_ID,
    orderNo: 'SO-20261101-0001',
    orderDate: new Date('2026-11-01T00:00:00.000Z'),
    currencyCode: 'TWD',
    orderStatus: 'COMPLETED',
    customerName: '林测试',
    lineSubtotalAmount: D('165000.00'),
    agreedTotalAmount: D('165000.00'),
    depositDueAmount: D('50000.00'),
    balanceDueAmount: D('115000.00'),
    issuer: { id: ISSUER_ID, displayName: 'SilnoGM', profile: { avatarUrl: null } },
    lines: [
      { standardUnitPriceAmount: D('160000.00'), quantity: 1 },
      { standardUnitPriceAmount: null, quantity: 2 },
    ],
    payments: [
      {
        id: 'p1', paymentType: 'DEPOSIT', origin: 'REVIEWED', amount: D('50000.00'),
        receivedAt: new Date('2026-11-02T00:00:00.000Z'), paymentMethod: '银行',
        remark: null, voidedAt: null, voidReason: null,
      },
      {
        id: 'p2', paymentType: 'COD_BALANCE', origin: 'COD_SETTLEMENT', amount: D('115000.00'),
        receivedAt: new Date('2026-12-01T00:00:00.000Z'), paymentMethod: null,
        remark: null, voidedAt: null, voidReason: null,
      },
      {
        id: 'p3', paymentType: 'OTHER', origin: 'LEGACY', amount: D('1000.00'),
        receivedAt: new Date('2026-11-03T00:00:00.000Z'), paymentMethod: null,
        remark: null, voidedAt: new Date('2026-11-04T00:00:00.000Z'), voidReason: '重复登记',
      },
    ],
    statusHistory: [{ changedAt: new Date('2026-11-20T08:00:00.000Z') }],
    ...overrides,
  }
}

function purchaseOrder(id: string, orderNo: string, overrides: Record<string, unknown> = {}) {
  return {
    id,
    orderNo,
    purchaseType: 'SALES_LINKED',
    orderStatus: 'CONFIRMED',
    paymentStatus: 'PARTIALLY_PAID',
    purchaseTotalAmount: D('10000.00'),
    ...overrides,
  }
}

function part(id: string, shipmentNo: string, order: ReturnType<typeof purchaseOrder>, items: unknown[]) {
  return {
    id,
    shipmentNo,
    purchaseOrderId: order.id,
    purchaseOrder: order,
    items,
  }
}

function settlement(overrides: Record<string, unknown> = {}) {
  return {
    id: 'settlement-1',
    status: 'ACTIVE',
    slhBillNo: 'SRB/20261201-001',
    containerBatchNo: 'CB-001',
    shipmentNo: 'SHIP-1',
    purchaseOrderNo: 'PO-001',
    codAmountTwd: D('129000.00'),
    ntdSurchargeAmountTwd: D('6000.00'),
    payableAmountCny: D('4555.00'),
    settlementAmountCny: D('19098.85'),
    salesAmount: D('165000.00'),
    salesCurrency: 'TWD',
    paymentFeeAmountCny: D('222.12'),
    foreignUnitsPerCny: D('5.2000'),
    rateSource: 'SYSTEM',
    allocationSnapshot: null,
    createdAt: new Date('2026-12-01T02:00:00.000Z'),
    ...overrides,
  }
}

function createFixture(options: {
  permissions?: string[]
  currencyCode?: string
  order?: unknown
  settlements?: unknown[]
  partyOrders?: unknown[]
  invoiceRequests?: unknown[]
} = {}) {
  const prisma = {
    salesOrder: {
      findFirst: jest.fn().mockResolvedValue(
        options.order === undefined ? createOrder({ currencyCode: options.currencyCode ?? 'TWD' }) : options.order,
      ),
      findMany: jest.fn().mockResolvedValue(options.partyOrders ?? []),
    },
    purchaseOrderPart: {
      findMany: jest.fn().mockResolvedValue([
        part('part-1', 'SHIP-1', purchaseOrder('po-1', 'PO-001'), [
          { quantity: 2, line: { actualPurchaseUnitPriceAmount: D('1000.00') } },
          { quantity: 1, line: { actualPurchaseUnitPriceAmount: D('2000.00') } },
        ]),
        part('part-2', 'SHIP-2', purchaseOrder('po-1', 'PO-001'), [
          { quantity: 1, line: { actualPurchaseUnitPriceAmount: D('3000.00') } },
        ]),
        part('part-3', 'SHIP-3', purchaseOrder('po-2', 'PO-002', {
          purchaseType: 'STOCK',
          orderStatus: 'COMPLETED',
          paymentStatus: 'PAID',
          purchaseTotalAmount: D('5000.00'),
        }), []),
      ]),
    },
    purchaseOrderPayment: {
      groupBy: jest.fn().mockResolvedValue([
        { purchaseOrderId: 'po-1', _sum: { amount: D('5000.00') } },
        { purchaseOrderId: 'po-2', _sum: { amount: D('5000.00') } },
      ]),
    },
    packagingCostRequest: {
      findMany: jest.fn().mockResolvedValue([
        { id: 'pkg-1', shipmentNo: 'SHIP-1', packagingTypeName: '木架', amount: D('500.00'), status: 'PENDING_PAYMENT' },
        { id: 'pkg-2', shipmentNo: 'SHIP-2', packagingTypeName: '木箱', amount: D('300.00'), status: 'PAID' },
      ]),
    },
    slhReconciliationSettlement: {
      findMany: jest.fn().mockResolvedValue(options.settlements ?? [
        settlement(),
        settlement({
          id: 'settlement-0', status: 'SUPERSEDED', codAmountTwd: D('1000.00'),
          settlementAmountCny: D('0.00'), payableAmountCny: D('0.00'),
          ntdSurchargeAmountTwd: D('0.00'), foreignUnitsPerCny: D('4.8000'),
        }),
      ]),
    },
    salesReceiptRequest: {
      groupBy: jest.fn().mockResolvedValue([
        { status: 'PENDING_REVIEW', _count: { _all: 1 }, _sum: { amount: D('1000.00') } },
      ]),
    },
    invoiceRequest: {
      findMany: jest.fn().mockResolvedValue(options.invoiceRequests ?? []),
    },
  }
  const dataScope = { resolve: jest.fn().mockResolvedValue('ALL') }
  const access = {
    getPermissionCodes: jest.fn().mockResolvedValue(
      options.permissions ?? ['sales-orders:read', 'purchase-orders:read', 'invoice-requests:read', 'invoice-requests:read-all'],
    ),
  }
  const service = new SalesOrderCloseoutQueryService(
    prisma as unknown as PrismaService,
    dataScope as unknown as DataScopeService,
    access as unknown as AccessControlService,
  )
  return { prisma, dataScope, access, service }
}

describe('SalesOrderCloseoutQueryService', () => {
  it('按货件当前归属归集采购成本，并把整单付款与结算合计分开呈现', async () => {
    const { service } = createFixture()
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.order).toMatchObject({
      id: SALES_ORDER_ID,
      orderNo: 'SO-20261101-0001',
      completedAt: '2026-11-20T08:00:00.000Z',
    })
    expect(result.sales).toEqual({
      standardSubtotalAmount: '160000.00',
      lineSubtotalAmount: '165000.00',
      agreedTotalAmount: '165000.00',
      depositDueAmount: '50000.00',
      balanceDueAmount: '115000.00',
      receivedAmount: '165000.00',
      outstandingAmount: '0.00',
    })

    expect(result.purchases?.shipments.map(row => row.costAmount)).toEqual(['4000.00', '3000.00', null])
    expect(result.purchases?.totals).toEqual({
      ownedCostAmount: '7000.00',
      purchaseTotalAmount: '15000.00',
      paidAmount: '10000.00',
      outstandingAmount: '5000.00',
    })
    expect(result.purchases?.costIncompleteShipmentCount).toBe(1)
    expect(result.purchases?.orders).toEqual([
      {
        id: 'po-1', orderNo: 'PO-001', purchaseType: 'SALES_LINKED', orderStatus: 'CONFIRMED',
        paymentStatus: 'PARTIALLY_PAID', purchaseTotalAmount: '10000.00', paidAmount: '5000.00',
        outstandingAmount: '5000.00', ownedShipmentCount: 2, ownedCostAmount: '7000.00',
      },
      {
        id: 'po-2', orderNo: 'PO-002', purchaseType: 'STOCK', orderStatus: 'COMPLETED',
        paymentStatus: 'PAID', purchaseTotalAmount: '5000.00', paidAmount: '5000.00',
        outstandingAmount: '0.00', ownedShipmentCount: 1, ownedCostAmount: '0.00',
      },
    ])
    expect(result.purchases?.packagingTotals).toEqual({ amount: '800.00', pendingAmount: '500.00' })

    expect(result.receipts.receivedAmount).toBe('165000.00')
    expect(result.receipts.payments).toHaveLength(3)
    expect(result.receipts.inFlightCount).toBe(1)
    expect(result.receipts.inFlightAmount).toBe('1000.00')

    expect(result.settlements.totals).toEqual({
      codAmountTwd: '129000.00',
      ntdSurchargeAmountTwd: '6000.00',
      payableAmountCny: '4555.00',
      settlementAmountCny: '19098.85',
    })
    expect(result.settlements.supersededCount).toBe(1)
    expect(result.settlements.paymentFeeOnceCny).toBe('222.12')
    expect(result.settlements.items[1]?.salesAmount).toBe('165000.00')

    expect(result.closeout).toEqual({
      convertible: true,
      rateNote: null,
      rate: '5.2000',
      rateSource: 'SYSTEM',
      revenueCny: '31730.77',
      purchaseCostCny: '7000.00',
      packagingCostCny: '800.00',
      freightPayableCny: '4555.00',
      ntdSurchargeCny: '1153.85',
      paymentFeeCny: '222.12',
      invoiceCostCny: '0.00',
      grossProfitCny: '17999.80',
      grossMarginPercent: '56.73',
      purchaseCostIncomplete: true,
    })
  })

  it('关联已结算发票计入开发票成本，明细按发票域权限返回', async () => {
    const { service } = createFixture({
      invoiceRequests: [
        {
          id: 'invoice-1', invoiceNo: 'INV/20261201-0001', status: 'SETTLED',
          totalAmount: D('283500'), settleAmountCny: D('3302.00'),
          settledAt: new Date('2026-12-02T00:00:00.000Z'),
          createdAt: new Date('2026-12-01T00:00:00.000Z'),
          createdById: ISSUER_ID, createdBy: { displayName: 'SilnoGM' },
        },
        {
          id: 'invoice-2', invoiceNo: 'INV/20261201-0002', status: 'ISSUED',
          totalAmount: D('100000'), settleAmountCny: null,
          settledAt: null,
          createdAt: new Date('2026-12-03T00:00:00.000Z'),
          createdById: ISSUER_ID, createdBy: { displayName: 'SilnoGM' },
        },
      ],
    })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.invoices?.totals).toEqual({
      invoiceCostCny: '3302.00',
      linkedCount: 2,
      settledCount: 1,
      unsettledCount: 1,
      cancelledCount: 0,
    })
    expect(result.invoices?.items.map(item => item.invoiceNo)).toEqual(['INV/20261201-0001', 'INV/20261201-0002'])
    expect(result.closeout?.invoiceCostCny).toBe('3302.00')
    expect(result.closeout?.grossProfitCny).toBe('14697.80')
  })

  it('缺少发票读取权限时不返回发票明细段，但毛利仍扣减发票成本', async () => {
    const { service } = createFixture({
      permissions: ['sales-orders:read', 'purchase-orders:read'],
      invoiceRequests: [
        {
          id: 'invoice-1', invoiceNo: 'INV/20261201-0001', status: 'SETTLED',
          totalAmount: D('283500'), settleAmountCny: D('3302.00'),
          settledAt: new Date('2026-12-02T00:00:00.000Z'),
          createdAt: new Date('2026-12-01T00:00:00.000Z'),
          createdById: ISSUER_ID, createdBy: { displayName: 'SilnoGM' },
        },
      ],
    })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.invoices).toBeUndefined()
    expect(result.closeout?.invoiceCostCny).toBe('3302.00')
  })

  it('按分摊快照补充整行/本单/原单归属提示，但不改父级结算与毛利', async () => {
    const originOrderId = '44444444-4444-4444-8444-444444444444'
    const allocationSnapshot = {
      items: [],
      parties: [
        {
          target: 'CURRENT_ORDER',
          salesOrderId: SALES_ORDER_ID,
          salesOrderNo: 'SO-20261101-0001',
          codAmountTwd: '129000.00',
          ntdSurchargeAmountTwd: '1000.00',
          payableAmountCny: '4555.00',
          settlementAmountCny: '12419.69',
          salesAmount: '165000.00',
          paymentFeeAmountCny: '222.12',
        },
        {
          target: 'ORIGIN_ORDER',
          salesOrderId: originOrderId,
          salesOrderNo: 'SO-ORIGIN-0001',
          codAmountTwd: null,
          ntdSurchargeAmountTwd: '1700.00',
          payableAmountCny: null,
          settlementAmountCny: '-326.92',
          salesAmount: null,
          paymentFeeAmountCny: null,
        },
      ],
      parent: {
        codAmountTwd: '129000.00',
        ntdSurchargeAmountTwd: '2700.00',
        payableAmountCny: '4555.00',
        settlementAmountCny: '12092.77',
        salesAmount: '165000.00',
        paymentFeeAmountCny: '222.12',
      },
    }
    const { service } = createFixture({
      settlements: [settlement({
        ntdSurchargeAmountTwd: D('2700.00'),
        settlementAmountCny: D('12092.77'),
        allocationSnapshot,
      })],
      partyOrders: [
        { id: SALES_ORDER_ID, issuer: { id: ISSUER_ID, displayName: 'SilnoGM', profile: { avatarUrl: null } } },
        { id: originOrderId, issuer: { id: '55555555-5555-4555-8555-555555555555', displayName: '王扬磊', profile: { avatarUrl: null } } },
      ],
    })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.settlements.totals).toEqual({
      codAmountTwd: '129000.00',
      ntdSurchargeAmountTwd: '2700.00',
      payableAmountCny: '4555.00',
      settlementAmountCny: '12092.77',
    })
    expect(result.settlements.attribution).toEqual({
      ntd: {
        totalTwd: '2700.00',
        currentTwd: '1000.00',
        originTwd: '1700.00',
        companyTwd: '0.00',
        legacyTwd: '0.00',
        totalCny: '519.23',
        currentCny: '192.31',
        originCny: '326.92',
        companyCny: '0.00',
        legacyCny: '0.00',
        originIssuers: [{ displayName: '王扬磊', amountTwd: '1700.00' }],
        legacyCount: 0,
      },
      settlementAmount: {
        totalCny: '12092.77',
        currentCny: '12419.69',
        originCny: '-326.92',
        companyCny: '0.00',
        legacyCny: '0.00',
        legacyCount: 0,
      },
    })
    // 方案 A 只提示归属，父级毛利公式保持不变。
    expect(result.closeout?.ntdSurchargeCny).toBe('519.23')
    expect(result.closeout?.grossProfitCny).toBe('18634.42')
  })

  it('缺少采购读取权限时不返回采购段与核算段，但结算段仍按销售读取权限返回', async () => {
    const { prisma, service } = createFixture({ permissions: ['sales-orders:read'] })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.purchases).toBeUndefined()
    expect(result.closeout).toBeUndefined()
    expect(result.settlements.totals.payableAmountCny).toBe('4555.00')
    expect(prisma.purchaseOrderPart.findMany).not.toHaveBeenCalled()
    expect(prisma.packagingCostRequest.findMany).not.toHaveBeenCalled()
  })

  it('非台币订单不折算利润，返回原因码', async () => {
    const { service } = createFixture({ currencyCode: 'MYR' })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.closeout).toMatchObject({
      convertible: false,
      rateNote: 'NON_TWD_ORDER',
      rate: null,
      grossProfitCny: '0.00',
      grossMarginPercent: null,
    })
  })

  it('没有有效结算汇率时不折算利润，毛利率为空', async () => {
    const { service } = createFixture({ settlements: [] })
    const result = await service.get(SALES_ORDER_ID, ACTOR_ID)

    expect(result.closeout).toMatchObject({
      convertible: false,
      rateNote: 'NO_SETTLEMENT_RATE',
      rate: null,
      grossMarginPercent: null,
    })
  })

  it('订单不在数据范围时返回 404', async () => {
    const { service } = createFixture({ order: null })
    await expect(service.get(SALES_ORDER_ID, ACTOR_ID)).rejects.toMatchObject({
      status: HttpStatus.NOT_FOUND,
    })
  })
})
