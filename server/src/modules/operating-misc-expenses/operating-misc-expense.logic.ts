import { createHash } from 'node:crypto'

import {
  OPERATING_MISC_EXPENSE_CATEGORY_SETTLEMENT_MODES,
  OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
  OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH,
  OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
  type OperatingMiscExpenseCategoryValue,
  type OperatingMiscExpenseSettlementModeValue,
} from './operating-misc-expense.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const REQUEST_KEY_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu

export interface OperatingMiscExpenseDraftInput {
  readonly category: string
  readonly settlementMode?: string
  readonly totalAmountCny: string
  readonly remark?: string
  readonly paymentProofMediaAssetId: string
  readonly items?: ReadonlyArray<{ readonly userId: string, readonly amount: string }>
}

export interface NormalizedOperatingMiscExpenseItem {
  readonly userId: string
  readonly amount: string
}

export interface NormalizedOperatingMiscExpenseDraft {
  readonly category: OperatingMiscExpenseCategoryValue
  readonly settlementMode: OperatingMiscExpenseSettlementModeValue
  readonly totalAmountCny: string
  readonly remark: string | null
  readonly paymentProofMediaAssetId: string
  readonly items: readonly NormalizedOperatingMiscExpenseItem[]
}

function isCategory(value: string): value is OperatingMiscExpenseCategoryValue {
  return (OPERATING_MISC_EXPENSE_CATEGORY_VALUES as readonly string[]).includes(value)
}

function isSettlementMode(value: string): value is OperatingMiscExpenseSettlementModeValue {
  return (OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES as readonly string[]).includes(value)
}

function requireUuid(value: unknown): string {
  if (typeof value !== 'string') {
    throw new RangeError('UUID 无效')
  }
  const normalized = value.trim().toLowerCase()
  if (!UUID_PATTERN.test(normalized)) {
    throw new RangeError('UUID 无效')
  }
  return normalized
}

function normalizePositiveAmount(value: unknown): string {
  if (typeof value !== 'string') {
    throw new RangeError('金额格式无效')
  }
  const normalized = value.trim()
  if (!AMOUNT_PATTERN.test(normalized)) {
    throw new RangeError('金额格式无效')
  }
  const [integer, fraction = ''] = normalized.split('.')
  const cents = BigInt(integer) * 100n + BigInt(fraction.padEnd(2, '0'))
  if (cents <= 0n) {
    throw new RangeError('金额必须大于 0')
  }
  return `${integer}.${fraction.padEnd(2, '0')}`
}

function amountInCents(value: string): bigint {
  const [integer, fraction = ''] = value.split('.')
  return BigInt(integer) * 100n + BigInt(fraction.padEnd(2, '0'))
}

/**
 * 非「其他」类别由固定映射决定结算方式，客户端即使传入相同值也视为非法载荷，
 * 避免以后有人误以为可以由客户端覆盖类别语义。只有 OTHER 必须显式选择。
 */
export function resolveOperatingMiscSettlementMode(
  category: string,
  requestedMode: string | undefined,
): OperatingMiscExpenseSettlementModeValue {
  if (!isCategory(category)) {
    throw new RangeError('杂费类别无效')
  }
  const fixed = OPERATING_MISC_EXPENSE_CATEGORY_SETTLEMENT_MODES[category]
  if (fixed !== null) {
    if (requestedMode !== undefined) {
      throw new RangeError('该杂费类别不允许指定结算方式')
    }
    return fixed
  }
  if (requestedMode === undefined || !isSettlementMode(requestedMode)) {
    throw new RangeError('「其他」类别必须选择结算方式')
  }
  return requestedMode
}

export function normalizeOperatingMiscExpenseRemark(value: string | undefined): string | null {
  if (value === undefined) {
    return null
  }
  const normalized = value.trim()
  if (normalized.length === 0) {
    return null
  }
  if (normalized.length > OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH) {
    throw new RangeError(`备注不能超过 ${OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH} 个字符`)
  }
  return normalized
}

export function normalizeOperatingMiscExpenseReason(value: string): string {
  const normalized = value.trim()
  if (normalized.length === 0 || normalized.length > OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH) {
    throw new RangeError(`原因不能为空且不能超过 ${OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH} 个字符`)
  }
  return normalized
}

/**
 * 校验整张录入表单：总额与明细合计必须精确到分相等；公司全担隐藏结算对象，
 * 因此不允许带任何用户明细；按比例与用户全担要求至少一名用户且不能重复。
 */
export function normalizeOperatingMiscExpenseDraft(
  input: OperatingMiscExpenseDraftInput,
): NormalizedOperatingMiscExpenseDraft {
  if (typeof input.category !== 'string' || !isCategory(input.category)) {
    throw new RangeError('杂费类别无效')
  }
  const settlementMode = resolveOperatingMiscSettlementMode(input.category, input.settlementMode)
  const totalAmountCny = normalizePositiveAmount(input.totalAmountCny)
  const remark = normalizeOperatingMiscExpenseRemark(input.remark)
  const paymentProofMediaAssetId = requireUuid(input.paymentProofMediaAssetId)
  const rawItems = input.items ?? []

  if (settlementMode === 'COMPANY_FULL') {
    if (rawItems.length > 0) {
      throw new RangeError('公司全担费用不需要配置结算对象')
    }
    return {
      category: input.category,
      settlementMode,
      totalAmountCny,
      remark,
      paymentProofMediaAssetId,
      items: [],
    }
  }

  if (rawItems.length === 0) {
    throw new RangeError('请选择结算对象并配置金额')
  }
  const seen = new Set<string>()
  const items: NormalizedOperatingMiscExpenseItem[] = []
  let totalCents = 0n
  for (const item of rawItems) {
    const userId = requireUuid(item.userId)
    if (seen.has(userId)) {
      throw new RangeError('结算对象不能重复')
    }
    seen.add(userId)
    const amount = normalizePositiveAmount(item.amount)
    totalCents += amountInCents(amount)
    items.push({ userId, amount })
  }
  if (totalCents !== amountInCents(totalAmountCny)) {
    throw new RangeError('各结算对象金额合计必须等于结算金额')
  }
  return {
    category: input.category,
    settlementMode,
    totalAmountCny,
    remark,
    paymentProofMediaAssetId,
    items,
  }
}

/** 财务侧运营杂费详情页的绝对地址（站内哈希路由），通知与资金流水跳转共用。 */
export function buildOperatingMiscExpenseDetailUrl(appOrigin: string, expenseId: string): string {
  return `${appOrigin}/#/qs-finance/realtime-payments/operating-misc-expenses/${encodeURIComponent(expenseId)}`
}

export function requireOperatingMiscRequestKey(value: unknown): string {
  if (typeof value !== 'string' || !REQUEST_KEY_PATTERN.test(value)) {
    throw new RangeError('缺少或非法的 Idempotency-Key 请求头')
  }
  return value.toLowerCase()
}

export function requireOperatingMiscMediaId(value: unknown): string {
  return requireUuid(value)
}

function sha256Bytes(value: string): Uint8Array<ArrayBuffer> {
  const bytes = new Uint8Array(32)
  bytes.set(createHash('sha256').update(value).digest())
  return bytes
}

export function hashOperatingMiscExpenseRequestKey(value: string): Uint8Array<ArrayBuffer> {
  return sha256Bytes(value)
}

/**
 * 请求指纹按 userId 排序明细，同一幂等键下仅调整用户顺序不应造成冲突；
 * 任何影响入账结果的字段（类别、方式、总额、备注、截图、每人金额）变化都必须冲突。
 */
export function hashOperatingMiscExpenseRequestFingerprint(
  submitterUserId: string,
  requestKey: string,
  draft: NormalizedOperatingMiscExpenseDraft,
): Uint8Array<ArrayBuffer> {
  const items = [...draft.items]
    .map(item => ({ userId: item.userId, amount: item.amount }))
    .sort((left, right) => left.userId.localeCompare(right.userId))
  return sha256Bytes(JSON.stringify({
    format: 'operating-misc-expense.create.v1',
    submitterUserId,
    requestKey,
    category: draft.category,
    settlementMode: draft.settlementMode,
    totalAmountCny: draft.totalAmountCny,
    remark: draft.remark,
    paymentProofMediaAssetId: draft.paymentProofMediaAssetId,
    items,
  }))
}

/** 编号指纹绑定幂等键与内容；同一幂等键改内容不能再占用或复用旧单号。 */
export function hashOperatingMiscExpenseNumberFingerprint(
  submitterUserId: string,
  requestKey: string,
  draft: NormalizedOperatingMiscExpenseDraft,
): string {
  const items = [...draft.items]
    .map(item => ({ userId: item.userId, amount: item.amount }))
    .sort((left, right) => left.userId.localeCompare(right.userId))
  return createHash('sha256').update(JSON.stringify({
    format: 'operating-misc-expense.number.v1',
    submitterUserId,
    requestKey,
    category: draft.category,
    settlementMode: draft.settlementMode,
    totalAmountCny: draft.totalAmountCny,
    remark: draft.remark,
    paymentProofMediaAssetId: draft.paymentProofMediaAssetId,
    items,
  })).digest('hex')
}

function formatShanghaiDate(value: Date): string {
  return new Intl.DateTimeFormat('en-CA', {
    day: '2-digit',
    month: '2-digit',
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
  }).format(value).replaceAll('-', '')
}

function safeDisplayName(value: string): string {
  return value
    .replace(/[<>:"/\\|?*\p{Cc}\p{Cf}]/gu, '_')
    .replace(/\s+/gu, ' ')
    .trim()
    .slice(0, 80) || '财务'
}

function requireExtension(extension: string): string {
  const normalized = extension.toLowerCase()
  if (!['.jpg', '.png', '.webp'].includes(normalized)) {
    throw new RangeError('图片扩展名无效')
  }
  return normalized
}

/** 付款截图展示名：录入人-运营杂费付款截图-{YYYYMMDD}，只改展示名不改对象键。 */
export function buildOperatingMiscExpenseProofFilename(input: {
  readonly displayName: string
  readonly extension: string
  readonly uploadedAt: Date
}): string {
  return [
    safeDisplayName(input.displayName),
    '-运营杂费付款截图-',
    formatShanghaiDate(input.uploadedAt),
    requireExtension(input.extension),
  ].join('')
}
