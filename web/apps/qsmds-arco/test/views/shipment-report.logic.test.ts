import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 货件仓运报表纯函数与图表配置使用 Node.js 内置 runner 校验。
import test from 'node:test'
import {
  ALL_ISSUERS,
  ALL_PURCHASE_TYPES,
  buildContainerVolumeTrendOption,
  buildHorizontalRankingOption,
  buildIssuerSelectOptions,
  buildPurchaseTypeSelectOptions,
  buildShipmentFlowTrendOption,
  buildShipmentReportQuery,
  buildStorageTrendOption,
  buildTimelinessTrendOption,
  formatContainerMetricValue,
  formatShipmentCount,
  formatShipmentDays,
  formatShipmentRate,
  resolveIssuerFilterValue,
  resolvePurchaseTypeFilterValue,
  SHIPMENT_REPORT_DEFAULT_METRICS,
  sortShipmentRankingByMetric,
} from '../../src/views/operations-report/shipment-report/shipment-report.logic'

const trendPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    shippedCount: 2,
    shippedQuantity: 5,
    receivedCount: 1,
    receivedQuantity: 2,
    containerLoadedCount: 1,
    containerLoadedQuantity: 2,
    seaExpressCount: 1,
    seaExpressQuantity: 3,
    deliveredCount: 0,
    deliveredQuantity: 0,
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    shippedCount: 1,
    shippedQuantity: 3,
    receivedCount: 0,
    receivedQuantity: 0,
    containerLoadedCount: 0,
    containerLoadedQuantity: 0,
    seaExpressCount: 0,
    seaExpressQuantity: 0,
    deliveredCount: 1,
    deliveredQuantity: 1,
  },
]

const containerPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    containerBatchCount: 2,
    packageCount: 6,
    grossWeightKg: null,
    volumeCai: '4.50',
    chargeableVolumeCai: '5.00',
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    containerBatchCount: 1,
    packageCount: 4,
    grossWeightKg: '5000.00',
    volumeCai: null,
    chargeableVolumeCai: '3.00',
  },
]

const timelinessPoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    shipToReceiveAvgDays: '1.00',
    shipToReceiveP50Days: '0.90',
    shipToReceiveP90Days: '1.80',
    shipToReceiveSampleCount: 3,
    receiveToDepartAvgDays: null,
    receiveToDepartP50Days: null,
    receiveToDepartP90Days: null,
    receiveToDepartSampleCount: 0,
    departToDeliverAvgDays: '5.00',
    departToDeliverP50Days: '4.50',
    departToDeliverP90Days: '8.00',
    departToDeliverSampleCount: 2,
  },
]

const storagePoints = [
  {
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    releasedShipmentCount: 2,
    releasedQuantity: 5,
    claimedShipmentCount: 1,
    claimedQuantity: 3,
  },
  {
    bucketStart: '2026-12-02',
    bucketEnd: '2026-12-02',
    releasedShipmentCount: 0,
    releasedQuantity: 0,
    claimedShipmentCount: 0,
    claimedQuantity: 0,
  },
]

test('货件仓运报表查询参数只保留有效筛选并处理哨兵值', () => {
  assert.deepEqual(buildShipmentReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    purchaseType: 'STOCK',
    issuerUserId: 'u1',
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'week',
    purchaseType: 'STOCK',
    issuerUserId: 'u1',
  })
  assert.deepEqual(buildShipmentReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    purchaseType: ALL_PURCHASE_TYPES,
    issuerUserId: ALL_ISSUERS,
  }), {
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
  })
  assert.equal(resolveIssuerFilterValue(ALL_ISSUERS, true), undefined)
  assert.equal(resolveIssuerFilterValue('u1', true), 'u1')
  assert.equal(resolveIssuerFilterValue('u1', false), undefined)
  assert.equal(resolvePurchaseTypeFilterValue(ALL_PURCHASE_TYPES), undefined)
  assert.equal(resolvePurchaseTypeFilterValue('SALES_LINKED'), 'SALES_LINKED')
  assert.equal(resolvePurchaseTypeFilterValue('STOCK'), 'STOCK')
  assert.equal(resolvePurchaseTypeFilterValue('UNKNOWN'), undefined)
})

test('运营与采购类型下拉选项沿用现有文案和禁用标记', () => {
  assert.deepEqual(buildIssuerSelectOptions([
    { userId: 'u1', displayName: '运营甲', status: 'ACTIVE' },
    { userId: 'u2', displayName: '运营乙', status: 'DISABLED' },
  ]), [
    { label: '全部运营', value: ALL_ISSUERS },
    { label: '运营甲', value: 'u1' },
    { label: '运营乙（已禁用）', value: 'u2' },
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

test('默认口径常量覆盖按件数、装柜计费材积与时效平均', () => {
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.trend, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.stage, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.warehouse, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.channel, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.issuer, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.containerVolume, 'chargeableVolumeCai')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.storage, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.storageTrend, 'shipmentCount')
  assert.equal(SHIPMENT_REPORT_DEFAULT_METRICS.timeliness, 'avg')
})

test('计数、天数和比例格式化区分空值与零分母', () => {
  assert.equal(formatShipmentCount(1234), '1,234')
  assert.equal(formatShipmentDays('2.50'), '2.50 天')
  assert.equal(formatShipmentDays(null), '—')
  assert.equal(formatShipmentRate(1, 3), '33.3%')
  assert.equal(formatShipmentRate(0, 0), '—')
  assert.equal(formatContainerMetricValue('containerBatchCount', 2), '2 柜')
  assert.equal(formatContainerMetricValue('packageCount', 1382), '1,382 件')
  assert.equal(formatContainerMetricValue('grossWeightKg', '593496.50'), '593.50 吨')
  assert.equal(formatContainerMetricValue('grossWeightKg', '28748.00'), '28.75 吨')
  assert.equal(formatContainerMetricValue('volumeCai', '3545.29'), '3,545.29 材')
  assert.equal(formatContainerMetricValue('chargeableVolumeCai', '68327.00'), '68,327.00 材')
  assert.equal(formatContainerMetricValue('grossWeightKg', null), '—')
})

test('各榜单按所选口径排序并截取 Top 10', () => {
  const items = [
    { key: 'a', shipmentCount: 3, quantity: 10 },
    { key: 'b', shipmentCount: 1, quantity: 99 },
    { key: 'c', shipmentCount: 2, quantity: 20 },
  ]
  assert.deepEqual(sortShipmentRankingByMetric(items, 'shipmentCount').map(item => item.key), ['a', 'c', 'b'])
  assert.deepEqual(sortShipmentRankingByMetric(items, 'quantity').map(item => item.key), ['b', 'c', 'a'])
  assert.deepEqual(sortShipmentRankingByMetric(items, 'shipmentCount', 2).map(item => item.key), ['a', 'c'])
})

test('货件流转趋势五条事件线支持按货件数与按件数切换', () => {
  const countOption = buildShipmentFlowTrendOption(trendPoints, 'day', 'shipmentCount')
  const countSeries = countOption.series as Array<{ name: string, type: string, data: number[] }>
  assert.equal((countOption.xAxis as { data: string[] }).data[0], '12-01')
  assert.deepEqual(countSeries.map(series => series.name), ['发货', '到仓', '装柜', '海快', '签收'])
  assert.ok(countSeries.every(series => series.type === 'line'))
  assert.deepEqual(countSeries.map(series => series.data), [[2, 1], [1, 0], [1, 0], [1, 0], [0, 1]])
  const countFormatter = (countOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(countFormatter({ dataIndex: 0 }), /2026-12-01/)
  assert.match(countFormatter({ dataIndex: 0 }), /发货：2 票/)
  assert.match(countFormatter({ dataIndex: 0 }), /装柜：1 票/)
  assert.match(countFormatter({ dataIndex: 0 }), /海快：1 票/)

  const quantityOption = buildShipmentFlowTrendOption(trendPoints, 'day', 'quantity')
  const quantitySeries = quantityOption.series as Array<{ data: number[] }>
  assert.deepEqual(quantitySeries.map(series => series.data), [[5, 3], [2, 0], [2, 0], [3, 0], [0, 1]])
  const quantityFormatter = (quantityOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(quantityFormatter({ dataIndex: 0 }), /发货：5 件/)
  assert.match(quantityFormatter({ dataIndex: 0 }), /海快：3 件/)
})

test('横向榜单输出标签、数值与完整 tooltip', () => {
  const option = buildHorizontalRankingOption({
    items: [
      { label: '华南仓', value: 2, tooltip: '货件数：2 票<br/>件数：6 件' },
      { label: '未记录', value: 1, tooltip: '货件数：1 票<br/>件数：4 件' },
    ],
    seriesName: '货件数',
  })
  assert.deepEqual((option.yAxis as { data: string[] }).data, ['华南仓', '未记录'])
  const series = option.series as Array<{ type: string, name: string, data: number[] }>
  assert.equal(series[0]?.type, 'bar')
  assert.equal(series[0]?.name, '货件数')
  assert.deepEqual(series[0]?.data, [2, 1])
  const formatter = (option.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.equal(formatter({ dataIndex: 0 }), '华南仓<br/>货件数：2 票<br/>件数：6 件')
})

test('海运装柜量五项指标切换并在 tooltip 展示全部数值', () => {
  const defaultOption = buildContainerVolumeTrendOption(containerPoints, 'day', 'chargeableVolumeCai')
  const defaultSeries = defaultOption.series as Array<{ type: string, name: string, data: Array<number | null> }>
  assert.equal(defaultSeries[0]?.type, 'line')
  assert.equal(defaultSeries[0]?.name, '计费材积')
  assert.deepEqual(defaultSeries[0]?.data, [5, 3])
  const formatter = (defaultOption.tooltip as { formatter: (input: unknown) => string }).formatter
  const firstTooltip = formatter({ dataIndex: 0 })
  assert.match(firstTooltip, /2026-12-01/)
  assert.match(firstTooltip, /货柜数量：2 柜/)
  assert.match(firstTooltip, /包装件数：6 件/)
  assert.match(firstTooltip, /毛重：—/)
  assert.match(firstTooltip, /装柜材积：4\.50 材/)
  assert.match(firstTooltip, /计费材积：5\.00 材/)
  const secondTooltip = formatter({ dataIndex: 1 })
  assert.match(secondTooltip, /毛重：5\.00 吨/)
  assert.match(secondTooltip, /装柜材积：—/)
  assert.match(secondTooltip, /计费材积：3\.00 材/)

  const batchOption = buildContainerVolumeTrendOption(containerPoints, 'day', 'containerBatchCount')
  const batchSeries = batchOption.series as Array<{ type: string, name: string, data: number[] }>
  assert.equal(batchSeries[0]?.type, 'bar')
  assert.equal(batchSeries[0]?.name, '货柜数量')
  assert.deepEqual(batchSeries[0]?.data, [2, 1])

  const weightOption = buildContainerVolumeTrendOption(containerPoints, 'day', 'grossWeightKg')
  const weightSeries = weightOption.series as Array<{ data: Array<number | null> }>
  // 毛重折线按吨绘制。
  assert.deepEqual(weightSeries[0]?.data, [null, 5])

  const volumeOption = buildContainerVolumeTrendOption(containerPoints, 'day', 'volumeCai')
  const volumeSeries = volumeOption.series as Array<{ type: string, name: string, data: Array<number | null> }>
  assert.equal(volumeSeries[0]?.type, 'line')
  assert.equal(volumeSeries[0]?.name, '装柜材积')
  assert.deepEqual(volumeSeries[0]?.data, [4.5, null])
})

test('阶段时效按平均/P50/P90 切换，tooltip 同时给出三者与样本量', () => {
  const avgOption = buildTimelinessTrendOption(timelinessPoints, 'day', 'avg')
  const avgSeries = avgOption.series as Array<{ name: string, data: Array<number | null> }>
  assert.deepEqual(avgSeries.map(series => series.name), ['发货→到仓', '到仓→装柜/海快', '装柜/海快→签收'])
  assert.deepEqual(avgSeries.map(series => series.data), [[1], [null], [5]])
  const formatter = (avgOption.tooltip as { formatter: (input: unknown) => string }).formatter
  const tooltip = formatter({ dataIndex: 0 })
  assert.match(tooltip, /发货→到仓：平均 1\.00 天 · P50 0\.90 天 · P90 1\.80 天 · 样本 3 票/)
  assert.match(tooltip, /到仓→装柜\/海快：无样本/)

  const p50Option = buildTimelinessTrendOption(timelinessPoints, 'day', 'p50')
  const p50Series = p50Option.series as Array<{ data: Array<number | null> }>
  assert.deepEqual(p50Series.map(series => series.data), [[0.9], [null], [4.5]])
  const p90Option = buildTimelinessTrendOption(timelinessPoints, 'day', 'p90')
  const p90Series = p90Option.series as Array<{ data: Array<number | null> }>
  assert.deepEqual(p90Series.map(series => series.data), [[1.8], [null], [8]])
})

test('寄仓流转趋势拆分新增寄仓与已认领出仓并支持口径切换', () => {
  const countOption = buildStorageTrendOption(storagePoints, 'day', 'shipmentCount')
  const countSeries = countOption.series as Array<{ name: string, type: string, data: number[] }>
  assert.deepEqual(countSeries.map(series => series.name), ['新增寄仓', '已认领出仓'])
  assert.ok(countSeries.every(series => series.type === 'bar'))
  assert.deepEqual(countSeries.map(series => series.data), [[2, 0], [1, 0]])
  const formatter = (countOption.tooltip as { formatter: (input: unknown) => string }).formatter
  assert.match(formatter({ dataIndex: 0 }), /新增寄仓：2 票/)
  assert.match(formatter({ dataIndex: 0 }), /已认领出仓：1 票/)

  const quantityOption = buildStorageTrendOption(storagePoints, 'day', 'quantity')
  const quantitySeries = quantityOption.series as Array<{ data: number[] }>
  assert.deepEqual(quantitySeries.map(series => series.data), [[5, 0], [3, 0]])
})
