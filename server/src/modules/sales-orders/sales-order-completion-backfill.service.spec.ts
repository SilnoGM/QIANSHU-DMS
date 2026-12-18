import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { SalesOrderAutomaticStateService } from './sales-order-automatic-state.service'
import { SalesOrderCompletionBackfillService } from './sales-order-completion-backfill.service'

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const ORDER_A = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const ORDER_B = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
const ORDER_C = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'
const ORDER_D = 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'

const POSTED_AT = new Date('2026-12-14T00:00:00.000Z')

function candidate(id: string, orderNo: string, orderStatus: 'CONFIRMED' | 'PENDING_RECONCILIATION' = 'CONFIRMED') {
  return { id, orderNo, orderStatus }
}

function coverageRow(overrides: {
  readonly salesOrderId: string
  readonly posted: boolean
}) {
  return {
    fundPostedAt: overrides.posted ? POSTED_AT : null,
    batch: { completedAt: null },
    settlements: [{ salesOrderId: overrides.salesOrderId }],
    matchedLoadingItem: { shipment: null },
  }
}

function setup(options: {
  readonly actor?: { status: string, roles: Array<{ role: { code: string } }> } | null
  readonly candidates?: ReturnType<typeof candidate>[]
  readonly coverageRows?: readonly unknown[]
  readonly outcomes?: Readonly<Record<string, 'COMPLETED' | 'PENDING_RECONCILIATION' | 'NONE'>>
} = {}) {
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([]),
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
    slhReconciliationBatchLine: {
      findMany: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(options.coverageRows ?? []),
    },
    $transaction: jest.fn<
      Promise<unknown>,
      [(tx: typeof transaction) => Promise<unknown>, { timeout: number }]
    >(callback => callback(transaction)),
  }
  const automaticState = {
    advanceWhenEligible: jest.fn<Promise<string>, [unknown, unknown, string, string, unknown]>()
      .mockImplementation((_tx, _context, orderId) => Promise.resolve(options.outcomes?.[orderId] ?? 'NONE')),
  }
  const service = new SalesOrderCompletionBackfillService(
    prisma as unknown as PrismaService,
    automaticState as unknown as SalesOrderAutomaticStateService,
  )
  return { automaticState, prisma, service, transaction }
}

describe('SalesOrderCompletionBackfillService', () => {
  it('rejects an actor that is not an active system admin', async () => {
    const fixture = setup({ actor: { status: 'DISABLED', roles: [{ role: { code: 'system_admin' } }] } })
    await expect(fixture.service.run({ actorUserId: ACTOR_ID })).rejects.toMatchObject({
      code: 'SALES_ORDER_COMPLETION_BACKFILL_ACTOR_INVALID',
    })
    expect(fixture.prisma.salesOrder.findMany).not.toHaveBeenCalled()
  })

  it('previews the planned outcome without writing in dry-run mode', async () => {
    const fixture = setup({
      candidates: [
        candidate(ORDER_A, 'SO-1'),
        candidate(ORDER_B, 'SO-2', 'PENDING_RECONCILIATION'),
        candidate(ORDER_C, 'SO-3'),
        candidate(ORDER_D, 'SO-4', 'PENDING_RECONCILIATION'),
      ],
      coverageRows: [
        coverageRow({ salesOrderId: ORDER_A, posted: true }),
        // 已核对但未入账：仍不满足完成条件，待对账订单跳过。
        coverageRow({ salesOrderId: ORDER_D, posted: false }),
      ],
    })
    await expect(fixture.service.run({ actorUserId: ACTOR_ID })).resolves.toMatchObject({
      mode: 'DRY_RUN',
      candidates: 4,
      completed: 1,
      advancedToReconciliation: 1,
      skipped: 2,
      items: [
        { salesOrderId: ORDER_A, covered: true, allLinesPosted: true, outcome: 'COMPLETED' },
        // 已待对账且未覆盖：执行时不会产生状态变化，预览同样按跳过。
        { salesOrderId: ORDER_B, covered: false, allLinesPosted: false, outcome: 'SKIPPED' },
        // 已确认且未覆盖：会推进到待对账。
        { salesOrderId: ORDER_C, covered: false, allLinesPosted: false, outcome: 'PENDING_RECONCILIATION' },
        // 已覆盖但未入账：不会推进到已完成。
        { salesOrderId: ORDER_D, covered: true, allLinesPosted: false, outcome: 'SKIPPED' },
      ],
    })
    expect(fixture.prisma.$transaction).not.toHaveBeenCalled()
    expect(fixture.automaticState.advanceWhenEligible).not.toHaveBeenCalled()
  })

  it('advances each candidate in its own transaction and maps NONE to skipped', async () => {
    const fixture = setup({
      candidates: [candidate(ORDER_A, 'SO-1'), candidate(ORDER_B, 'SO-2')],
      coverageRows: [coverageRow({ salesOrderId: ORDER_A, posted: true })],
      outcomes: { [ORDER_A]: 'COMPLETED', [ORDER_B]: 'NONE' },
    })
    const result = await fixture.service.run({ apply: true, actorUserId: ACTOR_ID, notify: false })
    expect(result).toMatchObject({
      mode: 'APPLY',
      completed: 1,
      advancedToReconciliation: 0,
      skipped: 1,
    })
    expect(fixture.prisma.$transaction).toHaveBeenCalledTimes(2)
    // 每单先锁订单行再推进（事务初始化语句也会走 $queryRaw，这里只断言锁语句存在）。
    const lockSql = fixture.transaction.$queryRaw.mock.calls
      .map(call => (call[0] as { sql?: string }).sql ?? '')
      .find(sql => sql.includes('FOR UPDATE'))
    expect(lockSql).toBeDefined()
    expect(fixture.automaticState.advanceWhenEligible).toHaveBeenCalledTimes(2)
    for (const call of fixture.automaticState.advanceWhenEligible.mock.calls) {
      expect(call[3]).toBe('COMPLETION_BACKFILL')
      expect(call[4]).toEqual({ notify: false })
    }
  })
})
