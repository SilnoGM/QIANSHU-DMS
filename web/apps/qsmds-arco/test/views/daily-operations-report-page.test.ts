import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 日常运营报表页面契约使用 Node.js 内置 runner。
import test from 'node:test'

const root = new URL('../../src/views/operations-report/daily-operations-report/', import.meta.url)
const pageUrl = new URL('index.vue', root)
const filterUrl = new URL('components/DailyOperationsReportFilterBar.vue', root)
const cardUrl = new URL('components/DailyOperationsReportChartCard.vue', root)
const kpiUrl = new URL('components/DailyOperationsReportKpiCards.vue', root)

test('日常运营报表页面通过报表组件接入图表、权限与视图切换', async () => {
  const source = await readFile(pageUrl, 'utf8')
  assert.match(source, /dailyOperationsReportsApi\.overview/u)
  assert.match(source, /dailyOperationsReportsApi\.issuerOptions/u)
  assert.match(source, /operating-misc-expenses:read-self/u)
  assert.match(source, /canSelectIssuer/u)
  assert.match(source, /buildDailyOperationsTrendOption/u)
  assert.match(source, /buildDailyOperationsCompositionOption/u)
  assert.match(source, /buildDailyOperationsCompanySplitOption/u)
  assert.match(source, /buildDailyOperationsMiscCategoryOption/u)
  assert.match(source, /miscCategoryDistribution/u)
  assert.doesNotMatch(source, /from ['"]echarts/u)
  assert.doesNotMatch(source, /echarts\.init/u)
  assert.doesNotMatch(source, /#[0-9a-f]{3,6}/iu)
})

test('筛选栏包含日期范围、粒度、快捷预设与运营视图切换', async () => {
  const source = await readFile(filterUrl, 'utf8')
  assert.match(source, /QsDateRangeFilter/u)
  assert.match(source, /aria-pressed/u)
  assert.match(source, /canSelectIssuer/u)
  assert.match(source, /FaSelect/u)
  assert.match(source, /dailyOperationsReport\.filter\.viewLabel/u)
})

test('图表卡片保留标题、口径说明、加载与空态以及可访问名称', async () => {
  const source = await readFile(cardUrl, 'utf8')
  assert.match(source, /<QsChart/u)
  assert.match(source, /:loading=/u)
  assert.match(source, /:empty=/u)
  assert.match(source, /:aria-label=/u)
  assert.match(source, /height=/u)
  assert.match(source, /update-mode="replace"/u)
})

test('KPI 卡片覆盖总费用与四类费用并展示公司个人承担', async () => {
  const source = await readFile(kpiUrl, 'utf8')
  assert.match(source, /dailyOperationsReport\.kpi\.total/u)
  assert.match(source, /dailyOperationsReport\.categories\.INVOICE/u)
  assert.match(source, /dailyOperationsReport\.categories\.ADVERTISING/u)
  assert.match(source, /dailyOperationsReport\.categories\.PROXY_NODE/u)
  assert.match(source, /dailyOperationsReport\.categories\.MISC/u)
  assert.match(source, /invoiceHint/u)
  assert.match(source, /categoryHint/u)
})
