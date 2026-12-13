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

  const [page] = operationsReportWorkbench.children ?? []
  assert.equal(page.path, '/qs-operations-report/personal-home')
  assert.equal(page.name, 'qsOperationsReportPersonalHome')
  assert.equal(page.meta?.title, '个人首页')
  assert.equal(page.meta?.icon, 'qs-operations-report')
  assert.deepEqual(page.meta?.auth, OPERATIONS_REPORT_PERMISSION)
  // 叶子必须由 singleMenu 包进 Layout；否则页面会脱离顶部导航、侧边栏与标签栏全屏渲染。
  assert.equal(page.meta?.singleMenu, true)
  assert.equal(typeof page.component, 'function')
  assert.match(moduleSource, /@\/views\/operations-report\/personal-home\/index\.vue/u)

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

test('个人首页直接 URL 只对持有运营报表准入码的身份开放', () => {
  const matcher = createRouterMatcher(
    buildRegisteredRoutes(
      [operationsReportWorkbench] as Parameters<typeof buildRegisteredRoutes>[0],
    ),
    {},
  )
  const canEnter = (permissions: string[]) => {
    const matched = matcher.resolve(
      { path: '/qs-operations-report/personal-home' },
      undefined!,
    )?.matched ?? []
    assert.ok(matched.length > 0)
    return matched.every(record => matchesAuthorization(permissions, record.meta?.auth ?? ''))
  }

  assert.equal(canEnter([OPERATIONS_REPORT_PERMISSION]), true)
  assert.equal(canEnter([]), false)
  assert.equal(canEnter(['sales-performance:read', 'sales-orders:read']), false)
  assert.equal(canEnter(['workbench:operations', 'workbench:finance']), false)
})
