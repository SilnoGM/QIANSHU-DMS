import {
  addDays,
  currentPeriodStart,
  formatAmountUnits,
  normalizeTargetAmount,
  parseAmountUnits,
  parseTargetNoticeChanges,
  periodRange,
  periodStartForYear,
  periodStartForYearMonth,
  progressPercent,
  resolveBusinessDateParts,
  SalesPerformanceValidationError,
} from './sales-performance.logic'

describe('sales performance business dates', () => {
  it('uses the Shanghai calendar date across the UTC boundary', () => {
    expect(resolveBusinessDateParts(new Date('2026-11-30T16:30:00.000Z'))).toEqual({
      year: 2026,
      month: 12,
      day: 1,
    })
  })

  it('resolves the current month and year start', () => {
    const now = new Date('2026-11-15T02:00:00.000Z')
    expect(currentPeriodStart('MONTH', now)).toBe('2026-11-01')
    expect(currentPeriodStart('YEAR', now)).toBe('2026-01-01')
  })

  it('returns inclusive period ranges with the next period start', () => {
    const now = new Date('2026-11-15T02:00:00.000Z')
    expect(periodRange('MONTH', now)).toEqual({
      periodStart: '2026-11-01',
      periodEnd: '2026-11-30',
      nextPeriodStart: '2026-12-01',
    })
    expect(periodRange('YEAR', now)).toEqual({
      periodStart: '2026-01-01',
      periodEnd: '2026-12-31',
      nextPeriodStart: '2027-01-01',
    })
  })

  it('crosses year and month boundaries', () => {
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01')
    expect(addDays('2026-03-01', -1)).toBe('2026-02-28')
    expect(periodStartForYear(2027)).toBe('2027-01-01')
    expect(periodStartForYearMonth(2027, 2)).toBe('2027-02-01')
  })
})

describe('sales performance target amounts', () => {
  it('normalizes integer and one-decimal targets to two decimals', () => {
    expect(normalizeTargetAmount('500000')).toBe('500000.00')
    expect(normalizeTargetAmount(' 500000.5 ')).toBe('500000.50')
    expect(normalizeTargetAmount('0.01')).toBe('0.01')
  })

  it.each(['0', '0.00', '-1', '', '1.234', '1e3', '1234567890123'])(
    'rejects invalid target %s',
    (value) => {
      expect(() => normalizeTargetAmount(value)).toThrow(SalesPerformanceValidationError)
    },
  )

  it('rejects non-string input', () => {
    expect(() => normalizeTargetAmount(500000)).toThrow(SalesPerformanceValidationError)
  })

  it('parses and formats amount units without floating point drift', () => {
    expect(parseAmountUnits('123456789012.34')).toBe(12345678901234n)
    expect(formatAmountUnits(12345678901234n)).toBe('123456789012.34')
    expect(parseAmountUnits(null)).toBe(0n)
  })

  it('rounds progress to one decimal and supports over-achievement', () => {
    expect(progressPercent('392500.00', '500000.00')).toBe('78.5')
    expect(progressPercent('500000.00', '500000.00')).toBe('100.0')
    expect(progressPercent('600000.00', '500000.00')).toBe('120.0')
    expect(progressPercent('1.00', null)).toBeNull()
    expect(progressPercent('1.00', '0.00')).toBeNull()
  })

  it('parses only valid stored target notice changes', () => {
    expect(parseTargetNoticeChanges([
      {
        periodType: 'MONTH',
        periodStart: '2026-11-01',
        previousAmount: '400000.00',
        newAmount: null,
      },
      {
        periodType: 'INVALID',
        periodStart: '2026-11-01',
        previousAmount: null,
        newAmount: '1.00',
      },
      {
        periodType: 'YEAR',
        periodStart: '2026-01-01',
        previousAmount: '100.00',
        newAmount: '200.00',
      },
    ])).toEqual([
      {
        periodType: 'MONTH',
        periodStart: '2026-11-01',
        previousAmount: '400000.00',
        newAmount: null,
      },
      {
        periodType: 'YEAR',
        periodStart: '2026-01-01',
        previousAmount: '100.00',
        newAmount: '200.00',
      },
    ])
    expect(parseTargetNoticeChanges({ periodType: 'MONTH' })).toEqual([])
  })
})
