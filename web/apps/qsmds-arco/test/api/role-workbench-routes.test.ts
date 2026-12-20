import type { RouteRecordRaw } from 'vue-router'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 验证工作台菜单按现有业务权限隔离。
import test from 'node:test'
import { createMemoryHistory, createRouter } from 'vue-router'

import { matchesAuthorization } from '../../src/composables/app/auth'
import { financeWorkbench, purchaseTransportWorkbench } from '../../src/router/modules/role.workbenches'
import {
  FINANCE_WORKBENCH_PERMISSION,
  PURCHASE_TRANSPORT_WORKBENCH_PERMISSION,
} from '../../src/router/modules/workbench-access'
import { filterAccessibleMenus } from '../../src/store/modules/app/menu.logic'

/**
 * 菜单数据里的叶子可能写相对路径（财务分组）或绝对路径（采运柜次沿用旧地址），
 * 这里按 vue-router 的解析规则还原成最终地址，避免把绝对路径拼成双前缀。
 */
function resolveMenuPath(basePath: string, routePath: string) {
  return routePath.startsWith('/') ? routePath : `${basePath.replace(/\/$/u, '')}/${routePath}`
}

test('财务和采运工作台需要准入码，组内入口再按业务权限收敛', () => {
  const menus = [financeWorkbench, purchaseTransportWorkbench]
  const visiblePaths = (permissions: string[]) => filterAccessibleMenus(
    menus,
    value => matchesAuthorization(permissions, value),
    () => true,
  ).flatMap(menu => menu.children?.filter(child => child.meta?.menu !== false).flatMap(child => child.children?.filter(leaf => leaf.meta?.menu !== false).map(leaf => resolveMenuPath(child.path!, leaf.path!)) ?? [child.path]) ?? [])

  assert.deepEqual(visiblePaths([]), [])
  // 业务码（含跨工作台共享的读取与付款码）单独不再放行任何工作台：分组门槛只认准入码。
  assert.deepEqual(visiblePaths(['sales-orders:read', 'purchase-orders:read']), [])
  assert.deepEqual(visiblePaths(['container-batches:read']), [])
  assert.deepEqual(visiblePaths(['sales-orders:payment', 'purchase-orders:payment', 'sales-receipts:read']), [])
  // 准入码只决定工作台本身，组内入口仍要各自的业务码。
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION]), [])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION]), [])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'purchase-orders:review']), ['/qs-purchase-transport/reviews'])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'purchase-orders:read']), ['/qs-purchase-transport/shipments'])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'container-batches:read']), ['/qs-purchase-transport/containers'])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'sea-express:read']), ['/qs-purchase-transport/slh-sea-express', '/qs-purchase-transport/yuji-sea-express'])
  assert.deepEqual(visiblePaths([PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'shipment-storage:read']), ['/qs-purchase-transport/storage'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'sales-receipts:read']), ['/qs-finance/realtime-payments/sales-receipts'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'packaging-costs:pay']), [])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'packaging-costs:read']), ['/qs-finance/realtime-payments/packaging-payments'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'purchase-orders:payment']), ['/qs-finance/realtime-payments/purchase-payments'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'operating-misc-expenses:read']), ['/qs-finance/realtime-payments/operating-misc-expenses'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'slh-bills:read']), ['/qs-finance/bill-reconciliation/slh-bill-management'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'slh-bills:reconcile']), ['/qs-finance/bill-reconciliation/slh-bill-reconciliation', '/qs-finance/bill-reconciliation/slh-reconciliation-issues'])
  // 发票管理：菜单只看审批那一个叶子，只读码放行不了菜单；运营侧的提交码更不该放行财务入口。
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'invoice-requests:review']), ['/qs-finance/invoices/approval'])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'invoice-requests:read']), [])
  assert.deepEqual(visiblePaths([FINANCE_WORKBENCH_PERMISSION, 'invoice-requests:create']), [])
  // 兼任两个工作台准入码时，两侧入口都可见；这是角色配置的并集语义，不是门槛失效。
  assert.deepEqual(
    visiblePaths([FINANCE_WORKBENCH_PERMISSION, PURCHASE_TRANSPORT_WORKBENCH_PERMISSION, 'sales-receipts:read', 'purchase-orders:read', 'purchase-orders:review', 'container-batches:read', 'sea-express:read']),
    [
      '/qs-finance/realtime-payments/sales-receipts',
      '/qs-purchase-transport/reviews',
      '/qs-purchase-transport/shipments',
      '/qs-purchase-transport/containers',
      '/qs-purchase-transport/slh-sea-express',
      '/qs-purchase-transport/yuji-sea-express',
    ],
  )
})

test('海运对账入口排在财务菜单最后，管理页与对账页各用独立权限', () => {
  const routes = financeWorkbench.children
  assert.deepEqual(routes.map(route => route.path), ['/qs-finance/realtime-payments', '/qs-finance/invoices', '/qs-finance/fund-accounts', '/qs-finance/sea-express', '/qs-finance/bill-reconciliation'])
  const group = routes[4]!
  assert.equal(group.name, 'qsFinanceBillReconciliation')
  assert.equal(group.meta?.title, 'workbench.billReconciliation')
  assert.equal(group.meta?.icon, 'qs-bill-reconciliation')
  assert.deepEqual(group.meta?.auth, ['slh-bills:read', 'slh-bills:reconcile'])
  assert.equal(typeof group.component, 'function')
  const leaves = group.children ?? []
  assert.deepEqual(leaves.filter(leaf => leaf.meta?.menu !== false).map(leaf => [leaf.path, leaf.name, leaf.meta?.title, leaf.meta?.icon, leaf.meta?.auth]), [
    ['slh-bill-management', 'qsFinanceBillReconciliationSlhBillManagement', 'workbench.slhBillManagement', 'qs-bill-management', 'slh-bills:read'],
    ['slh-bill-reconciliation', 'qsFinanceBillReconciliationSlhBillReconciliation', 'workbench.slhBillReconciliation', 'qs-bill-reconciliation-check', 'slh-bills:reconcile'],
    ['slh-reconciliation-issues', 'qsFinanceBillReconciliationSlhReconciliationIssues', 'workbench.slhReconciliationIssues', 'qs-bill-reconciliation-x', 'slh-bills:reconcile'],
  ])
  for (const leaf of leaves) {
    // 对账仍沿用占位页；账单管理已替换为真实页面，两者都保持叶子形状。
    assert.equal(typeof leaf.component, 'function')
    assert.notEqual(leaf.meta?.singleMenu, true)
  }
  // 有 children 的路由会被 Route Store 的 deleteMiddleRouteComponent 删掉自身组件，
  // 因此导入与详情必须是同组隐藏兄弟路由，列表页不能再挂子路由。
  assert.ok(leaves.every(leaf => leaf.children === undefined))
})

const FIVE_TUPLE = (leaf: { path?: string, name?: string, meta?: Record<string, unknown> }) => [leaf.path, leaf.name, leaf.meta?.title, leaf.meta?.icon, leaf.meta?.auth] as const

test('发票管理入口排在实收实付之后，审批与详情各用独立权限', () => {
  const routes = financeWorkbench.children
  const group = routes[1]!
  assert.equal(group.path, '/qs-finance/invoices')
  assert.equal(group.name, 'qsFinanceInvoices')
  assert.equal(group.meta?.title, 'workbench.invoiceManagement')
  assert.equal(group.meta?.icon, 'qs-invoices')
  assert.deepEqual(group.meta?.auth, ['invoice-requests:read', 'invoice-requests:review'])
  assert.equal(typeof group.component, 'function')
  const leaves = group.children ?? []
  assert.deepEqual(leaves.filter(leaf => leaf.meta?.menu !== false).map(FIVE_TUPLE), [
    ['approval', 'qsFinanceInvoicesApproval', 'workbench.invoiceApproval', 'qs-invoice-approval', 'invoice-requests:review'],
  ])
  // 审核独立页是隐藏叶子，挂回审批列表高亮；只读详情仍并入共用抽屉。
  assert.deepEqual(
    leaves.filter(leaf => leaf.meta?.menu === false).map(leaf => [leaf.path, leaf.name, leaf.meta?.title, leaf.meta?.activeMenu, leaf.meta?.auth]),
    [
      ['approval/:id', 'qsFinanceInvoicesApprovalDetail', 'workbench.invoiceApproval', '/qs-finance/invoices/approval', 'invoice-requests:review'],
    ],
  )
  assert.ok(leaves.every(leaf => leaf.children === undefined))
})

test('采运柜次按渠道分为顺联航与优集两组，组内页面继续用柜次业务权限', () => {
  const routes = purchaseTransportWorkbench.children
  assert.deepEqual(routes.filter(route => route.meta?.menu !== false).map(route => route.name), ['qsPurchaseTransportMachineViewings', 'qsPurchaseTransportReviews', 'qsPurchaseTransportShipments', 'qsPurchaseTransportSlhChannel', 'qsPurchaseTransportYujiChannel', 'qsPurchaseTransportStorage', 'qsPurchaseTransportProxyNodes', 'qsPurchaseTransportLeopardAdAccounts'])
  assert.equal(purchaseTransportWorkbench.meta?.title, 'workbench.purchaseTransport')
  const slhChannel = routes.find(route => route.name === 'qsPurchaseTransportSlhChannel')
  const yujiChannel = routes.find(route => route.name === 'qsPurchaseTransportYujiChannel')
  const storage = routes.find(route => route.name === 'qsPurchaseTransportStorage')
  const proxyNodes = routes.find(route => route.name === 'qsPurchaseTransportProxyNodes')
  const machineViewings = routes.find(route => route.name === 'qsPurchaseTransportMachineViewings')
  assert.equal(machineViewings?.meta?.auth, 'machine-viewings:read')
  assert.equal(machineViewings?.meta?.title, 'workbench.machineViewings')
  assert.equal(machineViewings?.meta?.icon, 'qs-date-time')
  assert.equal(machineViewings?.meta?.singleMenu, true)
  assert.match(String(machineViewings?.component), /workbenches\/machine-viewings\/index\.vue/u)
  assert.equal(routes[0]?.name, 'qsPurchaseTransportMachineViewings')
  assert.equal(routes[2]?.meta?.auth, 'purchase-orders:read')
  assert.equal(storage?.meta?.auth, 'shipment-storage:read')
  assert.equal(storage?.meta?.title, '寄仓管理')
  assert.match(String(storage?.component), /workbenches\/purchase-storage\/index\.vue/u)
  assert.equal(proxyNodes?.meta?.auth, 'proxy-nodes:manage')
  assert.equal(proxyNodes?.meta?.title, '静态节点')
  assert.equal(proxyNodes?.meta?.icon, 'qs-static-node')
  assert.match(String(proxyNodes?.component), /workbenches\/proxy-nodes\/index\.vue/u)
  const adAccounts = routes.find(route => route.name === 'qsPurchaseTransportLeopardAdAccounts')
  assert.equal(adAccounts?.meta?.auth, 'ad-accounts:manage')
  assert.equal(adAccounts?.meta?.title, '猎豹广告户管理')
  assert.equal(adAccounts?.meta?.icon, 'qs-ad-account')
  assert.equal(adAccounts?.meta?.singleMenu, true)
  assert.match(String(adAccounts?.component), /workbenches\/leopard-ad-accounts\/index\.vue/u)
  assert.equal(routes[1]?.meta?.auth, 'purchase-orders:review')

  // 渠道分组自身只承载菜单层级：有 component 才能让 layout 包住组内页面，
  // 分组权限取组内页面的并集，页面沿用既有绝对地址，旧书签与详情返回逻辑不受影响。
  assert.equal(slhChannel?.meta?.title, 'workbench.slhChannel')
  assert.equal(slhChannel?.meta?.icon, 'qs-container-management')
  assert.deepEqual(slhChannel?.meta?.auth, ['container-batches:read', 'sea-express:read'])
  assert.equal(typeof slhChannel?.component, 'function')
  const slhLeaves = (slhChannel?.children ?? []).filter(leaf => leaf.meta?.menu !== false)
  assert.deepEqual(slhLeaves.map(FIVE_TUPLE), [
    ['/qs-purchase-transport/containers', 'qsPurchaseTransportContainers', 'workbench.containers', 'qs-ocean-containers', 'container-batches:read'],
    ['/qs-purchase-transport/slh-sea-express', 'qsPurchaseTransportSlhSeaExpress', 'workbench.slhSeaExpress', 'qs-container-management', 'sea-express:read'],
  ])
  assert.match(String(slhLeaves[1]?.component), /workbenches\/sea-express\/index\.vue/u)
  // 详情与导入是列表的隐藏兄弟叶子，菜单不展示但仍保留原地址与原权限。
  assert.deepEqual(
    (slhChannel?.children ?? []).filter(leaf => leaf.meta?.menu === false).map(leaf => [leaf.path, leaf.name, leaf.meta?.title, leaf.meta?.activeMenu, leaf.meta?.auth]),
    [
      ['/qs-purchase-transport/containers/:id', 'qsPurchaseTransportContainerDetail', 'workbench.containerDetail', '/qs-purchase-transport/containers', 'container-batches:read'],
      ['/qs-purchase-transport/containers/:id/import', 'qsPurchaseTransportContainerImport', 'workbench.containerImport', '/qs-purchase-transport/containers', 'container-batches:update'],
    ],
  )

  assert.equal(yujiChannel?.meta?.title, 'workbench.yujiChannel')
  assert.equal(yujiChannel?.meta?.icon, 'qs-container-management')
  assert.deepEqual(yujiChannel?.meta?.auth, ['sea-express:read'])
  assert.equal(typeof yujiChannel?.component, 'function')
  const yujiLeaves = (yujiChannel?.children ?? []).filter(leaf => leaf.meta?.menu !== false)
  assert.deepEqual(yujiLeaves.map(FIVE_TUPLE), [
    ['/qs-purchase-transport/yuji-sea-express', 'qsPurchaseTransportYujiSeaExpress', 'workbench.yujiSeaExpress', 'qs-container-management', 'sea-express:read'],
  ])
  assert.match(String(yujiLeaves[0]?.component), /workbenches\/sea-express\/index\.vue/u)
  for (const group of [slhChannel, yujiChannel]) {
    for (const leaf of group?.children ?? []) {
      assert.equal(leaf.meta?.singleMenu, undefined)
    }
  }
})

test('财务分为实时收付、发票管理、账户管理、海快对账与海运对账，叶子路由保留独立权限', () => {
  assert.deepEqual(financeWorkbench.children.map(route => route.path), ['/qs-finance/realtime-payments', '/qs-finance/invoices', '/qs-finance/fund-accounts', '/qs-finance/sea-express', '/qs-finance/bill-reconciliation'])
  const routes = financeWorkbench.children.flatMap(route => route.children ?? [])
  // 海运对账分组新增挂起单可见叶子与导入/详情隐藏叶子；组内对账新增对账详情一个隐藏叶子；
  // 发票管理分组只有一个可见叶子与审核独立页隐藏叶子：只读详情仍并入共用抽屉；
  // 账户管理分组新增账户提款审批可见叶子与审批详情隐藏叶子；采购付款新增记录页隐藏叶子；
  // 实收实付新增广告充值、静态续费各自的列表与隐藏详情叶子，以及运营杂费的列表、新增与隐藏详情叶子。
  assert.equal(new Set(routes.map(route => route.name)).size, 29)
  const advertisingRecharges = routes.find(route => route.name === 'qsFinanceRealtimeAdvertisingRecharges')
  assert.equal(advertisingRecharges?.path, 'advertising-recharges')
  assert.equal(advertisingRecharges?.meta?.auth, 'advertising-recharges:read')
  assert.equal(advertisingRecharges?.meta?.icon, 'qs-advertising-recharge')
  assert.equal(advertisingRecharges?.meta?.menu, undefined)
  const advertisingRechargeDetail = routes.find(route => route.name === 'qsFinanceRealtimeAdvertisingRechargeDetail')
  assert.equal(advertisingRechargeDetail?.path, 'advertising-recharges/:id')
  assert.equal(advertisingRechargeDetail?.meta?.menu, false)
  assert.equal(advertisingRechargeDetail?.meta?.auth, 'advertising-recharges:read')
  assert.equal(advertisingRechargeDetail?.meta?.activeMenu, '/qs-finance/realtime-payments/advertising-recharges')
  const proxyNodeRenewals = routes.find(route => route.name === 'qsFinanceRealtimeProxyNodeRenewals')
  assert.equal(proxyNodeRenewals?.path, 'proxy-node-renewals')
  assert.equal(proxyNodeRenewals?.meta?.title, 'proxyNodeRenewal.financePageTitle')
  assert.equal(proxyNodeRenewals?.meta?.auth, 'proxy-node-renewals:read')
  assert.equal(proxyNodeRenewals?.meta?.icon, 'qs-static-node')
  assert.equal(proxyNodeRenewals?.meta?.menu, undefined)
  const proxyNodeRenewalDetail = routes.find(route => route.name === 'qsFinanceRealtimeProxyNodeRenewalDetail')
  assert.equal(proxyNodeRenewalDetail?.path, 'proxy-node-renewals/:id')
  assert.equal(proxyNodeRenewalDetail?.meta?.menu, false)
  assert.equal(proxyNodeRenewalDetail?.meta?.auth, 'proxy-node-renewals:read')
  assert.equal(proxyNodeRenewalDetail?.meta?.activeMenu, '/qs-finance/realtime-payments/proxy-node-renewals')
  const operatingMiscExpenses = routes.find(route => route.name === 'qsFinanceRealtimeOperatingMiscExpenses')
  assert.equal(operatingMiscExpenses?.path, 'operating-misc-expenses')
  assert.equal(operatingMiscExpenses?.meta?.title, 'operatingMisc.financePageTitle')
  assert.equal(operatingMiscExpenses?.meta?.auth, 'operating-misc-expenses:read')
  assert.equal(operatingMiscExpenses?.meta?.icon, 'qs-realtime-payments')
  assert.equal(operatingMiscExpenses?.meta?.menu, undefined)
  const operatingMiscExpenseCreate = routes.find(route => route.name === 'qsFinanceRealtimeOperatingMiscExpenseCreate')
  assert.equal(operatingMiscExpenseCreate?.path, 'operating-misc-expenses/create')
  assert.equal(operatingMiscExpenseCreate?.meta?.title, 'operatingMisc.create.title')
  assert.equal(operatingMiscExpenseCreate?.meta?.icon, 'qs-realtime-payments')
  assert.equal(operatingMiscExpenseCreate?.meta?.menu, false)
  assert.equal(operatingMiscExpenseCreate?.meta?.auth, 'operating-misc-expenses:create')
  assert.equal(operatingMiscExpenseCreate?.meta?.activeMenu, '/qs-finance/realtime-payments/operating-misc-expenses')
  assert.match(String(operatingMiscExpenseCreate?.component), /workbenches\/operating-misc-expenses\/create\.vue/u)
  const operatingMiscExpenseDetail = routes.find(route => route.name === 'qsFinanceRealtimeOperatingMiscExpenseDetail')
  assert.equal(operatingMiscExpenseDetail?.path, 'operating-misc-expenses/:id')
  assert.equal(operatingMiscExpenseDetail?.meta?.menu, false)
  assert.equal(operatingMiscExpenseDetail?.meta?.auth, 'operating-misc-expenses:read')
  assert.equal(operatingMiscExpenseDetail?.meta?.activeMenu, '/qs-finance/realtime-payments/operating-misc-expenses')
  const paymentRecords = routes.find(route => route.name === 'qsFinanceRealtimePurchasePaymentRecords')
  assert.equal(paymentRecords?.path, 'purchase-payment-records')
  assert.equal(paymentRecords?.meta?.menu, false)
  assert.equal(paymentRecords?.meta?.auth, 'purchase-orders:payment')
  assert.equal(paymentRecords?.meta?.activeMenu, '/qs-finance/realtime-payments/purchase-payments')
  const paymentDetail = routes.find(route => route.name === 'qsFinanceRealtimePurchasePayablePayment')
  assert.equal(paymentDetail?.meta?.menu, false)
  assert.equal(paymentDetail?.meta?.auth, 'purchase-orders:payment')
  const packagingPayment = routes.find(route => route.name === 'qsFinanceRealtimePackagingPayment')
  assert.equal(packagingPayment?.path, 'packaging-payments/:requestId/payment')
  assert.equal(packagingPayment?.meta?.menu, false)
  assert.equal(packagingPayment?.meta?.auth, 'packaging-costs:read')
  assert.equal(packagingPayment?.meta?.activeMenu, '/qs-finance/realtime-payments/packaging-payments')
  for (const route of routes) {
    assert.equal(typeof route.component, 'function')
    assert.equal(typeof route.meta?.auth, 'string')
    assert.notEqual(route.meta?.singleMenu, true)
  }
  const accountOnly = filterAccessibleMenus([financeWorkbench], value => matchesAuthorization([FINANCE_WORKBENCH_PERMISSION, 'fund-accounts:read'], value), () => true)
  assert.deepEqual(accountOnly[0]?.children?.map(route => route.path), ['/qs-finance/fund-accounts'])
  // 没有准入码时，即便持有页码也不显示财务工作台（分组门槛优先于组内业务码）。
  assert.deepEqual(
    filterAccessibleMenus([financeWorkbench], value => matchesAuthorization(['fund-accounts:read'], value), () => true),
    [],
  )
})

test('运营杂费新增页可解析，且不被详情参数路由吞掉', async () => {
  const withoutViews = (route: RouteRecordRaw): RouteRecordRaw => ({
    ...route,
    component: {},
    children: route.children?.map(withoutViews),
  }) as RouteRecordRaw
  const router = createRouter({
    history: createMemoryHistory(),
    routes: financeWorkbench.children.map(withoutViews),
  })
  await router.push('/qs-finance/realtime-payments/operating-misc-expenses/create')
  assert.equal(router.currentRoute.value.name, 'qsFinanceRealtimeOperatingMiscExpenseCreate')
  assert.equal(router.currentRoute.value.meta.auth, 'operating-misc-expenses:create')
  assert.equal(router.currentRoute.value.query.id, undefined)
  await router.push('/qs-finance/realtime-payments/operating-misc-expenses/expense-123')
  assert.equal(router.currentRoute.value.name, 'qsFinanceRealtimeOperatingMiscExpenseDetail')
  assert.equal(router.currentRoute.value.params.id, 'expense-123')
})

test('柜次详情可直接解析，隐藏菜单并保持对应列表高亮', async () => {
  const withoutViews = (route: RouteRecordRaw): RouteRecordRaw => ({
    ...route,
    component: {},
    children: route.children?.map(withoutViews),
  }) as RouteRecordRaw
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [...purchaseTransportWorkbench.children, ...financeWorkbench.children].map(withoutViews),
  })
  for (const [path, name, title, activeMenu, permission] of [
    ['/qs-purchase-transport/containers/container-123/import', 'qsPurchaseTransportContainerImport', 'workbench.containerImport', '/qs-purchase-transport/containers', 'container-batches:update'],
    ['/qs-purchase-transport/containers/container-123', 'qsPurchaseTransportContainerDetail', 'workbench.containerDetail', '/qs-purchase-transport/containers', 'container-batches:read'],
  ]) {
    await router.push(path)
    const route = router.currentRoute.value
    assert.equal(route.name, name)
    assert.equal(route.meta.title, title)
    assert.equal(route.meta.menu, false)
    assert.equal(route.meta.activeMenu, activeMenu)
    assert.equal(route.meta.auth, permission)
    assert.equal(route.params.id, name === 'qsPurchaseTransportContainerImport' ? 'container-123' : path.split('/').at(-1))
    assert.equal(matchesAuthorization([], route.meta.auth!), false)
  }
})
