import {
  averageOrderAmount,
  buildBuyerRanking,
  buildFulfillmentDistribution,
  buildPaymentTrendPoints,
  buildProductRanking,
  buildPurchaseTrendPoints,
  buildSupplierDurationMetrics,
  buildSupplierRanking,
  enumeratePurchaseReportBuckets,
  shanghaiCalendarDaysBetween,
  PURCHASE_REPORT_EFFECTIVE_STATUSES,
  PURCHASE_REPORT_FULFILLMENT_STATUSES,
  resolvePurchaseReportDateRange,
  resolveShanghaiReportRangeUtc,
  PurchaseReportValidationError,
} from './purchase-report.logic'

describe('purchase report date range and buckets', () => {
  it('validates calendar dates and rejects inverted ranges', () => {
    expect(resolvePurchaseReportDateRange('2026-12-01', '2026-12-01')).toMatchObject({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-01',
      startDate: new Date('2026-12-01T00:00:00.000Z'),
      endDate: new Date('2026-12-01T00:00:00.000Z'),
    })
    expect(() => resolvePurchaseReportDateRange('2026-12-02', '2026-12-01'))
      .toThrow(PurchaseReportValidationError)
    expect(() => resolvePurchaseReportDateRange('2026-02-30', '2026-03-01'))
      .toThrow(PurchaseReportValidationError)
  })

  it('enumerates clipped day, week, month, quarter and year buckets in range order', () => {
    expect(enumeratePurchaseReportBuckets('2026-12-01', '2026-12-03', 'day')).toEqual([
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-01' },
      { key: '2026-12-02', bucketStart: '2026-12-02', bucketEnd: '2026-12-02' },
      { key: '2026-12-03', bucketStart: '2026-12-03', bucketEnd: '2026-12-03' },
    ])
    expect(enumeratePurchaseReportBuckets('2026-12-01', '2026-12-13', 'week')).toEqual([
      { key: '2026-11-30', bucketStart: '2026-12-01', bucketEnd: '2026-12-06' },
      { key: '2026-12-07', bucketStart: '2026-12-07', bucketEnd: '2026-12-13' },
    ])
    expect(enumeratePurchaseReportBuckets('2026-11-15', '2026-12-10', 'month')).toEqual([
      { key: '2026-11-01', bucketStart: '2026-11-15', bucketEnd: '2026-11-30' },
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-10' },
    ])
    expect(enumeratePurchaseReportBuckets('2026-02-10', '2026-11-20', 'quarter')).toEqual([
      { key: '2026-01-01', bucketStart: '2026-02-10', bucketEnd: '2026-03-31' },
      { key: '2026-04-01', bucketStart: '2026-04-01', bucketEnd: '2026-06-30' },
      { key: '2026-07-01', bucketStart: '2026-07-01', bucketEnd: '2026-09-30' },
      { key: '2026-10-01', bucketStart: '2026-10-01', bucketEnd: '2026-11-20' },
    ])
    expect(enumeratePurchaseReportBuckets('2025-11-15', '2026-12-10', 'year')).toEqual([
      { key: '2025-01-01', bucketStart: '2025-11-15', bucketEnd: '2025-12-31' },
      { key: '2026-01-01', bucketStart: '2026-01-01', bucketEnd: '2026-12-10' },
    ])
  })

  it('converts Shanghai business days into UTC boundaries for payment timestamps', () => {
    const range = resolveShanghaiReportRangeUtc('2026-12-01', '2026-12-01')
    expect(range.start.toISOString()).toBe('2026-11-30T16:00:00.000Z')
    expect(range.endExclusive.toISOString()).toBe('2026-12-01T16:00:00.000Z')
  })

  it('keeps the approved effective statuses and four fulfillment stages', () => {
    expect(PURCHASE_REPORT_EFFECTIVE_STATUSES).toEqual(['CONFIRMED', 'COMPLETED'])
    expect(PURCHASE_REPORT_FULFILLMENT_STATUSES).toEqual([
      'PREPARING',
      'PARTIALLY_SHIPPED',
      'SHIPPED',
      'SIGNED',
    ])
  })
})

describe('purchase report aggregation helpers', () => {
  it('fills every trend bucket with purchase amounts and order counts', () => {
    const buckets = enumeratePurchaseReportBuckets('2026-11-15', '2026-12-10', 'month')
    const points = buildPurchaseTrendPoints(
      buckets,
      [
        { dateKey: '2026-11-15', purchaseAmount: '100.50', orderCount: 1 },
        { dateKey: '2026-11-30', purchaseAmount: '200.00', orderCount: 2 },
        { dateKey: '2026-12-08', purchaseAmount: '50.25', orderCount: 1 },
      ],
      'month',
    )

    expect(points).toEqual([
      {
        bucketStart: '2026-11-15',
        bucketEnd: '2026-11-30',
        purchaseAmount: '300.50',
        orderCount: 3,
      },
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-10',
        purchaseAmount: '50.25',
        orderCount: 1,
      },
    ])
  })

  it('splits payment trend by payment type and assigns timestamps to Shanghai days', () => {
    const buckets = enumeratePurchaseReportBuckets('2026-12-01', '2026-12-02', 'day')
    const points = buildPaymentTrendPoints(
      buckets,
      [
        // 上海时间 2026-12-01 00:00:00，属于 12 月 1 日。
        { paidAt: new Date('2026-11-30T16:00:00.000Z'), amount: '100.00', paymentType: 'DEPOSIT' },
        { paidAt: new Date('2026-12-01T15:59:59.000Z'), amount: '60.00', paymentType: 'BALANCE' },
        // 上海时间 2026-12-02 00:00:00。
        { paidAt: new Date('2026-12-01T16:00:00.000Z'), amount: '30.00', paymentType: 'OTHER' },
        { paidAt: new Date('2026-12-02T01:00:00.000Z'), amount: '20.00', paymentType: 'DEPOSIT' },
      ],
      'day',
    )

    expect(points).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        depositAmount: '100.00',
        balanceAmount: '60.00',
        otherAmount: '0.00',
        totalAmount: '160.00',
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        depositAmount: '20.00',
        balanceAmount: '0.00',
        otherAmount: '30.00',
        totalAmount: '50.00',
      },
    ])
  })

  it('computes average order amount without dividing by zero', () => {
    expect(averageOrderAmount('1000.00', 3)).toBe('333.33')
    expect(averageOrderAmount('100.00', 4)).toBe('25.00')
    expect(averageOrderAmount('0.00', 0)).toBeNull()
  })

  it('keeps dictionary and custom suppliers separate even when names match', () => {
    const ranking = buildSupplierRanking([
      {
        supplierValue: 'SUP_A',
        customSupplierName: null,
        supplierName: '同名供应商',
        purchaseAmount: '200.00',
        orderCount: 2,
      },
      {
        supplierValue: null,
        customSupplierName: '同名供应商',
        supplierName: '同名供应商',
        purchaseAmount: '150.00',
        orderCount: 1,
      },
      {
        supplierValue: 'SUP_B',
        customSupplierName: null,
        supplierName: '另一家',
        purchaseAmount: '100.00',
        orderCount: 2,
      },
    ])

    expect(ranking).toEqual([
      {
        supplierKey: 'DICTIONARY:SUP_A',
        supplierSource: 'DICTIONARY',
        supplierName: '同名供应商',
        purchaseAmount: '200.00',
        orderCount: 2,
      },
      {
        supplierKey: 'CUSTOM:同名供应商',
        supplierSource: 'CUSTOM',
        supplierName: '同名供应商',
        purchaseAmount: '150.00',
        orderCount: 1,
      },
      {
        supplierKey: 'DICTIONARY:SUP_B',
        supplierSource: 'DICTIONARY',
        supplierName: '另一家',
        purchaseAmount: '100.00',
        orderCount: 2,
      },
    ])

    const union = buildSupplierRanking([
      {
        supplierValue: 'SUP_A',
        customSupplierName: null,
        supplierName: '高频',
        purchaseAmount: '10.00',
        orderCount: 3,
      },
      {
        supplierValue: 'SUP_B',
        customSupplierName: null,
        supplierName: '高额',
        purchaseAmount: '1000.00',
        orderCount: 1,
      },
    ], 1)
    expect(union.map(item => item.supplierKey)).toEqual(['DICTIONARY:SUP_B', 'DICTIONARY:SUP_A'])
  })

  it('ranks products by purchase amount and quantity union while keeping both metrics', () => {
    const ranking = buildProductRanking([
      {
        purchaseOrderId: 'order-1',
        productId: 'p1',
        productNameSnapshot: '旧名',
        purchaseAmount: '100.00',
        quantity: 1,
      },
      {
        purchaseOrderId: 'order-2',
        productId: 'p1',
        productNameSnapshot: '新名',
        purchaseAmount: '100.00',
        quantity: 2,
      },
      {
        purchaseOrderId: 'order-2',
        productId: 'p1',
        productNameSnapshot: '新名',
        purchaseAmount: '50.00',
        quantity: 3,
      },
      {
        purchaseOrderId: 'order-1',
        productId: null,
        productNameSnapshot: '定制设备',
        purchaseAmount: '150.00',
        quantity: 1,
      },
    ])

    expect(ranking).toEqual([
      {
        productId: 'p1',
        productName: '新名',
        purchaseAmount: '250.00',
        quantity: 6,
        orderCount: 2,
      },
      {
        productId: null,
        productName: '定制设备',
        purchaseAmount: '150.00',
        quantity: 1,
        orderCount: 1,
      },
    ])

    const union = buildProductRanking([
      {
        purchaseOrderId: 'order-1',
        productId: 'p1',
        productNameSnapshot: '高频小量',
        purchaseAmount: '10.00',
        quantity: 50,
      },
      {
        purchaseOrderId: 'order-2',
        productId: 'p2',
        productNameSnapshot: '低频高额',
        purchaseAmount: '1000.00',
        quantity: 1,
      },
    ], 1)
    expect(union.map(item => item.productId)).toEqual(['p1', 'p2'])
  })

  it('ranks buyers, fulfillment stages and fills zero buckets', () => {
    const buyerRanking = buildBuyerRanking([
      { buyerUserId: 'u1', purchaseAmount: '100.00', orderCount: 2 },
      { buyerUserId: 'u2', purchaseAmount: '300.00', orderCount: 1 },
    ], new Map([['u1', '采购甲'], ['u2', '采购乙']]))

    expect(buyerRanking).toEqual([
      { userId: 'u2', displayName: '采购乙', purchaseAmount: '300.00', orderCount: 1 },
      { userId: 'u1', displayName: '采购甲', purchaseAmount: '100.00', orderCount: 2 },
    ])

    const distribution = buildFulfillmentDistribution([
      { status: 'SIGNED', purchaseAmount: '200.00', orderCount: 2 },
      { status: 'PREPARING', purchaseAmount: '100.00', orderCount: 1 },
    ])
    expect(distribution.map(item => item.status)).toEqual([
      'PREPARING',
      'PARTIALLY_SHIPPED',
      'SHIPPED',
      'SIGNED',
    ])
    expect(distribution[0]).toEqual({
      status: 'PREPARING',
      purchaseAmount: '100.00',
      orderCount: 1,
    })
    expect(distribution[1]).toEqual({
      status: 'PARTIALLY_SHIPPED',
      purchaseAmount: '0.00',
      orderCount: 0,
    })
  })
})

describe('purchase report supplier duration helpers', () => {
  it('计算 Asia/Shanghai 自然日差，同日为 0 天、上海零点跨日加 1 天', () => {
    // 上海 2026-12-01 00:00 对应 UTC 2026-11-30 16:00。
    const orderDate = new Date('2026-12-01T00:00:00.000Z')
    expect(shanghaiCalendarDaysBetween(orderDate, new Date('2026-12-01T15:59:59.000Z'))).toBe(0)
    expect(shanghaiCalendarDaysBetween(orderDate, new Date('2026-12-01T16:00:00.000Z'))).toBe(1)
    expect(shanghaiCalendarDaysBetween(
      new Date('2026-12-01T05:00:00.000Z'),
      new Date('2026-12-03T02:00:00.000Z'),
    )).toBe(2)
  })

  it('按供应商汇总平均天数并按耗时降序返回样本数', () => {
    const metrics = buildSupplierDurationMetrics([
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        startAt: new Date('2026-12-01T00:00:00.000Z'),
        endAt: new Date('2026-12-03T01:00:00.000Z'),
      },
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        startAt: new Date('2026-12-02T00:00:00.000Z'),
        endAt: new Date('2026-12-02T10:00:00.000Z'),
      },
      {
        supplierValue: 'SUP_B',
        supplierName: '供应商乙',
        startAt: new Date('2026-12-01T00:00:00.000Z'),
        endAt: new Date('2026-12-04T01:00:00.000Z'),
      },
      // 结束时间早于开始时间的异常样本不参与平均。
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        startAt: new Date('2026-12-05T00:00:00.000Z'),
        endAt: new Date('2026-12-01T00:00:00.000Z'),
      },
    ])

    expect(metrics).toEqual([
      {
        supplierValue: 'SUP_B',
        supplierName: '供应商乙',
        averageDays: '3.00',
        sampleCount: 1,
      },
      {
        supplierValue: 'SUP_A',
        supplierName: '供应商甲',
        averageDays: '1.00',
        sampleCount: 2,
      },
    ])
  })

  it('无有效样本时返回空数组，同均值按名称稳定排序', () => {
    expect(buildSupplierDurationMetrics([])).toEqual([])
    expect(buildSupplierDurationMetrics([{
      supplierValue: 'SUP_A',
      supplierName: '供应商甲',
      startAt: new Date('2026-12-01T00:00:00.000Z'),
      endAt: new Date('2026-11-30T15:00:00.000Z'),
    }])).toEqual([])

    const metrics = buildSupplierDurationMetrics([
      {
        supplierValue: 'SUP_B',
        supplierName: '乙供应商',
        startAt: new Date('2026-12-01T00:00:00.000Z'),
        endAt: new Date('2026-12-02T00:00:00.000Z'),
      },
      {
        supplierValue: 'SUP_A',
        supplierName: '甲供应商',
        startAt: new Date('2026-12-01T00:00:00.000Z'),
        endAt: new Date('2026-12-02T15:00:00.000Z'),
      },
    ])
    expect(metrics.map(item => item.supplierValue)).toEqual(['SUP_B', 'SUP_A'])
  })
})
