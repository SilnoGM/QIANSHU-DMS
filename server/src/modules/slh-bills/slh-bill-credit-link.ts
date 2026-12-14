import { Prisma } from '../../generated/prisma/client'
import type { ParsedSlhBillLine } from './slh-bill-parser.types'

/** 账单行分类：四项金额任一为负即红字行；不新增数据库 kind 列。 */
export type SlhBillLineKindValue = 'NORMAL' | 'CREDIT'
export type SlhCreditCandidateSource = 'SAME_BILL' | 'EXISTING'
export type SlhCreditCandidateState =
  | 'UNRECONCILED'
  | 'NO_BACKFILL'
  | 'BACKFILL_POSTED'
  | 'BACKFILL_UNPOSTED'
  | 'BLOCKED'

export interface SlhCreditCandidate {
  readonly source: SlhCreditCandidateSource
  readonly billId: string | null
  readonly billNo: string | null
  readonly billName: string | null
  readonly lineId: string | null
  readonly lineNumber: number
  readonly sourceRowNumber: number | null
  readonly codAmountTwd: string | null
  readonly payableAmountCny: string | null
  readonly containerBatchNameText: string
  readonly shippingMarkText: string | null
  readonly loadingDate: string
  readonly state: SlhCreditCandidateState
  readonly settlementId: string | null
  readonly requiresPostedReversalAck: boolean
  readonly blockedReason: string | null
}

export interface SlhCreditCorrectionInput {
  readonly lineNumber: number
  readonly originalLineId: string | null
  readonly originalLineNumber: number | null
  readonly reason: string
}

export interface SlhCreditCorrectionPlan {
  readonly creditLineNumber: number
  readonly original: SlhCreditCandidate
  readonly reason: string
  readonly requiresPostedReversalAck: boolean
}

export class SlhCreditLinkError extends Error {
  constructor(
    readonly code: string,
    readonly publicMessage: string,
    readonly status: 409 | 422 = 422,
  ) {
    super(publicMessage)
    this.name = 'SlhCreditLinkError'
  }
}

const MONEY_KEYS = ['freightAmountCny', 'codHandlingAmountCny', 'payableAmountCny', 'codAmountTwd'] as const

interface SlhLineAmounts {
  readonly freightAmountCny: string | null
  readonly codHandlingAmountCny: string | null
  readonly payableAmountCny: string | null
  readonly codAmountTwd: string | null
}

interface SlhLineIdentity {
  readonly containerBatchNameText: string
  readonly loadingDate: string
  readonly shippingMarkText: string | null
}

/** 四项金额任一为负即红字行；与数据库 CHECK 的判定保持同一口径。 */
export function isSlhCreditLine(line: SlhLineAmounts): boolean {
  return MONEY_KEYS.some(key => line[key] !== null && line[key].startsWith('-'))
}

/** 货件同一性：唛头按 NFKC、去空白、忽略大小写比较；柜号与装柜日期必须一致。 */
export function normalizeSlhCreditMark(value: string | null): string {
  return (value ?? '').normalize('NFKC').replace(/\s+/gu, '').toUpperCase()
}

function sameCreditShipment(credit: ParsedSlhBillLine, original: SlhLineIdentity): boolean {
  return credit.containerBatchName.trim() === original.containerBatchNameText.trim()
    && credit.loadingDate === original.loadingDate
    && normalizeSlhCreditMark(credit.shippingMarkText) === normalizeSlhCreditMark(original.shippingMarkText)
}

function codOpposite(left: string | null, right: string | null): boolean {
  if (left === null || right === null) {
    return left === null && right === null
  }
  return new Prisma.Decimal(left).plus(right).isZero()
}

function amount(value: Prisma.Decimal | null): string | null {
  return value === null ? null : value.toFixed(2)
}

function nonNegative(line: {
  freightAmountCny: Prisma.Decimal | null
  codHandlingAmountCny: Prisma.Decimal | null
  payableAmountCny: Prisma.Decimal | null
  codAmountTwd: Prisma.Decimal | null
}): boolean {
  return [line.freightAmountCny, line.codHandlingAmountCny, line.payableAmountCny, line.codAmountTwd]
    .every(value => value === null || value.gte(0))
}

const EXISTING_CANDIDATE_SELECT = {
  id: true,
  lineNumber: true,
  sourceRowNumber: true,
  shippingMarkText: true,
  containerBatchNameText: true,
  loadingDate: true,
  freightAmountCny: true,
  codHandlingAmountCny: true,
  payableAmountCny: true,
  codAmountTwd: true,
  bill: { select: { id: true, slhBillNo: true, billName: true } },
  reconciliationSettlements: {
    where: { status: 'ACTIVE' as const },
    orderBy: { createdAt: 'desc' as const },
    take: 1,
    select: {
      id: true,
      salesOrderId: true,
      codAmountTwd: true,
      codBackfillPolicy: true,
      batchLine: { select: { fundPostedAt: true, batch: { select: { completedAt: true } } } },
    },
  },
} satisfies Prisma.SlhBillLineSelect

type ExistingCandidateRow = Prisma.SlhBillLineGetPayload<{ select: typeof EXISTING_CANDIDATE_SELECT }>

type CreditLinkClient = Pick<Prisma.TransactionClient, 'slhBillLine' | 'salesOrderPayment'>

/**
 * 为解析出的红字行找原账单行候选：
 * - 同一份解析结果里的正数行（SAME_BILL，尚未入库）；
 * - 数据库里同柜/同装柜日期/同唛头、COD 相反、未被引用、账单未取代的正数行（EXISTING）。
 *
 * 候选状态用于导入前提示：已按 BACKFILL 入账的原行需要显式确认才允许链接。
 */
export async function findSlhCreditCandidates(
  client: CreditLinkClient,
  parsedLines: readonly ParsedSlhBillLine[],
): Promise<Map<number, SlhCreditCandidate[]>> {
  const result = new Map<number, SlhCreditCandidate[]>()
  const credits = parsedLines.filter(isSlhCreditLine)
  if (credits.length === 0) {
    return result
  }

  const existingRows = new Map<number, ExistingCandidateRow[]>()
  const settlementIds: string[] = []
  for (const credit of credits) {
    const rows = await client.slhBillLine.findMany({
      where: {
        correctionOfLineId: null,
        correctedBy: { is: null },
        containerBatchNameText: credit.containerBatchName,
        loadingDate: new Date(`${credit.loadingDate}T00:00:00.000Z`),
        bill: { supersededById: null },
        ...(credit.codAmountTwd === null
          ? { codAmountTwd: null }
          : { codAmountTwd: new Prisma.Decimal(credit.codAmountTwd).negated() }),
      },
      select: EXISTING_CANDIDATE_SELECT,
    })
    existingRows.set(credit.lineNumber, rows)
    for (const row of rows) {
      for (const settlement of row.reconciliationSettlements) {
        settlementIds.push(settlement.id)
      }
    }
  }

  const payments = settlementIds.length === 0 ? [] : await client.salesOrderPayment.findMany({
    where: { slhReconciliationSettlementId: { in: [...new Set(settlementIds)] } },
    select: { slhReconciliationSettlementId: true, amount: true, voidedAt: true, fundPostingBatchId: true },
  })
  const paymentBySettlement = new Map(payments.map(payment => [payment.slhReconciliationSettlementId as string, payment]))

  for (const credit of credits) {
    const sameBill: SlhCreditCandidate[] = parsedLines
      .filter(line => line.lineNumber !== credit.lineNumber
        && !isSlhCreditLine(line)
        && sameCreditShipment(credit, {
          containerBatchNameText: line.containerBatchName,
          loadingDate: line.loadingDate,
          shippingMarkText: line.shippingMarkText,
        })
        && codOpposite(credit.codAmountTwd, line.codAmountTwd))
      .map(line => ({
        source: 'SAME_BILL',
        billId: null,
        billNo: null,
        billName: null,
        lineId: null,
        lineNumber: line.lineNumber,
        sourceRowNumber: line.sourceRowNumber,
        codAmountTwd: line.codAmountTwd,
        payableAmountCny: line.payableAmountCny,
        containerBatchNameText: line.containerBatchName,
        shippingMarkText: line.shippingMarkText,
        loadingDate: line.loadingDate,
        state: 'UNRECONCILED',
        settlementId: null,
        requiresPostedReversalAck: false,
        blockedReason: null,
      }))

    const existing: SlhCreditCandidate[] = (existingRows.get(credit.lineNumber) ?? [])
      .filter(row => nonNegative(row)
        && normalizeSlhCreditMark(row.shippingMarkText)
          === normalizeSlhCreditMark(credit.shippingMarkText))
      .map((row) => {
        // 数组可能为空；未开 noUncheckedIndexedAccess 时下标类型不会带上 undefined。
        const settlement = row.reconciliationSettlements[0] ?? null
        const payment = settlement === null ? undefined : paymentBySettlement.get(settlement.id)
        let state: SlhCreditCandidateState = 'UNRECONCILED'
        let blockedReason: string | null = null
        if (settlement !== undefined && settlement !== null) {
          if (settlement.codBackfillPolicy === 'NO_BACKFILL') {
            state = 'NO_BACKFILL'
          }
          else if (settlement.batchLine.fundPostedAt === null && settlement.batchLine.batch.completedAt === null) {
            state = 'BACKFILL_UNPOSTED'
            blockedReason = '原账单行已按代收回填结算但尚未入账；请先撤销该行核对并重新结算为“代收不回填”'
          }
          else if (payment === undefined || payment.voidedAt !== null || payment.fundPostingBatchId === null
            || !payment.amount.equals(new Prisma.Decimal(credit.codAmountTwd ?? '0').negated())) {
            state = 'BLOCKED'
            blockedReason = '原账单行已入账，但找不到可作废的代收回填收款；请人工处理'
          }
          else {
            state = 'BACKFILL_POSTED'
          }
        }
        return {
          source: 'EXISTING' as const,
          billId: row.bill.id,
          billNo: row.bill.slhBillNo,
          billName: row.bill.billName,
          lineId: row.id,
          lineNumber: row.lineNumber,
          sourceRowNumber: row.sourceRowNumber,
          codAmountTwd: amount(row.codAmountTwd),
          payableAmountCny: amount(row.payableAmountCny),
          containerBatchNameText: row.containerBatchNameText,
          shippingMarkText: row.shippingMarkText,
          loadingDate: row.loadingDate.toISOString().slice(0, 10),
          state,
          settlementId: settlement?.id ?? null,
          requiresPostedReversalAck: state === 'BACKFILL_POSTED',
          blockedReason,
        }
      })

    result.set(credit.lineNumber, [...sameBill, ...existing])
  }

  return result
}

/**
 * 把导入入参里的 correction 解析成可执行的计划：每个红字行恰好一条；
 * 原行必须来自候选，且不允许链接未完成回填结算/缺少可作废收款的原行；
 * 已按 BACKFILL 入账的原行必须显式确认。
 */
export function planSlhCreditCorrections(
  parsedLines: readonly ParsedSlhBillLine[],
  corrections: readonly SlhCreditCorrectionInput[],
  candidatesByLine: ReadonlyMap<number, readonly SlhCreditCandidate[]>,
  postedCorrectionAcknowledged: boolean,
): SlhCreditCorrectionPlan[] {
  const credits = parsedLines.filter(isSlhCreditLine)
  const creditLineNumbers = new Set(credits.map(line => line.lineNumber))
  const seenCredits = new Set<number>()
  const plans: SlhCreditCorrectionPlan[] = []

  for (const correction of corrections) {
    if (!creditLineNumbers.has(correction.lineNumber)) {
      throw new SlhCreditLinkError('SLH_BILL_CREDIT_LINK_INVALID', `第 ${correction.lineNumber} 行不是红字行，不能关联冲减`)
    }
    if (seenCredits.has(correction.lineNumber)) {
      throw new SlhCreditLinkError('SLH_BILL_CREDIT_LINK_INVALID', `第 ${correction.lineNumber} 行只能关联一条原账单行`)
    }
    seenCredits.add(correction.lineNumber)

    const candidates = candidatesByLine.get(correction.lineNumber) ?? []
    const selected = correction.originalLineId !== null
      ? candidates.find(candidate => candidate.source === 'EXISTING' && candidate.lineId === correction.originalLineId)
      : candidates.find(candidate => candidate.source === 'SAME_BILL' && candidate.lineNumber === correction.originalLineNumber)
    if (selected === undefined) {
      throw new SlhCreditLinkError('SLH_BILL_CREDIT_LINK_INVALID', `第 ${correction.lineNumber} 行的原账单行不在可选范围内`)
    }
    if (selected.blockedReason !== null) {
      throw new SlhCreditLinkError('SLH_BILL_CREDIT_ORIGINAL_NOT_READY', selected.blockedReason, 409)
    }
    if (selected.requiresPostedReversalAck && !postedCorrectionAcknowledged) {
      throw new SlhCreditLinkError(
        'SLH_BILL_POSTED_CORRECTION_UNACKNOWLEDGED',
        `第 ${correction.lineNumber} 行要冲减的原账单行已经按代收回填入账；确认作废该收款后才能导入`,
        409,
      )
    }
    plans.push({
      creditLineNumber: correction.lineNumber,
      original: selected,
      reason: correction.reason,
      requiresPostedReversalAck: selected.requiresPostedReversalAck,
    })
  }

  const missing = credits.filter(line => !seenCredits.has(line.lineNumber))
  if (missing.length > 0) {
    throw new SlhCreditLinkError(
      'SLH_BILL_CREDIT_LINK_REQUIRED',
      `红字行必须关联原账单行：${missing.map(line => `第 ${line.lineNumber} 行`).join('、')}`,
    )
  }
  if (seenCredits.size !== creditLineNumbers.size) {
    throw new SlhCreditLinkError('SLH_BILL_CREDIT_LINK_INVALID', '红字行与原账单行的关联数量不一致')
  }
  return plans.sort((left, right) => left.creditLineNumber - right.creditLineNumber)
}
