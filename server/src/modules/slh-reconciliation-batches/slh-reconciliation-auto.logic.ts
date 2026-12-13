import { Prisma } from '../../generated/prisma/client'
import { SlhReconciliationAutoSkipReasonDto } from './slh-reconciliation-batch.dto'

/**
 * 自动对账只允许「订单还未结束、也还没进入完成态」的销售单：
 * DRAFT 尚未确认，COMPLETED 已经对账完成，CANCELLED/TERMINATED 不应再回填代收。
 * 与销售金额修正的可编辑状态保持同一档口径。
 */
export const SLH_AUTO_RECONCILE_ORDER_STATUSES = ['CONFIRMED', 'PENDING_RECONCILIATION'] as const

export interface SlhAutoReconcileOrderSnapshot {
  readonly id: string
  readonly orderNo: string
  readonly currencyCode: string
  readonly orderStatus: string
  /** 实际待收款：约定总额 − 未作废收款，两位小数。 */
  readonly outstandingAmount: string
  /** 在途表外收款合计：三步流转中的收款，不进入实际已收。 */
  readonly inFlightReceiptAmount: string
}

export interface SlhAutoReconcileMemberSnapshot {
  readonly id: string
  /** 账单明细行代收，两位小数；本行不涉及时为 null。 */
  readonly billCodAmountTwd: string | null
  /** 本行是否属于红字冲减关系（红字行本身、或被红字行冲减的原行）。 */
  readonly isCorrectionLinked: boolean
  /** 装柜明细行代收，两位小数；本行不涉及时为 null。 */
  readonly loadingCodAmountTwd: string | null
  /** 装柜唛头；用于预检列表定位订单组。 */
  readonly shippingMarkText: string | null
  readonly reconciledAt: Date | string | null
  /** 该账单行是否存在 OPEN 问题单（按 billLineId 跨批次判断）。 */
  readonly hasOpenIssue: boolean
  /** 该成员行是否已有有效结算（防御 reconciledAt 留痕缺失的数据）。 */
  readonly hasActiveSettlement: boolean
  readonly hasPurchaseSource: boolean
  readonly hasSalesSource: boolean
  /** 当前销售归属；调货行取调货后的订单，非销售归属为 null。 */
  readonly order: SlhAutoReconcileOrderSnapshot | null
}

export type SlhAutoReconcileGroupStatus = 'READY' | 'SKIPPED'

export interface SlhAutoReconcileGroupEvaluation {
  readonly salesOrderId: string | null
  readonly salesOrderNo: string | null
  readonly memberIds: readonly string[]
  readonly memberCount: number
  readonly shippingMarkTexts: readonly string[]
  readonly billCodAmountTwd: string | null
  readonly expectedOutstandingAmount: string | null
  readonly status: SlhAutoReconcileGroupStatus
  readonly reason: SlhReconciliationAutoSkipReasonDto | null
}

interface PendingGroup {
  readonly salesOrderId: string | null
  readonly salesOrderNo: string | null
  readonly members: SlhAutoReconcileMemberSnapshot[]
  readonly order: SlhAutoReconcileOrderSnapshot | null
}

/**
 * 把批次成员按当前销售归属分组，并判定每个订单组能否整组自动核对。
 *
 * 判定顺序即错误展示优先级：来源缺失 → 已有核对留痕 → 挂起 → 币种 → 订单状态
 * → 行级代收不等 → 组级金额不等。组内任一成员不满足就整组跳过，
 * 不做部分自动核对；预期待收按「实际待收 − 在途表外收款」计算，允许为 0。
 * 账单或装柜代收为空时按 0 参与比较（两端同为空视为「本行不涉及」）。
 */
export function evaluateSlhAutoReconcileGroups(
  members: readonly SlhAutoReconcileMemberSnapshot[],
): readonly SlhAutoReconcileGroupEvaluation[] {
  const groups = new Map<string, PendingGroup>()
  for (const member of members) {
    const key = member.order?.id ?? '__missing__'
    const existing = groups.get(key)
    if (existing !== undefined) {
      existing.members.push(member)
      continue
    }
    groups.set(key, {
      salesOrderId: member.order?.id ?? null,
      salesOrderNo: member.order?.orderNo ?? null,
      members: [member],
      order: member.order,
    })
  }

  return [...groups.values()]
    .sort((left, right) => compareGroupOrder(left, right))
    .map(group => evaluateGroup(group))
}

function compareGroupOrder(left: PendingGroup, right: PendingGroup): number {
  if (left.salesOrderNo !== right.salesOrderNo) {
    if (left.salesOrderNo === null) {
      return 1
    }
    if (right.salesOrderNo === null) {
      return -1
    }
    return left.salesOrderNo < right.salesOrderNo ? -1 : 1
  }
  return (left.salesOrderId ?? '') < (right.salesOrderId ?? '') ? -1 : 1
}

function evaluateGroup(group: PendingGroup): SlhAutoReconcileGroupEvaluation {
  const memberIds = group.members.map(member => member.id)
  const shippingMarkTexts = [...new Set(group.members
    .map(member => member.shippingMarkText?.trim() ?? '')
    .filter(mark => mark !== ''))]
  const base = {
    salesOrderId: group.salesOrderId,
    salesOrderNo: group.salesOrderNo,
    memberIds,
    memberCount: group.members.length,
    shippingMarkTexts,
  }
  const skip = (reason: SlhReconciliationAutoSkipReasonDto, sums?: {
    readonly billCodAmountTwd: string | null
    readonly expectedOutstandingAmount: string | null
  }): SlhAutoReconcileGroupEvaluation => ({
    ...base,
    billCodAmountTwd: sums?.billCodAmountTwd ?? null,
    expectedOutstandingAmount: sums?.expectedOutstandingAmount ?? null,
    status: 'SKIPPED',
    reason,
  })

  if (group.order === null
    || group.members.some(member => !member.hasPurchaseSource || !member.hasSalesSource)) {
    return skip(SlhReconciliationAutoSkipReasonDto.SOURCE_MISSING)
  }
  if (group.members.some(member => member.reconciledAt !== null || member.hasActiveSettlement)) {
    return skip(SlhReconciliationAutoSkipReasonDto.ALREADY_RECONCILED)
  }
  if (group.members.some(member => member.hasOpenIssue)) {
    return skip(SlhReconciliationAutoSkipReasonDto.HELD)
  }
  if (group.members.some(member => member.isCorrectionLinked)) {
    return skip(SlhReconciliationAutoSkipReasonDto.CORRECTION_REQUIRES_MANUAL)
  }
  if (group.order.currencyCode !== 'TWD') {
    return skip(SlhReconciliationAutoSkipReasonDto.NON_TWD)
  }
  if (!(SLH_AUTO_RECONCILE_ORDER_STATUSES as readonly string[]).includes(group.order.orderStatus)) {
    return skip(SlhReconciliationAutoSkipReasonDto.ORDER_STATUS_NOT_SETTLEABLE)
  }
  // 账单与装柜两端的空代收都是「本行不涉及此项」，按 0 参与逐行与组级比较；
  // 只有一边有值一边为空仍视为该行不相等，避免把漏填当成零代收放行。
  const lineCod = (value: string | null): Prisma.Decimal => new Prisma.Decimal(value ?? '0')
  if (group.members.some(member => !lineCod(member.billCodAmountTwd).equals(lineCod(member.loadingCodAmountTwd)))) {
    return skip(SlhReconciliationAutoSkipReasonDto.LINE_COD_MISMATCH)
  }

  const billCodTotal = group.members.reduce(
    (sum, member) => sum.plus(lineCod(member.billCodAmountTwd)),
    new Prisma.Decimal(0),
  )
  const expected = new Prisma.Decimal(group.order.outstandingAmount)
    .minus(group.order.inFlightReceiptAmount)
  const sums = {
    billCodAmountTwd: billCodTotal.toFixed(2),
    expectedOutstandingAmount: expected.toFixed(2),
  }
  if (!billCodTotal.equals(expected)) {
    return skip(SlhReconciliationAutoSkipReasonDto.AMOUNT_MISMATCH, sums)
  }
  return {
    ...base,
    ...sums,
    status: 'READY',
    reason: null,
  }
}
