import { HttpStatus } from '@nestjs/common'

import { hasPersistenceCode, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { FUND_POSTING_ERROR_CODES, FundPostingError } from '../fund-accounts/application/fund-posting.errors'
import { FundCalculationError } from '../fund-accounts/domain/fund-calculation.errors'
import { NumberingGenerationError } from '../numbering/numbering.errors'

export function proxyNodeRenewalFailure(code: string, message: string, status = 422): never {
  throw new ApiException(status, code, message)
}

export const PROXY_NODE_RENEWAL_ERROR_CODES = {
  NOT_FOUND: 'PROXY_NODE_RENEWAL_NOT_FOUND',
  NODE_UNAVAILABLE: 'PROXY_NODE_RENEWAL_NODE_UNAVAILABLE',
  ALREADY_ACTIVE: 'PROXY_NODE_RENEWAL_ALREADY_ACTIVE',
  STATE_CHANGED: 'PROXY_NODE_RENEWAL_STATE_CHANGED',
  STATUS_NOT_ALLOWED: 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED',
  VALIDATION_FAILED: 'PROXY_NODE_RENEWAL_VALIDATION_FAILED',
  ACCOUNT_UNAVAILABLE: 'PROXY_NODE_RENEWAL_ACCOUNT_UNAVAILABLE',
  QR_INVALID: 'PROXY_NODE_RENEWAL_QR_INVALID',
  QR_TOO_LARGE: 'PROXY_NODE_RENEWAL_QR_TOO_LARGE',
  QR_UNAVAILABLE: 'PROXY_NODE_RENEWAL_QR_UNAVAILABLE',
  PROOF_INVALID: 'PROXY_NODE_RENEWAL_PROOF_INVALID',
  PROOF_TOO_LARGE: 'PROXY_NODE_RENEWAL_PROOF_TOO_LARGE',
  PROOF_UNAVAILABLE: 'PROXY_NODE_RENEWAL_PROOF_UNAVAILABLE',
  NUMBER_UNAVAILABLE: 'PROXY_NODE_RENEWAL_NUMBER_UNAVAILABLE',
  POSTING_UNAVAILABLE: 'PROXY_NODE_RENEWAL_POSTING_UNAVAILABLE',
  IDEMPOTENCY_CONFLICT: 'PROXY_NODE_RENEWAL_IDEMPOTENCY_CONFLICT',
  CONFLICT: 'PROXY_NODE_RENEWAL_CONFLICT',
  INTERNAL_ERROR: 'INTERNAL_ERROR',
} as const

export type ProxyNodeRenewalErrorCode =
  (typeof PROXY_NODE_RENEWAL_ERROR_CODES)[keyof typeof PROXY_NODE_RENEWAL_ERROR_CODES]

const ACCOUNT_CONFIGURATION_CODES: ReadonlySet<string> = new Set([
  FUND_POSTING_ERROR_CODES.USER_NOT_FOUND,
  FUND_POSTING_ERROR_CODES.ACCOUNT_NOT_FOUND,
  FUND_POSTING_ERROR_CODES.ACCOUNT_UNAVAILABLE,
  FUND_POSTING_ERROR_CODES.COMPANY_ACCOUNT_UNAVAILABLE,
  FUND_POSTING_ERROR_CODES.SHARE_RATE_INVALID,
  FUND_POSTING_ERROR_CODES.POSTING_RULE_INVALID,
])

export function mapProxyNodeRenewalError(error: unknown): never {
  if (error instanceof ApiException) throw error
  if (error instanceof NumberingGenerationError) {
    return proxyNodeRenewalFailure(
      PROXY_NODE_RENEWAL_ERROR_CODES.NUMBER_UNAVAILABLE,
      '续费申请单号暂时无法派发，请检查编号规则 PROXY_NODE_RENEWAL_NO 后重试',
      HttpStatus.CONFLICT,
    )
  }
  if (error instanceof FundPostingError) {
    if (error.code === FUND_POSTING_ERROR_CODES.CONCURRENT_STATE_CHANGED) {
      return proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
        '资料已变化或正在处理，请刷新后重试',
        HttpStatus.CONFLICT,
      )
    }
    if (error.code === FUND_POSTING_ERROR_CODES.INTERNAL_ERROR) {
      return proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.INTERNAL_ERROR,
        '资金服务内部错误',
        HttpStatus.INTERNAL_SERVER_ERROR,
      )
    }
    if (ACCOUNT_CONFIGURATION_CODES.has(error.code)) {
      return proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.ACCOUNT_UNAVAILABLE,
        '申请人的资金账户或分成比例不可用，请先在账户管理中核对',
        HttpStatus.CONFLICT,
      )
    }
    return proxyNodeRenewalFailure(
      PROXY_NODE_RENEWAL_ERROR_CODES.POSTING_UNAVAILABLE,
      '资金分摊规则当前不可用，付款未完成',
      HttpStatus.CONFLICT,
    )
  }
  if (error instanceof FundCalculationError) {
    return proxyNodeRenewalFailure(
      PROXY_NODE_RENEWAL_ERROR_CODES.POSTING_UNAVAILABLE,
      '当前金额无法按网络IP/VPN费用规则分摊，付款未完成',
      HttpStatus.CONFLICT,
    )
  }
  const facts = readPersistenceErrorFacts(error)
  if (['P2002', '23505'].some(code => hasPersistenceCode(facts, code))) {
    return proxyNodeRenewalFailure(
      PROXY_NODE_RENEWAL_ERROR_CODES.CONFLICT,
      '续费申请或编号已经存在，请刷新后重试',
      HttpStatus.CONFLICT,
    )
  }
  if (['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) {
    return proxyNodeRenewalFailure(
      PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
      '资料已变化或正在处理，请刷新后重试',
      HttpStatus.CONFLICT,
    )
  }
  throw error
}
