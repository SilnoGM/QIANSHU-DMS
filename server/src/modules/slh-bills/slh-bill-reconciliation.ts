import type { Prisma } from '../../generated/prisma/client'

/**
 * 对账状态是「账单管理」与「账单对账」共用的桥：明细行二态、账单三态，
 * 两者取值不同但同源——账单三态只由明细行的对账情况汇总派生，不单独存储。
 * 本模块是这套取值的唯一定义处，接口层与派生逻辑都从这里取。
 */

/** 明细行对账状态：已对账由该行的对账时刻是否存在决定。 */
export type SlhBillLineReconciliationStatus = 'PENDING' | 'RECONCILED'

/** 账单对账状态：未对账 / 部分对账 / 对账完成。 */
export type SlhBillReconciliationStatus = 'PENDING' | 'PARTIAL' | 'COMPLETED'

/**
 * 批次成员行「钱已入账」的唯一口径：提前入账（`fund_posted_at`）或随完成批次入账
 * （批次 `completed_at`）。`fund_posted_at` 只标记「入账已核对项」的提前入账，
 * 完成批次正常入账的行没有它——两者必须取并集，不能只认 `fund_posted_at`。
 * 装柜明细行的「已对账」与账单行的「已入账」都从这里派生。
 */
export const POSTED_BATCH_LINE_WHERE = {
  OR: [
    { fundPostedAt: { not: null } },
    { batch: { completedAt: { not: null } } },
  ],
} satisfies Prisma.SlhReconciliationBatchLineWhereInput

/** 账单行已入账判定所需的结算快照：只传 ACTIVE 结算，归属同一批次行。 */
export interface SlhBillLinePostedSettlement {
  readonly status: string
  readonly batchLine: {
    readonly fundPostedAt: Date | null
    readonly batch: { readonly completedAt: Date | null }
  }
}

/** 账单行是否已入账：任一 ACTIVE 结算对应的批次行已入账（提前入账或批次完成）。 */
export function resolveSlhBillLinePosted(
  settlements: readonly SlhBillLinePostedSettlement[],
): boolean {
  return settlements.some(settlement => settlement.status === 'ACTIVE'
    && (settlement.batchLine.fundPostedAt !== null
      || settlement.batchLine.batch.completedAt !== null))
}

export function resolveSlhBillLineReconciliationStatus(reconciledAt: Date | null): SlhBillLineReconciliationStatus {
  return reconciledAt === null ? 'PENDING' : 'RECONCILED'
}

/**
 * 账单三态由明细行汇总派生：一条都没对 → 未对账；全部对完 → 对账完成；中间 → 部分对账。
 * 明细行数为 0 时按未对账处理（账单必然有明细，此分支只作防御）；已对账行数多于总行数时按完成处理，
 * 避免脏数据把状态卡在「部分对账」。
 */
export function resolveSlhBillReconciliationStatus(input: { lineCount: number, reconciledLineCount: number }): SlhBillReconciliationStatus {
  if (input.reconciledLineCount <= 0) {
    return 'PENDING'
  }
  return input.reconciledLineCount >= input.lineCount ? 'COMPLETED' : 'PARTIAL'
}
