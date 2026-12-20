import type { Prisma } from '../../../generated/prisma/client'
import {
  readSalesOrderReconciliationCoverage,
  resolveSalesOrderCompletionHold,
  type SalesOrderReconciliationCoverage,
} from './sales-order-reconciliation-state'

const ORDER_A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const ORDER_B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'

/**
 * 成员行的读取替身：覆盖与入账判定只依赖「有效结算归属」「当前货件归属」以及
 * 「提前入账标记 / 批次完成时间」三类事实。有 ACTIVE 结算时结算优先（与入账归组
 * postingOrderIdOf 同源），没有结算才看当前归属。
 */
function memberRow(overrides: {
  readonly settledOrderIds?: readonly string[]
  readonly ownerSalesOrderId?: string | null
  readonly ownerType?: 'SALES_ORDER' | 'STORAGE'
  readonly fundPostedAt?: Date | null
  readonly batchCompletedAt?: Date | null
} = {}) {
  const ownerSalesOrderId = overrides.ownerSalesOrderId === undefined ? null : overrides.ownerSalesOrderId
  return {
    fundPostedAt: overrides.fundPostedAt ?? null,
    batch: { completedAt: overrides.batchCompletedAt ?? null },
    settlements: (overrides.settledOrderIds ?? []).map(salesOrderId => ({ salesOrderId })),
    matchedLoadingItem: {
      shipment: ownerSalesOrderId === null
        ? null
        : {
            ownershipCurrent: {
              ownerType: overrides.ownerType ?? 'SALES_ORDER',
              ownerSalesOrderId,
            },
          },
    },
  }
}

function clientWith(rows: readonly unknown[]) {
  const findMany = jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(rows)
  return {
    findMany,
    client: {
      slhReconciliationBatchLine: { findMany },
    } as unknown as Prisma.TransactionClient,
  }
}

const postedState: SalesOrderReconciliationCoverage = {
  covered: true, unpostedLineCount: 0, allLinesPosted: true,
}
const inProgressState: SalesOrderReconciliationCoverage = {
  covered: true, unpostedLineCount: 1, allLinesPosted: false,
}
const uncoveredState: SalesOrderReconciliationCoverage = {
  covered: false, unpostedLineCount: 0, allLinesPosted: false,
}
const payable = { fulfillmentStatus: 'SIGNED', paymentStatus: 'PAID' } as const

describe('readSalesOrderReconciliationCoverage', () => {
  it('空入参不查询，结果按入参逐单给出（未覆盖时 allLinesPosted 为 false）', async () => {
    const empty = clientWith([])
    await expect(readSalesOrderReconciliationCoverage(empty.client, []))
      .resolves.toEqual(new Map())
    expect(empty.findMany).not.toHaveBeenCalled()

    const { client } = clientWith([
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: new Date('2026-12-14T00:00:00Z') }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A, ORDER_B])
    expect(states.get(ORDER_A)).toEqual({ covered: true, unpostedLineCount: 0, allLinesPosted: true })
    expect(states.get(ORDER_B)).toEqual({ covered: false, unpostedLineCount: 0, allLinesPosted: false })
  })

  it('已核对但未入账不算完成：fund_posted_at 与批次 completed_at 都为空时仍待核对入账', async () => {
    const { client } = clientWith([
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: null, batchCompletedAt: null }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A])
    expect(states.get(ORDER_A)).toEqual({ covered: true, unpostedLineCount: 1, allLinesPosted: false })
  })

  it('提前入账（fund_posted_at）或所属批次完成（completed_at）任一成立都算已入账', async () => {
    const early = clientWith([
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: new Date('2026-12-14T00:00:00Z') }),
    ])
    expect((await readSalesOrderReconciliationCoverage(early.client, [ORDER_A])).get(ORDER_A))
      .toEqual({ covered: true, unpostedLineCount: 0, allLinesPosted: true })

    const completedBatch = clientWith([
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: null, batchCompletedAt: new Date('2026-12-14T01:00:00Z') }),
    ])
    expect((await readSalesOrderReconciliationCoverage(completedBatch.client, [ORDER_A])).get(ORDER_A))
      .toEqual({ covered: true, unpostedLineCount: 0, allLinesPosted: true })
  })

  it('多行订单任一归属行未入账都不算完成，并累计未入账行数', async () => {
    const { client } = clientWith([
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: new Date('2026-12-14T00:00:00Z') }),
      memberRow({ settledOrderIds: [ORDER_A], fundPostedAt: null, batchCompletedAt: null }),
      memberRow({ ownerSalesOrderId: ORDER_A }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A])
    expect(states.get(ORDER_A)).toEqual({ covered: true, unpostedLineCount: 2, allLinesPosted: false })
  })

  it('有效结算归属优先：结算给 A 的行即使当前归属是 B，也只覆盖 A', async () => {
    const { client } = clientWith([
      memberRow({
        settledOrderIds: [ORDER_A],
        ownerSalesOrderId: ORDER_B,
        fundPostedAt: new Date('2026-12-14T00:00:00Z'),
      }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A, ORDER_B])
    expect(states.get(ORDER_A)).toEqual({ covered: true, unpostedLineCount: 0, allLinesPosted: true })
    expect(states.get(ORDER_B)).toEqual({ covered: false, unpostedLineCount: 0, allLinesPosted: false })
  })

  it('没有结算时看当前归属：只认 SALES_ORDER 归属，且未结算行不算入账', async () => {
    const { client } = clientWith([
      memberRow({ ownerSalesOrderId: ORDER_A }),
      memberRow({ ownerSalesOrderId: ORDER_B, ownerType: 'STORAGE' }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A, ORDER_B])
    expect(states.get(ORDER_A)).toEqual({ covered: true, unpostedLineCount: 1, allLinesPosted: false })
    expect(states.get(ORDER_B)).toEqual({ covered: false, unpostedLineCount: 0, allLinesPosted: false })
  })

  it('结算归属不在本次集合时不回落到当前归属：一行只归属一个订单', async () => {
    const { client } = clientWith([
      memberRow({ settledOrderIds: ['cccccccc-cccc-4ccc-8ccc-cccccccccccc'], ownerSalesOrderId: ORDER_A }),
    ])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A])
    expect(states.get(ORDER_A)).toEqual({ covered: false, unpostedLineCount: 0, allLinesPosted: false })
  })

  it('货件没有当前归属（备货采购）不归到任何订单名下', async () => {
    const { client } = clientWith([memberRow()])
    const states = await readSalesOrderReconciliationCoverage(client, [ORDER_A])
    expect(states.get(ORDER_A)).toEqual({ covered: false, unpostedLineCount: 0, allLinesPosted: false })
  })
})

describe('resolveSalesOrderCompletionHold', () => {
  it.each(['CONFIRMED', 'COMPLETED', 'CANCELLED'] as const)(
    '%s 订单不显示停留原因',
    (orderStatus) => {
      expect(resolveSalesOrderCompletionHold({ orderStatus, ...payable }, inProgressState)).toBeNull()
    },
  )

  it('待对账但未签收或未收齐：先提示收齐款项，计数字段保持契约形状', () => {
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', fulfillmentStatus: 'SEA_TRANSIT', paymentStatus: 'PAID' },
      uncoveredState,
    )).toEqual({ reason: 'PAYMENT_INCOMPLETE', pendingBatchCount: 0, unreconciledMemberCount: 0 })
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', fulfillmentStatus: 'SIGNED', paymentStatus: 'PARTIALLY_PAID' },
      uncoveredState,
    )).toEqual({ reason: 'PAYMENT_INCOMPLETE', pendingBatchCount: 0, unreconciledMemberCount: 0 })
  })

  it('待对账且已被账单覆盖但尚未全部核对入账：提示对账中', () => {
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', ...payable },
      inProgressState,
    )).toEqual({ reason: 'RECONCILIATION_IN_PROGRESS', pendingBatchCount: 0, unreconciledMemberCount: 0 })
  })

  it('待对账且全部归属行已核对入账：不显示原因（兜底，正常会被自动推进到已完成）', () => {
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', ...payable },
      postedState,
    )).toBeNull()
  })

  it('待对账且未被账单覆盖（含读取缺失）：等待账单对账', () => {
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', ...payable },
      uncoveredState,
    )).toEqual({ reason: 'AWAITING_RECONCILIATION_COVERAGE', pendingBatchCount: 0, unreconciledMemberCount: 0 })
    expect(resolveSalesOrderCompletionHold(
      { orderStatus: 'PENDING_RECONCILIATION', ...payable },
      undefined,
    )).toEqual({ reason: 'AWAITING_RECONCILIATION_COVERAGE', pendingBatchCount: 0, unreconciledMemberCount: 0 })
  })
})
