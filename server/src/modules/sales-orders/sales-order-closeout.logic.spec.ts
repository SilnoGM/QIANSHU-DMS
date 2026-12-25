import {
  buildCloseoutSettlementAttribution,
  computeCloseoutProfit,
  computePartCost,
  resolveCloseoutRate,
  resolvePaymentFeeOnceCny,
  sumActiveSettlementTotals,
  sumCloseoutAmounts,
  sumSettledInvoiceCosts,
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
      invoiceCostCny: '0.00',
      rate: '5.2000',
    })).toEqual({
      revenueCny: '31730.77',
      ntdSurchargeCny: '1153.85',
      grossProfitCny: '5299.80',
      grossMarginPercent: '16.70',
    })
  })

  it('收入折算后为 0 时不提供毛利率，避免除零', () => {
    expect(computeCloseoutProfit({
      agreedTotalAmount: '0.00',
      purchaseCostCny: '120.00',
      packagingCostCny: '0.00',
      freightPayableCny: '0.00',
      ntdSurchargeAmountTwd: '0.00',
      paymentFeeCny: '0.00',
      invoiceCostCny: '0.00',
      rate: '5.2000',
    })).toEqual({
      revenueCny: '0.00',
      ntdSurchargeCny: '0.00',
      grossProfitCny: '-120.00',
      grossMarginPercent: null,
    })
  })

  it('负毛利返回负毛利率', () => {
    expect(computeCloseoutProfit({
      agreedTotalAmount: '520.00',
      purchaseCostCny: '150.00',
      packagingCostCny: '0.00',
      freightPayableCny: '0.00',
      ntdSurchargeAmountTwd: '0.00',
      paymentFeeCny: '0.00',
      invoiceCostCny: '0.00',
      rate: '5.2000',
    }).grossMarginPercent).toBe('-50.00')
  })
})

describe('sumSettledInvoiceCosts', () => {
  it('只累计已结算发票的入账成本，未结算与已取消不计', () => {
    expect(sumSettledInvoiceCosts([
      { status: 'SETTLED', settleAmountCny: '3302.00' },
      { status: 'SETTLED', settleAmountCny: '31.00' },
      { status: 'ISSUED', settleAmountCny: null },
      { status: 'CANCELLED', settleAmountCny: null },
    ])).toBe('3333.00')
    expect(sumSettledInvoiceCosts([])).toBe('0.00')
  })
})

describe('computeCloseoutProfit', () => {
  it('把开发票成本计入毛利扣减', () => {
    expect(computeCloseoutProfit({
      agreedTotalAmount: '520.00',
      purchaseCostCny: '0.00',
      packagingCostCny: '0.00',
      freightPayableCny: '0.00',
      ntdSurchargeAmountTwd: '0.00',
      paymentFeeCny: '0.00',
      invoiceCostCny: '40.00',
      rate: '5.2000',
    })).toMatchObject({
      revenueCny: '100.00',
      grossProfitCny: '60.00',
      grossMarginPercent: '60.00',
    })
  })
})

describe('buildCloseoutSettlementAttribution', () => {
  function source(overrides: Record<string, unknown> = {}) {
    return {
      status: 'ACTIVE' as const,
      ntdSurchargeAmountTwd: '2700.00',
      settlementAmountCny: '12092.77',
      parties: [
        {
          target: 'CURRENT_ORDER' as const,
          salesOrderId: 'so-current',
          salesOrderNo: 'SO/20261115-00875',
          issuerDisplayName: '孔凤来',
          ntdSurchargeAmountTwd: '1000.00',
          settlementAmountCny: '12419.69',
        },
        {
          target: 'ORIGIN_ORDER' as const,
          salesOrderId: 'so-origin',
          salesOrderNo: 'SO/20261101-00528',
          issuerDisplayName: '王扬磊',
          ntdSurchargeAmountTwd: '1700.00',
          settlementAmountCny: '-326.92',
        },
      ],
      ...overrides,
    }
  }

  it('按快照拆分整行、本单、原单与公司，并按结算汇率折算人民币', () => {
    expect(buildCloseoutSettlementAttribution([source()], '5.2000')).toEqual({
      ntd: {
        totalTwd: '2700.00',
        currentTwd: '1000.00',
        originTwd: '1700.00',
        companyTwd: '0.00',
        legacyTwd: '0.00',
        totalCny: '519.23',
        currentCny: '192.31',
        originCny: '326.92',
        companyCny: '0.00',
        legacyCny: '0.00',
        originIssuers: [{ displayName: '王扬磊', amountTwd: '1700.00' }],
        legacyCount: 0,
      },
      settlementAmount: {
        totalCny: '12092.77',
        currentCny: '12419.69',
        originCny: '-326.92',
        companyCny: '0.00',
        legacyCny: '0.00',
        legacyCount: 0,
      },
    })
  })

  it('无快照旧记录进入未分摊桶，不能按父级冒充本单承担', () => {
    const result = buildCloseoutSettlementAttribution([
      source({
        ntdSurchargeAmountTwd: '700.00',
        settlementAmountCny: '31924.17',
        parties: null,
      }),
    ], '4.8000')
    expect(result.ntd).toEqual({
      totalTwd: '700.00',
      currentTwd: '0.00',
      originTwd: '0.00',
      companyTwd: '0.00',
      legacyTwd: '700.00',
      totalCny: '145.83',
      currentCny: '0.00',
      originCny: '0.00',
      companyCny: '0.00',
      legacyCny: '145.83',
      originIssuers: [],
      legacyCount: 1,
    })
    expect(result.settlementAmount).toEqual({
      totalCny: '31924.17',
      currentCny: '0.00',
      originCny: '0.00',
      companyCny: '0.00',
      legacyCny: '31924.17',
      legacyCount: 1,
    })
  })

  it('快照存在但没有本单 party 时本单为 0，不回退父级', () => {
    const result = buildCloseoutSettlementAttribution([
      source({
        ntdSurchargeAmountTwd: '700.00',
        settlementAmountCny: '-145.83',
        parties: [{
          target: 'ORIGIN_ORDER',
          salesOrderId: 'so-origin',
          salesOrderNo: 'SO/20261103-00608',
          issuerDisplayName: '赵继普',
          ntdSurchargeAmountTwd: '700.00',
          settlementAmountCny: '-145.83',
        }],
      }),
    ], '4.8000')
    expect(result.ntd.currentTwd).toBe('0.00')
    expect(result.ntd.originTwd).toBe('700.00')
    expect(result.ntd.legacyTwd).toBe('0.00')
    expect(result.settlementAmount.currentCny).toBe('0.00')
    expect(result.settlementAmount.originCny).toBe('-145.83')
  })

  it('公司目标单独汇总，不混入本单或原单', () => {
    const result = buildCloseoutSettlementAttribution([
      source({
        ntdSurchargeAmountTwd: '300.00',
        settlementAmountCny: '-50.00',
        parties: [
          {
            target: 'CURRENT_ORDER',
            salesOrderId: 'so-current',
            salesOrderNo: 'SO/20261115-00875',
            issuerDisplayName: '孔凤来',
            ntdSurchargeAmountTwd: '100.00',
            settlementAmountCny: '10.00',
          },
          {
            target: 'COMPANY',
            salesOrderId: null,
            salesOrderNo: null,
            issuerDisplayName: null,
            ntdSurchargeAmountTwd: '200.00',
            settlementAmountCny: '-60.00',
          },
        ],
      }),
    ], '4.8000')
    expect(result.ntd.companyTwd).toBe('200.00')
    expect(result.ntd.currentTwd).toBe('100.00')
    expect(result.ntd.originTwd).toBe('0.00')
    expect(result.settlementAmount.companyCny).toBe('-60.00')
  })

  it('同一原单出单人的 NTD 跨记录合并', () => {
    const result = buildCloseoutSettlementAttribution([
      source({
        ntdSurchargeAmountTwd: '100.00',
        settlementAmountCny: '100.00',
        parties: [{
          target: 'ORIGIN_ORDER',
          salesOrderId: 'so-origin',
          salesOrderNo: 'SO/20261101-00528',
          issuerDisplayName: '王扬磊',
          ntdSurchargeAmountTwd: '100.00',
          settlementAmountCny: '100.00',
        }],
      }),
      source({
        ntdSurchargeAmountTwd: '200.00',
        settlementAmountCny: '200.00',
        parties: [{
          target: 'ORIGIN_ORDER',
          salesOrderId: 'so-origin',
          salesOrderNo: 'SO/20261101-00528',
          issuerDisplayName: '王扬磊',
          ntdSurchargeAmountTwd: '200.00',
          settlementAmountCny: '200.00',
        }],
      }),
    ], null)
    expect(result.ntd.originIssuers).toEqual([{ displayName: '王扬磊', amountTwd: '300.00' }])
    expect(result.ntd.originCny).toBeNull()
  })

  it('被取代记录不参与归属', () => {
    const result = buildCloseoutSettlementAttribution([
      source({ status: 'SUPERSEDED' }),
    ], '5.2000')
    expect(result.ntd.totalTwd).toBe('0.00')
    expect(result.settlementAmount.totalCny).toBe('0.00')
    expect(result.ntd.legacyCount).toBe(0)
  })

  it('快照 party 合计与父级有残差时，残差进入未分摊桶', () => {
    const result = buildCloseoutSettlementAttribution([
      source({
        ntdSurchargeAmountTwd: '1000.00',
        settlementAmountCny: '1000.00',
        parties: [{
          target: 'CURRENT_ORDER',
          salesOrderId: 'so-current',
          salesOrderNo: 'SO/20261115-00875',
          issuerDisplayName: '孔凤来',
          ntdSurchargeAmountTwd: '900.00',
          settlementAmountCny: '1000.00',
        }],
      }),
    ], null)
    expect(result.ntd.currentTwd).toBe('900.00')
    expect(result.ntd.legacyTwd).toBe('100.00')
    expect(result.ntd.legacyCount).toBe(1)
  })
})
