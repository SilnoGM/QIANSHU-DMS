import { Prisma } from '../../generated/prisma/client'
import { toSimplified } from '../../infrastructure/search/search-dictionary'
import { seaExpressFailure, SEA_EXPRESS_ERROR_CODES } from './sea-express.errors'

const Decimal = Prisma.Decimal

const DECIMAL_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u

/** 出货重量：两位小数，必须大于 0；账单侧后续仍以账单值为准覆盖。 */
export function parseDispatchWeight(value: string): string {
  const trimmed = value.trim()
  if (!DECIMAL_PATTERN.test(trimmed)) {
    seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '出货重量必须是最多两位小数的正数')
  }
  const parsed = new Decimal(trimmed)
  if (!parsed.greaterThan(0)) {
    seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '出货重量必须大于 0')
  }
  return parsed.toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2)
}

/** 运费：两位小数，允许 0；账单导入后以账单值为准覆盖。 */
export function parseDispatchMoney(value: string): string {
  const trimmed = value.trim()
  if (!DECIMAL_PATTERN.test(trimmed)) {
    seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '运费必须是最多两位小数的非负数')
  }
  return new Decimal(trimmed).toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2)
}

/** 产品名快照：去空去重后以中文顿号连接，供列表展示与账单品名匹配。 */
export function joinProductNames(names: readonly (string | null | undefined)[]): string | null {
  const unique = [...new Set(names
    .map(name => name?.trim() ?? '')
    .filter(name => name !== ''))]
  return unique.length === 0 ? null : unique.join('、')
}

export function isSeaExpressRowVoidable(status: string): boolean {
  return status === 'DISPATCHED'
}

/**
 * 对账匹配用的手机号归一：只留数字，去掉国家码 886 与前导 0，取后 9 位。
 * 账单里的 935809529、0958-563-257 与地址串中嵌入的号码都能归一到同一值。
 */
export function normalizeRecipientPhone(value: string | null | undefined): string | null {
  if (typeof value !== 'string') {
    return null
  }
  let digits = value.replace(/\D/gu, '')
  if (digits.startsWith('886')) {
    digits = digits.slice(3)
  }
  digits = digits.replace(/^0+/u, '')
  if (digits.length < 9) {
    return null
  }
  return digits.slice(-9)
}

/** 对账匹配用的文本归一：NFKC、去空白与标点、繁转简、统一大写。 */
export function normalizeMatchText(value: string | null | undefined): string | null {
  if (typeof value !== 'string') {
    return null
  }
  const normalized = toSimplified(value.normalize('NFKC'))
    .replace(/[\s\p{P}\p{S}]+/gu, '')
    .toUpperCase()
  return normalized === '' ? null : normalized
}

/** 品名匹配的最小单位：按空白/标点切分后做简繁归一。 */
export function goodsTokens(value: string | null | undefined): string[] {
  if (typeof value !== 'string') {
    return []
  }
  return [...new Set(toSimplified(value.normalize('NFKC'))
    .split(/[\s\p{P}\p{S}]+/u)
    .map(token => token.trim().toUpperCase())
    .filter(token => token.length > 0))]
}
