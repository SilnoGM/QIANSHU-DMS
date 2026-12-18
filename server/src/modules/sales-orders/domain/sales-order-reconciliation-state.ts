import type { Prisma } from '../../../generated/prisma/client'
import type {
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentStatus,
  SalesOrderStatus,
} from '../../../generated/prisma/enums'

/**
 * 订单级对账进度：订单在顺联航对账批次中的归属成员行，以及这些行是否已全部核对入账。
 *
 * 归属规则必须与入账归组（`postingOrderIdOf`）同源，否则调货（货件归属转移）后会出现
 * 「钱记给了 B、覆盖却算在 A」：
 * 1. 成员行已有有效结算（ACTIVE）→ 取结算记录上的 `sales_order_id`（核对当时冻结的归属）；
 * 2. 成员行还没有结算 → 取货件的当前销售归属（`ownership_current`，owner_type 为 SALES_ORDER）。
 *
 * 「已核对且已入账」的判定：该行有 ACTIVE 结算，且 `fund_posted_at` 非空或所属批次
 * `completed_at` 非空。完成批次只写批次完成时间、不写 `fund_posted_at`，两列必须取并集。
 * 判定与入账归组（`postingOrderIdOf`）逐字一致：对账域不读归属事件状态，这里也不读，
 * 否则同一条成员行会在「入账记给谁」和「算不算被覆盖」上给出不同答案。
 */
export interface SalesOrderReconciliationCoverage {
  /** 是否被任意顺联航对账批次的成员行覆盖（归属本单的成员行数 > 0）。 */
  readonly covered: boolean
  /** 归属本单的成员行中尚未完成核对入账的行数；未被覆盖时为 0。 */
  readonly unpostedLineCount: number
  /** 归属本单的成员行是否全部已核对并入账；未被覆盖时为 false。 */
  readonly allLinesPosted: boolean
}

/** 待对账订单停在「待对账」的可见原因（完成判定见自动状态服务）。 */
export type SalesOrderCompletionHoldReason
  = | 'AWAITING_RECONCILIATION_COVERAGE'
    | 'RECONCILIATION_IN_PROGRESS'
    | 'PAYMENT_INCOMPLETE'

/**
 * `pendingBatchCount` / `unreconciledMemberCount` 是历史契约字段：完成口径改为
 * 「已签收 + 已付清 + 全部归属成员行已核对入账」后不再下发批次/行计数，两个计数恒为 0，
 * 保留字段只为不破坏列表/详情的前端读取。
 */
export interface SalesOrderCompletionHold {
  readonly reason: SalesOrderCompletionHoldReason
  readonly pendingBatchCount: number
  readonly unreconciledMemberCount: number
}

const NO_COVERAGE: SalesOrderReconciliationCoverage = Object.freeze({
  covered: false,
  unpostedLineCount: 0,
  allLinesPosted: false,
})

const HOLD_COUNTS = Object.freeze({
  pendingBatchCount: 0,
  unreconciledMemberCount: 0,
})

/**
 * 停留原因与自动状态服务的完成判定共用同一份对账进度事实，保证「为什么没自动完成」的
 * 展示口径与推进口径不漂移：
 * - 不满足签收/付清前置 → PAYMENT_INCOMPLETE；
 * - 待对账但尚未被任何批次覆盖 → AWAITING_RECONCILIATION_COVERAGE；
 * - 已被批次覆盖、但仍有归属成员行未核对入账 → RECONCILIATION_IN_PROGRESS；
 * - 全部归属成员行已核对入账 → null（正常会被自动推进到已完成，这里兜底不显示原因）。
 */
export function resolveSalesOrderCompletionHold(
  order: {
    readonly orderStatus: SalesOrderStatus
    readonly fulfillmentStatus: SalesOrderFulfillmentStatus
    readonly paymentStatus: SalesOrderPaymentStatus
  },
  state: SalesOrderReconciliationCoverage | undefined,
): SalesOrderCompletionHold | null {
  if (order.orderStatus !== 'PENDING_RECONCILIATION') {
    return null
  }
  if (order.fulfillmentStatus !== 'SIGNED' || order.paymentStatus !== 'PAID') {
    return { reason: 'PAYMENT_INCOMPLETE', ...HOLD_COUNTS }
  }
  // 读取缺失按未覆盖处理：宁可提示「等待账单对账」，也不要把没被覆盖的订单显示成
  // 即将自动完成。
  if (state === undefined || !state.covered) {
    return { reason: 'AWAITING_RECONCILIATION_COVERAGE', ...HOLD_COUNTS }
  }
  if (!state.allLinesPosted) {
    return { reason: 'RECONCILIATION_IN_PROGRESS', ...HOLD_COUNTS }
  }
  return null
}

/**
 * 批量读取订单级对账进度：列表页一次覆盖当页全部待对账订单，详情页传单个主键。
 * 调用方可以传事务客户端（自动状态服务在持锁事务内）或常规客户端（读路径）。
 */
export async function readSalesOrderReconciliationCoverage(
  client: Prisma.TransactionClient,
  salesOrderIds: readonly string[],
): Promise<ReadonlyMap<string, SalesOrderReconciliationCoverage>> {
  if (salesOrderIds.length === 0) {
    return new Map()
  }
  const ids = [...salesOrderIds]
  const rows = await client.slhReconciliationBatchLine.findMany({
    where: {
      OR: [
        // 已有有效结算：按结算归属判定。
        { settlements: { some: { status: 'ACTIVE', salesOrderId: { in: ids } } } },
        // 尚未结算：按当前销售归属判定。
        {
          settlements: { none: { status: 'ACTIVE' } },
          matchedLoadingItem: {
            shipment: {
              ownershipCurrent: {
                ownerType: 'SALES_ORDER',
                ownerSalesOrderId: { in: ids },
              },
            },
          },
        },
      ],
    },
    select: {
      fundPostedAt: true,
      batch: { select: { completedAt: true } },
      settlements: { where: { status: 'ACTIVE' }, select: { salesOrderId: true } },
      matchedLoadingItem: {
        select: {
          shipment: {
            select: {
              ownershipCurrent: {
                select: { ownerType: true, ownerSalesOrderId: true },
              },
            },
          },
        },
      },
    },
  })
  const requested = new Set(ids)
  const covered = new Set<string>()
  const unpostedByOrder = new Map<string, number>()
  const accumulate = (salesOrderId: string, posted: boolean): void => {
    covered.add(salesOrderId)
    if (!posted) {
      unpostedByOrder.set(salesOrderId, (unpostedByOrder.get(salesOrderId) ?? 0) + 1)
    }
  }
  for (const row of rows) {
    // 提前入账写 fund_posted_at；完成批次只写 completed_at，两列任一成立即视为已入账。
    const posted = row.fundPostedAt !== null || row.batch.completedAt !== null
    const settledOrderIds = row.settlements
      .map(settlement => settlement.salesOrderId)
      .filter(salesOrderId => requested.has(salesOrderId))
    if (settledOrderIds.length > 0) {
      for (const salesOrderId of settledOrderIds) {
        accumulate(salesOrderId, posted)
      }
      continue
    }
    // 有结算但归属不在本次集合：这一行已经归属别人的订单，不回落到当前归属。
    if (row.settlements.length > 0) {
      continue
    }
    const ownership = row.matchedLoadingItem.shipment?.ownershipCurrent
    if (ownership === null || ownership === undefined) {
      continue
    }
    if (ownership.ownerType !== 'SALES_ORDER') {
      continue
    }
    const ownerSalesOrderId = ownership.ownerSalesOrderId
    if (ownerSalesOrderId !== null && requested.has(ownerSalesOrderId)) {
      // 未结算的成员行按当前归属归到订单，但仍未核对入账。
      accumulate(ownerSalesOrderId, false)
    }
  }
  const states = new Map<string, SalesOrderReconciliationCoverage>()
  for (const salesOrderId of ids) {
    if (!covered.has(salesOrderId)) {
      states.set(salesOrderId, NO_COVERAGE)
      continue
    }
    const unpostedLineCount = unpostedByOrder.get(salesOrderId) ?? 0
    states.set(salesOrderId, {
      covered: true,
      unpostedLineCount,
      allLinesPosted: unpostedLineCount === 0,
    })
  }
  return states
}
