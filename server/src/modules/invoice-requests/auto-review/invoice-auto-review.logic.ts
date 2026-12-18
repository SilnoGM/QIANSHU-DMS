import {
  INVOICE_AUTO_REVIEW_MAX_ATTEMPTS,
  INVOICE_AUTO_REVIEW_RETRY_DELAYS_MS,
} from './invoice-auto-review.constants'

export type InvoiceAutoReviewFailureKind = 'RETRYABLE' | 'TERMINAL'

/**
 * 无法通过重试恢复的错误码：单据不存在、身份/状态不允许与校验失败直接转人工；
 * 状态冲突等并发问题允许重试，由扫描任务重新读取状态判断是否已被人工处理。
 */
const TERMINAL_FAILURE_CODES = new Set<string>([
  'INVOICE_REQUEST_NOT_FOUND',
  'INVOICE_REQUEST_OWNER_ONLY',
  'INVOICE_REQUEST_STATUS_NOT_ALLOWED',
  'VALIDATION_FAILED',
  'FORBIDDEN',
  'PASSWORD_CHANGE_REQUIRED',
])

export function classifyInvoiceAutoReviewFailure(
  code: string | null | undefined,
): InvoiceAutoReviewFailureKind {
  return code !== null && code !== undefined && TERMINAL_FAILURE_CODES.has(code)
    ? 'TERMINAL'
    : 'RETRYABLE'
}

/** 返回本次失败后的等待时间；次数已用尽时返回 null。 */
export function invoiceAutoReviewRetryDelayMs(attempts: number): number | null {
  if (!Number.isInteger(attempts) || attempts < 1) return null
  if (attempts >= INVOICE_AUTO_REVIEW_MAX_ATTEMPTS) return null
  return INVOICE_AUTO_REVIEW_RETRY_DELAYS_MS[attempts - 1] ?? null
}

export interface InvoiceAutoReviewRequestState {
  readonly status: string
  readonly version: number
  readonly submittedOnBehalfByUserId: string | null
}

export type InvoiceAutoReviewPreflight =
  | { readonly action: 'PROCEED' }
  | { readonly action: 'DONE' }
  | { readonly action: 'CANCELLED' }
  | {
    readonly action: 'BLOCKED'
    readonly retryable: boolean
    readonly code: string
    readonly message: string
  }

/**
 * 任务执行前的只读分诊；正式审核仍由 notify 事务内的版本与状态校验兜底。
 * 申请单已进入通知后状态视为完成；退回/取消或已被新版本重新提交的任务不再执行，
 * 避免把业务终态当作临时故障反复重试。
 */
export function classifyInvoiceAutoReviewRequest(
  state: InvoiceAutoReviewRequestState,
  requestVersion: number,
): InvoiceAutoReviewPreflight {
  if (state.status === 'NOTIFIED' || state.status === 'ISSUED' || state.status === 'SETTLED') {
    return { action: 'DONE' }
  }
  if (state.status === 'CANCELLED' || state.status === 'RETURNED') {
    return { action: 'CANCELLED' }
  }
  // 版本更新且仍在待审核：说明已重新提交生成了新任务，旧任务直接作废。
  if (state.version > requestVersion && state.status === 'PENDING_REVIEW') {
    return { action: 'CANCELLED' }
  }
  if (state.version !== requestVersion) {
    return { action: 'BLOCKED', retryable: false, code: 'INVOICE_REQUEST_STATE_CHANGED', message: '开票申请版本已变化，需人工核实' }
  }
  if (state.submittedOnBehalfByUserId !== null) {
    return { action: 'BLOCKED', retryable: false, code: 'INVOICE_REQUEST_STATE_CHANGED', message: '代导入历史单据不支持自动审核，需人工处理' }
  }
  if (state.status !== 'PENDING_REVIEW') {
    return { action: 'BLOCKED', retryable: false, code: 'INVOICE_REQUEST_STATUS_NOT_ALLOWED', message: '开票申请已不处于待审核状态' }
  }
  return { action: 'PROCEED' }
}
