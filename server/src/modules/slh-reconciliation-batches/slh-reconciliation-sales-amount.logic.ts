import { Prisma } from '../../generated/prisma/client'

/** Prisma 暴露的 Decimal 就是 decimal.js 的实现，服务端不额外引入直接依赖。 */
const Decimal = Prisma.Decimal

/**
 * 销售金额修正的服务端口径：新总额必须等于「全部未作废收款 + 在途表外收款 +
 * 本批次该订单成员行的账单代收合计」。三个分量由调用方在锁内重读后传入，
 * 这里只负责相加与格式校验，保证前端预览与服务端判定同一条公式。
 */
export function resolveSlhSalesAmountTarget(input: {
  readonly receivedAmount: string
  readonly inFlightReceiptAmount: string
  readonly billCodAmountTwd: string
}): string {
  return new Decimal(input.receivedAmount)
    .plus(input.inFlightReceiptAmount)
    .plus(input.billCodAmountTwd)
    .toFixed(2)
}

export type SlhSalesAmountErrorCode =
  | 'SLH_RECON_SALES_AMOUNT_MISMATCH'
  | 'SLH_RECON_SALES_AMOUNT_INVALID'
  | 'SLH_RECON_SALES_AMOUNT_SPLIT_UNREACHABLE'
  | 'SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH'
  | 'SLH_RECON_SALES_LINE_NOT_FOUND'
  | 'SLH_RECON_SALES_LINE_DUPLICATED'

/** 金额修正的校验失败：code 是稳定错误码，message 直接面向用户。 */
export class SlhSalesAmountValidationError extends Error {
  constructor(readonly code: SlhSalesAmountErrorCode, message: string) {
    super(message)
    this.name = 'SlhSalesAmountValidationError'
  }
}

export interface SlhSalesLineCurrent {
  readonly lineId: string
  readonly quantity: number
  readonly unitPriceAmount: string
}

export interface SlhSalesLineAdjustment {
  readonly lineId: string
  readonly targetUnitPriceAmount: string
}

export interface SlhSalesLineResult {
  readonly lineId: string
  readonly quantity: number
  readonly unitPriceAmount: string
  readonly lineTotalAmount: string
}

export type SlhSalesAmountValidationResult
  = | { readonly ok: true, readonly lines: readonly SlhSalesLineResult[] }
    | { readonly ok: false, readonly error: SlhSalesAmountValidationError }

const AMOUNT_PATTERN = /^-?(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

function parseAmount(value: string, code: SlhSalesAmountErrorCode, message: string): Prisma.Decimal {
  if (!AMOUNT_PATTERN.test(value)) {
    throw new SlhSalesAmountValidationError(code, message)
  }
  return new Decimal(value)
}

function invalid(message: string): SlhSalesAmountValidationError {
  return new SlhSalesAmountValidationError('SLH_RECON_SALES_AMOUNT_INVALID', message)
}

/**
 * 校验一次销售金额修正：目标金额与行级拆分都要精确成立。
 *
 * 顺序即用户最容易理解的失败顺序：先比目标金额与服务端公式，再比行级合计；
 * 行级任何遗漏都会在这里被拒绝，不静默取整、不自动凑数。
 */
export function validateSlhSalesAmountAdjustment(input: {
  readonly expectedTargetAmount: string
  readonly targetAmount: string
  readonly depositDueAmount: string
  readonly balanceDueAmount: string
  readonly lines: readonly SlhSalesLineCurrent[]
  readonly adjustments: readonly SlhSalesLineAdjustment[]
}): SlhSalesAmountValidationResult {
  try {
    const expected = parseAmount(input.expectedTargetAmount, 'SLH_RECON_SALES_AMOUNT_INVALID', '服务端计算的新总额格式无效')
    const target = parseAmount(input.targetAmount, 'SLH_RECON_SALES_AMOUNT_MISMATCH', '新总额必须等于已收、在途与账单尾款之和')
    if (target.isNegative()) {
      throw new SlhSalesAmountValidationError('SLH_RECON_SALES_AMOUNT_INVALID', '新总额不能为负数')
    }
    if (!target.equals(expected)) {
      throw new SlhSalesAmountValidationError(
        'SLH_RECON_SALES_AMOUNT_MISMATCH',
        `新总额必须等于已收、在途与账单尾款之和 ${expected.toFixed(2)}，当前提交 ${target.toFixed(2)}`,
      )
    }
    const deposit = parseAmount(input.depositDueAmount, 'SLH_RECON_SALES_AMOUNT_INVALID', '定金格式无效')
    const balance = parseAmount(input.balanceDueAmount, 'SLH_RECON_SALES_AMOUNT_INVALID', '尾款格式无效')
    if (!deposit.plus(balance).equals(target)) {
      throw new SlhSalesAmountValidationError(
        'SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH',
        '定金与尾款之和必须等于新总额',
      )
    }
    if (deposit.isNegative() || balance.isNegative()) {
      throw new SlhSalesAmountValidationError(
        'SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH',
        '定金与尾款不能为负数；新总额低于定金时请先调整定金',
      )
    }
    const adjustments = new Map<string, string>()
    for (const adjustment of input.adjustments) {
      if (adjustments.has(adjustment.lineId)) {
        throw new SlhSalesAmountValidationError('SLH_RECON_SALES_LINE_DUPLICATED', '同一产品行不能重复提交调整')
      }
      adjustments.set(adjustment.lineId, adjustment.targetUnitPriceAmount)
    }
    for (const lineId of adjustments.keys()) {
      if (!input.lines.some(line => line.lineId === lineId)) {
        throw new SlhSalesAmountValidationError('SLH_RECON_SALES_LINE_NOT_FOUND', '要调整的产品行不属于当前销售订单')
      }
    }
    const results: SlhSalesLineResult[] = []
    for (const line of input.lines) {
      const unitPriceText = adjustments.get(line.lineId) ?? line.unitPriceAmount
      let unitPrice: Prisma.Decimal
      try {
        unitPrice = parseAmount(unitPriceText, 'SLH_RECON_SALES_AMOUNT_INVALID', '产品单价格式无效')
        if (unitPrice.isNegative()) {
          throw invalid(`产品行「${line.lineId}」的单价不能为负数`)
        }
      }
      catch {
        throw invalid(`产品行「${line.lineId}」的单价必须是非负、最多两位小数的金额`)
      }
      results.push({
        lineId: line.lineId,
        quantity: line.quantity,
        unitPriceAmount: unitPrice.toFixed(2),
        lineTotalAmount: unitPrice.times(line.quantity).toFixed(2),
      })
    }
    const total = results.reduce((sum, line) => sum.plus(line.lineTotalAmount), new Decimal(0))
    if (!total.equals(target)) {
      throw new SlhSalesAmountValidationError(
        'SLH_RECON_SALES_AMOUNT_SPLIT_UNREACHABLE',
        `按当前产品行数量无法精确拆分到 ${target.toFixed(2)}（合计 ${total.toFixed(2)}）；请调整其他行或挂起处理`,
      )
    }
    return { ok: true, lines: results }
  }
  catch (error) {
    if (error instanceof SlhSalesAmountValidationError) {
      return { ok: false, error }
    }
    throw error
  }
}
