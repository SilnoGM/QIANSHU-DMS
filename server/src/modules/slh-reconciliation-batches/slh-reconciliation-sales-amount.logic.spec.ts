import { Prisma } from '../../generated/prisma/client'
import {
  SlhSalesAmountValidationError,
  resolveSlhSalesAmountTarget,
  validateSlhSalesAmountAdjustment,
} from './slh-reconciliation-sales-amount.logic'

const Decimal = Prisma.Decimal

const lines = [
  { lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' },
  { lineId: 'line-b', quantity: 3, unitPriceAmount: '50.00' },
]

describe('resolveSlhSalesAmountTarget', () => {
  it('sums received, in-flight receipts and this batch order bill COD', () => {
    expect(resolveSlhSalesAmountTarget({
      receivedAmount: '1000.00',
      inFlightReceiptAmount: '200.00',
      billCodAmountTwd: '300.50',
    })).toBe('1500.50')
  })

  it('treats missing components as zero and keeps two decimals', () => {
    expect(resolveSlhSalesAmountTarget({
      receivedAmount: '0.00',
      inFlightReceiptAmount: '0.00',
      billCodAmountTwd: '0.00',
    })).toBe('0.00')
  })
})

describe('validateSlhSalesAmountAdjustment', () => {
  it('rejects a split whose line totals cannot reach the target', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '150.00',
      depositDueAmount: '0.00',
      balanceDueAmount: '150.00',
      lines,
      adjustments: [
        { lineId: 'line-a', targetUnitPriceAmount: '100.00' },
        { lineId: 'line-b', targetUnitPriceAmount: '16.66' },
      ],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_AMOUNT_SPLIT_UNREACHABLE')
  })

  it('accepts a split whose line totals add up to the target', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '150.00',
      depositDueAmount: '0.00',
      balanceDueAmount: '150.00',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [{ lineId: 'line-a', targetUnitPriceAmount: '150.00' }],
    })
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(result.lines).toEqual([
      { lineId: 'line-a', quantity: 1, unitPriceAmount: '150.00', lineTotalAmount: '150.00' },
    ])
  })

  it('rejects a target that does not equal the server-side formula', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '149.99',
      depositDueAmount: '0.00',
      balanceDueAmount: '149.99',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [{ lineId: 'line-a', targetUnitPriceAmount: '150.00' }],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_AMOUNT_MISMATCH')
  })

  it('rejects deposit and balance that do not add up to the target', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '150.00',
      depositDueAmount: '10.00',
      balanceDueAmount: '130.00',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [{ lineId: 'line-a', targetUnitPriceAmount: '150.00' }],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH')
  })

  it('rejects a negative or over-precision unit price', () => {
    for (const targetUnitPriceAmount of ['-1.00', '10.001', 'abc']) {
      const result = validateSlhSalesAmountAdjustment({
        expectedTargetAmount: '150.00',
        targetAmount: '150.00',
        depositDueAmount: '0.00',
        balanceDueAmount: '150.00',
        lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
        adjustments: [{ lineId: 'line-a', targetUnitPriceAmount }],
      })
      expect(result.ok).toBe(false)
      if (result.ok) continue
      expect(result.error).toBeInstanceOf(SlhSalesAmountValidationError)
    }
  })

  it('rejects adjustments for lines outside the order', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '150.00',
      depositDueAmount: '0.00',
      balanceDueAmount: '150.00',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [{ lineId: 'line-x', targetUnitPriceAmount: '150.00' }],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_LINE_NOT_FOUND')
  })

  it('rejects duplicate line adjustments', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '150.00',
      targetAmount: '150.00',
      depositDueAmount: '0.00',
      balanceDueAmount: '150.00',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [
        { lineId: 'line-a', targetUnitPriceAmount: '150.00' },
        { lineId: 'line-a', targetUnitPriceAmount: '150.00' },
      ],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_LINE_DUPLICATED')
  })

  it('rejects a target below deposit (balance would be negative)', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '100.00',
      targetAmount: '100.00',
      depositDueAmount: '120.00',
      balanceDueAmount: '-20.00',
      lines: [{ lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' }],
      adjustments: [{ lineId: 'line-a', targetUnitPriceAmount: '100.00' }],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.code).toBe('SLH_RECON_SALES_PAYMENT_TERMS_MISMATCH')
  })

  it('reports the unreachable total when a quantity-three line cannot absorb a cent', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '180.00',
      targetAmount: '180.00',
      depositDueAmount: '30.00',
      balanceDueAmount: '150.00',
      lines: [
        { lineId: 'line-a', quantity: 1, unitPriceAmount: '100.00' },
        { lineId: 'line-b', quantity: 3, unitPriceAmount: '50.00' },
      ],
      adjustments: [
        { lineId: 'line-a', targetUnitPriceAmount: '100.00' },
        { lineId: 'line-b', targetUnitPriceAmount: '26.66' },
      ],
    })
    expect(result.ok).toBe(false)
    if (result.ok) return
    expect(result.error.message).toContain('179.98')
  })

  it('accepts an exact multi-line combination', () => {
    const result = validateSlhSalesAmountAdjustment({
      expectedTargetAmount: '180.00',
      targetAmount: '180.00',
      depositDueAmount: '30.00',
      balanceDueAmount: '150.00',
      lines: [
        { lineId: 'line-a', quantity: 2, unitPriceAmount: '30.00' },
        { lineId: 'line-b', quantity: 3, unitPriceAmount: '40.00' },
      ],
      adjustments: [
        { lineId: 'line-a', targetUnitPriceAmount: '30.00' },
        { lineId: 'line-b', targetUnitPriceAmount: '40.00' },
      ],
    })
    expect(result.ok).toBe(true)
    if (!result.ok) return
    expect(result.lines.reduce((sum, line) => sum.plus(line.lineTotalAmount), new Decimal(0)).toFixed(2)).toBe('180.00')
  })
})
