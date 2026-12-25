import type { AccessControlService } from '../access-control/access-control.service'
import type { DataScopeService } from '../access-control/data-scope.service'
import { Prisma } from '../../generated/prisma/client'
import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { DailyOperationsReportQueryService } from './daily-operations-report-query.service'

const ACTOR_ID = '11111111-1111-4111-8111-111111111111'
const OTHER_ID = '22222222-2222-4222-8222-222222222222'

const OPERATIONS_PERMISSIONS = [
  'invoice-requests:read',
  'advertising-recharges:read-self',
  'proxy-node-renewals:read-self',
  'operating-misc-expenses:read-self',
]
const FINANCE_PERMISSIONS = [
  'invoice-requests:read',
  'invoice-requests:read-all',
  'advertising-recharges:read',
  'proxy-node-renewals:read',
  'operating-misc-expenses:read',
  'data-scope:all',
]

function decimal(value: string) {
  return new Prisma.Decimal(value)
}

function createFixture(
  scope: 'SELF' | 'ALL',
  permissionCodes: readonly string[] = scope === 'SELF' ? OPERATIONS_PERMISSIONS : FINANCE_PERMISSIONS,
) {
  const prisma = {
    invoiceRequest: { findMany: jest.fn().mockResolvedValue([]) },
    advertisingRechargeRequest: { findMany: jest.fn().mockResolvedValue([]) },
    proxyNodeRenewalRequest: { findMany: jest.fn().mockResolvedValue([]) },
    operatingMiscExpense: { findMany: jest.fn().mockResolvedValue([]) },
    fundLedgerEntry: { findMany: jest.fn().mockResolvedValue([]) },
    user: {
      findFirst: jest.fn().mockResolvedValue(null),
      findUnique: jest.fn().mockResolvedValue(null),
      findMany: jest.fn().mockResolvedValue([]),
    },
  }
  const accessControl = {
    getPermissionCodes: jest.fn().mockResolvedValue([...permissionCodes]),
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(scope),
  }
  return {
    service: new DailyOperationsReportQueryService(
      prisma as unknown as PrismaService,
      accessControl as unknown as AccessControlService,
      dataScope as unknown as DataScopeService,
    ),
    prisma,
    accessControl,
    dataScope,
  }
}

function mockLedger(
  prisma: ReturnType<typeof createFixture>['prisma'],
  amounts: Readonly<Record<string, string>>,
) {
  prisma.fundLedgerEntry.findMany.mockResolvedValue(
    Object.entries(amounts).map(([batchId, amount]) => ({
      batchId,
      amount: decimal(amount),
    })),
  )
}

const QUERY = { dateFrom: '2026-12-01', dateTo: '2026-12-02' }

interface FindManyCall {
  readonly where?: Record<string, unknown>
  readonly select?: { readonly postings?: { readonly where?: unknown } }
}

function firstFindManyArg(mock: unknown): FindManyCall {
  const calls = (mock as { mock: { calls: unknown[][] } }).mock.calls
  return calls[0]?.[0] as FindManyCall
}

describe('DailyOperationsReportQueryService overview', () => {
  it('returns self-scoped four-domain data for operations staff', async () => {
    const { service, prisma } = createFixture('SELF')
    prisma.user.findUnique.mockResolvedValue({ displayName: '运营甲' })
    prisma.invoiceRequest.findMany.mockResolvedValue([{
      id: 'invoice-1',
      settledAt: new Date('2026-12-01T01:00:00.000Z'),
      settleAmountCny: decimal('100.00'),
      totalAmount: decimal('10000'),
      taxAmount: decimal('500'),
      fundPostingBatchId: 'batch-invoice',
    }])
    prisma.advertisingRechargeRequest.findMany.mockResolvedValue([{
      id: 'ad-1',
      paidAt: new Date('2026-12-02T01:00:00.000Z'),
      paymentAmountCny: decimal('50.00'),
      fundPostingBatchId: 'batch-ad',
    }])
    prisma.proxyNodeRenewalRequest.findMany.mockResolvedValue([{
      id: 'proxy-1',
      paidAt: new Date('2026-12-01T02:00:00.000Z'),
      renewalCostCny: decimal('30.00'),
      fundPostingBatchId: 'batch-proxy',
    }])
    prisma.operatingMiscExpense.findMany.mockResolvedValue([{
      id: 'misc-1',
      submittedAt: new Date('2026-12-01T03:00:00.000Z'),
      category: 'REPAIR',
      totalAmountCny: decimal('70.00'),
      postings: [{ id: 'posting-1', amount: decimal('70.00'), fundPostingBatchId: 'batch-misc' }],
    }])
    mockLedger(prisma, {
      'batch-invoice': '60.00',
      'batch-ad': '20.00',
      'batch-proxy': '10.00',
      'batch-misc': '30.00',
    })

    const result = await service.overview(QUERY, ACTOR_ID)

    expect(result.meta).toEqual({
      currencyCode: 'CNY',
      timeZone: 'Asia/Shanghai',
      dateFrom: '2026-12-01',
      dateTo: '2026-12-02',
      granularity: 'day',
      viewScope: 'SELF',
      canSelectIssuer: false,
      selectedIssuerUserId: ACTOR_ID,
      selectedIssuerName: '运营甲',
      visibleDomains: ['INVOICE', 'ADVERTISING', 'PROXY_NODE', 'MISC'],
    })
    expect(result.kpis.totalAmountCny).toBe('250.00')
    expect(result.kpis.companyAmountCny).toBe('120.00')
    expect(result.kpis.userAmountCny).toBe('130.00')
    expect(result.kpis.totalCount).toBe(4)
    expect(result.kpis.invoiceFaceAmountTwd).toBe('10000')
    expect(result.kpis.invoiceTaxAmountTwd).toBe('500')
    expect(result.trend).toEqual([
      expect.objectContaining({
        bucketStart: '2026-12-01',
        totalAmountCny: '200.00',
        invoiceAmountCny: '100.00',
        proxyNodeAmountCny: '30.00',
        miscAmountCny: '70.00',
        advertisingAmountCny: '0.00',
      }),
      expect.objectContaining({
        bucketStart: '2026-12-02',
        totalAmountCny: '50.00',
        advertisingAmountCny: '50.00',
      }),
    ])
    expect(result.miscCategoryDistribution.find(item => item.category === 'REPAIR')).toEqual({
      category: 'REPAIR',
      amountCny: '70.00',
      companyAmountCny: '30.00',
      userAmountCny: '40.00',
      count: 1,
    })

    expect(firstFindManyArg(prisma.invoiceRequest.findMany).where).toEqual({
      status: 'SETTLED',
      settledAt: {
        gte: new Date('2026-11-30T16:00:00.000Z'),
        lt: new Date('2026-12-02T16:00:00.000Z'),
      },
      createdById: ACTOR_ID,
    })
    expect(firstFindManyArg(prisma.advertisingRechargeRequest.findMany).where).toEqual({
      status: 'PAID',
      paidAt: {
        gte: new Date('2026-11-30T16:00:00.000Z'),
        lt: new Date('2026-12-02T16:00:00.000Z'),
      },
      applicantUserId: ACTOR_ID,
    })
    expect(firstFindManyArg(prisma.proxyNodeRenewalRequest.findMany).where).toEqual({
      status: 'COMPLETED',
      paidAt: {
        gte: new Date('2026-11-30T16:00:00.000Z'),
        lt: new Date('2026-12-02T16:00:00.000Z'),
      },
      applicantUserId: ACTOR_ID,
    })
    const miscArgs = firstFindManyArg(prisma.operatingMiscExpense.findMany)
    expect(miscArgs.where).toEqual({
      status: 'POSTED',
      submittedAt: {
        gte: new Date('2026-11-30T16:00:00.000Z'),
        lt: new Date('2026-12-02T16:00:00.000Z'),
      },
      postings: { some: { userId: ACTOR_ID } },
    })
    expect(miscArgs.select?.postings?.where).toEqual({ userId: ACTOR_ID })
  })

  it('rejects another issuer under self scope before querying data', async () => {
    const { service, prisma } = createFixture('SELF')
    await expect(service.overview({
      ...QUERY,
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'FORBIDDEN',
      publicMessage: '运营人员只能查看本人运营数据',
    })
    expect(prisma.invoiceRequest.findMany).not.toHaveBeenCalled()
  })

  it('allows full-scope roles to filter by a specific operations staff user', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findFirst.mockResolvedValue({ id: OTHER_ID, displayName: '运营乙' })
    prisma.invoiceRequest.findMany.mockResolvedValue([{
      id: 'invoice-1',
      settledAt: new Date('2026-12-01T01:00:00.000Z'),
      settleAmountCny: decimal('100.00'),
      totalAmount: decimal('10000'),
      taxAmount: decimal('500'),
      fundPostingBatchId: 'batch-invoice',
    }])
    mockLedger(prisma, { 'batch-invoice': '80.00' })

    const result = await service.overview({ ...QUERY, issuerUserId: OTHER_ID }, ACTOR_ID)

    expect(result.meta).toMatchObject({
      viewScope: 'ALL',
      canSelectIssuer: true,
      selectedIssuerUserId: OTHER_ID,
      selectedIssuerName: '运营乙',
    })
    expect(firstFindManyArg(prisma.invoiceRequest.findMany).where).toMatchObject({ createdById: OTHER_ID })
    expect(firstFindManyArg(prisma.advertisingRechargeRequest.findMany).where).toMatchObject({ applicantUserId: OTHER_ID })
    expect(firstFindManyArg(prisma.proxyNodeRenewalRequest.findMany).where).toMatchObject({ applicantUserId: OTHER_ID })
    const miscArgs = firstFindManyArg(prisma.operatingMiscExpense.findMany)
    expect(miscArgs.where).toMatchObject({ postings: { some: { userId: OTHER_ID } } })
    expect(miscArgs.select?.postings?.where).toEqual({ userId: OTHER_ID })
    expect(result.kpis.totalAmountCny).toBe('100.00')
    expect(result.kpis.companyAmountCny).toBe('80.00')
    expect(result.kpis.userAmountCny).toBe('20.00')
  })

  it('uses full-total and all-posting company split for all-operator view', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.operatingMiscExpense.findMany.mockResolvedValue([{
      id: 'misc-1',
      submittedAt: new Date('2026-12-01T03:00:00.000Z'),
      category: 'RENT_PROPERTY',
      totalAmountCny: decimal('100.00'),
      postings: [
        { id: 'posting-1', amount: decimal('40.00'), fundPostingBatchId: 'batch-1' },
        { id: 'posting-2', amount: decimal('60.00'), fundPostingBatchId: 'batch-2' },
      ],
    }])
    mockLedger(prisma, { 'batch-1': '20.00', 'batch-2': '30.00' })

    const result = await service.overview(QUERY, ACTOR_ID)

    expect(result.meta.viewScope).toBe('ALL')
    expect(result.meta.selectedIssuerUserId).toBeNull()
    expect(result.kpis.totalAmountCny).toBe('100.00')
    expect(result.kpis.companyAmountCny).toBe('50.00')
    expect(result.kpis.userAmountCny).toBe('50.00')
    expect(result.miscCategoryDistribution.find(item => item.category === 'RENT_PROPERTY')).toEqual({
      category: 'RENT_PROPERTY',
      amountCny: '100.00',
      companyAmountCny: '50.00',
      userAmountCny: '50.00',
      count: 1,
    })
    const miscArgs = firstFindManyArg(prisma.operatingMiscExpense.findMany)
    expect(miscArgs.where).toEqual({
      status: 'POSTED',
      submittedAt: {
        gte: new Date('2026-11-30T16:00:00.000Z'),
        lt: new Date('2026-12-02T16:00:00.000Z'),
      },
    })
    expect(miscArgs.select?.postings?.where).toBeUndefined()
  })

  it('hides domains without read permissions and does not query their tables', async () => {
    const { service, prisma } = createFixture('ALL', [
      'invoice-requests:read',
      'invoice-requests:read-all',
    ])
    prisma.invoiceRequest.findMany.mockResolvedValue([{
      id: 'invoice-1',
      settledAt: new Date('2026-12-01T01:00:00.000Z'),
      settleAmountCny: decimal('100.00'),
      totalAmount: decimal('10000'),
      taxAmount: decimal('500'),
      fundPostingBatchId: 'batch-invoice',
    }])
    mockLedger(prisma, { 'batch-invoice': '60.00' })

    const result = await service.overview(QUERY, ACTOR_ID)

    expect(result.meta.visibleDomains).toEqual(['INVOICE'])
    expect(result.kpis.categories).toHaveLength(1)
    expect(result.kpis.totalAmountCny).toBe('100.00')
    expect(result.miscCategoryDistribution).toEqual([])
    expect(prisma.advertisingRechargeRequest.findMany).not.toHaveBeenCalled()
    expect(prisma.proxyNodeRenewalRequest.findMany).not.toHaveBeenCalled()
    expect(prisma.operatingMiscExpense.findMany).not.toHaveBeenCalled()
  })

  it('rejects an unknown operator and invalid date range', async () => {
    const { service, prisma } = createFixture('ALL')
    await expect(service.overview({
      ...QUERY,
      issuerUserId: OTHER_ID,
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '指定的运营人员不存在',
    })
    await expect(service.overview({
      dateFrom: '2026-12-02',
      dateTo: '2026-12-01',
    }, ACTOR_ID)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      publicMessage: '开始日期不能晚于结束日期',
    })
    expect(prisma.invoiceRequest.findMany).not.toHaveBeenCalled()
  })
})

describe('DailyOperationsReportQueryService issuer options', () => {
  it('returns no switchable options for operations self scope', async () => {
    const { service, prisma } = createFixture('SELF')
    await expect(service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: false,
      items: [],
    })
    expect(prisma.user.findMany).not.toHaveBeenCalled()
  })

  it('lists operations staff for full-scope roles', async () => {
    const { service, prisma } = createFixture('ALL')
    prisma.user.findMany.mockResolvedValue([
      { id: OTHER_ID, displayName: '运营乙', status: 'ACTIVE' },
    ])
    await expect(service.issuerOptions(ACTOR_ID)).resolves.toEqual({
      canSelectIssuer: true,
      items: [{ userId: OTHER_ID, displayName: '运营乙', status: 'ACTIVE' }],
    })
    expect(prisma.user.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { roles: { some: { role: { code: 'operations_staff' } } } },
    }))
  })
})
