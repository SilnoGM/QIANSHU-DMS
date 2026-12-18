import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AuditService } from '../audit/audit.service'
import { SalesOrderCompletionRepairService } from './sales-order-completion-repair.service'

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const ORDER_A = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const ORDER_B = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'

function candidate(id: string, orderNo: string) {
  return { id, orderNo, orderStatus: 'COMPLETED' as const }
}

function setup(options: {
  readonly actor?: { status: string, roles: Array<{ role: { code: string } }> } | null
  readonly candidates?: ReturnType<typeof candidate>[]
  readonly currentStatus?: 'COMPLETED' | 'PENDING_RECONCILIATION' | null
  readonly activeSettlement?: { id: string } | null
} = {}) {
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([]),
    salesOrder: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(
        options.currentStatus === null
          ? null
          : {
              id: ORDER_A,
              orderStatus: options.currentStatus ?? 'COMPLETED',
            },
      ),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    slhReconciliationSettlement: {
      findFirst: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(options.activeSettlement ?? null),
    },
    salesOrderStatusHistory: {
      create: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
  }
  const prisma = {
    user: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(
        options.actor === undefined
          ? { status: 'ACTIVE', roles: [{ role: { code: 'system_admin' } }] }
          : options.actor,
      ),
    },
    salesOrder: {
      findMany: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(options.candidates ?? []),
    },
    $transaction: jest.fn<
      Promise<unknown>,
      [(tx: typeof transaction) => Promise<unknown>, { timeout: number }]
    >(callback => callback(transaction)),
  }
  const audit = {
    record: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }
  const service = new SalesOrderCompletionRepairService(
    prisma as unknown as PrismaService,
    audit as unknown as AuditService,
  )
  return { audit, prisma, service, transaction }
}

describe('SalesOrderCompletionRepairService', () => {
  it('rejects an actor that is not an active system admin', async () => {
    const fixture = setup({ actor: { status: 'DISABLED', roles: [{ role: { code: 'system_admin' } }] } })
    await expect(fixture.service.run({ actorUserId: ACTOR_ID })).rejects.toMatchObject({
      code: 'SALES_ORDER_COMPLETION_REPAIR_ACTOR_INVALID',
    })
    expect(fixture.prisma.salesOrder.findMany).not.toHaveBeenCalled()
  })

  it('selects only completed zero-active-settlement orders and previews without writing', async () => {
    const fixture = setup({
      candidates: [candidate(ORDER_A, 'SO-1'), candidate(ORDER_B, 'SO-2')],
    })
    await expect(fixture.service.run({ actorUserId: ACTOR_ID })).resolves.toEqual({
      mode: 'DRY_RUN',
      candidates: 2,
      reopened: 2,
      skipped: 0,
      items: [
        { salesOrderId: ORDER_A, orderNo: 'SO-1', fromStatus: 'COMPLETED', outcome: 'REOPENED' },
        { salesOrderId: ORDER_B, orderNo: 'SO-2', fromStatus: 'COMPLETED', outcome: 'REOPENED' },
      ],
    })
    expect(fixture.prisma.salesOrder.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: {
        orderStatus: 'COMPLETED',
        reconciliationSettlements: { none: { status: 'ACTIVE' } },
      },
      orderBy: { id: 'asc' },
      take: 1000,
    }))
    expect(fixture.prisma.$transaction).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('reopens each candidate in its own transaction with history and audit', async () => {
    const fixture = setup({ candidates: [candidate(ORDER_A, 'SO-1')] })
    const result = await fixture.service.run({ apply: true, actorUserId: ACTOR_ID })
    expect(result).toMatchObject({ mode: 'APPLY', candidates: 1, reopened: 1, skipped: 0 })
    expect(fixture.prisma.$transaction).toHaveBeenCalledTimes(1)
    const lockSql = fixture.transaction.$queryRaw.mock.calls
      .map(call => (call[0] as { sql?: string }).sql ?? '')
      .find(sql => sql.includes('FOR UPDATE'))
    expect(lockSql).toBeDefined()
    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: ORDER_A },
      data: { orderStatus: 'PENDING_RECONCILIATION', version: { increment: 1 } },
    })
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledWith({
      data: {
        salesOrderId: ORDER_A,
        dimension: 'ORDER',
        fromStatus: 'COMPLETED',
        toStatus: 'PENDING_RECONCILIATION',
        reason: '完成口径调整：顺联航对账尚无有效结算，回退待对账',
        changedByUserId: ACTOR_ID,
      },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.transaction,
      expect.objectContaining({
        eventType: 'SALES_ORDER_ORDER_STATUS_CHANGED',
        actorUserId: ACTOR_ID,
        targetType: 'SALES_ORDER',
        targetId: ORDER_A,
        metadata: {
          automatic: true,
          fromStatus: 'COMPLETED',
          toStatus: 'PENDING_RECONCILIATION',
          trigger: 'COMPLETION_REPAIR',
        },
      }),
    )
  })

  it('skips orders whose state or settlement changed before the locked transaction', async () => {
    const changed = setup({
      candidates: [candidate(ORDER_A, 'SO-1')],
      currentStatus: 'PENDING_RECONCILIATION',
    })
    await expect(changed.service.run({ apply: true, actorUserId: ACTOR_ID })).resolves.toMatchObject({
      mode: 'APPLY', candidates: 1, reopened: 0, skipped: 1,
      items: [{ outcome: 'SKIPPED' }],
    })
    expect(changed.transaction.salesOrder.update).not.toHaveBeenCalled()
    expect(changed.audit.record).not.toHaveBeenCalled()

    const settled = setup({
      candidates: [candidate(ORDER_A, 'SO-1')],
      activeSettlement: { id: 'settlement-id' },
    })
    await expect(settled.service.run({ apply: true, actorUserId: ACTOR_ID })).resolves.toMatchObject({
      mode: 'APPLY', reopened: 0, skipped: 1,
    })
    expect(settled.transaction.salesOrder.update).not.toHaveBeenCalled()
    expect(settled.transaction.salesOrderStatusHistory.create).not.toHaveBeenCalled()
  })
})
