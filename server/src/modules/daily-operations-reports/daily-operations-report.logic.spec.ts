import {
  buildDailyOperationsReportAggregation,
  DAILY_OPERATIONS_REPORT_MISC_CATEGORIES,
  enumerateDailyOperationsReportBuckets,
  resolveDailyOperationsReportAccess,
  resolveDailyOperationsReportDateRange,
  resolveDailyOperationsReportIssuerFilter,
  resolveShanghaiReportRangeUtc,
  DailyOperationsReportValidationError,
} from './daily-operations-report.logic'

describe('daily operations report access', () => {
  it('forces operations staff to self scope even with full read codes', () => {
    const access = resolveDailyOperationsReportAccess(
      [
        'invoice-requests:read',
        'invoice-requests:read-all',
        'advertising-recharges:read',
        'proxy-node-renewals:read',
        'operating-misc-expenses:read',
        'data-scope:all',
      ],
      'SELF',
    )
    expect(access).toEqual({
      scope: 'SELF',
      canSelectIssuer: false,
      domainScopes: {
        INVOICE: 'SELF',
        ADVERTISING: 'SELF',
        PROXY_NODE: 'SELF',
        MISC: 'SELF',
      },
      visibleDomains: ['INVOICE', 'ADVERTISING', 'PROXY_NODE', 'MISC'],
    })
  })

  it('gives finance and admin full scope and operator switching', () => {
    const access = resolveDailyOperationsReportAccess(
      [
        'invoice-requests:read',
        'invoice-requests:read-all',
        'advertising-recharges:read',
        'proxy-node-renewals:read',
        'operating-misc-expenses:read',
        'data-scope:all',
      ],
      'ALL',
    )
    expect(access.canSelectIssuer).toBe(true)
    expect(Object.values(access.domainScopes)).toEqual(['ALL', 'ALL', 'ALL', 'ALL'])
  })

  it('hides domains without a read permission and keeps self-only codes self', () => {
    const access = resolveDailyOperationsReportAccess(
      ['advertising-recharges:read-self', 'operating-misc-expenses:read-self'],
      'SELF',
    )
    expect(access.visibleDomains).toEqual(['ADVERTISING', 'MISC'])
    expect(access.domainScopes).toMatchObject({
      INVOICE: 'NONE',
      ADVERTISING: 'SELF',
      PROXY_NODE: 'NONE',
      MISC: 'SELF',
    })
    expect(resolveDailyOperationsReportAccess([], 'ALL').visibleDomains).toEqual([])
  })

  it('resolves issuer filters without leaking self-only domains under another operator', () => {
    expect(resolveDailyOperationsReportIssuerFilter('NONE', 'ALL', null, 'actor')).toBe('NONE')
    expect(resolveDailyOperationsReportIssuerFilter('ALL', 'SELF', null, 'actor')).toBe('actor')
    expect(resolveDailyOperationsReportIssuerFilter('ALL', 'ALL', null, 'actor')).toBe('ALL')
    expect(resolveDailyOperationsReportIssuerFilter('ALL', 'ALL', 'other', 'actor')).toBe('other')
    expect(resolveDailyOperationsReportIssuerFilter('SELF', 'ALL', 'other', 'actor')).toBe('NONE')
    expect(resolveDailyOperationsReportIssuerFilter('SELF', 'ALL', 'actor', 'actor')).toBe('actor')
  })
})

describe('daily operations report period helpers', () => {
  it('validates date range and buckets by Shanghai day boundaries', () => {
    expect(resolveDailyOperationsReportDateRange('2026-12-01', '2026-12-01')).toMatchObject({
      dateFrom: '2026-12-01',
      dateTo: '2026-12-01',
    })
    expect(() => resolveDailyOperationsReportDateRange('2026-12-02', '2026-12-01'))
      .toThrow(DailyOperationsReportValidationError)
    expect(resolveShanghaiReportRangeUtc('2026-12-01', '2026-12-01')).toEqual({
      start: new Date('2026-11-30T16:00:00.000Z'),
      endExclusive: new Date('2026-12-01T16:00:00.000Z'),
    })
    expect(enumerateDailyOperationsReportBuckets('2026-12-01', '2026-12-02', 'day')).toEqual([
      { key: '2026-12-01', bucketStart: '2026-12-01', bucketEnd: '2026-12-01' },
      { key: '2026-12-02', bucketStart: '2026-12-02', bucketEnd: '2026-12-02' },
    ])
  })
})

describe('daily operations report aggregation', () => {
  const buckets = enumerateDailyOperationsReportBuckets('2026-12-01', '2026-12-02', 'day')

  it('aggregates four domains with company/user split, invoice face value and misc categories', () => {
    const result = buildDailyOperationsReportAggregation({
      buckets,
      granularity: 'day',
      visibleDomains: ['INVOICE', 'ADVERTISING', 'PROXY_NODE', 'MISC'],
      facts: {
        invoice: [{
          occurredAt: new Date('2026-12-01T00:00:00.000Z'),
          amountCny: '100.10',
          companyAmountCny: '60.05',
          invoiceFaceAmountTwd: '10000',
          invoiceTaxAmountTwd: '500',
        }],
        advertising: [{
          occurredAt: new Date('2026-12-02T00:00:00.000Z'),
          amountCny: '50.20',
          companyAmountCny: '20.10',
        }],
        proxyNode: [{
          // 上海时间 2026-12-01 00:00:00，验证时区边界归入 12 月 1 日。
          occurredAt: new Date('2026-11-30T16:00:00.000Z'),
          amountCny: '30.00',
          companyAmountCny: '10.00',
        }],
        misc: [{
          occurredAt: new Date('2026-12-01T08:00:00.000Z'),
          amountCny: '70.00',
          companyAmountCny: '30.00',
          miscCategory: 'REPAIR',
        }],
      },
    })

    expect(result.kpis).toEqual({
      totalAmountCny: '250.30',
      companyAmountCny: '120.15',
      userAmountCny: '130.15',
      totalCount: 4,
      invoiceFaceAmountTwd: '10000',
      invoiceTaxAmountTwd: '500',
      categories: [
        { domain: 'INVOICE', amountCny: '100.10', companyAmountCny: '60.05', userAmountCny: '40.05', count: 1 },
        { domain: 'ADVERTISING', amountCny: '50.20', companyAmountCny: '20.10', userAmountCny: '30.10', count: 1 },
        { domain: 'PROXY_NODE', amountCny: '30.00', companyAmountCny: '10.00', userAmountCny: '20.00', count: 1 },
        { domain: 'MISC', amountCny: '70.00', companyAmountCny: '30.00', userAmountCny: '40.00', count: 1 },
      ],
    })
    expect(result.trend).toEqual([
      {
        bucketStart: '2026-12-01',
        bucketEnd: '2026-12-01',
        totalAmountCny: '200.10',
        companyAmountCny: '100.05',
        userAmountCny: '100.05',
        invoiceAmountCny: '100.10',
        advertisingAmountCny: '0.00',
        proxyNodeAmountCny: '30.00',
        miscAmountCny: '70.00',
        invoiceCount: 1,
        advertisingCount: 0,
        proxyNodeCount: 1,
        miscCount: 1,
      },
      {
        bucketStart: '2026-12-02',
        bucketEnd: '2026-12-02',
        totalAmountCny: '50.20',
        companyAmountCny: '20.10',
        userAmountCny: '30.10',
        invoiceAmountCny: '0.00',
        advertisingAmountCny: '50.20',
        proxyNodeAmountCny: '0.00',
        miscAmountCny: '0.00',
        invoiceCount: 0,
        advertisingCount: 1,
        proxyNodeCount: 0,
        miscCount: 0,
      },
    ])
    expect(result.miscCategoryDistribution).toHaveLength(DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.length)
    expect(result.miscCategoryDistribution.find(item => item.category === 'REPAIR')).toEqual({
      category: 'REPAIR',
      amountCny: '70.00',
      companyAmountCny: '30.00',
      userAmountCny: '40.00',
      count: 1,
    })
    expect(result.miscCategoryDistribution.find(item => item.category === 'OTHER')).toEqual({
      category: 'OTHER',
      amountCny: '0.00',
      companyAmountCny: '0.00',
      userAmountCny: '0.00',
      count: 0,
    })
  })

  it('excludes invisible domains from totals and misc distribution', () => {
    const result = buildDailyOperationsReportAggregation({
      buckets,
      granularity: 'day',
      visibleDomains: ['INVOICE'],
      facts: {
        invoice: [{
          occurredAt: new Date('2026-12-01T00:00:00.000Z'),
          amountCny: '100.00',
          companyAmountCny: '50.00',
          invoiceFaceAmountTwd: '1000',
          invoiceTaxAmountTwd: '50',
        }],
        advertising: [{
          occurredAt: new Date('2026-12-01T00:00:00.000Z'),
          amountCny: '999.00',
          companyAmountCny: '999.00',
        }],
        proxyNode: [],
        misc: [{
          occurredAt: new Date('2026-12-01T00:00:00.000Z'),
          amountCny: '888.00',
          companyAmountCny: '888.00',
          miscCategory: 'REPAIR',
        }],
      },
    })

    expect(result.kpis.totalAmountCny).toBe('100.00')
    expect(result.kpis.categories).toHaveLength(1)
    expect(result.kpis.categories[0]?.domain).toBe('INVOICE')
    expect(result.miscCategoryDistribution).toEqual([])
    expect(result.trend[0]?.totalAmountCny).toBe('100.00')
    expect(result.trend[0]?.advertisingAmountCny).toBe('0.00')
    expect(result.trend[0]?.miscAmountCny).toBe('0.00')
  })

  it('rejects malformed amounts and missing misc categories', () => {
    expect(() => buildDailyOperationsReportAggregation({
      buckets,
      granularity: 'day',
      visibleDomains: ['INVOICE'],
      facts: {
        invoice: [{ occurredAt: new Date(), amountCny: '1.234', companyAmountCny: '0.00' }],
        advertising: [],
        proxyNode: [],
        misc: [],
      },
    })).toThrow(RangeError)
    expect(() => buildDailyOperationsReportAggregation({
      buckets,
      granularity: 'day',
      visibleDomains: ['MISC'],
      facts: {
        invoice: [],
        advertising: [],
        proxyNode: [],
        misc: [{ occurredAt: new Date(), amountCny: '1.00', companyAmountCny: '0.00' }],
      },
    })).toThrow('杂费事实缺少类别')
  })
})
