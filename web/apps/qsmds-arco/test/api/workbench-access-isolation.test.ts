import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 工作台准入契约使用 Node.js 内置 runner。
import test from 'node:test'
import { createRouterMatcher } from 'vue-router'

import { matchesAuthorization } from '../../src/composables/app/auth'
import UserRoles from '../../src/router/modules/admin.user-roles'
import ApplicationSettings from '../../src/router/modules/application.settings'
import BasicData from '../../src/router/modules/basic.data'
import { operationsReportWorkbench } from '../../src/router/modules/operations.report'
import operationsWorkbenchRoutes from '../../src/router/modules/operations.workbench'
import ProductManagement from '../../src/router/modules/product.management'
import { financeWorkbench, purchaseTransportWorkbench } from '../../src/router/modules/role.workbenches'
import SupplierPaymentProfiles from '../../src/router/modules/supplier.payment.profiles'
import SystemAudit from '../../src/router/modules/system.audit'
import {
  ADMIN_WORKBENCH_PERMISSION,
  FINANCE_WORKBENCH_PERMISSION,
  OPERATIONS_REPORT_PERMISSION,
  OPERATIONS_WORKBENCH_PERMISSION,
  PURCHASE_TRANSPORT_WORKBENCH_PERMISSION,
  SYSTEM_MANAGEMENT_PERMISSION,
} from '../../src/router/modules/workbench-access'
import { filterAccessibleMenus } from '../../src/store/modules/app/menu.logic'
import { buildRegisteredRoutes } from '../../src/store/modules/app/route.logic'

const routesSource = readFileSync(
  new URL('../../src/router/routes.ts', import.meta.url),
  'utf8',
)
const workbenchesSource = readFileSync(
  new URL('../../src/router/modules/role.workbenches.ts', import.meta.url),
  'utf8',
)

/**
 * 与 routes.ts 的 asyncRoutes 同形：运营、管理员与系统管理分组在 routes.ts 内联装配，
 * 这里用同一份子路由数组与同一个准入常量复刻，并由「routes.ts 装配」用例锁住源码。
 */
const operationsWorkbench = {
  meta: {
    title: '千树运营工作台',
    auth: [OPERATIONS_WORKBENCH_PERMISSION],
  },
  children: [...operationsWorkbenchRoutes],
}
const adminWorkbench = {
  meta: {
    title: '管理员工作台',
    auth: [ADMIN_WORKBENCH_PERMISSION],
  },
  children: [BasicData, ProductManagement, UserRoles, SupplierPaymentProfiles],
}
const systemManagement = {
  meta: {
    title: '系统管理',
    auth: [SYSTEM_MANAGEMENT_PERMISSION],
  },
  children: [SystemAudit, ApplicationSettings],
}

const routesRaw = [
  operationsWorkbench,
  operationsReportWorkbench,
  financeWorkbench,
  purchaseTransportWorkbench,
  adminWorkbench,
  systemManagement,
]

const rolePermissions: Record<string, string[]> = {
  operations_staff: [
    'exchange-rates:read',
    'fund-accounts:read-self',
    'fund-withdrawals:create',
    'invoice-requests:cancel',
    'invoice-requests:create',
    'invoice-requests:read',
    'machine-viewings:create',
    'machine-viewings:read',
    'packaging-costs:create',
    'purchase-orders:create',
    'purchase-orders:document',
    'purchase-orders:payment',
    'purchase-orders:read',
    'purchase-orders:update',
    'sales-orders:create',
    'sales-orders:document',
    'sales-orders:payment',
    'sales-orders:read',
    'sales-orders:update',
    'sales-receipts:void',
    'sea-express:dispatch',
    'sea-express:read',
    'sea-express:void',
    'shipment-storage:read',
    OPERATIONS_WORKBENCH_PERMISSION,
    OPERATIONS_REPORT_PERMISSION,
  ],
  finance_staff: [
    'exchange-rates:read',
    'fund-accounts:create',
    'fund-accounts:manual-adjust',
    'fund-accounts:read',
    'fund-accounts:update-share-rate',
    'fund-business-sources:manage',
    'fund-posting-types:manage',
    'fund-transactions:reverse',
    'fund-withdrawals:review',
    'invoice-requests:cancel',
    'invoice-requests:document',
    'invoice-requests:read',
    'invoice-requests:read-all',
    'invoice-requests:return',
    'invoice-requests:review',
    'invoice-requests:settle',
    'packaging-costs:pay',
    'packaging-costs:read',
    'purchase-orders:payment',
    'sales-receipts:read',
    'sales-receipts:review',
    'sales-receipts:void',
    'sea-express:read',
    'sea-express:reconcile',
    'sea-express:settle',
    'sea-express:settle-reverse',
    'slh-bills:create',
    'slh-bills:read',
    'slh-bills:reconcile',
    'slh-reconciliation:adjust-sales-amount',
    'slh-reconciliation:fix-loading-item',
    FINANCE_WORKBENCH_PERMISSION,
    OPERATIONS_REPORT_PERMISSION,
  ],
  purchasing_staff: [
    'container-batches:create',
    'container-batches:read',
    'container-batches:update',
    'machine-viewings:read',
    'purchase-orders:read',
    'purchase-orders:review',
    'purchase-orders:update',
    'sales-orders:read',
    'sea-express:dispatch',
    'sea-express:read',
    'sea-express:void',
    'shipment-storage:claim',
    'shipment-storage:read',
    'shipment-storage:relocate',
    PURCHASE_TRANSPORT_WORKBENCH_PERMISSION,
    OPERATIONS_REPORT_PERMISSION,
  ],
}

function visibleMainRouteTitles(permissions: string[]) {
  return filterAccessibleMenus(
    routesRaw as Parameters<typeof filterAccessibleMenus>[0],
    value => matchesAuthorization(permissions, value),
    () => true,
  ).map(menu => menu.meta?.title)
}

const registeredMatcher = createRouterMatcher(
  buildRegisteredRoutes(routesRaw as Parameters<typeof buildRegisteredRoutes>[0]),
  {},
)
function canEnter(permissions: string[], path: string) {
  const matched = registeredMatcher.resolve({ path }, undefined!)?.matched ?? []
  assert.ok(matched.length > 0, `路由未注册：${path}`)
  return matched.every(record => matchesAuthorization(permissions, record.meta?.auth ?? ''))
}

test('三个角色只看到自己工作台与运营报表，业务码本身不再放行其它工作台', () => {
  assert.deepEqual(visibleMainRouteTitles(rolePermissions.operations_staff), ['千树运营工作台', '千树运营报表'])
  assert.deepEqual(visibleMainRouteTitles(rolePermissions.finance_staff), ['千树运营报表', 'workbench.finance'])
  assert.deepEqual(visibleMainRouteTitles(rolePermissions.purchasing_staff), ['千树运营报表', 'workbench.purchaseTransport'])

  // 运营报表是独立准入码：三个业务角色都能进入个人首页与报表页，但业务读码本身不放行。
  for (const [label, permissions] of [
    ['运营', rolePermissions.operations_staff],
    ['财务', rolePermissions.finance_staff],
    ['采运', rolePermissions.purchasing_staff],
  ] as const) {
    for (const path of ['/qs-operations-report/personal-home', '/qs-operations-report/sales-report', '/qs-operations-report/purchase-report', '/qs-operations-report/shipment-report']) {
      assert.equal(canEnter(permissions, path), true, `${label}角色应能进入 ${path}`)
    }
  }
  for (const path of ['/qs-operations-report/personal-home', '/qs-operations-report/sales-report', '/qs-operations-report/purchase-report', '/qs-operations-report/shipment-report']) {
    assert.equal(canEnter(['sales-performance:read', 'sales-orders:read'], path), false)
  }

  // 准入码是唯一的分组门槛：只有业务码（含跨工作台共享的采购付款/读取）不得看到任何工作台。
  assert.deepEqual(visibleMainRouteTitles(['purchase-orders:read', 'purchase-orders:payment', 'sales-receipts:void']), [])
  assert.deepEqual(visibleMainRouteTitles([]), [])
})

test('直接 URL 准入与菜单一致：跨工作台路径全部被拦截，自己工作台（含隐藏页）可进入', () => {
  const operationsStaff = rolePermissions.operations_staff
  const financeStaff = rolePermissions.finance_staff
  const purchasingStaff = rolePermissions.purchasing_staff

  for (const path of [
    '/qs-finance/realtime-payments/purchase-payments',
    '/qs-finance/realtime-payments/purchase-payments/batch',
    '/qs-finance/bill-reconciliation/slh-bill-management',
    '/qs-finance/fund-accounts/list',
    '/qs-finance/fund-accounts/withdrawal-approvals',
    '/qs-finance/fund-accounts/withdrawal-approvals/6f2d0f7a-21c4-4b68-8c82-9a5fe2ac4cf5',
    '/qs-purchase-transport/reviews',
    '/qs-purchase-transport/containers',
    '/qs-purchase-transport/containers/container-1/import',
    '/qs-purchase-transport/slh-sea-express',
    '/qs-purchase-transport/yuji-sea-express',
    '/qs-purchase-transport/storage',
    '/qs-purchase-transport/machine-viewings',
    '/qs-finance/invoices/approval',
    '/system/audit',
    '/system/application-settings',
  ]) {
    assert.equal(canEnter(operationsStaff, path), false, `运营角色不应进入 ${path}`)
  }
  for (const path of [
    '/qs-operations/sales/pending-sales-orders',
    '/qs-operations/sales/sales-orders/create',
    '/qs-operations/purchase/purchase-orders/create',
    '/qs-operations/warehouse-transport/ocean-containers',
    '/qs-operations/warehouse-transport/ocean-containers/all',
    '/qs-operations/warehouse-transport/goods-storage',
    '/qs-operations/invoices/create',
    '/qs-operations/invoices/records',
    '/qs-operations/machine-viewings',
    '/qs-operations/personal-finance/fund-accounts',
    '/qs-operations/personal-finance/withdrawals',
  ]) {
    assert.equal(canEnter(operationsStaff, path), true, `运营角色应能进入 ${path}`)
  }

  for (const path of [
    '/qs-operations/sales/pending-sales-orders',
    '/qs-operations/sales/sales-orders/create',
    '/qs-operations/purchase/purchase-orders',
    '/qs-operations/warehouse-transport/ocean-containers',
    '/qs-operations/warehouse-transport/ocean-containers/all',
    '/qs-operations/invoices/create',
    '/qs-operations/invoices/records',
    '/qs-operations/machine-viewings',
    '/qs-operations/personal-finance/fund-accounts',
    '/qs-operations/personal-finance/withdrawals',
    '/qs-purchase-transport/containers',
    '/qs-purchase-transport/slh-sea-express',
    '/qs-purchase-transport/yuji-sea-express',
    '/system/audit',
    '/system/application-settings',
  ]) {
    assert.equal(canEnter(financeStaff, path), false, `财务角色不应进入 ${path}`)
  }
  for (const path of [
    '/qs-finance/realtime-payments/sales-receipts',
    '/qs-finance/realtime-payments/purchase-payments/batch',
    '/qs-finance/realtime-payments/purchase-payment-records',
    '/qs-finance/bill-reconciliation/slh-bill-management/import',
    '/qs-finance/fund-accounts/transactions',
    '/qs-finance/fund-accounts/withdrawal-approvals',
    '/qs-finance/fund-accounts/withdrawal-approvals/6f2d0f7a-21c4-4b68-8c82-9a5fe2ac4cf5',
    '/qs-finance/invoices/approval',
  ]) {
    assert.equal(canEnter(financeStaff, path), true, `财务角色应能进入 ${path}`)
  }

  for (const path of [
    '/qs-operations/sales/pending-sales-orders',
    '/qs-operations/purchase/purchase-orders',
    '/qs-operations/warehouse-transport/warehouse-arrivals',
    '/qs-operations/warehouse-transport/ocean-containers',
    '/qs-operations/warehouse-transport/ocean-containers/all',
    '/qs-operations/warehouse-transport/goods-storage',
    '/qs-operations/invoices/create',
    '/qs-operations/invoices/records',
    '/qs-operations/machine-viewings',
    '/qs-operations/personal-finance/fund-accounts',
    '/qs-operations/personal-finance/withdrawals',
    '/qs-finance/realtime-payments/purchase-payments',
    '/qs-finance/fund-accounts/withdrawal-approvals',
    '/qs-finance/fund-accounts/withdrawal-approvals/6f2d0f7a-21c4-4b68-8c82-9a5fe2ac4cf5',
    '/qs-finance/invoices/approval',
    '/system/audit',
    '/system/application-settings',
  ]) {
    assert.equal(canEnter(purchasingStaff, path), false, `采运角色不应进入 ${path}`)
  }
  for (const path of [
    '/qs-purchase-transport/reviews',
    '/qs-purchase-transport/shipments',
    '/qs-purchase-transport/storage',
    '/qs-purchase-transport/containers',
    '/qs-purchase-transport/containers/container-1',
    '/qs-purchase-transport/containers/container-1/import',
    '/qs-purchase-transport/slh-sea-express',
    '/qs-purchase-transport/yuji-sea-express',
    '/qs-purchase-transport/machine-viewings',
  ]) {
    assert.equal(canEnter(purchasingStaff, path), true, `采运角色应能进入 ${path}`)
  }
})

test('系统管理只对管理员权限（audit:read，系统专用）开放', () => {
  assert.equal(matchesAuthorization(rolePermissions.operations_staff, SYSTEM_MANAGEMENT_PERMISSION), false)
  assert.equal(matchesAuthorization(rolePermissions.finance_staff, SYSTEM_MANAGEMENT_PERMISSION), false)
  assert.equal(matchesAuthorization(rolePermissions.purchasing_staff, SYSTEM_MANAGEMENT_PERMISSION), false)

  const adminPermissions = ['users:read', 'roles:read', 'audit:read']
  assert.deepEqual(
    filterAccessibleMenus(
      [systemManagement] as unknown as Parameters<typeof filterAccessibleMenus>[0],
      value => matchesAuthorization(adminPermissions, value),
      () => true,
    ).map(menu => menu.meta?.title),
    ['系统管理'],
  )
  assert.equal(canEnter(adminPermissions, '/system/audit'), true)
  assert.equal(canEnter(adminPermissions, '/system/application-settings'), true)
  assert.equal(canEnter([], '/system/application-settings'), false)
})

test('管理员工作台只对管理员准入码开放，业务读码不再放行', () => {
  // 历史缺陷：管理员工作台曾用四个子模块读取权限的并集做门槛，任何业务角色
  // 一旦获得其中一条（例如运营/财务的 exchange-rates:read）就会看到并进入该工作台。
  for (const permissions of [
    rolePermissions.operations_staff,
    rolePermissions.finance_staff,
    rolePermissions.purchasing_staff,
    ['exchange-rates:read'],
    ['regions:read', 'products:read', 'users:read', 'supplier-payment-profiles:read'],
    [],
  ]) {
    assert.deepEqual(
      visibleMainRouteTitles(permissions).includes('管理员工作台'),
      false,
      `业务码不得放行管理员工作台：${permissions.join(',') || '无权限'}`,
    )
  }
  // 准入码是必要条件而不是充分条件：只持有它时四个子模块都不可见，主导航不显示；
  // 与任一子模块读取码组合后才同时出现工作台与对应模块。
  assert.deepEqual(visibleMainRouteTitles([ADMIN_WORKBENCH_PERMISSION]), [])
  assert.deepEqual(
    visibleMainRouteTitles([ADMIN_WORKBENCH_PERMISSION, 'regions:read']),
    ['管理员工作台'],
  )
  assert.deepEqual(
    visibleMainRouteTitles([ADMIN_WORKBENCH_PERMISSION, 'users:read']),
    ['管理员工作台'],
  )
  assert.deepEqual(visibleMainRouteTitles(['regions:read']), [])

  // 准入码只决定工作台本身，具体页面仍要各自的业务码。
  for (const path of [
    '/admin/basic-data/currencies',
    '/admin/basic-data/exchange-rates',
    '/admin/products/list',
    '/admin/users',
  ]) {
    assert.equal(canEnter([ADMIN_WORKBENCH_PERMISSION], path), false, `仅有准入码不得进入 ${path}`)
  }
  for (const path of [
    '/admin/basic-data/currencies',
    '/admin/basic-data/exchange-rates',
    '/admin/products/list',
    '/admin/users',
  ]) {
    for (const [label, permissions] of [
      ['运营', rolePermissions.operations_staff],
      ['财务', rolePermissions.finance_staff],
      ['采运', rolePermissions.purchasing_staff],
    ] as const) {
      assert.equal(canEnter(permissions, path), false, `${label}角色不应进入 ${path}`)
    }
  }
  assert.equal(
    canEnter([ADMIN_WORKBENCH_PERMISSION, 'exchange-rates:read'], '/admin/basic-data/exchange-rates'),
    true,
  )
  assert.equal(
    canEnter([ADMIN_WORKBENCH_PERMISSION, 'currencies:read'], '/admin/basic-data/currencies'),
    true,
  )
})

test('routes.ts 与 role.workbenches.ts 按准入常量装配分组门槛', () => {
  assert.match(routesSource, /from '\.\/modules\/workbench-access'/u)
  assert.match(
    routesSource,
    /title: '千树运营工作台'[\s\S]{0,200}?auth: \[OPERATIONS_WORKBENCH_PERMISSION\]/u,
  )
  assert.match(
    routesSource,
    /title: '系统管理'[\s\S]{0,200}?auth: \[SYSTEM_MANAGEMENT_PERMISSION\]/u,
  )
  assert.match(
    routesSource,
    /title: '管理员工作台'[\s\S]{0,200}?auth: \[ADMIN_WORKBENCH_PERMISSION\]/u,
  )
  // 并集门槛已退役：五个主导航分组都只声明独立准入码，业务码不再参与工作台准入。
  assert.doesNotMatch(routesSource, /ADMIN_WORKBENCH_PERMISSIONS/u)
  assert.match(
    workbenchesSource,
    /auth: \[FINANCE_WORKBENCH_PERMISSION\]/u,
  )
  assert.match(
    workbenchesSource,
    /auth: \[PURCHASE_TRANSPORT_WORKBENCH_PERMISSION\]/u,
  )
})
