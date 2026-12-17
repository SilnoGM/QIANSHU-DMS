import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 货件仓运报表页面契约使用 Node.js 内置 runner 校验接入红线。
import test from 'node:test'

const pageUrl = new URL('../../src/views/operations-report/shipment-report/index.vue', import.meta.url)
const filterUrl = new URL('../../src/views/operations-report/shipment-report/components/ShipmentReportFilterBar.vue', import.meta.url)
const cardUrl = new URL('../../src/views/operations-report/shipment-report/components/ShipmentReportChartCard.vue', import.meta.url)
const kpiUrl = new URL('../../src/views/operations-report/shipment-report/components/ShipmentReportKpiCards.vue', import.meta.url)

test('货件仓运报表页面通过 QsChart 接入图表、按任一权限加载并支持筛选切换', async () => {
  const source = await readFile(pageUrl, 'utf8')
  assert.match(source, /import QsChart from '@\/components\/business\/QsChart\/index\.vue'/u)
  assert.match(source, /shipmentReportsApi\.overview/u)
  assert.match(source, /shipmentReportsApi\.issuerOptions/u)
  assert.match(source, /auth\(\['purchase-orders:read', 'purchase-orders:payment'\]\)/u)
  assert.match(source, /canSelectIssuer/u)
  assert.match(source, /buildShipmentFlowTrendOption/u)
  assert.match(source, /buildContainerVolumeTrendOption/u)
  assert.match(source, /containerVolumeSummary/u)
  assert.match(source, /formatContainerMetricValue/u)
  assert.match(source, /buildTimelinessTrendOption/u)
  assert.match(source, /buildStorageTrendOption/u)
  assert.match(source, /buildHorizontalRankingOption/u)
  assert.match(source, /sortShipmentRankingByMetric/u)
  assert.match(source, /purchaseTypeOptions/u)
  assert.match(source, /ShipmentReportMetricToggle/u)
  assert.match(source, /xl:col-span-2/u)
  assert.doesNotMatch(source, /from ['"]echarts/u)
  assert.doesNotMatch(source, /echarts\.init/u)
  assert.doesNotMatch(source, /#[0-9a-f]{3,6}/iu)
  assert.doesNotMatch(source, /<FaPageMain/u)
  assert.doesNotMatch(source, /<FaPageHeader/u)
})

test('筛选栏包含日期范围、粒度、采购类型与运营筛选', async () => {
  const source = await readFile(filterUrl, 'utf8')
  assert.match(source, /QsDateRangeFilter/u)
  assert.match(source, /aria-pressed/u)
  assert.match(source, /canSelectIssuer/u)
  assert.match(source, /FaSelect/u)
  assert.match(source, /shipmentReport\.filter\.purchaseTypeLabel/u)
  assert.match(source, /shipmentReport\.filter\.issuerLabel/u)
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

test('五张 KPI 卡展示货件数、件数、到仓/签收率与平均签收时长', async () => {
  const source = await readFile(kpiUrl, 'utf8')
  for (const key of [
    'shippedShipmentCount',
    'receivedShipmentCount',
    'departedShipmentCount',
    'deliveredShipmentCount',
    'averageDeliveryDays',
    'formatShipmentRate',
    'formatShipmentCount',
  ]) {
    assert.match(source, new RegExp(key, 'u'))
  }
})
