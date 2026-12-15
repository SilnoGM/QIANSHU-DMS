import {
  averageOrderValue,
  buildCollectionTrendPoints,
  buildFulfillmentDistribution,
  buildIssuerRanking,
  buildCityRanking,
  buildProductRanking,
  buildSalesTrendPoints,
  enumerateSalesReportBuckets,
  resolveSalesReportDateRange,
  resolveShanghaiReportRangeUtc,
  SalesReportValidationError,
} from './sales-report.logic'

describe('sales report date range and buckets', () => {
  it('validates real calendar dates and rejects inverted ranges', () => {
    expect(resolveSalesReportDateRange('2026-12-01', '2026-12-01')).toMatchObject({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-01',
      startDate: new Date('2026-12-01T00:00:00.000Z'),
      endDate: new Date('2026-12-01T00:00:00.000Z'),
    })
    expect(() => resolveSalesReportDateRange('2026-12-02', '2026-12-01'))
      .toThrow(SalesReportValidationError)
    expect(() => resolveSalesReportDateRange('2026-02-30', '2026-03-01'))
      .toThrow(SalesReportValidationError)
  })

  it('enumerates clipped day, week, month, quarter and year buckets in range order', () => {
    expect(enumerateSalesReportBuckets('2026-12-01', '2026-12-03', 'day')).toEqual([
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-01' },
      { key: '2026-12-02', bucketStart: '2026-12-02', bucketEnd: '2026-12-02' },
      { key: '2026-12-03', bucketStart: '2026-12-03', bucketEnd: '2026-12-03' },
    ])

    // 2026-12-01 是周二；首周从查询起点裁剪到周日，次周为完整自然周。
    expect(enumerateSalesReportBuckets('2026-12-01', '2026-12-13', 'week')).toEqual([
      { key: '2026-11-30', bucketStart: '2026-12-01', bucketEnd: '2026-12-06' },
      { key: '2026-12-07', bucketStart: '2026-12-07', bucketEnd: '2026-12-13' },
    ])

    expect(enumerateSalesReportBuckets('2026-11-15', '2026-12-10', 'month')).toEqual([
      { key: '2026-11-01', bucketStart: '2026-11-15', bucketEnd: '2026-11-30' },
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-10' },
    ])

    expect(enumerateSalesReportBuckets('2026-02-10', '2026-11-20', 'quarter')).toEqual([
      { key: '2026-01-01', bucketStart: '2026-02-10', bucketEnd: '2026-03-31' },
      { key: '2026-04-01', bucketStart: '2026-04-01', bucketEnd: '2026-06-30' },
      { key: '2026-07-01', bucketStart: '2026-07-01', bucketEnd: '2026-09-30' },
      { key: '2026-10-01', bucketStart: '2026-10-01', bucketEnd: '2026-11-20' },
    ])

    expect(enumerateSalesReportBuckets('2025-11-15', '2026-12-10', 'year')).toEqual([
      { key: '2025-01-01', bucketStart: '2025-11-15', bucketEnd: '2025-12-31' },
      { key: '2026-01-01', bucketStart: '2026-01-01', bucketEnd: '2026-12-10' },
    ])
  })

  it('converts Shanghai business days into UTC boundaries for receivedAt queries', () => {
    const range = resolveShanghaiReportRangeUtc('2026-12-01', '2026-12-01')
    expect(range.start.toISOString()).toBe('2026-11-30T16:00:00.000Z')
    expect(range.endExclusive.toISOString()).toBe('2026-12-01T16:00:00.000Z')
  })
})

describe('sales report aggregation helpers', () => {
  it('fills every trend bucket and aggregates order amounts and counts', () => {
    const buckets = enumerateSalesReportBuckets('2026-11-15', '2026-12-10', 'month')
    const points = buildSalesTrendPoints(
      buckets,
      [
        { dateKey: '2026-11-15', salesAmount: '100.50', orderCount: 1 },
        { dateKey: '2026-11-30', salesAmount: '200.00', orderCount: 2 },
        { dateKey: '2026-12-08', salesAmount: '50.25', orderCount: 1 },
      ],
      'month',
    )

    expect(points).toEqual([
      {
        bucketStart: '2026-11-15',
        bucketEnd: '2026-11-30',
        salesAmount: '300.50',
        orderCount: 3,
      },
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-10',
        salesAmount: '50.25',
        orderCount: 1,
      },
    ])
  })

  it('splits collection trend by origin and assigns timestamps to Shanghai days', () => {
    const buckets = enumerateSalesReportBuckets('2026-12-01', '2026-12-02', 'day')
    const points = buildCollectionTrendPoints(
      buckets,
      [
        // 上海时间 2026-12-01 00:00:00，属于 12 月 1 日。
        { receivedAt: new Date('2026-11-30T16:00:00.000Z'), amount: '100.00', origin: 'REVIEWED' },
        // 上海时间 2026-12-01 23:59:59。
        { receivedAt: new Date('2026-12-01T15:59:59.000Z'), amount: '60.00', origin: 'COD_SETTLEMENT' },
        // 上海时间 2026-12-02 00:00:00。
        { receivedAt: new Date('2026-12-01T16:00:00.000Z'), amount: '30.00', origin: 'SEA_EXPRESS_COD_SETTLEMENT' },
        { receivedAt: new Date('2026-12-02T01:00:00.000Z'), amount: '20.00', origin: 'LEGACY' },
      ],
      'day',
    )

    expect(points).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        reviewedAmount: '100.00',
        legacyAmount: '0.00',
        codSettlementAmount: '60.00',
        seaExpressCodSettlementAmount: '0.00',
        totalAmount: '160.00',
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        reviewedAmount: '0.00',
        legacyAmount: '20.00',
        codSettlementAmount: '0.00',
        seaExpressCodSettlementAmount: '30.00',
        totalAmount: '50.00',
      },
    ])
  })

  it('computes average order value without dividing by zero', () => {
    expect(averageOrderValue('1000.00', 3)).toBe('333.33')
    expect(averageOrderValue('100.00', 4)).toBe('25.00')
    expect(averageOrderValue('0.00', 0)).toBeNull()
  })

  it('ranks products by distinct order count and keeps sales amount for metric switching', () => {
    const ranking = buildProductRanking([
      { salesOrderId: 'order-1', productId: 'p1', productNameSnapshot: '旧名', salesAmount: '100.00' },
      { salesOrderId: 'order-2', productId: 'p1', productNameSnapshot: '新名', salesAmount: '100.00' },
      { salesOrderId: 'order-2', productId: 'p1', productNameSnapshot: '新名', salesAmount: '50.00' },
      { salesOrderId: 'order-1', productId: null, productNameSnapshot: '定制礼盒', salesAmount: '150.00' },
      { salesOrderId: 'order-1', productId: 'p2', productNameSnapshot: '产品二', salesAmount: '100.00' },
      { salesOrderId: 'order-2', productId: 'p2', productNameSnapshot: '产品二', salesAmount: '100.00' },
      { salesOrderId: 'order-3', productId: 'p2', productNameSnapshot: '产品二', salesAmount: '100.00' },
    ], 10)

    expect(ranking).toEqual([
      { productId: 'p2', productName: '产品二', salesAmount: '300.00', orderCount: 3 },
      { productId: 'p1', productName: '新名', salesAmount: '250.00', orderCount: 2 },
      { productId: null, productName: '定制礼盒', salesAmount: '150.00', orderCount: 1 },
    ])

    const union = buildProductRanking([
      { salesOrderId: 'order-1', productId: 'p1', productNameSnapshot: '高频低价', salesAmount: '10.00' },
      { salesOrderId: 'order-2', productId: 'p1', productNameSnapshot: '高频低价', salesAmount: '10.00' },
      { salesOrderId: 'order-3', productId: 'p2', productNameSnapshot: '低频高价', salesAmount: '1000.00' },
    ], 1)
    expect(union).toEqual([
      { productId: 'p1', productName: '高频低价', salesAmount: '20.00', orderCount: 2 },
      { productId: 'p2', productName: '低频高价', salesAmount: '1000.00', orderCount: 1 },
    ])
  })

  it('ranks issuers, regions and fulfillment statuses deterministically', () => {
    const issuerRanking = buildIssuerRanking([
      { issuerUserId: 'u1', salesAmount: '100.00', orderCount: 2 },
      { issuerUserId: 'u2', salesAmount: '300.00', orderCount: 1 },
    ], new Map([['u1', '甲'], ['u2', '乙']]))

    expect(issuerRanking).toEqual([
      { userId: 'u2', displayName: '乙', salesAmount: '300.00', orderCount: 1 },
      { userId: 'u1', displayName: '甲', salesAmount: '100.00', orderCount: 2 },
    ])

    const cityRanking = buildCityRanking([
      { regionName: ' ', salesAmount: '50.00', orderCount: 1 },
      { regionName: '台北市', salesAmount: '200.00', orderCount: 2 },
      { regionName: '新北市', salesAmount: '200.00', orderCount: 1 },
    ], 2)

    expect(cityRanking).toEqual([
      { regionName: '台北市', salesAmount: '200.00', orderCount: 2 },
      { regionName: '新北市', salesAmount: '200.00', orderCount: 1 },
    ])

    const distribution = buildFulfillmentDistribution([
      { status: 'SIGNED', salesAmount: '200.00', orderCount: 2 },
      { status: 'PREPARING', salesAmount: '100.00', orderCount: 1 },
    ])
    expect(distribution.map(item => item.status)).toEqual([
      'PENDING',
      'PREPARING',
      'LAND_TRANSIT',
      'WAREHOUSE_ARRIVED',
      'SEA_TRANSIT',
      'SIGNED',
    ])
    expect(distribution.find(item => item.status === 'PREPARING')).toEqual({
      status: 'PREPARING',
      salesAmount: '100.00',
      orderCount: 1,
    })
    expect(distribution[0]).toEqual({
      status: 'PENDING',
      salesAmount: '0.00',
      orderCount: 0,
    })
  })
})
