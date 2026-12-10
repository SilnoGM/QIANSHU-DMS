import type { SalesOrderPaymentTermsRequestDto } from '@/api/generated/types.gen'

export interface SalesOrderPaymentTermsDraft {
  readonly agreedTotalAmount: string | null
  readonly depositDueAmount: string | null
  readonly reason: string
}

export type SalesOrderPaymentTermsBuildResult
  = | { readonly valid: true, readonly request: SalesOrderPaymentTermsRequestDto }
    | { readonly valid: false, readonly fieldErrors: Readonly<Record<string, string>> }

export interface SalesOrderPaymentTermsAdjustment {
  readonly kind: 'SURCHARGE' | 'DISCOUNT' | 'NONE'
  readonly amount: string
}

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u
const SERVER_AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,4})?$/u
const AMOUNT_SCALE = 2n

function amountUnits(value: string): bigint | null {
  if (!AMOUNT_PATTERN.test(value)) {
    return null
  }
  const [whole = '0', fraction = ''] = value.split('.')
  return BigInt(whole) * 10n ** AMOUNT_SCALE + BigInt(fraction.padEnd(2, '0'))
}

/**
 * 服务端金额（已收款/待审核）当前按两位小数落库，但接口历史上有四位小数字符串。
 * 后两位非零时向上取整到分，保证客户端算出的下限不会低于服务端容量校验的口径。
 */
function serverAmountUnits(value: string): bigint | null {
  if (!SERVER_AMOUNT_PATTERN.test(value)) {
    return null
  }
  const [whole = '0', fraction = ''] = value.split('.')
  const padded = fraction.padEnd(4, '0')
  const remainder = BigInt(padded.slice(2))
  return BigInt(whole) * 10n ** AMOUNT_SCALE
    + BigInt(padded.slice(0, 2))
    + (remainder > 0n ? 1n : 0n)
}

function formatUnits(units: bigint): string {
  const scale = 10n ** AMOUNT_SCALE
  return `${units / scale}.${(units % scale).toString().padStart(2, '0')}`
}

/**
 * 应收总额 = 产品小计 + 价外调整。正数为加收，负数为折让；只用于展示，
 * 请求仍只提交应收总额、定金与尾款三项自洽金额。
 */
export function salesOrderPaymentTermsAdjustment(
  lineSubtotalAmount: string,
  agreedTotalAmount: string | null,
): SalesOrderPaymentTermsAdjustment | null {
  const lineUnits = amountUnits(lineSubtotalAmount)
  const agreedUnits = amountUnits((agreedTotalAmount ?? '').trim())
  if (lineUnits === null || agreedUnits === null) {
    return null
  }
  const difference = agreedUnits - lineUnits
  if (difference === 0n) {
    return { kind: 'NONE', amount: '0.00' }
  }
  return difference > 0n
    ? { kind: 'SURCHARGE', amount: formatUnits(difference) }
    : { kind: 'DISCOUNT', amount: formatUnits(-difference) }
}

/**
 * 已确认订单的收款约定：应收总额可以高于或低于产品小计，尾款始终按
 * 「应收总额 − 定金」重算。下限是已收款 + 待审核收款，服务端另有同一道容量校验。
 */
export function buildSalesOrderPaymentTermsRequest(input: {
  readonly receivedAmount: string
  readonly pendingReceiptAmount: string
  readonly draft: SalesOrderPaymentTermsDraft
}): SalesOrderPaymentTermsBuildResult {
  const fieldErrors: Record<string, string> = {}
  const agreedText = (input.draft.agreedTotalAmount ?? '').trim()
  const depositText = (input.draft.depositDueAmount ?? '').trim()
  const reason = input.draft.reason.trim()

  if (agreedText.length === 0) {
    fieldErrors.agreedTotalAmount = '请填写约定总价'
  }
  const agreedUnits = amountUnits(agreedText)
  if (agreedText.length > 0 && agreedUnits === null) {
    fieldErrors.agreedTotalAmount = '请填写有效金额（最多两位小数）'
  }

  if (depositText.length === 0) {
    fieldErrors.depositDueAmount = '请填写约定定金'
  }
  const depositUnits = amountUnits(depositText)
  if (depositText.length > 0 && depositUnits === null) {
    fieldErrors.depositDueAmount = '请填写有效金额（最多两位小数）'
  }
  else if (depositUnits !== null && agreedUnits !== null && depositUnits > agreedUnits) {
    fieldErrors.depositDueAmount = '约定定金不能超过应收总额'
  }

  if (agreedUnits !== null) {
    const receivedUnits = serverAmountUnits(input.receivedAmount)
    const pendingUnits = serverAmountUnits(input.pendingReceiptAmount)
    if (
      receivedUnits !== null
      && pendingUnits !== null
      && agreedUnits < receivedUnits + pendingUnits
    ) {
      fieldErrors.agreedTotalAmount = '应收总额不能低于已收款与待审核收款合计'
    }
  }

  if (reason.length === 0) {
    fieldErrors.reason = '请填写本次修改原因'
  }
  else if ([...reason].length > 500) {
    fieldErrors.reason = '修改原因不能超过 500 个字符'
  }

  if (
    Object.keys(fieldErrors).length > 0
    || agreedUnits === null
    || depositUnits === null
  ) {
    return { valid: false, fieldErrors }
  }
  return {
    valid: true,
    request: {
      agreedTotalAmount: formatUnits(agreedUnits),
      depositDueAmount: formatUnits(depositUnits),
      balanceDueAmount: formatUnits(agreedUnits - depositUnits),
      reason,
    },
  }
}

/** 表单回显用：尾款 = 应收总额 − 当前输入的定金；输入不合法时返回 null。 */
export function salesOrderPaymentTermsBalance(
  agreedTotalAmount: string,
  depositDueAmount: string | null,
): string | null {
  const agreedUnits = amountUnits(agreedTotalAmount)
  const depositText = (depositDueAmount ?? '').trim()
  const depositUnits = amountUnits(depositText)
  if (agreedUnits === null || depositText.length === 0 || depositUnits === null) {
    return null
  }
  if (depositUnits > agreedUnits) {
    return null
  }
  return formatUnits(agreedUnits - depositUnits)
}

/** 只比较应收总额与定金；仅填写原因不构成可保存变更。 */
export function salesOrderPaymentTermsDraftChanged(
  currentAgreedTotalAmount: string,
  currentDepositDueAmount: string,
  draft: SalesOrderPaymentTermsDraft,
): boolean {
  const currentAgreedUnits = amountUnits(currentAgreedTotalAmount)
  const currentDepositUnits = amountUnits(currentDepositDueAmount)
  const draftAgreedUnits = amountUnits((draft.agreedTotalAmount ?? '').trim())
  const draftDepositUnits = amountUnits((draft.depositDueAmount ?? '').trim())
  if (
    currentAgreedUnits === null
    || currentDepositUnits === null
    || draftAgreedUnits === null
    || draftDepositUnits === null
  ) {
    return false
  }
  return currentAgreedUnits !== draftAgreedUnits
    || currentDepositUnits !== draftDepositUnits
}
