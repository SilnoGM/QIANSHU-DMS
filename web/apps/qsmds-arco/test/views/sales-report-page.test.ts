import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 销售报表页面契约使用 Node.js 内置 runner 校验接入红线。
import test from 'node:test'

const pageUrl = new URL('../../src/views/operations-report/sales-report/index.vue', import.meta.url)
const filterUrl = new URL('../../src/views/operations-report/sales-report/components/SalesReportFilterBar.vue', import.meta.url)
const cardUrl = new URL('../../src/views/operations-report/sales-report/components/SalesReportChartCard.vue', import.meta.url)

test('销售报表页面通过 QsChart 接入图表、按权限加载并支持视图切换', async () => {
  const source = await readFile(pageUrl, 'utf8')
  assert.match(source, /import QsChart from '@\/components\/business\/QsChart\/index\.vue'/u)
  assert.match(source, /salesReportsApi\.overview/u)
  assert.match(source, /salesReportsApi\.issuerOptions/u)
  assert.match(source, /auth\('sales-orders:read'\)/u)
  assert.match(source, /canSelectIssuer/u)
  assert.match(source, /buildSalesTrendOption/u)
  assert.match(source, /buildOrderCountTrendOption/u)
  assert.match(source, /buildHorizontalRankingOption/u)
  assert.match(source, /buildCollectionTrendOption/u)
  assert.match(source, /item\.orderCount/u)
  assert.match(source, /cityRanking/u)
  assert.match(source, /SalesReportMetricToggle/u)
  assert.doesNotMatch(source, /regionRankings/u)
  assert.doesNotMatch(source, /regionDimension/u)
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
  assert.match(source, /salesReport\.filter\.viewLabel/u)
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
