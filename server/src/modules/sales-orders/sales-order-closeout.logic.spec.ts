import {
  computeCloseoutProfit,
  computePartCost,
  resolveCloseoutRate,
  resolvePaymentFeeOnceCny,
  sumActiveSettlementTotals,
  sumCloseoutAmounts,
} from './sales-order-closeout.logic'

function settlement(overrides: Partial<Parameters<typeof sumActiveSettlementTotals>[0][number]> = {}) {
  return {
    status: 'ACTIVE' as const,
    codAmountTwd: '129000.00',
    ntdSurchargeAmountTwd: '6000.00',
    payableAmountCny: '4555.00',
    settlementAmountCny: '19098.85',
    paymentFeeAmountCny: '222.12',
    foreignUnitsPerCny: '5.2000',
    rateSource: 'SYSTEM',
    createdAt: '2026-12-01T02:00:00.000Z',
    ...overrides,
  }
}

describe('sumCloseoutAmounts', () => {
  it('把 null 当 0 并按两位小数格式化', () => {
    expect(sumCloseoutAmounts(['1.20', null, '3.456'])).toBe('4.66')
    expect(sumCloseoutAmounts([null, null])).toBe('0.00')
  })
})

describe('sumActiveSettlementTotals', () => {
  it('只累计 ACTIVE 行，salesAmount 不参与合计', () => {
    const totals = sumActiveSettlementTotals([
      settlement(),
      settlement({
        codAmountTwd: '1000.00',
        ntdSurchargeAmountTwd: null,
        payableAmountCny: '100.00',
        settlementAmountCny: '-50.00',
      }),
      settlement({ status: 'SUPERSEDED', codAmountTwd: '999999.00' }),
    ])
    expect(totals).toEqual({
      codAmountTwd: '130000.00',
      ntdSurchargeAmountTwd: '6000.00',
      payableAmountCny: '4655.00',
      settlementAmountCny: '19048.85',
    })
  })
})

describe('resolveCloseoutRate', () => {
  it('有效行汇率一致时直接采用并保留来源', () => {
    expect(resolveCloseoutRate([settlement()])).toEqual({
      convertible: true,
      rate: '5.2000',
      rateSource: 'SYSTEM',
      note: null,
    })
  })

  it('汇率不一致时按代收台币加权', () => {
    const result = resolveCloseoutRate([
      settlement({ codAmountTwd: '5200.00', foreignUnitsPerCny: '5.2000' }),
      settlement({ codAmountTwd: '4800.00', foreignUnitsPerCny: '4.8000' }),
    ])
    // (5200 + 4800) / (5200/5.2 + 4800/4.8) = 10000 / 2000 = 5
    expect(result).toEqual({
      convertible: true,
      rate: '5.0000',
      rateSource: null,
      note: 'COD_WEIGHTED',
    })
  })

  it('没有代收金额时退回最近一条有效行汇率', () => {
    const result = resolveCloseoutRate([
      settlement({ codAmountTwd: null, foreignUnitsPerCny: '5.2000', createdAt: '2026-12-01T02:00:00.000Z' }),
      settlement({ codAmountTwd: '0.00', foreignUnitsPerCny: '4.8000', createdAt: '2026-12-02T02:00:00.000Z' }),
    ])
    expect(result).toEqual({
      convertible: true,
      rate: '4.8000',
      rateSource: 'SYSTEM',
      note: 'LATEST_SETTLEMENT',
    })
  })

  it('没有有效汇率时不可折算', () => {
    expect(resolveCloseoutRate([settlement({ status: 'SUPERSEDED' })])).toEqual({
      convertible: false,
      rate: null,
      rateSource: null,
      note: 'NO_SETTLEMENT_RATE',
    })
  })

  it('忽略非正汇率行', () => {
    expect(resolveCloseoutRate([
      settlement({ foreignUnitsPerCny: '0.0000', codAmountTwd: '5200.00' }),
      settlement({ codAmountTwd: '4800.00', foreignUnitsPerCny: '4.8000' }),
    ])).toEqual({
      convertible: true,
      rate: '4.8000',
      rateSource: 'SYSTEM',
      note: null,
    })
  })
})

describe('resolvePaymentFeeOnceCny', () => {
  it('取最早一条有效结算行的正费用，不累计多行', () => {
    expect(resolvePaymentFeeOnceCny([
      settlement({ paymentFeeAmountCny: '222.12', createdAt: '2026-12-02T02:00:00.000Z' }),
      settlement({ paymentFeeAmountCny: '222.12', createdAt: '2026-12-01T02:00:00.000Z' }),
    ])).toBe('222.12')
  })

  it('只有被取代行有费用时不计入', () => {
    expect(resolvePaymentFeeOnceCny([
      settlement({ status: 'SUPERSEDED', paymentFeeAmountCny: '222.12' }),
      settlement({ paymentFeeAmountCny: null }),
    ])).toBe('0.00')
  })
})

describe('computePartCost', () => {
  it('按货件行数量乘实际采购单价归集', () => {
    expect(computePartCost([
      { quantity: 2, unitPriceAmount: '100.50' },
      { quantity: 3, unitPriceAmount: '20.00' },
    ])).toEqual({ costAmount: '261.00', incomplete: false })
  })

  it('货件没有行明细时成本不可用而不是按 0 计', () => {
    expect(computePartCost([])).toEqual({ costAmount: null, incomplete: true })
  })
})

describe('computeCloseoutProfit', () => {
  it('收入按约定总额折算，金流费按整单一次，结算金额不作为成本', () => {
    expect(computeCloseoutProfit({
      agreedTotalAmount: '165000.00',
      purchaseCostCny: '20000.00',
      packagingCostCny: '500.00',
      freightPayableCny: '4555.00',
      ntdSurchargeAmountTwd: '6000.00',
      paymentFeeCny: '222.12',
      rate: '5.2000',
    })).toEqual({
      revenueCny: '31730.77',
      ntdSurchargeCny: '1153.85',
      grossProfitCny: '5299.80',
    })
  })
})
