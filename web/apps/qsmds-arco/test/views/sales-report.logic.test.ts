import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 销售报表纯函数与图表配置使用 Node.js 内置 runner 校验。
import test from 'node:test'
import {
  ALL_ISSUERS,
  buildCollectionTrendOption,
  buildHorizontalRankingOption,
  buildIssuerSelectOptions,
  buildOrderCountTrendOption,
  buildSalesReportQuery,
  buildSalesTrendOption,
  defaultGranularityForPreset,
  formatBucketAxisLabel,
  formatBucketRangeLabel,
  formatSalesReportAmount,
  resolveCollectionSeries,
  resolveIssuerFilterValue,
  resolvePresetRange,
  resolveShanghaiTodayKey,
  SALES_REPORT_DEFAULT_METRICS,
  sortRankingByMetric,
} from '../../src/views/operations-report/sales-report/sales-report.logic'

const trendPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    salesAmount: '100.00',
    orderCount: 2,
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    salesAmount: '200.50',
    orderCount: 1,
  },
]

const collectionPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    reviewedAmount: '100.00',
    legacyAmount: '0.00',
    codSettlementAmount: '0.00',
    seaExpressCodSettlementAmount: '30.00',
    totalAmount: '130.00',
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    reviewedAmount: '0.00',
    legacyAmount: '0.00',
    codSettlementAmount: '50.00',
    seaExpressCodSettlementAmount: '0.00',
    totalAmount: '50.00',
  },
]

test('销售报表日期预设按上海业务日计算并给出默认粒度', () => {
  assert.equal(resolveShanghaiTodayKey(new Date('2026-11-30T16:30:00.000Z')), '2026-12-01')
  assert.deepEqual(resolvePresetRange('thisMonth', '2026-12-02'), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
  })
  assert.deepEqual(resolvePresetRange('lastMonth', '2026-12-02'), {
    dateFrom: '2026-11-01',
    dateTo: '2026-11-30',
  })
  assert.deepEqual(resolvePresetRange('last30Days', '2026-12-02'), {
    dateFrom: '2026-11-03',
    dateTo: '2026-12-02',
  })
  assert.deepEqual(resolvePresetRange('thisQuarter', '2026-12-02'), {
    dateFrom: '2026-10-01',
    dateTo: '2026-12-02',
  })
  assert.deepEqual(resolvePresetRange('lastQuarter', '2026-12-02'), {
    dateFrom: '2026-07-01',
    dateTo: '2026-09-30',
  })
  assert.deepEqual(resolvePresetRange('lastQuarter', '2026-01-15'), {
    dateFrom: '2025-10-01',
    dateTo: '2025-12-31',
  })
  assert.deepEqual(resolvePresetRange('thisYear', '2026-12-02'), {
    dateFrom: '2026-01-01',
    dateTo: '2026-12-02',
  })
  assert.equal(defaultGranularityForPreset('thisYear'), 'month')
  assert.equal(defaultGranularityForPreset('thisQuarter'), 'month')
  assert.equal(defaultGranularityForPreset('lastQuarter'), 'month')
  assert.equal(defaultGranularityForPreset('thisMonth'), 'day')
  assert.equal(defaultGranularityForPreset('last30Days'), 'day')
})

test('查询参数与运营视图选择收敛到同一份 issuerUserId', () => {
  assert.deepEqual(buildSalesReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    issuerUserId: 'u1',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    issuerUserId: 'u1',
  })
  assert.deepEqual(buildSalesReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    issuerUserId: '',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
  })
  assert.equal(resolveIssuerFilterValue(ALL_ISSUERS, true), undefined)
  assert.equal(resolveIssuerFilterValue('u1', true), 'u1')
  assert.equal(resolveIssuerFilterValue('u1', false), undefined)
  assert.deepEqual(buildIssuerSelectOptions([
    { userId: 'u1', displayName: '运营甲', status: 'ACTIVE' },
    { userId: 'u2', displayName: '运营乙', status: 'DISABLED' },
  ]), [
    { label: '全部运营', value: ALL_ISSUERS },
    { label: '运营甲', value: 'u1' },
    { label: '运营乙（已禁用）', value: 'u2' },
  ])
})

test('时间桶轴标签与 tooltip 区间覆盖日周月季年', () => {
  assert.equal(formatBucketAxisLabel('2026-12-01', 'day'), '12-01')
  assert.equal(formatBucketAxisLabel('2026-12-07', 'week'), '12-07')
  assert.equal(formatBucketAxisLabel('2026-12-01', 'month'), '2026-12')
  assert.equal(formatBucketAxisLabel('2026-10-01', 'quarter'), '2026 Q4')
  assert.equal(formatBucketAxisLabel('2026-01-01', 'year'), '2026')
  assert.equal(formatBucketRangeLabel({
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
  }, 'day'), '2026-12-01')
  assert.equal(formatBucketRangeLabel({
    bucketStart: '2026-12-07',
    bucketEnd: '2026-12-13',
  }, 'week'), '2026-12-07 ~ 2026-12-13')
  assert.equal(formatBucketRangeLabel({
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-31',
  }, 'month'), '2026-12')
  assert.equal(formatBucketRangeLabel({
    bucketStart: '2026-10-01',
    bucketEnd: '2026-12-31',
  }, 'quarter'), '2026 Q4')
  assert.equal(formatBucketRangeLabel({
    bucketStart: '2026-01-01',
    bucketEnd: '2026-12-31',
  }, 'year'), '2026')
})

test('销售额趋势与订单数趋势各用独立图表且金额口径完整', () => {
  const salesOption = buildSalesTrendOption(trendPoints, 'day')
  const salesSeries = salesOption.series as Array<{
    type: string
    name: string
    data: number[]
  }>
  assert.equal((salesOption.xAxis as { data: string[] }).data[0], '12-01')
  assert.equal((salesOption.yAxis as { min: number }).min, 0)
  assert.equal(salesSeries[0]?.type, 'line')
  assert.equal(salesSeries[0]?.name, '销售额')
  assert.deepEqual(salesSeries[0]?.data, [100, 200.5])
  const salesFormatter = (salesOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(salesFormatter({ dataIndex: 1 }), /2026-12-02/)
  assert.match(salesFormatter({ dataIndex: 1 }), /NT\$200\.50/)

  const countOption = buildOrderCountTrendOption(trendPoints, 'day')
  const countSeries = countOption.series as Array<{
    type: string
    name: string
    data: number[]
  }>
  assert.equal((countOption.yAxis as { min: number }).min, 0)
  assert.equal(countSeries[0]?.type, 'bar')
  assert.equal(countSeries[0]?.name, '订单数')
  assert.deepEqual(countSeries[0]?.data, [2, 1])
  const countFormatter = (countOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(countFormatter({ dataIndex: 0 }), /2026-12-01/)
  assert.match(countFormatter({ dataIndex: 0 }), /2 单/)
})

test('横向排行柱状图从 0 起且 tooltip 保留完整金额', () => {
  const option = buildHorizontalRankingOption({
    items: [
      { label: '产品甲', value: 1000, tooltip: '销售额：NT$1,000.00<br/>数量：3' },
      { label: '产品乙', value: 500, tooltip: '销售额：NT$500.00<br/>数量：1' },
    ],
    seriesName: '销售额',
    valueType: 'amount',
  })
  const yAxis = option.yAxis as { type: string, inverse: boolean, data: string[] }
  const xAxis = option.xAxis as { type: string, min: number }
  const series = option.series as Array<{ type: string, name: string, data: number[] }>
  assert.equal(yAxis.type, 'category')
  assert.equal(yAxis.inverse, true)
  assert.deepEqual(yAxis.data, ['产品甲', '产品乙'])
  assert.equal(xAxis.min, 0)
  assert.equal(series[0]?.type, 'bar')
  assert.equal(series[0]?.name, '销售额')
  assert.deepEqual(series[0]?.data, [1000, 500])
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /产品甲/)
  assert.match(formatter({ dataIndex: 0 }), /NT\$1,000\.00/)
})

test('回款趋势按 origin 拆分，只显示有金额的来源并保持固定顺序', () => {
  assert.deepEqual(
    resolveCollectionSeries(collectionPoints).map(series => series.field),
    ['reviewedAmount', 'codSettlementAmount', 'seaExpressCodSettlementAmount'],
  )
  assert.deepEqual(
    resolveCollectionSeries([
      {
        ...collectionPoints[0]!,
        legacyAmount: '10.00',
      },
    ]).map(series => series.field),
    ['reviewedAmount', 'seaExpressCodSettlementAmount', 'legacyAmount'],
  )
  assert.deepEqual(resolveCollectionSeries([{
    ...collectionPoints[0]!,
    reviewedAmount: '0.00',
    legacyAmount: '0.00',
    codSettlementAmount: '0.00',
    seaExpressCodSettlementAmount: '0.00',
    totalAmount: '0.00',
  }]), [])

  const option = buildCollectionTrendOption(collectionPoints, 'day')
  const series = option.series as Array<{ type: string, name: string, stack: string, data: number[] }>
  assert.deepEqual(series.map(item => item.name), ['常规收款', '海运代收回填', '海快代收回填'])
  assert.ok(series.every(item => item.type === 'bar' && item.stack === 'collection'))
  assert.deepEqual(series[0]?.data, [100, 0])
  assert.equal((option.legend as { show: boolean }).show, true)
  assert.equal((option.yAxis as { min: number }).min, 0)
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /2026-12-01/)
  assert.match(formatter({ dataIndex: 0 }), /常规收款：NT\$100\.00/)
  assert.match(formatter({ dataIndex: 0 }), /海快代收回填：NT\$30\.00/)
  assert.doesNotMatch(JSON.stringify(option), /#[0-9a-f]{3,6}/iu)
})

test('排行卡默认统计口径与按口径排序符合产品约定', () => {
  assert.deepEqual(SALES_REPORT_DEFAULT_METRICS, {
    trend: 'salesAmount',
    issuer: 'salesAmount',
    product: 'orderCount',
    city: 'orderCount',
    fulfillment: 'orderCount',
  })
  const items = [
    { name: '甲', salesAmount: '100.00', orderCount: 5 },
    { name: '乙', salesAmount: '300.00', orderCount: 2 },
    { name: '丙', salesAmount: '50.00', orderCount: 8 },
  ]
  assert.deepEqual(
    sortRankingByMetric(items, 'salesAmount').map(item => item.name),
    ['乙', '甲', '丙'],
  )
  assert.deepEqual(
    sortRankingByMetric(items, 'orderCount').map(item => item.name),
    ['丙', '甲', '乙'],
  )
  assert.deepEqual(
    sortRankingByMetric(items, 'orderCount', 2).map(item => item.name),
    ['丙', '甲'],
  )
})

test('趋势双口径切换支持销售额柱状与订单数折线', () => {
  const salesBar = buildSalesTrendOption(trendPoints, 'day', 'bar')
  const salesSeries = salesBar.series as Array<{ type: string, data: number[] }>
  assert.equal(salesSeries[0]?.type, 'bar')
  assert.deepEqual(salesSeries[0]?.data, [100, 200.5])
  assert.equal((salesBar.xAxis as { boundaryGap: boolean }).boundaryGap, true)

  const countLine = buildOrderCountTrendOption(trendPoints, 'day', 'line')
  const countSeries = countLine.series as Array<{ type: string, data: number[] }>
  assert.equal(countSeries[0]?.type, 'line')
  assert.deepEqual(countSeries[0]?.data, [2, 1])
  assert.equal((countLine.xAxis as { boundaryGap: boolean }).boundaryGap, false)
})

test('销售额金额展示统一保留两位小数', () => {
  assert.equal(formatSalesReportAmount('2978000.00'), 'NT$297.80万')
  assert.equal(formatSalesReportAmount('103000.00'), 'NT$10.30万')
  assert.equal(formatSalesReportAmount('0.00'), 'NT$0.00')
  assert.equal(formatSalesReportAmount('1234.50'), 'NT$1,234.50')
  assert.equal(formatSalesReportAmount('162200100.00'), 'NT$1.62亿')
  assert.equal(formatSalesReportAmount('100000000.00'), 'NT$1.00亿')
  assert.equal(formatSalesReportAmount(null), '—')
})
