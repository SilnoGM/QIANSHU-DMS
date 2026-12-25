import { HttpStatus } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AccessControlService } from '../access-control/access-control.service'
import type { DataScopeService } from '../access-control/data-scope.service'
import { SalesOrderFundChangeQueryService } from './sales-order-fund-change-query.service'

const SALES_ORDER_ID = '11111111-1111-4111-8111-111111111111'
const ACTOR_ID = '22222222-2222-4222-8222-222222222222'
const ISSUER_ID = '33333333-3333-4333-8333-333333333333'
const ORIGIN_ORDER_ID = '44444444-4444-4444-8444-444444444444'
const ORIGIN_ISSUER_ID = '55555555-5555-4555-8555-555555555555'

const D = (value: string) => new Prisma.Decimal(value)

interface EntryFixture {
  readonly id: string
  readonly lineNo: number
  readonly accountTarget: 'USER' | 'COMPANY'
  readonly direction: 'CREDIT' | 'DEBIT'
  readonly amount: string
  readonly userId?: string | null
  readonly displayName?: string | null
}

function batchRow(input: {
  readonly id: string
  readonly batchNo?: string
  readonly summary?: string
  readonly businessNo?: string | null
  readonly metadata?: Record<string, unknown>
  readonly postedAt?: string
  readonly reversalOfBatchId?: string | null
  readonly reversalReason?: string | null
  readonly entries: readonly EntryFixture[]
  readonly sourceSnapshot?: Record<string, unknown> | null
}) {
  return {
    id: input.id,
    batchNo: input.batchNo ?? `FP-${input.id}`,
    postingTypeCodeSnapshot: 'ORDER_SETTLEMENT',
    postingTypeNameSnapshot: '订单结算',
    businessSourceCodeSnapshot: 'SLH_BILL_FINANCE_SETTLEMENT',
    businessSourceNameSnapshot: '顺联航账单结算',
    businessId: 'business-1',
    businessNo: input.businessNo ?? null,
    summary: input.summary ?? '资金变动',
    metadata: input.metadata ?? {},
    businessOccurredAt: new Date('2026-12-09T00:00:00.000Z'),
    postedAt: new Date(input.postedAt ?? '2026-12-09T00:00:00.000Z'),
    reversalOfBatchId: input.reversalOfBatchId ?? null,
    reversalReason: input.reversalReason ?? null,
    entries: input.entries.map(entry => ({
      id: entry.id,
      lineNo: entry.lineNo,
      accountTarget: entry.accountTarget,
      direction: entry.direction,
      amount: D(entry.amount),
      account: {
        ownerType: entry.accountTarget,
        userId: entry.userId ?? null,
        user: entry.accountTarget === 'COMPANY'
          ? null
          : {
              displayName: entry.displayName ?? '孔凤来',
              profile: { avatarUrl: null },
            },
      },
    })),
    sourceSnapshot: input.sourceSnapshot === undefined
      ? {
          headline: '来源说明',
          subjectName: '林测试',
          actionLabel: '资金变动',
          documentNo: 'DOC-1',
          linkKind: 'SALES_ORDER',
          linkId: SALES_ORDER_ID,
          detail: [{ label: '销售单', value: 'SO-20261209-0001' }],
        }
      : input.sourceSnapshot,
  }
}

const FINAL_BATCHES = [
  batchRow({
    id: 'batch-receipt',
    summary: '销售收款审核入账',
    entries: [
      { id: 'e-r1', lineNo: 1, accountTarget: 'USER', direction: 'CREDIT', amount: '100.00', userId: ISSUER_ID },
    ],
  }),
  batchRow({
    id: 'batch-settlement-current',
    summary: '结算入账',
    metadata: { allocationTarget: 'CURRENT_ORDER', allocationOrderNo: 'SO-20261209-0001' },
    entries: [
      { id: 'e-s1', lineNo: 1, accountTarget: 'USER', direction: 'CREDIT', amount: '70.00', userId: ISSUER_ID },
      { id: 'e-s2', lineNo: 2, accountTarget: 'COMPANY', direction: 'CREDIT', amount: '30.00' },
    ],
  }),
  batchRow({
    id: 'batch-settlement-company-charge',
    summary: '公司承担杂费',
    metadata: { allocationTarget: 'COMPANY', allocationOrderNo: null },
    entries: [
      { id: 'e-c1', lineNo: 1, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '9.00' },
    ],
  }),
  batchRow({
    id: 'batch-fee',
    summary: '金流费',
    metadata: { allocationTarget: 'CURRENT_ORDER', allocationOrderNo: 'SO-20261209-0001' },
    entries: [
      { id: 'e-f1', lineNo: 1, accountTarget: 'USER', direction: 'DEBIT', amount: '7.00', userId: ISSUER_ID },
      { id: 'e-f2', lineNo: 2, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '3.00' },
    ],
  }),
  batchRow({
    id: 'batch-origin-side',
    summary: '原单分摊扣费',
    metadata: { allocationTarget: 'ORIGIN_ORDER', allocationOrderNo: 'SO-20261209-0001' },
    entries: [
      { id: 'e-o1', lineNo: 1, accountTarget: 'USER', direction: 'DEBIT', amount: '30.00', userId: ISSUER_ID },
      { id: 'e-o2', lineNo: 2, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '5.00' },
    ],
  }),
  batchRow({
    id: 'batch-purchase',
    summary: '采购尾款付款',
    entries: [
      { id: 'e-p1', lineNo: 1, accountTarget: 'USER', direction: 'DEBIT', amount: '40.00', userId: ISSUER_ID },
      { id: 'e-p2', lineNo: 2, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '10.00' },
    ],
  }),
  batchRow({
    id: 'batch-purchase-reversal',
    summary: '采购付款冲正',
    reversalOfBatchId: 'batch-purchase',
    reversalReason: '重复付款',
    entries: [
      { id: 'e-pr1', lineNo: 1, accountTarget: 'USER', direction: 'CREDIT', amount: '40.00', userId: ISSUER_ID },
      { id: 'e-pr2', lineNo: 2, accountTarget: 'COMPANY', direction: 'CREDIT', amount: '10.00' },
    ],
  }),
  batchRow({
    id: 'batch-packaging',
    summary: '打木架费用付款',
    entries: [
      { id: 'e-k1', lineNo: 1, accountTarget: 'USER', direction: 'DEBIT', amount: '20.00', userId: ISSUER_ID },
      { id: 'e-k2', lineNo: 2, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '5.00' },
    ],
  }),
  batchRow({
    id: 'batch-storage',
    summary: '寄仓货物成本退还',
    entries: [
      { id: 'e-st1', lineNo: 1, accountTarget: 'USER', direction: 'CREDIT', amount: '10.00', userId: ISSUER_ID },
      { id: 'e-st2', lineNo: 2, accountTarget: 'COMPANY', direction: 'CREDIT', amount: '2.00' },
    ],
  }),
  batchRow({
    id: 'batch-sea',
    summary: '海快结算',
    entries: [
      { id: 'e-sea1', lineNo: 1, accountTarget: 'USER', direction: 'CREDIT', amount: '50.00', userId: ISSUER_ID },
      { id: 'e-sea2', lineNo: 2, accountTarget: 'COMPANY', direction: 'CREDIT', amount: '5.00' },
    ],
  }),
]

const SLH_BATCH_ROWS = [
  { id: 'batch-settlement-current', businessId: 'settlement-1', postingTypeCodeSnapshot: 'ORDER_SETTLEMENT', metadata: { allocationTarget: 'CURRENT_ORDER', allocationOrderNo: 'SO-20261209-0001' } },
  { id: 'batch-settlement-company-charge', businessId: 'settlement-1', postingTypeCodeSnapshot: 'SLH_BILL_COMPANY_ALLOCATION', metadata: { allocationTarget: 'COMPANY', allocationOrderNo: null } },
  { id: 'batch-settlement-origin', businessId: 'settlement-1', postingTypeCodeSnapshot: 'ORDER_SETTLEMENT', metadata: { allocationTarget: 'ORIGIN_ORDER', allocationOrderNo: 'SO-ORIGIN-0001' } },
  { id: 'batch-fee', businessId: SALES_ORDER_ID, postingTypeCodeSnapshot: 'FULL_FLOW_PAYMENT_FEE', metadata: { allocationTarget: 'CURRENT_ORDER', allocationOrderNo: 'SO-20261209-0001' } },
  { id: 'batch-origin-side', businessId: 'other-settlement', postingTypeCodeSnapshot: 'ORDER_SETTLEMENT', metadata: { allocationTarget: 'ORIGIN_ORDER', allocationOrderNo: 'SO-20261209-0001' } },
]

function createFixture(options: {
  permissions?: string[]
  order?: unknown
  invoiceRequests?: unknown[]
  extraBatches?: ReturnType<typeof batchRow>[]
} = {}) {
  const prisma = {
    salesOrder: {
      findFirst: jest.fn().mockResolvedValue(options.order === undefined
        ? {
            id: SALES_ORDER_ID,
            orderNo: 'SO-20261209-0001',
            issuerUserId: ISSUER_ID,
          }
        : options.order),
      findMany: jest.fn().mockResolvedValue([
        {
          id: ORIGIN_ORDER_ID,
          issuer: { id: ORIGIN_ISSUER_ID, displayName: '王扬磊', profile: { avatarUrl: null } },
        },
        {
          id: SALES_ORDER_ID,
          issuer: { id: ISSUER_ID, displayName: '孔凤来', profile: { avatarUrl: null } },
        },
      ]),
    },
    salesOrderPayment: {
      findMany: jest.fn().mockResolvedValue([
        { origin: 'REVIEWED', fundPostingBatchId: 'batch-receipt', fundReversalBatchId: null },
        { origin: 'COD_SETTLEMENT', fundPostingBatchId: 'batch-settlement-current', fundReversalBatchId: null },
      ]),
    },
    purchaseOrderPayment: {
      findMany: jest.fn().mockImplementation((args: { where?: Record<string, unknown> }) => {
        if (args.where?.['purchaseOrderId'] !== undefined) {
          return Promise.resolve([
            {
              amount: D('500.00'),
              paidAt: new Date('2026-12-08T00:00:00.000Z'),
              paymentType: 'DEPOSIT',
              voidedAt: null,
              purchaseOrder: { orderNo: 'PO-STOCK' },
            },
          ])
        }
        return Promise.resolve([
          {
            id: 'purchase-payment-1',
            amount: D('50.00'),
            paidAt: new Date('2026-12-08T00:00:00.000Z'),
            paymentType: 'BALANCE',
            voidedAt: null,
            fundPostingBatchId: 'batch-purchase',
            fundReversalBatchId: 'batch-purchase-reversal',
          },
        ])
      }),
    },
    purchaseOrderPart: {
      findMany: jest.fn().mockResolvedValue([{ purchaseOrderId: 'po-stock' }]),
    },
    packagingCostRequest: {
      findMany: jest.fn().mockResolvedValue([
        { id: 'pkg-1', shipmentNo: 'SHIP-1', packagingTypeName: '木架' },
      ]),
    },
    shipmentStorageRecord: {
      findMany: jest.fn().mockResolvedValue([
        { id: 'storage-1', shipmentNoSnapshot: 'SHIP-1' },
      ]),
    },
    shipmentCostEvent: {
      findMany: jest.fn().mockResolvedValue([
        { id: 'event-1', storageRecordId: 'storage-1', direction: 'RELEASE', fundPostingBatchIds: ['batch-storage'] },
      ]),
    },
    slhReconciliationSettlement: {
      findMany: jest.fn().mockResolvedValue([
        {
          id: 'settlement-1',
          status: 'ACTIVE',
          allocationSnapshot: {
            items: [],
            parties: [
              {
                target: 'CURRENT_ORDER',
                salesOrderId: SALES_ORDER_ID,
                salesOrderNo: 'SO-20261209-0001',
                codAmountTwd: '1000.00',
                ntdSurchargeAmountTwd: '1000.00',
                payableAmountCny: '0.00',
                settlementAmountCny: '70.00',
                salesAmount: '1000.00',
                paymentFeeAmountCny: '0.00',
              },
              {
                target: 'ORIGIN_ORDER',
                salesOrderId: ORIGIN_ORDER_ID,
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
              codAmountTwd: '1000.00',
              ntdSurchargeAmountTwd: '2700.00',
              payableAmountCny: '0.00',
              settlementAmountCny: '-256.92',
              salesAmount: '1000.00',
              paymentFeeAmountCny: '0.00',
            },
          },
        },
      ]),
    },
    slhSeaExpressSettlement: {
      findMany: jest.fn().mockResolvedValue([
        { id: 'sea-1', status: 'ACTIVE', postingBatchIds: ['batch-sea'] },
      ]),
    },
    youjiSeaExpressSettlement: {
      findMany: jest.fn().mockResolvedValue([]),
    },
    invoiceRequest: {
      findMany: jest.fn().mockResolvedValue(options.invoiceRequests ?? []),
    },
    fundPostingBatch: {
      findMany: jest.fn().mockImplementation((args: { select?: Record<string, unknown>, where?: Record<string, unknown> }) => {
        if (args.select?.['entries'] !== undefined) {
          return Promise.resolve([...FINAL_BATCHES, ...(options.extraBatches ?? [])])
        }
        if (args.where?.['reversalOfBatchId'] !== undefined) {
          return Promise.resolve([
            { id: 'batch-purchase-reversal', reversalOfBatchId: 'batch-purchase', reversalReason: '重复付款' },
          ])
        }
        if (args.where?.['businessSourceCodeSnapshot'] === 'PACKAGING_COST') {
          return Promise.resolve([{ id: 'batch-packaging', businessId: 'pkg-1' }])
        }
        if (typeof args.where?.['businessSourceCodeSnapshot'] === 'object') {
          return Promise.resolve(SLH_BATCH_ROWS)
        }
        return Promise.resolve([])
      }),
    },
  }
  const dataScope = { resolve: jest.fn().mockResolvedValue('ALL') }
  const access = {
    getPermissionCodes: jest.fn().mockResolvedValue(options.permissions ?? [
      'sales-orders:read',
      'purchase-orders:read',
      'packaging-costs:read',
      'shipment-storage:read',
      'invoice-requests:read',
      'invoice-requests:read-all',
    ]),
  }
  const service = new SalesOrderFundChangeQueryService(
    prisma as unknown as PrismaService,
    dataScope as unknown as DataScopeService,
    access as unknown as AccessControlService,
  )
  return { prisma, dataScope, access, service }
}

describe('SalesOrderFundChangeQueryService', () => {
  it('按批次归集所有来源，业务净额含公司/其他账户，个人净额只统计本单出单人', async () => {
    const { service } = createFixture()
    const result = await service.get(SALES_ORDER_ID, {}, ACTOR_ID)

    expect(result.total).toBe(10)
    expect(result.items.map(item => item.batchId)).toEqual([
      'batch-receipt',
      'batch-settlement-current',
      'batch-settlement-company-charge',
      'batch-fee',
      'batch-origin-side',
      'batch-purchase',
      'batch-purchase-reversal',
      'batch-packaging',
      'batch-storage',
      'batch-sea',
    ])
    expect(result.categoryCounts).toEqual({
      RECEIPT: 1,
      PURCHASE: 2,
      PACKAGING: 1,
      STORAGE: 1,
      SLH_SETTLEMENT: 4,
      SEA_EXPRESS: 1,
      INVOICE_COST: 0,
      OTHER: 0,
    })
    expect(result.totals).toEqual({
      business: { inflowCny: '317.00', outflowCny: '129.00', netCny: '188.00' },
      personal: { inflowCny: '270.00', outflowCny: '97.00', netCny: '173.00', hasEntries: true },
    })
    expect(result.hiddenCategories).toEqual([])
    expect(result.references).toEqual({
      sharedPurchases: [{
        purchaseOrderNo: 'PO-STOCK',
        paidAmountCny: '500.00',
        paymentCount: 1,
        latestPaidAt: '2026-12-08T00:00:00.000Z',
      }],
      originTransfers: [{
        issuerDisplayName: '王扬磊',
        amountCny: '326.92',
        count: 1,
      }],
    })

    const settlement = result.items.find(item => item.batchId === 'batch-settlement-current')
    expect(settlement).toMatchObject({
      category: 'SLH_SETTLEMENT',
      sourceRole: 'CURRENT_ORDER',
      accountSummary: 'CURRENT_AND_COMPANY',
      signedAmountCny: '100.00',
      direction: 'IN',
      reversalStatus: 'NONE',
    })
    expect(settlement?.note).toContain('含代收回填')
    expect(result.items.find(item => item.batchId === 'batch-settlement-company-charge')).toMatchObject({
      accountSummary: 'COMPANY_ONLY',
      signedAmountCny: '-9.00',
    })
    expect(result.items.find(item => item.batchId === 'batch-origin-side')).toMatchObject({
      sourceRole: 'ORIGIN_ORDER',
      accountSummary: 'CURRENT_AND_COMPANY',
      signedAmountCny: '-35.00',
    })
    expect(result.items.find(item => item.batchId === 'batch-purchase')).toMatchObject({
      reversalStatus: 'REVERSED',
      reversalReason: '重复付款',
    })
    expect(result.items.find(item => item.batchId === 'batch-purchase-reversal')).toMatchObject({
      reversalStatus: 'REVERSAL',
      reversalReason: '重复付款',
    })
    // 本单结算里的原单目标不属于本单账户，不进入主列表。
    expect(result.items.some(item => item.batchId === 'batch-settlement-origin')).toBe(false)
  })

  it('分页只影响列表，汇总按当前筛选的全量批次计算', async () => {
    const { service } = createFixture()
    const result = await service.get(SALES_ORDER_ID, { page: 1, pageSize: 3, category: 'SLH_SETTLEMENT' }, ACTOR_ID)

    expect(result.items).toHaveLength(3)
    expect(result.total).toBe(4)
    expect(result.items.every(item => item.category === 'SLH_SETTLEMENT')).toBe(true)
    expect(result.totals).toEqual({
      business: { inflowCny: '100.00', outflowCny: '54.00', netCny: '46.00' },
      personal: { inflowCny: '70.00', outflowCny: '37.00', netCny: '33.00', hasEntries: true },
    })
    // 类别计数字段仍是全量。
    expect(result.categoryCounts.SLH_SETTLEMENT).toBe(4)
    expect(result.categoryCounts.RECEIPT).toBe(1)
  })

  it('方向筛选只保留对应净额的批次', async () => {
    const { service } = createFixture()
    const result = await service.get(SALES_ORDER_ID, { direction: 'OUT' }, ACTOR_ID)

    expect(result.total).toBe(5)
    expect(result.items.every(item => item.direction === 'OUT')).toBe(true)
    expect(result.totals.business.netCny).toBe('-129.00')
  })

  it('缺少采购/包装/寄仓权限时隐藏对应类别并给出提示', async () => {
    const { prisma, service } = createFixture({ permissions: ['sales-orders:read'] })
    const result = await service.get(SALES_ORDER_ID, {}, ACTOR_ID)

    expect(result.hiddenCategories).toEqual(['PURCHASE', 'PACKAGING', 'STORAGE', 'INVOICE_COST'])
    expect(result.categoryCounts.PURCHASE).toBe(0)
    expect(result.categoryCounts.PACKAGING).toBe(0)
    expect(result.categoryCounts.STORAGE).toBe(0)
    expect(result.categoryCounts.INVOICE_COST).toBe(0)
    expect(result.references.sharedPurchases).toEqual([])
    expect(prisma.purchaseOrderPayment.findMany).not.toHaveBeenCalled()
    expect(prisma.packagingCostRequest.findMany).not.toHaveBeenCalled()
    expect(prisma.shipmentStorageRecord.findMany).not.toHaveBeenCalled()
  })

  it('把关联已结算发票的资金批次归入开发票成本并参与净额', async () => {
    const { service } = createFixture({
      invoiceRequests: [{ fundPostingBatchId: 'batch-invoice' }],
      extraBatches: [batchRow({
        id: 'batch-invoice',
        summary: '开票服务费及邮寄费',
        businessNo: 'INV/20261201-0001',
        sourceSnapshot: {
          headline: '测试公司 · 开票服务费及邮寄费',
          subjectName: '测试公司',
          actionLabel: '开票服务费及邮寄费',
          documentNo: 'INV/20261201-0001',
          linkKind: 'INVOICE_REQUEST',
          linkId: 'invoice-1',
          detail: [{ label: '发票金额', value: '283500' }],
        },
        entries: [
          { id: 'e-inv1', lineNo: 1, accountTarget: 'USER', direction: 'DEBIT', amount: '6.00', userId: ISSUER_ID },
          { id: 'e-inv2', lineNo: 2, accountTarget: 'COMPANY', direction: 'DEBIT', amount: '4.00' },
        ],
      })],
    })
    const result = await service.get(SALES_ORDER_ID, {}, ACTOR_ID)

    expect(result.total).toBe(11)
    expect(result.categoryCounts.INVOICE_COST).toBe(1)
    const invoice = result.items.find(item => item.batchId === 'batch-invoice')
    expect(invoice).toMatchObject({
      category: 'INVOICE_COST',
      sourceRole: 'CURRENT_ORDER',
      signedAmountCny: '-10.00',
      direction: 'OUT',
      accountSummary: 'CURRENT_AND_COMPANY',
    })
    expect(result.totals.business).toEqual({ inflowCny: '317.00', outflowCny: '139.00', netCny: '178.00' })
    expect(result.totals.personal).toEqual({ inflowCny: '270.00', outflowCny: '103.00', netCny: '167.00', hasEntries: true })
  })

  it('缺少发票读取权限时不查询也不展示开发票成本类别', async () => {
    const { prisma, service } = createFixture({ permissions: [
      'sales-orders:read',
      'purchase-orders:read',
      'packaging-costs:read',
      'shipment-storage:read',
    ] })
    const result = await service.get(SALES_ORDER_ID, {}, ACTOR_ID)
    expect(result.hiddenCategories).toContain('INVOICE_COST')
    expect(result.categoryCounts.INVOICE_COST).toBe(0)
    expect(prisma.invoiceRequest.findMany).not.toHaveBeenCalled()
  })

  it('订单不在数据范围时返回 404', async () => {
    const { service } = createFixture({ order: null })
    await expect(service.get(SALES_ORDER_ID, {}, ACTOR_ID)).rejects.toMatchObject({
      status: HttpStatus.NOT_FOUND,
    })
  })
})
