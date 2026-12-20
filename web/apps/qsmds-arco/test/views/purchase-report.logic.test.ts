import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 采购报表纯函数与图表配置使用 Node.js 内置 runner 校验。
import test from 'node:test'
import {
  ALL_BUYERS,
  ALL_PURCHASE_TYPES,
  buildBuyerSelectOptions,
  buildHorizontalRankingOption,
  buildPaymentTrendOption,
  buildPurchaseAmountTrendOption,
  buildPurchaseOrderCountTrendOption,
  buildPurchaseReportQuery,
  buildPurchaseTypeSelectOptions,
  buildSupplierDurationOption,
  formatPurchaseReportAmount,
  formatPurchaseReportDays,
  formatPurchaseReportFull,
  PAYMENT_SERIES_DEFINITIONS,
  PURCHASE_REPORT_DEFAULT_METRICS,
  resolveBuyerFilterValue,
  resolvePaymentSeries,
  resolvePurchaseTypeFilterValue,
  sortPurchaseProductRankingByMetric,
  sortPurchaseRankingByMetric,
} from '../../src/views/operations-report/purchase-report/purchase-report.logic'

const trendPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    purchaseAmount: '100.00',
    orderCount: 2,
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    purchaseAmount: '200.50',
    orderCount: 1,
  },
]

const paymentPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    depositAmount: '100.00',
    balanceAmount: '0.00',
    otherAmount: '0.00',
    totalAmount: '100.00',
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    depositAmount: '0.00',
    balanceAmount: '50.00',
    otherAmount: '30.00',
    totalAmount: '80.00',
  },
]

test('采购报表查询参数只保留有效采购类型与经办人筛选', () => {
  assert.deepEqual(buildPurchaseReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    purchaseType: 'STOCK',
    buyerUserId: 'buyer-1',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    purchaseType: 'STOCK',
    buyerUserId: 'buyer-1',
  })
  assert.deepEqual(buildPurchaseReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    purchaseType: ALL_PURCHASE_TYPES,
    buyerUserId: ALL_BUYERS,
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
  })
  assert.equal(resolveBuyerFilterValue(ALL_BUYERS, true), undefined)
  assert.equal(resolveBuyerFilterValue('buyer-1', true), 'buyer-1')
  assert.equal(resolveBuyerFilterValue('buyer-1', false), undefined)
  assert.equal(resolvePurchaseTypeFilterValue(ALL_PURCHASE_TYPES), undefined)
  assert.equal(resolvePurchaseTypeFilterValue('SALES_LINKED'), 'SALES_LINKED')
  assert.equal(resolvePurchaseTypeFilterValue('STOCK'), 'STOCK')
  assert.equal(resolvePurchaseTypeFilterValue('UNKNOWN'), undefined)
})

test('采购类型与经办人下拉选项处理禁用用户与本人范围', () => {
  assert.deepEqual(buildBuyerSelectOptions([
    { userId: 'u1', displayName: '采购甲', status: 'ACTIVE' },
    { userId: 'u2', displayName: '采购乙', status: 'DISABLED' },
  ]), [
    { label: '全部采购员', value: ALL_BUYERS },
    { label: '采购甲', value: 'u1' },
    { label: '采购乙（已禁用）', value: 'u2' },
  ])
  assert.deepEqual(buildPurchaseTypeSelectOptions(true), [
    { label: '全部采购类型', value: ALL_PURCHASE_TYPES },
    { label: '销售关联采购', value: 'SALES_LINKED' },
    { label: '备货采购', value: 'STOCK' },
  ])
  assert.deepEqual(buildPurchaseTypeSelectOptions(false), [
    { label: '全部采购类型', value: ALL_PURCHASE_TYPES },
    { label: '销售关联采购', value: 'SALES_LINKED' },
  ])
})

test('采购报表金额展示使用人民币符号并保留两位小数', () => {
  assert.equal(formatPurchaseReportAmount('2978000.00'), '¥297.80万')
  assert.equal(formatPurchaseReportAmount('103000.00'), '¥10.30万')
  assert.equal(formatPurchaseReportAmount('0.00'), '¥0.00')
  assert.equal(formatPurchaseReportAmount('1234.50'), '¥1,234.50')
  assert.equal(formatPurchaseReportAmount('162200100.00'), '¥1.62亿')
  assert.equal(formatPurchaseReportAmount('100000000.00'), '¥1.00亿')
  assert.equal(formatPurchaseReportAmount(null), '—')
  assert.equal(formatPurchaseReportFull('1234.50'), '¥1,234.50')
  assert.equal(formatPurchaseReportFull(undefined), '—')
  assert.equal(formatPurchaseReportDays('0.79'), '0.79 天')
  assert.equal(formatPurchaseReportDays('2.00'), '2.00 天')
  assert.equal(formatPurchaseReportDays(null), '—')
  assert.equal(formatPurchaseReportDays('bad'), '—')
})

test('供应商平均时长图按平均天数降序并显示样本数与天数单位', () => {
  const option = buildSupplierDurationOption([
    { supplierValue: 'SUP_A', supplierName: '供应商甲', averageDays: '0.36', sampleCount: 3 },
    { supplierValue: 'SUP_B', supplierName: '供应商乙', averageDays: '0.79', sampleCount: 1 },
    { supplierValue: 'SUP_C', supplierName: '供应商丙', averageDays: '0.00', sampleCount: 0 },
  ])
  const yAxis = option.yAxis as { type: string, inverse: boolean, data: string[] }
  const xAxis = option.xAxis as {
    min: number
    axisLabel: { formatter: (value: number) => string }
  }
  const series = option.series as Array<{ type: string, name: string, data: number[] }>
  assert.equal(yAxis.type, 'category')
  assert.equal(yAxis.inverse, true)
  assert.deepEqual(yAxis.data, ['供应商乙', '供应商甲'])
  assert.equal(xAxis.min, 0)
  assert.equal(xAxis.axisLabel.formatter(0.5), '0.5 天')
  assert.equal(xAxis.axisLabel.formatter(1), '1 天')
  assert.equal(series[0]?.type, 'bar')
  assert.equal(series[0]?.name, '平均天数')
  assert.deepEqual(series[0]?.data, [0.79, 0.36])
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /供应商乙/)
  assert.match(formatter({ dataIndex: 0 }), /0\.79 天/)
  assert.match(formatter({ dataIndex: 0 }), /样本：1 单/)
  assert.doesNotMatch(JSON.stringify(option), /#[0-9a-f]{3,6}/iu)
})

test('采购金额与采购单数趋势各用独立图表且支持口径切换', () => {
  const amountOption = buildPurchaseAmountTrendOption(trendPoints, 'day')
  const amountSeries = amountOption.series as Array<{
    type: string
    name: string
    data: number[]
  }>
  assert.equal((amountOption.xAxis as { data: string[] }).data[0], '12-01')
  assert.equal((amountOption.yAxis as { min: number }).min, 0)
  assert.equal(amountSeries[0]?.type, 'line')
  assert.equal(amountSeries[0]?.name, '采购金额')
  assert.deepEqual(amountSeries[0]?.data, [100, 200.5])
  const amountFormatter = (amountOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(amountFormatter({ dataIndex: 1 }), /2026-12-02/)
  assert.match(amountFormatter({ dataIndex: 1 }), /¥200\.50/)

  const countOption = buildPurchaseOrderCountTrendOption(trendPoints, 'day')
  const countSeries = countOption.series as Array<{
    type: string
    name: string
    data: number[]
  }>
  assert.equal(countSeries[0]?.type, 'bar')
  assert.equal(countSeries[0]?.name, '采购单数')
  assert.deepEqual(countSeries[0]?.data, [2, 1])
  const countFormatter = (countOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(countFormatter({ dataIndex: 0 }), /2026-12-01/)
  assert.match(countFormatter({ dataIndex: 0 }), /2 单/)

  const amountBar = buildPurchaseAmountTrendOption(trendPoints, 'day', 'bar')
  assert.equal((amountBar.series as Array<{ type: string }>)[0]?.type, 'bar')
  assert.equal((amountBar.xAxis as { boundaryGap: boolean }).boundaryGap, true)
  const countLine = buildPurchaseOrderCountTrendOption(trendPoints, 'day', 'line')
  assert.equal((countLine.series as Array<{ type: string }>)[0]?.type, 'line')
  assert.equal((countLine.xAxis as { boundaryGap: boolean }).boundaryGap, false)
})

test('横向排行柱状图从 0 起且 tooltip 保留完整金额', () => {
  const option = buildHorizontalRankingOption({
    items: [
      { label: '供应商甲', value: 1000, tooltip: '采购额：¥1,000.00<br/>单量：3 单' },
      { label: '供应商乙', value: 500, tooltip: '采购额：¥500.00<br/>单量：1 单' },
    ],
    seriesName: '采购金额',
    valueType: 'amount',
  })
  const yAxis = option.yAxis as { type: string, inverse: boolean, data: string[] }
  const xAxis = option.xAxis as { type: string, min: number }
  const series = option.series as Array<{ type: string, name: string, data: number[] }>
  assert.equal(yAxis.type, 'category')
  assert.equal(yAxis.inverse, true)
  assert.deepEqual(yAxis.data, ['供应商甲', '供应商乙'])
  assert.equal(xAxis.min, 0)
  assert.equal(series[0]?.type, 'bar')
  assert.equal(series[0]?.name, '采购金额')
  assert.deepEqual(series[0]?.data, [1000, 500])
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /供应商甲/)
  assert.match(formatter({ dataIndex: 0 }), /¥1,000\.00/)
})

test('付款趋势按付款类型拆分，只显示有金额的类型并保持固定顺序', () => {
  assert.deepEqual(
    PAYMENT_SERIES_DEFINITIONS.map(item => item.field),
    ['depositAmount', 'balanceAmount', 'otherAmount'],
  )
  assert.deepEqual(
    resolvePaymentSeries(paymentPoints).map(series => series.field),
    ['depositAmount', 'balanceAmount', 'otherAmount'],
  )
  assert.deepEqual(
    resolvePaymentSeries([
      {
        ...paymentPoints[0]!,
        depositAmount: '0.00',
        otherAmount: '10.00',
      },
    ]).map(series => series.field),
    ['otherAmount'],
  )
  assert.deepEqual(resolvePaymentSeries([{
    ...paymentPoints[0]!,
    depositAmount: '0.00',
    balanceAmount: '0.00',
    otherAmount: '0.00',
    totalAmount: '0.00',
  }]), [])

  const option = buildPaymentTrendOption(paymentPoints, 'day')
  const series = option.series as Array<{ type: string, name: string, stack: string, data: number[] }>
  assert.deepEqual(series.map(item => item.name), ['定金', '尾款', '其他'])
  assert.ok(series.every(item => item.type === 'bar' && item.stack === 'payment'))
  assert.deepEqual(series[0]?.data, [100, 0])
  assert.equal((option.legend as { show: boolean }).show, true)
  assert.equal((option.yAxis as { min: number }).min, 0)
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /2026-12-01/)
  assert.match(formatter({ dataIndex: 0 }), /定金：¥100\.00/)
  assert.match(formatter({ dataIndex: 0 }), /合计：¥100\.00/)
  assert.doesNotMatch(JSON.stringify(option), /#[0-9a-f]{3,6}/iu)
})

test('排行卡默认统计口径与产品按采购量排序符合约定', () => {
  assert.deepEqual(PURCHASE_REPORT_DEFAULT_METRICS, {
    trend: 'purchaseAmount',
    supplier: 'orderCount',
    product: 'quantity',
    buyer: 'purchaseAmount',
    fulfillment: 'orderCount',
  })
  const rankingItems = [
    { name: '甲', purchaseAmount: '100.00', orderCount: 5 },
    { name: '乙', purchaseAmount: '300.00', orderCount: 2 },
    { name: '丙', purchaseAmount: '50.00', orderCount: 8 },
  ]
  assert.deepEqual(
    sortPurchaseRankingByMetric(rankingItems, 'purchaseAmount').map(item => item.name),
    ['乙', '甲', '丙'],
  )
  assert.deepEqual(
    sortPurchaseRankingByMetric(rankingItems, 'orderCount').map(item => item.name),
    ['丙', '甲', '乙'],
  )
  assert.deepEqual(
    sortPurchaseRankingByMetric(rankingItems, 'orderCount', 2).map(item => item.name),
    ['丙', '甲'],
  )

  const productItems = [
    { name: '设备甲', purchaseAmount: '100.00', quantity: 3, orderCount: 2 },
    { name: '设备乙', purchaseAmount: '300.00', quantity: 1, orderCount: 1 },
    { name: '设备丙', purchaseAmount: '50.00', quantity: 8, orderCount: 4 },
  ]
  assert.deepEqual(
    sortPurchaseProductRankingByMetric(productItems, 'quantity').map(item => item.name),
    ['设备丙', '设备甲', '设备乙'],
  )
  assert.deepEqual(
    sortPurchaseProductRankingByMetric(productItems, 'purchaseAmount', 2).map(item => item.name),
    ['设备乙', '设备甲'],
  )
})
