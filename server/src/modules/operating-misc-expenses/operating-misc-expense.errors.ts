import { HttpStatus } from '@nestjs/common'

import { hasPersistenceCode, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { FUND_POSTING_ERROR_CODES, FundPostingError } from '../fund-accounts/application/fund-posting.errors'
import { FundCalculationError } from '../fund-accounts/domain/fund-calculation.errors'
import { NumberingGenerationError } from '../numbering/numbering.errors'

export function operatingMiscExpenseFailure(code: string, message: string, status = 422): never {
  throw new ApiException(status, code, message)
}

export const OPERATING_MISC_EXPENSE_ERROR_CODES = {
  NOT_FOUND: 'OPERATING_MISC_EXPENSE_NOT_FOUND',
  STATE_CHANGED: 'OPERATING_MISC_EXPENSE_STATE_CHANGED',
  STATUS_NOT_ALLOWED: 'OPERATING_MISC_EXPENSE_STATUS_NOT_ALLOWED',
  VALIDATION_FAILED: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED',
  ACCOUNT_UNAVAILABLE: 'OPERATING_MISC_EXPENSE_ACCOUNT_UNAVAILABLE',
  PROOF_INVALID: 'OPERATING_MISC_EXPENSE_PROOF_INVALID',
  PROOF_TOO_LARGE: 'OPERATING_MISC_EXPENSE_PROOF_TOO_LARGE',
  PROOF_UNAVAILABLE: 'OPERATING_MISC_EXPENSE_PROOF_UNAVAILABLE',
  NUMBER_UNAVAILABLE: 'OPERATING_MISC_EXPENSE_NUMBER_UNAVAILABLE',
  POSTING_UNAVAILABLE: 'OPERATING_MISC_EXPENSE_POSTING_UNAVAILABLE',
  IDEMPOTENCY_CONFLICT: 'OPERATING_MISC_EXPENSE_IDEMPOTENCY_CONFLICT',
  CONFLICT: 'OPERATING_MISC_EXPENSE_CONFLICT',
  INTERNAL_ERROR: 'INTERNAL_ERROR',
} as const

export type OperatingMiscExpenseErrorCode =
  (typeof OPERATING_MISC_EXPENSE_ERROR_CODES)[keyof typeof OPERATING_MISC_EXPENSE_ERROR_CODES]

const ACCOUNT_CONFIGURATION_CODES: ReadonlySet<string> = new Set([
  FUND_POSTING_ERROR_CODES.USER_NOT_FOUND,
  FUND_POSTING_ERROR_CODES.ACCOUNT_NOT_FOUND,
  FUND_POSTING_ERROR_CODES.ACCOUNT_UNAVAILABLE,
  FUND_POSTING_ERROR_CODES.COMPANY_ACCOUNT_UNAVAILABLE,
  FUND_POSTING_ERROR_CODES.SHARE_RATE_INVALID,
  FUND_POSTING_ERROR_CODES.POSTING_RULE_INVALID,
])

export function mapOperatingMiscExpenseError(error: unknown): never {
  if (error instanceof ApiException) throw error
  if (error instanceof NumberingGenerationError) {
    return operatingMiscExpenseFailure(
      OPERATING_MISC_EXPENSE_ERROR_CODES.NUMBER_UNAVAILABLE,
      '运营杂费单号暂时无法派发，请检查编号规则 OPERATING_MISC_EXPENSE_NO 后重试',
      HttpStatus.CONFLICT,
    )
  }
  if (error instanceof FundPostingError) {
    if (error.code === FUND_POSTING_ERROR_CODES.CONCURRENT_STATE_CHANGED) {
      return operatingMiscExpenseFailure(
        OPERATING_MISC_EXPENSE_ERROR_CODES.STATE_CHANGED,
        '资料已变化或正在处理，请刷新后重试',
        HttpStatus.CONFLICT,
      )
    }
    if (error.code === FUND_POSTING_ERROR_CODES.INTERNAL_ERROR) {
      return operatingMiscExpenseFailure(
        OPERATING_MISC_EXPENSE_ERROR_CODES.INTERNAL_ERROR,
        '资金服务内部错误',
        HttpStatus.INTERNAL_SERVER_ERROR,
      )
    }
    if (ACCOUNT_CONFIGURATION_CODES.has(error.code)) {
      return operatingMiscExpenseFailure(
        OPERATING_MISC_EXPENSE_ERROR_CODES.ACCOUNT_UNAVAILABLE,
        '结算对象的资金账户或分成比例不可用，请先在账户管理中核对',
        HttpStatus.CONFLICT,
      )
    }
    return operatingMiscExpenseFailure(
      OPERATING_MISC_EXPENSE_ERROR_CODES.POSTING_UNAVAILABLE,
      '资金分摊规则当前不可用，运营杂费未入账',
      HttpStatus.CONFLICT,
    )
  }
  if (error instanceof FundCalculationError) {
    return operatingMiscExpenseFailure(
      OPERATING_MISC_EXPENSE_ERROR_CODES.POSTING_UNAVAILABLE,
      '当前金额无法按运营杂费规则分摊，运营杂费未入账',
      HttpStatus.CONFLICT,
    )
  }
  const facts = readPersistenceErrorFacts(error)
  if (['P2002', '23505'].some(code => hasPersistenceCode(facts, code))) {
    return operatingMiscExpenseFailure(
      OPERATING_MISC_EXPENSE_ERROR_CODES.CONFLICT,
      '运营杂费或编号已经存在，请刷新后重试',
      HttpStatus.CONFLICT,
    )
  }
  if (['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) {
    return operatingMiscExpenseFailure(
      OPERATING_MISC_EXPENSE_ERROR_CODES.STATE_CHANGED,
      '资料已变化或正在处理，请刷新后重试',
      HttpStatus.CONFLICT,
    )
  }
  throw error
}
