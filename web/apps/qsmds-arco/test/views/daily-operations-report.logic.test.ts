import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 日常运营报表页面契约使用 Node.js 内置 runner。
import test from 'node:test'

import {
  ALL_ISSUERS,
  buildDailyOperationsCompanySplitOption,
  buildDailyOperationsCompositionOption,
  buildDailyOperationsMiscCategoryOption,
  buildDailyOperationsReportQuery,
  buildDailyOperationsTrendOption,
  buildIssuerSelectOptions,
  DAILY_OPERATIONS_REPORT_MISC_CATEGORIES,
  formatDailyOperationsAmount,
  formatDailyOperationsFull,
  formatInvoiceFaceAmountTwd,
  resolveDailyOperationsReportColors,
} from '../../src/views/operations-report/daily-operations-report/daily-operations-report.logic'

const colors = resolveDailyOperationsReportColors([
  '#111111',
  '#222222',
  '#333333',
  '#444444',
  '#555555',
  '#666666',
  '#777777',
])
const categoryLabels = {
  INVOICE: '开发票',
  ADVERTISING: '广告费',
  PROXY_NODE: '静态节点',
  MISC: '各种杂费',
}
const chartLabels = {
  total: '合计',
  company: '公司承担',
  user: '个人承担',
  count: '笔数',
  empty: '暂无数据',
}
const combinedLabels = { ...categoryLabels, ...chartLabels }
const miscLabels = Object.fromEntries(
  DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.map(category => [category, category]),
) as Record<(typeof DAILY_OPERATIONS_REPORT_MISC_CATEGORIES)[number], string>

test('运营查询仅在可切换且选中具体运营时携带 issuerUserId', () => {
  assert.deepEqual(buildDailyOperationsReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    issuerSelectValue: ALL_ISSUERS,
    canSelectIssuer: true,
  }), { dateFrom: '2026-12-01', dateTo: '2026-12-02', granularity: 'day' })
  assert.deepEqual(buildDailyOperationsReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    issuerSelectValue: 'u1',
    canSelectIssuer: true,
  }), { dateFrom: '2026-12-01', dateTo: '2026-12-02', granularity: 'day', issuerUserId: 'u1' })
  assert.deepEqual(buildDailyOperationsReportQuery({
    dateFrom: '2026-12-01',
    dateTo: '2026-12-02',
    granularity: 'day',
    issuerSelectValue: 'u1',
    canSelectIssuer: false,
  }), { dateFrom: '2026-12-01', dateTo: '2026-12-02', granularity: 'day' })
})

test('运营选项包含全部运营与禁用状态标记', () => {
  assert.deepEqual(buildIssuerSelectOptions(
    [
      { userId: 'u1', displayName: '运营甲', status: 'ACTIVE' },
      { userId: 'u2', displayName: '运营乙', status: 'DISABLED' },
    ],
    { all: '全部运营', disabled: '（已禁用）' },
  ), [
    { label: '全部运营', value: ALL_ISSUERS },
    { label: '运营甲', value: 'u1' },
    { label: '运营乙（已禁用）', value: 'u2' },
  ])
})

test('金额格式化区分人民币与发票票面台币', () => {
  assert.equal(formatDailyOperationsAmount('1234.50'), '¥1,234.50')
  assert.equal(formatDailyOperationsAmount('12345.67'), '¥1.23万')
  assert.equal(formatDailyOperationsFull('12345.67'), '¥12,345.67')
  assert.equal(formatInvoiceFaceAmountTwd('21948489'), 'NT$21,948,489')
})

test('趋势、构成、承担与杂费类别图只使用传入的颜色和可见分类', () => {
  const points = [{
    bucketStart: '2026-12-01',
    bucketEnd: '2026-12-01',
    totalAmountCny: '250.00',
    companyAmountCny: '120.00',
    userAmountCny: '130.00',
    invoiceAmountCny: '100.00',
    advertisingAmountCny: '50.00',
    proxyNodeAmountCny: '30.00',
    miscAmountCny: '70.00',
    invoiceCount: 1,
    advertisingCount: 1,
    proxyNodeCount: 1,
    miscCount: 1,
  }]
  const categories = [
    { domain: 'INVOICE', amountCny: '100.00', companyAmountCny: '60.00', userAmountCny: '40.00', count: 1 },
    { domain: 'ADVERTISING', amountCny: '50.00', companyAmountCny: '20.00', userAmountCny: '30.00', count: 1 },
    { domain: 'PROXY_NODE', amountCny: '30.00', companyAmountCny: '10.00', userAmountCny: '20.00', count: 1 },
    { domain: 'MISC', amountCny: '70.00', companyAmountCny: '30.00', userAmountCny: '40.00', count: 1 },
  ] as const
  const trend = buildDailyOperationsTrendOption(
    points,
    'day',
    ['INVOICE', 'ADVERTISING', 'PROXY_NODE', 'MISC'],
    colors,
    combinedLabels,
  ) as { series: { name: string, stack?: string, data: number[] }[] }
  assert.deepEqual(trend.series.map(series => series.name), ['开发票', '广告费', '静态节点', '各种杂费', '合计'])
  assert.equal(trend.series.filter(series => series.stack === 'expense').length, 4)
  assert.deepEqual(trend.series[0]?.data, [100])

  const partialTrend = buildDailyOperationsTrendOption(
    points,
    'day',
    ['INVOICE'],
    colors,
    combinedLabels,
  ) as { series: { name: string, data: number[] }[] }
  assert.deepEqual(partialTrend.series.map(series => series.name), ['开发票', '合计'])

  const composition = buildDailyOperationsCompositionOption(
    categories,
    colors,
    combinedLabels,
    '总费用',
    '¥250.00',
  ) as { series: { type: string, data: { value: number }[] }[] }
  assert.equal(composition.series[0]?.type, 'pie')
  assert.equal(composition.series[0]?.data.length, 4)

  const split = buildDailyOperationsCompanySplitOption(
    categories,
    colors,
    combinedLabels,
  ) as { series: { type: string, stack: string, data: number[] }[] }
  assert.equal(split.series.length, 2)
  assert.deepEqual(split.series[0]?.data, [60, 20, 10, 30])
  assert.deepEqual(split.series[1]?.data, [40, 30, 20, 40])

  const miscItems = DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.map(category => ({
    category,
    amountCny: category === 'REPAIR' ? '70.00' : '0.00',
    companyAmountCny: category === 'REPAIR' ? '30.00' : '0.00',
    userAmountCny: category === 'REPAIR' ? '40.00' : '0.00',
    count: category === 'REPAIR' ? 1 : 0,
  }))
  const misc = buildDailyOperationsMiscCategoryOption(
    miscItems,
    colors,
    miscLabels,
    chartLabels,
  ) as { series: { data: number[] }[], yAxis: { data: string[] } }
  assert.equal(misc.series[0]?.data.length, 12)
  assert.equal(misc.yAxis.data.length, 12)
})

test('日常运营报表三语 locale 键完整对齐', () => {
  function messageEntries(value: Record<string, unknown>, prefix = ''): [string, string][] {
    return Object.entries(value).flatMap(([key, message]) => typeof message === 'string'
      ? [[`${prefix}${key}`, message]]
      : messageEntries(message as Record<string, unknown>, `${prefix}${key}.`))
  }
  const messages = ['zh-cn', 'zh-tw', 'en'].map(locale => new Map(messageEntries(JSON.parse(readFileSync(
    new URL(`../../src/locales/lang/daily-operations-report/${locale}.json`, import.meta.url),
    'utf8',
  )))))
  for (const translated of messages) {
    assert.deepEqual([...translated.keys()].sort(), [...messages[0].keys()].sort())
    for (const [key, value] of messages[0]) {
      const placeholders = value.match(/\{\w+\}/gu) ?? []
      assert.deepEqual(translated.get(key)?.match(/\{\w+\}/gu) ?? [], placeholders, key)
      assert.ok(translated.get(key)?.trim(), key)
    }
  }
})
