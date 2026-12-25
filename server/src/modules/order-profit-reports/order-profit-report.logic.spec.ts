import {
  buildOrderProfitCostStructure,
  buildOrderProfitIssuerRanking,
  buildOrderProfitReportKpis,
  buildOrderProfitMarginDistribution,
  buildOrderProfitReportRows,
  buildOrderProfitTrend,
  enumerateOrderProfitBuckets,
  filterOrderProfitRows,
  matchesOrderSupplierFilter,
  ORDER_PROFIT_COST_KEYS,
  ORDER_PROFIT_MARGIN_BUCKETS,
  paginateOrderProfitRows,
  resolveOrderProfitDateRange,
  resolveOrderProfitMarginBucket,
  resolveOrderSupplierValues,
  sortOrderProfitRows,
  type OrderProfitOrderFact,
  type OrderProfitReportRow,
} from './order-profit-report.logic'


function fact(overrides: Partial<OrderProfitOrderFact> = {}): OrderProfitOrderFact {
  return {
    salesOrderId: overrides.salesOrderId ?? 'order-1',
    orderNo: overrides.orderNo ?? 'SO/20261201-00001',
    orderDate: overrides.orderDate ?? '2026-12-01',
    completedAt: overrides.completedAt ?? '2026-12-05T02:00:00.000Z',
    customerName: overrides.customerName ?? '林测试',
    currencyCode: overrides.currencyCode ?? 'TWD',
    agreedTotalAmount: overrides.agreedTotalAmount ?? '165000.00',
    issuerUserId: overrides.issuerUserId ?? 'issuer-1',
    issuerDisplayName: overrides.issuerDisplayName ?? '运营甲',
    issuerAvatarUrl: overrides.issuerAvatarUrl ?? null,
    settlements: overrides.settlements ?? [{
      status: 'ACTIVE',
      codAmountTwd: '165000.00',
      ntdSurchargeAmountTwd: '6000.00',
      payableAmountCny: '4555.00',
      settlementAmountCny: '19098.85',
      paymentFeeAmountCny: '222.12',
      foreignUnitsPerCny: '5.2000',
      rateSource: 'SYSTEM',
      createdAt: '2026-12-01T02:00:00.000Z',
    }],
    parts: overrides.parts ?? [
      { id: 'part-1', items: [
        { quantity: 2, unitPriceAmount: '1000.00' },
        { quantity: 1, unitPriceAmount: '2000.00' },
      ] },
      { id: 'part-2', items: [{ quantity: 1, unitPriceAmount: '3000.00' }] },
    ],
    packaging: overrides.packaging ?? [
      { shipmentId: 'part-1', amount: '500.00', status: 'PENDING_PAYMENT' },
      { shipmentId: 'part-2', amount: '300.00', status: 'PAID' },
    ],
    invoices: overrides.invoices ?? [],
  }
}

function row(overrides: Partial<OrderProfitReportRow> = {}): OrderProfitReportRow {
  return {
    salesOrderId: 'order-1',
    orderNo: 'SO/20261201-00001',
    orderDate: '2026-12-01',
    completedAt: '2026-12-05T02:00:00.000Z',
    customerName: '林测试',
    issuer: { id: 'issuer-1', displayName: '运营甲', avatarUrl: null },
    currencyCode: 'TWD',
    agreedTotalAmount: '52000.00',
    rate: '5.2000',
    rateSource: 'SYSTEM',
    rateNote: null,
    accountingState: 'COMPLETE',
    revenueCny: '10000.00',
    purchaseCostCny: '3000.00',
    packagingCostCny: '500.00',
    freightPayableCny: '1000.00',
    ntdSurchargeCny: '0.00',
    paymentFeeCny: '100.00',
    invoiceCostCny: '0.00',
    costTotalCny: '4600.00',
    grossProfitCny: '5400.00',
    grossMarginPercent: '54.00',
    purchaseCostIncomplete: false,
    missingPurchaseCostShipmentCount: 0,
    ownedShipmentCount: 1,
    packagingPendingAmountCny: '0.00',
    settlementCount: 1,
    ...overrides,
  }
}

describe('order profit report date range and buckets', () => {
  it('validates date ranges and enumerates clipped buckets', () => {
    expect(resolveOrderProfitDateRange('2026-12-01', '2026-12-01')).toMatchObject({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-01',
    })
    expect(() => resolveOrderProfitDateRange('2026-12-02', '2026-12-01')).toThrow()
    expect(enumerateOrderProfitBuckets('2026-11-15', '2026-12-10', 'month')).toEqual([
      { key: '2026-11-01', bucketStart: '2026-11-15', bucketEnd: '2026-11-30' },
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-10' },
    ])
    expect(ORDER_PROFIT_COST_KEYS).toEqual([
      'PURCHASE',
      'PACKAGING',
      'FREIGHT',
      'NTD_SURCHARGE',
      'PAYMENT_FEE',
      'INVOICE_COST',
    ])
    expect(ORDER_PROFIT_MARGIN_BUCKETS).toEqual([
      'NEGATIVE',
      '0_10',
      '10_20',
      '20_30',
      '30_40',
      '40_PLUS',
    ])
  })
})

describe('compute order profit rows', () => {
  it('reuses closeout profit arithmetic and sums six costs', () => {
    const [computed] = buildOrderProfitReportRows([fact()])
    expect(computed).toMatchObject({
      accountingState: 'COMPLETE',
      rate: '5.2000',
      rateNote: null,
      revenueCny: '31730.77',
      purchaseCostCny: '7000.00',
      packagingCostCny: '800.00',
      freightPayableCny: '4555.00',
      ntdSurchargeCny: '1153.85',
      paymentFeeCny: '222.12',
      invoiceCostCny: '0.00',
      costTotalCny: '13730.97',
      grossProfitCny: '17999.80',
      grossMarginPercent: '56.73',
      purchaseCostIncomplete: false,
      packagingPendingAmountCny: '500.00',
      ownedShipmentCount: 2,
      settlementCount: 1,
    })
  })

  it('sums linked settled invoice cost and ignores unsettled invoices', () => {
    const [computed] = buildOrderProfitReportRows([fact({
      invoices: [
        { status: 'SETTLED', settleAmountCny: '100.20' },
        { status: 'SETTLED', settleAmountCny: '30.00' },
        { status: 'ISSUED', settleAmountCny: null },
        { status: 'CANCELLED', settleAmountCny: null },
      ],
    })])
    expect(computed).toMatchObject({
      invoiceCostCny: '130.20',
      costTotalCny: '13861.17',
      grossProfitCny: '17869.60',
    })
  })

  it('flags missing purchase lines or missing owned shipments as cost incomplete', () => {
    const [missingItems] = buildOrderProfitReportRows([fact({
      parts: [
        { id: 'part-1', items: [{ quantity: 1, unitPriceAmount: '1000.00' }] },
        { id: 'part-2', items: [] },
      ],
    })])
    expect(missingItems).toMatchObject({
      accountingState: 'COST_INCOMPLETE',
      purchaseCostIncomplete: true,
      missingPurchaseCostShipmentCount: 1,
      purchaseCostCny: '1000.00',
      grossProfitCny: '23999.80',
    })

    const [noShipment] = buildOrderProfitReportRows([fact({ parts: [] })])
    expect(noShipment).toMatchObject({
      accountingState: 'COST_INCOMPLETE',
      purchaseCostIncomplete: true,
      ownedShipmentCount: 0,
      purchaseCostCny: '0.00',
    })
  })

  it('marks orders without a usable settlement rate as rate missing with null converted fields', () => {
    const [computed] = buildOrderProfitReportRows([fact({
      settlements: [{
        status: 'SUPERSEDED',
        codAmountTwd: '165000.00',
        ntdSurchargeAmountTwd: '6000.00',
        payableAmountCny: '4555.00',
        settlementAmountCny: '19098.85',
        paymentFeeAmountCny: '222.12',
        foreignUnitsPerCny: '5.2000',
        rateSource: 'SYSTEM',
        createdAt: '2026-12-01T02:00:00.000Z',
      }],
    })])
    expect(computed).toMatchObject({
      accountingState: 'RATE_MISSING',
      rate: null,
      rateNote: 'NO_SETTLEMENT_RATE',
      revenueCny: null,
      ntdSurchargeCny: null,
      costTotalCny: null,
      grossProfitCny: null,
      grossMarginPercent: null,
      purchaseCostCny: '7000.00',
      packagingCostCny: '800.00',
      freightPayableCny: '0.00',
      paymentFeeCny: '0.00',
      settlementCount: 0,
    })
  })

  it('marks non-TWD orders as rate missing with a dedicated note', () => {
    const [computed] = buildOrderProfitReportRows([fact({ currencyCode: 'MYR' })])
    expect(computed).toMatchObject({
      accountingState: 'RATE_MISSING',
      rateNote: 'NON_TWD_ORDER',
      rate: null,
      revenueCny: null,
      grossProfitCny: null,
    })
  })

  it('uses weighted rate, ignores superseded rows and charges payment fee once', () => {
    const [computed] = buildOrderProfitReportRows([fact({
      agreedTotalAmount: '10000.00',
      settlements: [
        {
          status: 'ACTIVE',
          codAmountTwd: '5200.00',
          ntdSurchargeAmountTwd: null,
          payableAmountCny: '100.00',
          settlementAmountCny: '900.00',
          paymentFeeAmountCny: '20.00',
          foreignUnitsPerCny: '5.2000',
          rateSource: 'SYSTEM',
          createdAt: '2026-12-02T02:00:00.000Z',
        },
        {
          status: 'ACTIVE',
          codAmountTwd: '4800.00',
          ntdSurchargeAmountTwd: '500.00',
          payableAmountCny: '200.00',
          settlementAmountCny: '800.00',
          paymentFeeAmountCny: '25.00',
          foreignUnitsPerCny: '4.8000',
          rateSource: 'MANUAL',
          createdAt: '2026-12-01T02:00:00.000Z',
        },
        {
          status: 'SUPERSEDED',
          codAmountTwd: '999999.00',
          ntdSurchargeAmountTwd: '999999.00',
          payableAmountCny: '999999.00',
          settlementAmountCny: '999999.00',
          paymentFeeAmountCny: '999.00',
          foreignUnitsPerCny: '9.0000',
          rateSource: 'SYSTEM',
          createdAt: '2026-11-01T02:00:00.000Z',
        },
      ],
      parts: [{ id: 'part-1', items: [{ quantity: 1, unitPriceAmount: '1000.00' }] }],
      packaging: [],
    })])
    // 加权汇率 (5200+4800)/(5200/5.2+4800/4.8)=5.0000；金流费取更早的 25.00。
    expect(computed).toMatchObject({
      accountingState: 'COMPLETE',
      rate: '5.0000',
      rateNote: 'COD_WEIGHTED',
      revenueCny: '2000.00',
      ntdSurchargeCny: '100.00',
      freightPayableCny: '300.00',
      paymentFeeCny: '25.00',
      costTotalCny: '1425.00',
      grossProfitCny: '575.00',
      grossMarginPercent: '28.75',
      settlementCount: 2,
    })
  })

  it('ignores cancelled packaging and keeps pending packaging in the warning amount', () => {
    const [computed] = buildOrderProfitReportRows([fact({
      packaging: [
        { shipmentId: 'part-1', amount: '500.00', status: 'PENDING_PAYMENT' },
        { shipmentId: 'part-2', amount: '300.00', status: 'CANCELLED' },
      ],
    })])
    expect(computed?.packagingCostCny).toBe('500.00')
    expect(computed?.packagingPendingAmountCny).toBe('500.00')
  })
})

describe('order profit aggregate builders', () => {
  const rows = [
    row(),
    row({
      salesOrderId: 'order-2',
      orderNo: 'SO/20261202-00001',
      orderDate: '2026-12-02',
      grossProfitCny: '-200.00',
      grossMarginPercent: '-2.00',
      revenueCny: '10000.00',
      costTotalCny: '10200.00',
      purchaseCostCny: '5000.00',
      packagingCostCny: '1000.00',
      freightPayableCny: '4000.00',
      ntdSurchargeCny: '0.00',
      paymentFeeCny: '200.00',
      invoiceCostCny: '0.00',
      issuer: { id: 'issuer-2', displayName: '运营乙', avatarUrl: null },
    }),
    row({
      salesOrderId: 'order-3',
      orderNo: 'SO/20261203-00001',
      orderDate: '2026-12-03',
      accountingState: 'COST_INCOMPLETE',
      purchaseCostIncomplete: true,
      packagingPendingAmountCny: '100.00',
    }),
    row({
      salesOrderId: 'order-4',
      orderNo: 'SO/20261204-00001',
      orderDate: '2026-12-04',
      accountingState: 'RATE_MISSING',
      rate: null,
      rateNote: 'NO_SETTLEMENT_RATE',
      revenueCny: null,
      ntdSurchargeCny: null,
      costTotalCny: null,
      grossProfitCny: null,
      grossMarginPercent: null,
      packagingPendingAmountCny: '50.00',
    }),
  ]

  it('aggregates only complete rows and preserves data quality counts', () => {
    const kpis = buildOrderProfitReportKpis(rows)
    expect(kpis).toMatchObject({
      orderCount: 2,
      totalCompletedOrderCount: 4,
      excludedOrderCount: 2,
      costIncompleteOrderCount: 1,
      rateMissingOrderCount: 1,
      lossOrderCount: 1,
      revenueCny: '20000.00',
      costCny: '14800.00',
      grossProfitCny: '5200.00',
      grossMarginPercent: '26.00',
      averageRevenueCny: '10000.00',
      averageOrderProfitCny: '2600.00',
      costRatePercent: '74.00',
      packagingPendingOrderCount: 2,
      packagingPendingAmountCny: '150.00',
      costBreakdown: {
        purchaseCostCny: '8000.00',
        packagingCostCny: '1500.00',
        freightPayableCny: '5000.00',
        ntdSurchargeCny: '0.00',
        paymentFeeCny: '300.00',
        invoiceCostCny: '0.00',
      },
    })
  })

  it('builds zero-filled trend buckets by order date and skips non-complete rows', () => {
    const buckets = enumerateOrderProfitBuckets('2026-12-01', '2026-12-03', 'day')
    const trend = buildOrderProfitTrend(rows, buckets, 'day')
    expect(trend).toHaveLength(3)
    expect(trend[0]).toMatchObject({
      bucketStart: '2026-12-01',
      bucketEnd: '2026-12-01',
      orderCount: 1,
      revenueCny: '10000.00',
      costCny: '4600.00',
      grossProfitCny: '5400.00',
      grossMarginPercent: '54.00',
      costBreakdown: {
        purchaseCostCny: '3000.00',
        packagingCostCny: '500.00',
        freightPayableCny: '1000.00',
        ntdSurchargeCny: '0.00',
        paymentFeeCny: '100.00',
      },
    })
    expect(trend[1]).toMatchObject({
      orderCount: 1,
      revenueCny: '10000.00',
      grossProfitCny: '-200.00',
      grossMarginPercent: '-2.00',
    })
    expect(trend[2]).toMatchObject({
      orderCount: 0,
      revenueCny: '0.00',
      costCny: '0.00',
      grossProfitCny: '0.00',
      grossMarginPercent: null,
    })
  })

  it('builds cost structure shares from complete rows', () => {
    const structure = buildOrderProfitCostStructure(rows)
    expect(structure.map(item => [item.key, item.amountCny])).toEqual([
      ['PURCHASE', '8000.00'],
      ['PACKAGING', '1500.00'],
      ['FREIGHT', '5000.00'],
      ['NTD_SURCHARGE', '0.00'],
      ['PAYMENT_FEE', '300.00'],
      ['INVOICE_COST', '0.00'],
    ])
    expect(structure[0]).toMatchObject({
      costSharePercent: '54.05',
      revenueSharePercent: '40.00',
    })
    expect(structure[4]).toMatchObject({
      costSharePercent: '2.03',
      revenueSharePercent: '1.50',
    })
  })

  it('classifies margin distribution buckets with documented boundaries', () => {
    expect(resolveOrderProfitMarginBucket('-0.01')).toBe('NEGATIVE')
    expect(resolveOrderProfitMarginBucket('0.00')).toBe('0_10')
    expect(resolveOrderProfitMarginBucket('9.99')).toBe('0_10')
    expect(resolveOrderProfitMarginBucket('10.00')).toBe('10_20')
    expect(resolveOrderProfitMarginBucket('39.99')).toBe('30_40')
    expect(resolveOrderProfitMarginBucket('40.00')).toBe('40_PLUS')
    expect(resolveOrderProfitMarginBucket(null)).toBeNull()

    const distribution = buildOrderProfitMarginDistribution([
      row({ grossMarginPercent: '54.00', grossProfitCny: '5400.00' }),
      row({ salesOrderId: 'order-2', grossMarginPercent: '-2.00', grossProfitCny: '-200.00' }),
      row({ salesOrderId: 'order-3', grossMarginPercent: null, grossProfitCny: '0.00' }),
    ])
    const byBucket = new Map(distribution.map(item => [item.bucket, item]))
    expect(byBucket.get('NEGATIVE')).toMatchObject({ orderCount: 1, grossProfitCny: '-200.00' })
    expect(byBucket.get('40_PLUS')).toMatchObject({ orderCount: 1, grossProfitCny: '5400.00' })
    expect(byBucket.get('10_20')).toMatchObject({ orderCount: 0, revenueCny: '0.00' })
  })

  it('builds issuer ranking sorted by gross profit with weighted margin', () => {
    const ranking = buildOrderProfitIssuerRanking([
      ...rows,
      row({
        salesOrderId: 'order-5',
        issuer: { id: 'issuer-2', displayName: '运营乙', avatarUrl: null },
        revenueCny: '30000.00',
        costTotalCny: '12000.00',
        grossProfitCny: '18000.00',
        grossMarginPercent: '60.00',
      }),
    ])
    expect(ranking.map(item => item.userId)).toEqual(['issuer-2', 'issuer-1'])
    expect(ranking[0]).toMatchObject({
      displayName: '运营乙',
      orderCount: 2,
      revenueCny: '40000.00',
      costCny: '22200.00',
      grossProfitCny: '17800.00',
      grossMarginPercent: '44.50',
    })
    expect(ranking[1]).toMatchObject({
      displayName: '运营甲',
      orderCount: 1,
      grossMarginPercent: '54.00',
    })
  })
})

describe('order profit supplier filter matching', () => {
  it('deduplicates supplier values and ignores custom/blank lines', () => {
    expect(resolveOrderSupplierValues(['SUP_A', 'SUP_A', null, undefined, '  ', ' SUP_B ']))
      .toEqual(['SUP_A', 'SUP_B'])
    expect(resolveOrderSupplierValues([null, undefined])).toEqual([])
  })

  it('supports any-supplier inclusion and exclusive no-supplier matching', () => {
    expect(matchesOrderSupplierFilter(['SUP_A', 'SUP_B'], undefined)).toBe(true)
    expect(matchesOrderSupplierFilter(['SUP_A', 'SUP_B'], 'SUP_A')).toBe(true)
    expect(matchesOrderSupplierFilter(['SUP_A', 'SUP_B'], 'SUP_C')).toBe(false)
    expect(matchesOrderSupplierFilter([], '__NO_SUPPLIER__')).toBe(true)
    expect(matchesOrderSupplierFilter(['SUP_A'], '__NO_SUPPLIER__')).toBe(false)
  })
})

describe('order profit list filtering, sorting and pagination', () => {
  const rows = [
    row(),
    row({
      salesOrderId: 'order-2',
      orderNo: 'SO/20261202-00001',
      orderDate: '2026-12-02',
      grossProfitCny: '-50.00',
      grossMarginPercent: '-1.00',
      packagingPendingAmountCny: '0.00',
    }),
    row({
      salesOrderId: 'order-3',
      orderNo: 'SO/20261203-00001',
      orderDate: '2026-12-03',
      accountingState: 'COST_INCOMPLETE',
      purchaseCostIncomplete: true,
    }),
    row({
      salesOrderId: 'order-4',
      orderNo: 'SO/20261204-00001',
      orderDate: '2026-12-04',
      accountingState: 'RATE_MISSING',
      revenueCny: null,
      grossProfitCny: null,
      grossMarginPercent: null,
      packagingPendingAmountCny: '30.00',
    }),
  ]

  it('filters by accounting state, issue flag, loss flag and pending packaging', () => {
    expect(filterOrderProfitRows(rows, { accountingState: 'COST_INCOMPLETE' }).map(item => item.salesOrderId))
      .toEqual(['order-3'])
    expect(filterOrderProfitRows(rows, { flag: 'LOSS' }).map(item => item.salesOrderId))
      .toEqual(['order-2'])
    expect(filterOrderProfitRows(rows, { packagingPending: true }).map(item => item.salesOrderId))
      .toEqual(['order-4'])
    expect(filterOrderProfitRows(rows, { flag: 'ISSUES' }).map(item => item.salesOrderId))
      .toEqual(['order-3', 'order-4'])
  })

  it('sorts numeric fields with null values last and paginates deterministically', () => {
    const desc = sortOrderProfitRows(rows, 'grossProfitCny', 'desc')
    expect(desc.map(item => item.salesOrderId)).toEqual(['order-1', 'order-3', 'order-2', 'order-4'])
    const asc = sortOrderProfitRows(rows, 'grossProfitCny', 'asc')
    expect(asc.map(item => item.salesOrderId)).toEqual(['order-2', 'order-1', 'order-3', 'order-4'])
    const byDate = sortOrderProfitRows(rows, 'orderDate', 'desc')
    expect(byDate.map(item => item.salesOrderId)).toEqual(['order-4', 'order-3', 'order-2', 'order-1'])

    expect(paginateOrderProfitRows(rows, 1, 2).map(item => item.salesOrderId))
      .toEqual(['order-1', 'order-2'])
    expect(paginateOrderProfitRows(rows, 2, 2).map(item => item.salesOrderId))
      .toEqual(['order-3', 'order-4'])
    expect(paginateOrderProfitRows(rows, 3, 2)).toEqual([])
  })
})
