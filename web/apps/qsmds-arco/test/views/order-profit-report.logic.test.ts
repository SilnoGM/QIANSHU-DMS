import type {
  OrderProfitReportCostStructureItemDto,
  OrderProfitReportIssuerRankingItemDto,
  OrderProfitReportMarginDistributionItemDto,
  OrderProfitReportOrderRowDto,
  OrderProfitReportTrendPointDto,
} from '../../src/api/generated/types.gen'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 订单利润报表纯函数与图表配置使用 Node.js 内置 runner 校验。
import test from 'node:test'
import {
  ALL_ISSUERS,
  ALL_SUPPLIERS,
  buildIssuerSelectOptions,
  buildOrderProfitCostBarModel,
  buildOrderProfitCostRateTrendOption,
  buildOrderProfitCostStructureOption,
  buildOrderProfitHorizontalRankingOption,
  buildOrderProfitMarginDistributionOption,
  buildOrderProfitOrderListQuery,
  buildOrderProfitReportQuery,
  buildOrderProfitSupplierSelectOptions,
  buildOrderProfitTrendOption,
  DEFAULT_ORDER_PROFIT_LIST_FILTER,
  formatOrderProfitAmount,
  formatOrderProfitCount,
  formatOrderProfitFull,
  formatOrderProfitOriginalAmount,
  formatOrderProfitPercent,
  isOrderProfitLoss,
  NO_SUPPLIER,
  orderProfitCostColor,
  resolveIssuerFilterValue,
  resolveOrderProfitAmountTone,
  resolveOrderProfitColors,
  resolveSupplierFilterValue,
  sortOrderProfitIssuerRanking,
} from '../../src/views/operations-report/order-profit-report/order-profit-report.logic'

const palette = ['green', 'blue', 'amber', 'purple', 'red', 'cyan', 'lime', 'pink']
const colors = resolveOrderProfitColors(palette)
const costLabels = {
  PURCHASE: '采购成本',
  PACKAGING: '包装费',
  FREIGHT: '海运应付',
  NTD_SURCHARGE: '台币杂费',
  PAYMENT_FEE: '金流费',
  INVOICE_COST: '开发票成本',
}

function row(overrides: Partial<OrderProfitReportOrderRowDto> = {}): OrderProfitReportOrderRowDto {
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

const trendPoints: OrderProfitReportTrendPointDto[] = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    orderCount: 1,
    revenueCny: '10000.00',
    costCny: '4600.00',
    costBreakdown: {
      purchaseCostCny: '3000.00',
      packagingCostCny: '500.00',
      freightPayableCny: '1000.00',
      ntdSurchargeCny: '0.00',
      paymentFeeCny: '100.00',
      invoiceCostCny: '0.00',
    },
    grossProfitCny: '5400.00',
    grossMarginPercent: '54.00',
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    orderCount: 0,
    revenueCny: '0.00',
    costCny: '0.00',
    costBreakdown: {
      purchaseCostCny: '0.00',
      packagingCostCny: '0.00',
      freightPayableCny: '0.00',
      ntdSurchargeCny: '0.00',
      paymentFeeCny: '0.00',
      invoiceCostCny: '0.00',
    },
    grossProfitCny: '0.00',
    grossMarginPercent: null,
  },
]

test('订单利润报表查询参数省略哨兵值并携带列表筛选与排序', () => {
  assert.deepEqual(buildOrderProfitReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
    issuerSelectValue: ALL_ISSUERS,
    canSelectIssuer: true,
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
  })
  assert.deepEqual(buildOrderProfitOrderListQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    issuerSelectValue: 'issuer-1',
    canSelectIssuer: true,
    page: 2,
    pageSize: 20,
    sortBy: 'grossProfitCny',
    sortOrder: 'desc',
    filter: { flag: 'ISSUES', accountingState: null, packagingPending: true },
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    issuerUserId: 'issuer-1',
    page: 2,
    pageSize: 20,
    sortBy: 'grossProfitCny',
    sortOrder: 'desc',
    flag: 'ISSUES',
    packagingPending: true,
  })
  assert.deepEqual(buildOrderProfitOrderListQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    issuerSelectValue: 'issuer-1',
    canSelectIssuer: false,
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, accountingState: 'RATE_MISSING' },
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    accountingState: 'RATE_MISSING',
  })
  assert.deepEqual(buildOrderProfitOrderListQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    filter: DEFAULT_ORDER_PROFIT_LIST_FILTER,
    keyword: '  陳先生  ',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    keyword: '陳先生',
  })
  assert.deepEqual(buildOrderProfitOrderListQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    filter: DEFAULT_ORDER_PROFIT_LIST_FILTER,
    keyword: '   ',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
  })
  assert.equal(resolveIssuerFilterValue(ALL_ISSUERS, true), undefined)
  assert.equal(resolveIssuerFilterValue('issuer-1', false), undefined)
  assert.equal(resolveIssuerFilterValue('issuer-1', true), 'issuer-1')
  assert.deepEqual(buildOrderProfitReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
    supplierSelectValue: 'FENGQIWANGONGCHANG',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
    supplierValue: 'FENGQIWANGONGCHANG',
  })
  assert.deepEqual(buildOrderProfitOrderListQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    supplierSelectValue: NO_SUPPLIER,
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
    filter: DEFAULT_ORDER_PROFIT_LIST_FILTER,
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'day',
    supplierValue: NO_SUPPLIER,
    page: 1,
    pageSize: 20,
    sortBy: 'orderDate',
    sortOrder: 'desc',
  })
  assert.deepEqual(buildOrderProfitReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
    supplierSelectValue: ALL_SUPPLIERS,
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-31',
    granularity: 'month',
  })
  assert.equal(resolveSupplierFilterValue(ALL_SUPPLIERS), undefined)
  assert.equal(resolveSupplierFilterValue(''), undefined)
  assert.equal(resolveSupplierFilterValue(NO_SUPPLIER), NO_SUPPLIER)
  assert.equal(resolveSupplierFilterValue('SUP_A'), 'SUP_A')
})

test('运营下拉选项与格式化函数遵循报表约定', () => {
  assert.deepEqual(buildIssuerSelectOptions([
    { userId: 'u1', displayName: '运营甲', status: 'ACTIVE' },
    { userId: 'u2', displayName: '运营乙', status: 'DISABLED' },
  ]), [
    { label: '全部运营', value: ALL_ISSUERS },
    { label: '运营甲', value: 'u1' },
    { label: '运营乙（已禁用）', value: 'u2' },
  ])
  assert.deepEqual(buildOrderProfitSupplierSelectOptions([
    { value: 'SUP_A', label: '供应商甲', effectiveEnabled: true },
    { value: 'SUP_B', label: '供应商乙', effectiveEnabled: false },
  ]), [
    { label: '全部供应商', value: ALL_SUPPLIERS },
    { label: '无供应商', value: NO_SUPPLIER },
    { label: '供应商甲', value: 'SUP_A' },
    { label: '供应商乙（已停用）', value: 'SUP_B' },
  ])
  assert.equal(formatOrderProfitAmount('2978000.00'), '¥297.80万')
  assert.equal(formatOrderProfitAmount('162200100.00'), '¥1.62亿')
  assert.equal(formatOrderProfitAmount(null), '—')
  assert.equal(formatOrderProfitFull('10961.54'), '¥10,961.54')
  assert.equal(formatOrderProfitFull(undefined), '—')
  assert.equal(formatOrderProfitPercent('49.60'), '49.60%')
  assert.equal(formatOrderProfitPercent('-2.00'), '-2.00%')
  assert.equal(formatOrderProfitPercent(null), '—')
  assert.equal(formatOrderProfitCount(12), '12')
  assert.equal(formatOrderProfitOriginalAmount('57000.00', 'TWD'), 'TWD 57,000.00')
  assert.equal(resolveOrderProfitAmountTone('1.00'), 'positive')
  assert.equal(resolveOrderProfitAmountTone('-1.00'), 'negative')
  assert.equal(resolveOrderProfitAmountTone(null), 'neutral')
  assert.equal(isOrderProfitLoss({ accountingState: 'COMPLETE', grossProfitCny: '-0.01' }), true)
  assert.equal(isOrderProfitLoss({ accountingState: 'COST_INCOMPLETE', grossProfitCny: '-0.01' }), false)
})

test('成本语义色固定映射且六项成本与收入趋势使用传入色板', () => {
  assert.equal(colors.purchase, 'blue')
  assert.equal(colors.packaging, 'purple')
  assert.equal(colors.freight, 'amber')
  assert.equal(colors.ntdSurcharge, 'cyan')
  assert.equal(colors.paymentFee, 'pink')
  assert.equal(colors.profit, 'green')
  assert.equal(colors.loss, 'red')
  assert.equal(orderProfitCostColor('PURCHASE', colors), colors.purchase)

  const option = buildOrderProfitTrendOption(trendPoints, 'day', colors, {
    revenue: '收入',
    cost: '成本',
    grossProfit: '毛利',
    grossMargin: '毛利率',
    orderCount: '订单数',
  })
  const yAxis = option.yAxis as Array<{ type: string, axisLabel: { formatter: (value: number) => string } }>
  assert.equal(yAxis.length, 2)
  assert.equal(yAxis[1]?.axisLabel.formatter(50), '50%')
  const series = option.series as Array<{
    name: string
    type: string
    data: Array<number | null>
    yAxisIndex?: number
    itemStyle?: { color?: string }
  }>
  assert.deepEqual(series.map(item => [item.type, item.name]), [
    ['bar', '收入'],
    ['bar', '成本'],
    ['line', '毛利率'],
  ])
  assert.deepEqual(series[0]?.data, [10000, 0])
  assert.deepEqual(series[2]?.data, [54, null])
  assert.equal(series[2]?.yAxisIndex, 1)
  assert.equal(series[0]?.itemStyle?.color, 'green')
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /收入：¥10,000\.00/)
  assert.match(formatter({ dataIndex: 0 }), /毛利率：54\.00%/)
  assert.match(formatter({ dataIndex: 0 }), /订单数：1/)
})

test('成本结构环形图固定六项顺序并携带中心合计', () => {
  const items: OrderProfitReportCostStructureItemDto[] = [
    { key: 'PURCHASE', amountCny: '3000.00', costSharePercent: '65.22', revenueSharePercent: '30.00' },
    { key: 'PACKAGING', amountCny: '500.00', costSharePercent: '10.87', revenueSharePercent: '5.00' },
    { key: 'FREIGHT', amountCny: '1000.00', costSharePercent: '21.74', revenueSharePercent: '10.00' },
    { key: 'NTD_SURCHARGE', amountCny: '0.00', costSharePercent: '0.00', revenueSharePercent: '0.00' },
    { key: 'PAYMENT_FEE', amountCny: '100.00', costSharePercent: '2.17', revenueSharePercent: '1.00' },
    { key: 'INVOICE_COST', amountCny: '0.00', costSharePercent: '0.00', revenueSharePercent: '0.00' },
  ]
  const option = buildOrderProfitCostStructureOption(items, colors, {
    costLabels,
    centerLabel: '成本合计',
    centerValue: '¥4,600.00',
    costShareLabel: '占成本',
    revenueShareLabel: '占收入',
  })
  const title = option.title as { text: string, subtext: string, left: string, textAlign?: string }
  assert.equal(title.text, '¥4,600.00')
  assert.equal(title.subtext, '成本合计')
  assert.equal(title.left, 'center')
  assert.equal(title.textAlign, undefined)
  const series = option.series as Array<{
    type: string
    data: Array<{ name: string, value: number, itemStyle: { color: string } }>
  }>
  assert.equal(series[0]?.type, 'pie')
  assert.deepEqual(series[0]?.data.map(item => item.name), ['采购成本', '包装费', '海运应付', '台币杂费', '金流费', '开发票成本'])
  assert.deepEqual(series[0]?.data.map(item => item.itemStyle.color), [
    'blue',
    'purple',
    'amber',
    'cyan',
    'pink',
    'lime',
  ])
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /占成本：65\.22%/)
  assert.match(formatter({ dataIndex: 0 }), /占收入：30\.00%/)
})

test('成本费用率趋势使用六项堆叠柱与毛利率折线，零收入桶返回空值', () => {
  const option = buildOrderProfitCostRateTrendOption(trendPoints, 'day', colors, {
    costLabels,
    costTotal: '成本率',
    grossMargin: '毛利率',
    revenue: '收入',
  })
  const series = option.series as Array<{
    name: string
    type: string
    stack?: string
    data: Array<number | null>
    itemStyle?: { color?: string }
  }>
  assert.equal(series.length, 7)
  assert.equal(series.slice(0, 6).every(item => item.type === 'bar' && item.stack === 'costRate'), true)
  assert.equal(series[0]?.data[0], 30)
  assert.equal(series[0]?.data[1], null)
  assert.equal(series[4]?.data[0], 1)
  assert.equal(series[5]?.data[0], 0)
  assert.equal(series[6]?.type, 'line')
  assert.deepEqual(series[6]?.data, [54, null])
  assert.equal(series[1]?.itemStyle?.color, 'purple')
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /成本率：46\.00%/)
  assert.match(formatter({ dataIndex: 0 }), /毛利率：54\.00%/)
  assert.doesNotMatch(formatter({ dataIndex: 1 }), /成本率：/)
})

test('毛利率区间分布突出亏损桶并在提示中给出收入与毛利', () => {
  const items: OrderProfitReportMarginDistributionItemDto[] = [
    { bucket: 'NEGATIVE', orderCount: 2, revenueCny: '20000.00', grossProfitCny: '-500.00' },
    { bucket: '0_10', orderCount: 0, revenueCny: '0.00', grossProfitCny: '0.00' },
    { bucket: '10_20', orderCount: 0, revenueCny: '0.00', grossProfitCny: '0.00' },
    { bucket: '20_30', orderCount: 0, revenueCny: '0.00', grossProfitCny: '0.00' },
    { bucket: '30_40', orderCount: 0, revenueCny: '0.00', grossProfitCny: '0.00' },
    { bucket: '40_PLUS', orderCount: 1, revenueCny: '10000.00', grossProfitCny: '5400.00' },
  ]
  const option = buildOrderProfitMarginDistributionOption(items, colors, {
    bucketLabels: {
      'NEGATIVE': '亏损',
      '0_10': '0%–10%',
      '10_20': '10%–20%',
      '20_30': '20%–30%',
      '30_40': '30%–40%',
      '40_PLUS': '40% 以上',
    },
    orderCount: '订单数',
    revenue: '收入',
    grossProfit: '毛利',
  })
  const series = option.series as Array<{
    type: string
    data: Array<{ value: number, itemStyle: { color: string } }>
  }>
  assert.equal(series[0]?.type, 'bar')
  assert.equal(series[0]?.data[0]?.value, 2)
  assert.equal(series[0]?.data[0]?.itemStyle.color, 'red')
  assert.equal(series[0]?.data[5]?.itemStyle.color, 'green')
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /亏损/)
  assert.match(formatter({ dataIndex: 0 }), /毛利：¥-500\.00/)
})

test('出单人排行按所选指标排序截取前 10 并保持空值最后', () => {
  const items: OrderProfitReportIssuerRankingItemDto[] = [
    { userId: 'u1', displayName: '运营甲', orderCount: 1, revenueCny: '10000.00', costCny: '4600.00', grossProfitCny: '5400.00', grossMarginPercent: '54.00' },
    { userId: 'u2', displayName: '运营乙', orderCount: 2, revenueCny: '20000.00', costCny: '2000.00', grossProfitCny: '18000.00', grossMarginPercent: '90.00' },
    { userId: 'u3', displayName: '运营丙', orderCount: 1, revenueCny: '0.00', costCny: '100.00', grossProfitCny: '-100.00', grossMarginPercent: null },
  ]
  assert.deepEqual(
    sortOrderProfitIssuerRanking(items, 'grossProfitCny').map(item => item.userId),
    ['u2', 'u1', 'u3'],
  )
  assert.deepEqual(
    sortOrderProfitIssuerRanking(items, 'revenueCny').map(item => item.userId),
    ['u2', 'u1', 'u3'],
  )
  assert.deepEqual(
    sortOrderProfitIssuerRanking(items, 'grossMarginPercent').map(item => item.userId),
    ['u2', 'u1', 'u3'],
  )
  const option = buildOrderProfitHorizontalRankingOption({
    items: [{ label: '运营乙', value: 18000, tooltip: '毛利：¥18,000.00' }],
    seriesName: '毛利',
    valueType: 'amount',
  })
  const xAxis = option.xAxis as { axisLabel: { formatter: (value: number) => string } }
  assert.equal(xAxis.axisLabel.formatter(18000), '¥1.80万')
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /运营乙/)
  assert.match(formatter({ dataIndex: 0 }), /¥18,000\.00/)
})

test('列表收入拆解条按收入与成本的较大值为基准并处理亏损与不可折算', () => {
  const profitable = buildOrderProfitCostBarModel(row(), colors, costLabels, '毛利')
  assert.equal(profitable.rateMissing, false)
  assert.equal(profitable.overrunAmountCny, null)
  assert.deepEqual(profitable.segments.map(segment => segment.key), [
    'PURCHASE',
    'PACKAGING',
    'FREIGHT',
    'PAYMENT_FEE',
    'PROFIT',
  ])
  const totalWidth = profitable.segments.reduce((sum, segment) => sum + segment.widthPercent, 0)
  assert.equal(Math.round(totalWidth), 100)

  const loss = buildOrderProfitCostBarModel(row({
    costTotalCny: '12000.00',
    grossProfitCny: '-2000.00',
    purchaseCostCny: '8000.00',
    packagingCostCny: '1000.00',
    freightPayableCny: '2000.00',
    ntdSurchargeCny: '500.00',
    paymentFeeCny: '500.00',
  }), colors, costLabels, '毛利')
  assert.equal(loss.overrunAmountCny, '2000.00')
  assert.equal(loss.segments.some(segment => segment.key === 'PROFIT'), false)
  assert.equal(Math.round(loss.segments.reduce((sum, segment) => sum + segment.widthPercent, 0)), 100)

  const missingRate = buildOrderProfitCostBarModel(row({
    accountingState: 'RATE_MISSING',
    revenueCny: null,
    ntdSurchargeCny: null,
    costTotalCny: null,
    grossProfitCny: null,
    grossMarginPercent: null,
  }), colors, costLabels, '毛利')
  assert.equal(missingRate.rateMissing, true)
  assert.deepEqual(missingRate.segments, [])
})

test('列表收入拆解条包含非零开发票成本段', () => {
  const model = buildOrderProfitCostBarModel(row({
    invoiceCostCny: '100.00',
    costTotalCny: '4700.00',
    grossProfitCny: '5300.00',
  }), colors, costLabels, '毛利')
  assert.deepEqual(model.segments.map(segment => segment.key), [
    'PURCHASE',
    'PACKAGING',
    'FREIGHT',
    'PAYMENT_FEE',
    'INVOICE_COST',
    'PROFIT',
  ])
})
