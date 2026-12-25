import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 运营报表顶部导航契约使用 Node.js 内置 runner。
import test from 'node:test'
import { createRouterMatcher } from 'vue-router'

import { matchesAuthorization } from '../../src/composables/app/auth'
import { operationsReportWorkbench } from '../../src/router/modules/operations.report'
import { OPERATIONS_REPORT_PERMISSION } from '../../src/router/modules/workbench-access'
import { filterAccessibleMenus } from '../../src/store/modules/app/menu.logic'
import { buildRegisteredRoutes } from '../../src/store/modules/app/route.logic'

const moduleSource = readFileSync(
  new URL('../../src/router/modules/operations.report.ts', import.meta.url),
  'utf8',
)
const routesSource = readFileSync(
  new URL('../../src/router/routes.ts', import.meta.url),
  'utf8',
)

function visibleMainTitles(permissions: string[]) {
  return filterAccessibleMenus(
    [operationsReportWorkbench] as Parameters<typeof filterAccessibleMenus>[0],
    value => matchesAuthorization(permissions, value),
    () => true,
  ).map(menu => menu.meta?.title)
}

test('千树运营报表以独立准入码装配在运营工作台之后', () => {
  assert.equal(operationsReportWorkbench.meta?.title, '千树运营报表')
  assert.equal(operationsReportWorkbench.meta?.icon, 'qs-operations-report')
  assert.deepEqual(operationsReportWorkbench.meta?.auth, [OPERATIONS_REPORT_PERMISSION])

  const [page, salesReport, purchaseReport, shipmentReport, orderProfitReport, dailyOperationsReport] = operationsReportWorkbench.children ?? []
  assert.equal(page.path, '/qs-operations-report/personal-home')
  assert.equal(page.name, 'qsOperationsReportPersonalHome')
  assert.equal(page.meta?.title, '个人首页')
  assert.equal(page.meta?.icon, 'qs-personal-home')
  assert.deepEqual(page.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  // 叶子必须由 singleMenu 包进 Layout；否则页面会脱离顶部导航、侧边栏与标签栏全屏渲染。
  assert.equal(page.meta?.singleMenu, true)
  assert.equal(typeof page.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/personal-home\/index\.vue/u)

  assert.equal(salesReport.path, '/qs-operations-report/sales-report')
  assert.equal(salesReport.name, 'qsOperationsReportSalesReport')
  assert.equal(salesReport.meta?.title, '销售报表')
  assert.equal(salesReport.meta?.icon, 'qs-sales-report')
  assert.deepEqual(salesReport.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  assert.equal(salesReport.meta?.singleMenu, true)
  assert.equal(typeof salesReport.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/sales-report\/index\.vue/u)

  assert.equal(purchaseReport.path, '/qs-operations-report/purchase-report')
  assert.equal(purchaseReport.name, 'qsOperationsReportPurchaseReport')
  assert.equal(purchaseReport.meta?.title, '采购报表')
  assert.equal(purchaseReport.meta?.icon, 'qs-purchase-report')
  assert.deepEqual(purchaseReport.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  assert.equal(purchaseReport.meta?.singleMenu, true)
  assert.equal(typeof purchaseReport.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/purchase-report\/index\.vue/u)

  assert.equal(shipmentReport.path, '/qs-operations-report/shipment-report')
  assert.equal(shipmentReport.name, 'qsOperationsReportShipmentReport')
  assert.equal(shipmentReport.meta?.title, '货件仓运报表')
  assert.equal(shipmentReport.meta?.icon, 'qs-shipment-report')
  assert.deepEqual(shipmentReport.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  assert.equal(shipmentReport.meta?.singleMenu, true)
  assert.equal(typeof shipmentReport.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/shipment-report\/index\.vue/u)

  assert.equal(orderProfitReport.path, '/qs-operations-report/order-profit-report')
  assert.equal(orderProfitReport.name, 'qsOperationsReportOrderProfitReport')
  assert.equal(orderProfitReport.meta?.title, '订单利润报表')
  assert.equal(orderProfitReport.meta?.icon, 'qs-order-profit-report')
  assert.deepEqual(orderProfitReport.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  assert.equal(orderProfitReport.meta?.singleMenu, true)
  assert.equal(typeof orderProfitReport.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/order-profit-report\/index\.vue/u)

  assert.equal(dailyOperationsReport.path, '/qs-operations-report/daily-operations-report')
  assert.equal(dailyOperationsReport.name, 'qsOperationsReportDailyOperationsReport')
  assert.equal(dailyOperationsReport.meta?.title, '日常运营报表')
  assert.equal(dailyOperationsReport.meta?.icon, 'qs-daily-operations-report')
  assert.deepEqual(dailyOperationsReport.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  assert.equal(dailyOperationsReport.meta?.singleMenu, true)
  assert.equal(typeof dailyOperationsReport.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/daily-operations-report\/index\.vue/u)

  // 运营工作台保持最左，报表分组件紧随其后，财务工作台再往后。
  assert.match(
    routesSource,
    /import \{ operationsReportWorkbench \} from '\.\/modules\/operations\.report'/u,
  )
  const asyncRoutesSource = routesSource.slice(routesSource.indexOf('const asyncRoutes'))
  const operationsIndex = asyncRoutesSource.indexOf('...OperationsWorkbenchRoutes')
  const reportIndex = asyncRoutesSource.indexOf('operationsReportWorkbench,')
  const financeIndex = asyncRoutesSource.indexOf('financeWorkbench,')
  assert.ok(operationsIndex > 0 && operationsIndex < reportIndex)
  assert.ok(reportIndex < financeIndex)
})

test('只有运营报表准入码放行菜单，业务读码不再代替准入码', () => {
  assert.deepEqual(visibleMainTitles([OPERATIONS_REPORT_PERMISSION]), ['千树运营报表'])
  assert.deepEqual(visibleMainTitles([]), [])
  assert.deepEqual(visibleMainTitles(['sales-performance:read', 'sales-orders:read']), [])
  assert.deepEqual(visibleMainTitles(['workbench:operations', 'workbench:finance', 'workbench:purchase-transport']), [])
  assert.deepEqual(
    visibleMainTitles([OPERATIONS_REPORT_PERMISSION, 'workbench:operations']),
    ['千树运营报表'],
  )
})

test('个人首页与销售报表直接 URL 只对持有运营报表准入码的身份开放', () => {
  const matcher = createRouterMatcher(
    buildRegisteredRoutes(
      [operationsReportWorkbench] as Parameters<typeof buildRegisteredRoutes>[0],
    ),
    {},
  )
  const canEnter = (permissions: string[], path: string) => {
    const matched = matcher.resolve(
      { path },
      undefined!,
    )?.matched ?? []
    assert.ok(matched.length > 0, `路由未注册：${path}`)
    return matched.every(record => matchesAuthorization(permissions, record.meta?.auth ?? ''))
  }

  for (const path of ['/qs-operations-report/personal-home', '/qs-operations-report/sales-report', '/qs-operations-report/purchase-report', '/qs-operations-report/shipment-report', '/qs-operations-report/order-profit-report', '/qs-operations-report/daily-operations-report']) {
    assert.equal(canEnter([OPERATIONS_REPORT_PERMISSION], path), true, `${path} 应对准入码开放`)
    assert.equal(canEnter([], path), false, `${path} 不应匿名开放`)
    assert.equal(canEnter(['sales-performance:read', 'sales-orders:read'], path), false, `${path} 不应由业务读码开放`)
    assert.equal(canEnter(['workbench:operations', 'workbench:finance'], path), false, `${path} 不应由其他工作台准入码开放`)
  }
})

test('货件仓运报表页面使用正式报表实现并允许采购读或付款权限访问', () => {
  const pageSource = readFileSync(
    new URL('../../src/views/operations-report/shipment-report/index.vue', import.meta.url),
    'utf8',
  )
  assert.match(pageSource, /defineOptions\(\{ name: 'OperationsReportShipmentReport' \}\)/u)
  assert.doesNotMatch(pageSource, /<FaPageMain/u)
  assert.match(pageSource, /QsChart/u)
  assert.match(pageSource, /purchase-orders:read/u)
  assert.match(pageSource, /purchase-orders:payment/u)
  assert.doesNotMatch(pageSource, /workbench\.pending/u)
})

test('销售报表页面使用正式报表实现', () => {
  const pageSource = readFileSync(
    new URL('../../src/views/operations-report/sales-report/index.vue', import.meta.url),
    'utf8',
  )
  assert.match(pageSource, /defineOptions\(\{ name: 'OperationsReportSalesReport' \}\)/u)
  assert.doesNotMatch(pageSource, /<FaPageMain/u)
  assert.match(pageSource, /QsChart/u)
  assert.doesNotMatch(pageSource, /workbench\.pending/u)
})

test('采购报表页面使用正式报表实现并允许采购读或付款权限访问', () => {
  const pageSource = readFileSync(
    new URL('../../src/views/operations-report/purchase-report/index.vue', import.meta.url),
    'utf8',
  )
  assert.match(pageSource, /defineOptions\(\{ name: 'OperationsReportPurchaseReport' \}\)/u)
  assert.doesNotMatch(pageSource, /<FaPageMain/u)
  assert.match(pageSource, /QsChart/u)
  assert.match(pageSource, /purchase-orders:read/u)
  assert.match(pageSource, /purchase-orders:payment/u)
  assert.doesNotMatch(pageSource, /workbench\.pending/u)
})

test('日常运营报表页面使用正式报表实现并声明本人口径读取权限', () => {
  const pageSource = readFileSync(
    new URL('../../src/views/operations-report/daily-operations-report/index.vue', import.meta.url),
    'utf8',
  )
  assert.match(pageSource, /defineOptions\(\{ name: 'OperationsReportDailyOperationsReport' \}\)/u)
  assert.doesNotMatch(pageSource, /<FaPageMain/u)
  assert.match(pageSource, /operating-misc-expenses:read-self/u)
  assert.match(pageSource, /dailyOperationsReportsApi\.overview/u)
  assert.match(pageSource, /dailyOperationsReportsApi\.issuerOptions/u)
  assert.doesNotMatch(pageSource, /workbench\.pending/u)
})
