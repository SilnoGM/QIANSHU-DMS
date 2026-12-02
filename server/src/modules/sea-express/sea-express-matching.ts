import { goodsTokens, normalizeMatchText, normalizeRecipientPhone } from './sea-express.logic'

export interface SeaExpressMatchLine {
  readonly warehouseReceiptReference: string
  readonly carrierMarkText: string
  readonly goodsName: string
  readonly grossWeightKg: string | null
  readonly recipientName: string | null
  readonly recipientPhone: string | null
  readonly loadingDate: string
}

export interface SeaExpressMatchCandidate {
  readonly rowId: string
  readonly warehouseReceiptReference: string | null
  readonly goodsName: string | null
  readonly grossWeightKg: string | null
  readonly recipientName: string | null
  readonly recipientPhone: string | null
  readonly productNames: string | null
  readonly dispatchedAt: string | null
}

export interface SeaExpressMatchOutcome {
  readonly rowId: string | null
  readonly ambiguous: boolean
  readonly score: number | null
}

/** 账单与出货登记之间允许的日期跨度：账单装柜日期通常等于或略晚于发货时间。 */
const MAXIMUM_DATE_DISTANCE_DAYS = 15
/** 最优与次优分差小于该值时判为多候选，交财务人工确认。 */
const AMBIGUITY_MARGIN = 5

function dateDistanceDays(left: string, right: string): number | null {
  const leftTime = Date.parse(`${left}T00:00:00Z`)
  const rightTime = Date.parse(`${right}T00:00:00Z`)
  if (!Number.isFinite(leftTime) || !Number.isFinite(rightTime)) {
    return null
  }
  return Math.abs(leftTime - rightTime) / 86_400_000
}

function tokenOverlap(left: string | null, right: string | null): number {
  const leftTokens = new Set(goodsTokens(left))
  const rightTokens = new Set(goodsTokens(right))
  if (leftTokens.size === 0 || rightTokens.size === 0) {
    return 0
  }
  let overlap = 0
  for (const token of leftTokens) {
    if (rightTokens.has(token)) {
      overlap += 1
    }
  }
  return overlap / Math.max(leftTokens.size, rightTokens.size)
}

function weightDistance(left: string | null, right: string | null): number | null {
  if (left === null || right === null) {
    return null
  }
  const leftValue = Number(left)
  const rightValue = Number(right)
  if (!Number.isFinite(leftValue) || !Number.isFinite(rightValue)) {
    return null
  }
  return Math.abs(leftValue - rightValue)
}

/**
 * 单条账单行对单个出货行的匹配评分；null 表示存在硬冲突，不能命中。
 *
 * 顺联航：发货时拿不到入仓单号/嘜头，只能靠收件人电话（必需）+ 姓名 + 品名 + 日期。
 * 优集：发货时已写入入仓单号、品名与重量，优先按入仓单号 + 品名 + 重量命中。
 */
export function scoreSeaExpressCandidate(
  vendor: 'SLH' | 'YOUJI',
  line: SeaExpressMatchLine,
  candidate: SeaExpressMatchCandidate,
): number | null {
  const linePhone = normalizeRecipientPhone(line.recipientPhone)
  const candidatePhone = normalizeRecipientPhone(candidate.recipientPhone)
  const receiptMatches = candidate.warehouseReceiptReference !== null && candidate.warehouseReceiptReference === line.warehouseReceiptReference
  if (candidate.warehouseReceiptReference !== null && candidate.warehouseReceiptReference !== line.warehouseReceiptReference) {
    // 入仓单号是承运商给的外部批次号；两边都有但不一致时绝不可能是同一票。
    return null
  }

  const weightGap = weightDistance(line.grossWeightKg, candidate.grossWeightKg)
  if (vendor === 'YOUJI' && weightGap !== null && weightGap > 1) {
    return null
  }

  const phoneMatches = linePhone !== null && candidatePhone !== null && linePhone === candidatePhone
  if (vendor === 'SLH' && !phoneMatches) {
    return null
  }
  if (vendor === 'YOUJI' && !receiptMatches && !phoneMatches) {
    return null
  }

  const distance = dateDistanceDays(line.loadingDate, candidate.dispatchedAt?.slice(0, 10) ?? '')
  if (distance === null || distance > MAXIMUM_DATE_DISTANCE_DAYS) {
    return null
  }

  let score = vendor === 'YOUJI' && receiptMatches ? 50 : vendor === 'SLH' && receiptMatches ? 10 : 0
  if (phoneMatches) {
    score += 30
  }
  const lineName = normalizeMatchText(line.recipientName)
  const candidateName = normalizeMatchText(candidate.recipientName)
  if (lineName !== null && candidateName !== null) {
    if (lineName === candidateName) {
      score += 15
    }
    else if (lineName.includes(candidateName) || candidateName.includes(lineName)) {
      score += 8
    }
  }
  const nameScore = tokenOverlap(line.goodsName, candidate.goodsName)
  const productScore = tokenOverlap(line.goodsName, candidate.productNames)
  score += Math.round(Math.max(nameScore, productScore) * 20)
  if (weightGap !== null) {
    score += weightGap <= 0.5 ? 20 : weightGap <= 2 ? 8 : 0
  }
  score += Math.max(0, MAXIMUM_DATE_DISTANCE_DAYS - distance)
  return score
}

/** 在候选集中选唯一最优；没有候选或多候选都返回 null 并标记 ambiguous。 */
export function pickSeaExpressCandidate(
  vendor: 'SLH' | 'YOUJI',
  line: SeaExpressMatchLine,
  candidates: readonly SeaExpressMatchCandidate[],
): SeaExpressMatchOutcome {
  const scored = candidates
    .map(candidate => ({ rowId: candidate.rowId, score: scoreSeaExpressCandidate(vendor, line, candidate) }))
    .filter((entry): entry is { rowId: string, score: number } => entry.score !== null)
    .sort((left, right) => right.score - left.score)
  if (scored.length === 0) {
    return { rowId: null, ambiguous: false, score: null }
  }
  const best = scored[0]
  if (scored.length > 1 && best.score - scored[1].score < AMBIGUITY_MARGIN) {
    return { rowId: null, ambiguous: true, score: best.score }
  }
  return { rowId: best.rowId, ambiguous: false, score: best.score }
}
