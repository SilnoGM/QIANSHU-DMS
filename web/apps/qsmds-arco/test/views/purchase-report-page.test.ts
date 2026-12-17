import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 采购报表页面契约使用 Node.js 内置 runner 校验接入红线。
import test from 'node:test'

const pageUrl = new URL('../../src/views/operations-report/purchase-report/index.vue', import.meta.url)
const filterUrl = new URL('../../src/views/operations-report/purchase-report/components/PurchaseReportFilterBar.vue', import.meta.url)
const cardUrl = new URL('../../src/views/operations-report/purchase-report/components/PurchaseReportChartCard.vue', import.meta.url)

test('采购报表页面通过 QsChart 接入图表、按任一权限加载并支持筛选切换', async () => {
  const source = await readFile(pageUrl, 'utf8')
  assert.match(source, /import QsChart from '@\/components\/business\/QsChart\/index\.vue'/u)
  assert.match(source, /purchaseReportsApi\.overview/u)
  assert.match(source, /purchaseReportsApi\.buyerOptions/u)
  assert.match(source, /auth\(\['purchase-orders:read', 'purchase-orders:payment'\]\)/u)
  assert.match(source, /canSelectBuyer/u)
  assert.match(source, /buildPurchaseAmountTrendOption/u)
  assert.match(source, /buildPurchaseOrderCountTrendOption/u)
  assert.match(source, /buildHorizontalRankingOption/u)
  assert.match(source, /buildPaymentTrendOption/u)
  assert.match(source, /buildSupplierDurationOption/u)
  assert.match(source, /supplierDeliveryMetrics/u)
  assert.match(source, /supplierCompletionMetrics/u)
  assert.match(source, /supplierTransitMetrics/u)
  assert.match(source, /purchaseReport\.charts\.supplierDeliveryTitle/u)
  assert.match(source, /purchaseReport\.charts\.supplierCompletionTitle/u)
  assert.match(source, /purchaseReport\.charts\.supplierTransitTitle/u)
  assert.match(source, /i-lucide:timer/u)
  assert.match(source, /i-lucide:calendar-check/u)
  assert.match(source, /i-lucide:route/u)
  assert.match(source, /xl:grid-cols-3/u)
  assert.match(source, /sortPurchaseProductRankingByMetric/u)
  assert.match(source, /purchaseTypeOptions/u)
  assert.match(source, /PurchaseReportMetricToggle/u)
  assert.doesNotMatch(source, /from ['"]echarts/u)
  assert.doesNotMatch(source, /echarts\.init/u)
  assert.doesNotMatch(source, /#[0-9a-f]{3,6}/iu)
})

test('筛选栏包含日期范围、粒度、采购类型与采购经办人筛选', async () => {
  const source = await readFile(filterUrl, 'utf8')
  assert.match(source, /QsDateRangeFilter/u)
  assert.match(source, /aria-pressed/u)
  assert.match(source, /canSelectBuyer/u)
  assert.match(source, /FaSelect/u)
  assert.match(source, /purchaseReport\.filter\.purchaseTypeLabel/u)
  assert.match(source, /purchaseReport\.filter\.buyerLabel/u)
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
