import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 运营个人财务与财务提款审批入口契约使用 Node.js 内置 runner。
import test from 'node:test'
import { createRouterMatcher } from 'vue-router'

import { matchesAuthorization } from '../../src/composables/app/auth'
import fundAccountManagementRoutes from '../../src/router/modules/fund-account.management'
import operationsWorkbenchRoutes from '../../src/router/modules/operations.workbench'
import { financeWorkbench } from '../../src/router/modules/role.workbenches'
import {
  FINANCE_WORKBENCH_PERMISSION,
  OPERATIONS_WORKBENCH_PERMISSION,
} from '../../src/router/modules/workbench-access'
import { filterAccessibleMenus } from '../../src/store/modules/app/menu.logic'
import { buildRegisteredRoutes } from '../../src/store/modules/app/route.logic'

/** 与 seed 数据集一致的内置角色权限集合（只保留断言用到的部分）。 */
const operationsStaff = [
  'fund-accounts:read-self',
  'fund-withdrawals:create',
  OPERATIONS_WORKBENCH_PERMISSION,
]
const financeStaff = [
  'fund-accounts:read',
  'fund-withdrawals:review',
  FINANCE_WORKBENCH_PERMISSION,
]

const personalFinanceGroup = operationsWorkbenchRoutes.find(
  route => route.name === 'qsOperationsPersonalFinance',
)

const registeredMatcher = createRouterMatcher(
  buildRegisteredRoutes([
    {
      meta: { title: '千树运营工作台', auth: [OPERATIONS_WORKBENCH_PERMISSION] },
      children: [...operationsWorkbenchRoutes],
    },
    financeWorkbench,
  ] as Parameters<typeof buildRegisteredRoutes>[0]),
  {},
)

function canEnter(permissions: string[], path: string) {
  const matched = registeredMatcher.resolve({ path }, undefined!)?.matched ?? []
  assert.ok(matched.length > 0, `路由未注册：${path}`)
  return matched.every(record => matchesAuthorization(permissions, record.meta?.auth ?? ''))
}

function visibleLeafPaths(group: unknown, permissions: string[]) {
  // 菜单过滤只按权限裁剪，隐藏叶子（meta.menu === false）由菜单装配阶段剔除，这里同口径过滤。
  return (filterAccessibleMenus(
    [group] as Parameters<typeof filterAccessibleMenus>[0],
    value => matchesAuthorization(permissions, value),
    () => true,
  )[0]?.children ?? [])
    .filter(leaf => leaf.meta?.menu !== false)
    .map(leaf => leaf.path)
}

test('运营工作台新增个人财务分组，两个叶子各用独立权限', () => {
  assert.equal(personalFinanceGroup?.path, '/qs-operations/personal-finance')
  assert.equal(personalFinanceGroup?.meta?.title, '个人财务')
  assert.equal(personalFinanceGroup?.meta?.icon, 'qs-personal-finance')
  // 分组的任何一条 auth 都只用于菜单过滤：组内叶子业务码的并集。
  assert.deepEqual(personalFinanceGroup?.meta?.auth, [
    'fund-accounts:read-self',
    'fund-withdrawals:create',
  ])
  assert.equal(typeof personalFinanceGroup?.component, 'function')
  // 两个叶子各自独立授权，分组不声明 redirect：显式重定向会把只持有其中一个码的
  // 角色送到无权限页面，交给 Route Store 的既有回退（进入第一个有权限的子路由）。
  assert.equal(personalFinanceGroup?.redirect, undefined)
  assert.deepEqual(
    personalFinanceGroup?.children?.map(route => ({
      auth: route.meta?.auth,
      icon: route.meta?.icon,
      name: route.name,
      path: route.path,
      title: route.meta?.title,
    })),
    [
      {
        auth: 'fund-accounts:read-self',
        icon: 'qs-fund-account-list',
        name: 'qsOperationsPersonalFinanceFundAccounts',
        path: 'fund-accounts',
        title: '资金账户',
      },
      {
        auth: 'fund-withdrawals:create',
        icon: 'qs-fund-withdrawal',
        name: 'qsOperationsPersonalFinanceWithdrawals',
        path: 'withdrawals',
        title: '提款申请',
      },
    ],
  )
  const [fundAccounts, withdrawals] = personalFinanceGroup?.children ?? []
  assert.match(String(fundAccounts?.component), /operations\/personal-finance\/fund-accounts\/index\.vue/u)
  assert.match(String(withdrawals?.component), /operations\/personal-finance\/withdrawals\/index\.vue/u)
  assert.ok(
    operationsWorkbenchRoutes.at(-2) === personalFinanceGroup,
    '个人财务分组之后只剩网络与广告分组',
  )
  assert.equal(operationsWorkbenchRoutes.at(-1)?.name, 'qsOperationsNetworkAds')
})

test('运营工作台网络与广告分组：静态代理、猎豹广告户、广告户充值各自独立授权', () => {
  const networkAdsGroup = operationsWorkbenchRoutes.find(
    route => route.name === 'qsOperationsNetworkAds',
  )
  assert.equal(networkAdsGroup?.path, '/qs-operations/network-ads')
  assert.equal(networkAdsGroup?.meta?.title, '网络与广告')
  assert.equal(networkAdsGroup?.meta?.icon, 'qs-network-ads')
  assert.deepEqual(networkAdsGroup?.meta?.auth, [
    'proxy-nodes:read',
    'ad-accounts:read',
    'advertising-recharges:read-self',
    'proxy-node-renewals:read-self',
  ])
  // 三个叶子权限互不覆盖，分组不设固定 redirect，交给 Route Store 回退。
  assert.equal(networkAdsGroup?.redirect, undefined)
  assert.deepEqual(
    networkAdsGroup?.children?.map(route => ({
      auth: route.meta?.auth,
      icon: route.meta?.icon,
      name: route.name,
      path: route.path,
      title: route.meta?.title,
    })),
    [
      {
        auth: 'proxy-nodes:read',
        icon: 'qs-static-node',
        name: 'qsOperationsNetworkAdsStaticNodes',
        path: 'static-nodes',
        title: '静态代理',
      },
      {
        auth: 'proxy-node-renewals:read-self',
        icon: 'qs-static-node',
        name: 'qsOperationsNetworkAdsProxyNodeRenewals',
        path: 'proxy-node-renewals',
        title: '静态续费',
      },
      {
        auth: 'ad-accounts:read',
        icon: 'qs-ad-account',
        name: 'qsOperationsNetworkAdsLeopardAdAccounts',
        path: 'leopard-ad-accounts',
        title: '猎豹广告户',
      },
      {
        auth: 'advertising-recharges:read-self',
        icon: 'qs-advertising-recharge',
        name: 'qsOperationsNetworkAdsAdvertisingRecharges',
        path: 'advertising-recharges',
        title: '广告户充值',
      },
    ],
  )
  assert.match(String(networkAdsGroup?.children?.[0]?.component), /views\/operations\/network-ads\/static-nodes\/index\.vue/u)
  assert.match(String(networkAdsGroup?.children?.[1]?.component), /workbenches\/network-ads\/proxy-node-renewals\/index\.vue/u)
  assert.match(String(networkAdsGroup?.children?.[2]?.component), /views\/operations\/network-ads\/leopard-ad-accounts\/index\.vue/u)
  assert.match(String(networkAdsGroup?.children?.[3]?.component), /workbenches\/network-ads\/advertising-recharges\/index\.vue/u)

  assert.deepEqual(
    visibleLeafPaths(networkAdsGroup, [OPERATIONS_WORKBENCH_PERMISSION, 'advertising-recharges:read-self']),
    ['advertising-recharges'],
  )
  assert.deepEqual(
    visibleLeafPaths(networkAdsGroup, [OPERATIONS_WORKBENCH_PERMISSION, 'proxy-nodes:read']),
    ['static-nodes'],
  )
  assert.deepEqual(
    visibleLeafPaths(networkAdsGroup, [OPERATIONS_WORKBENCH_PERMISSION, 'ad-accounts:read']),
    ['leopard-ad-accounts'],
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'advertising-recharges:read-self'], '/qs-operations/network-ads/advertising-recharges'),
    true,
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'proxy-nodes:read'], '/qs-operations/network-ads/static-nodes'),
    true,
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'ad-accounts:read'], '/qs-operations/network-ads/leopard-ad-accounts'),
    true,
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'proxy-nodes:read'], '/qs-operations/network-ads/leopard-ad-accounts'),
    false,
    '静态代理读取权限不能进入猎豹广告户页',
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'network-nodes:read'], '/qs-operations/network-ads/static-nodes'),
    false,
    '旧的占位权限不能进入静态节点页',
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'advertising-recharges:read'], '/qs-operations/network-ads/advertising-recharges'),
    false,
    '财务侧全量读取码不能进入运营广告充值页',
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'proxy-node-renewals:read-self'], '/qs-operations/network-ads/proxy-node-renewals'),
    true,
  )
  assert.equal(
    canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'proxy-node-renewals:read'], '/qs-operations/network-ads/proxy-node-renewals'),
    false,
    '财务侧全量读取码不能进入运营静态续费页',
  )
})

test('资金账户流水（本人）不借用财务侧全量账户读取权限', () => {
  // 本人账户读取必须独立授权：运营即便持有 workbench:operations，也不能凭
  // fund-accounts:read 之外的关系进入财务账户管理组。
  assert.equal(canEnter([OPERATIONS_WORKBENCH_PERMISSION, 'fund-accounts:read-self'], '/qs-finance/fund-accounts/list'), false)
  assert.equal(canEnter([FINANCE_WORKBENCH_PERMISSION, 'fund-accounts:read'], '/qs-operations/personal-finance/fund-accounts'), false)
})

test('财务账户管理新增账户提款审批叶子，分组菜单过滤并集同步扩展', () => {
  assert.deepEqual(fundAccountManagementRoutes.meta?.auth, [
    'fund-accounts:read',
    'fund-withdrawals:review',
  ])
  const approval = fundAccountManagementRoutes.children?.find(
    route => route.name === 'qsFinanceFundWithdrawalApprovals',
  )
  assert.equal(approval?.path, 'withdrawal-approvals')
  assert.equal(approval?.meta?.title, '账户提款审批')
  assert.equal(approval?.meta?.icon, 'qs-fund-withdrawal')
  assert.equal(approval?.meta?.auth, 'fund-withdrawals:review')
  assert.match(String(approval?.component), /admin\/fund-account-management\/withdrawal-approvals\/index\.vue/u)
  // 审批详情页是列表的隐藏兄弟叶子：URL 可直达，面包屑回到列表。
  const detail = fundAccountManagementRoutes.children?.find(
    route => route.name === 'qsFinanceFundWithdrawalApproval',
  )
  assert.equal(detail?.path, 'withdrawal-approvals/:id')
  assert.equal(detail?.meta?.menu, false)
  assert.equal(detail?.meta?.activeMenu, '/qs-finance/fund-accounts/withdrawal-approvals')
  assert.equal(detail?.meta?.auth, 'fund-withdrawals:review')
  assert.match(String(detail?.component), /admin\/fund-account-management\/withdrawal-approvals\/approval-page\.vue/u)
  // 叶子顺序：两个既有账户页之后追加列表与详情，既有页面契约不变。
  assert.deepEqual(
    fundAccountManagementRoutes.children?.map(route => route.name),
    [
      'qsFinanceFundAccountList',
      'qsFinanceFundAccountTransactions',
      'qsFinanceFundWithdrawalApprovals',
      'qsFinanceFundWithdrawalApproval',
    ],
  )
  assert.ok(financeWorkbench.children.includes(fundAccountManagementRoutes))
})

test('菜单按角色权限集合可见：个人财务与账户提款审批各归各的工作台', () => {
  // 运营：个人财务两个叶子都可见。
  assert.deepEqual(
    visibleLeafPaths(personalFinanceGroup, operationsStaff),
    ['fund-accounts', 'withdrawals'],
  )
  // 只有工作台准入码、没有业务码时不显示分组。
  assert.deepEqual(visibleLeafPaths(personalFinanceGroup, [OPERATIONS_WORKBENCH_PERMISSION]), [])
  // 只持有其中一个业务码时，分组保留但只显示对应叶子。
  assert.deepEqual(visibleLeafPaths(personalFinanceGroup, ['fund-accounts:read-self']), ['fund-accounts'])
  assert.deepEqual(visibleLeafPaths(personalFinanceGroup, ['fund-withdrawals:create']), ['withdrawals'])

  // 财务：账户管理组保留两个既有页面与新的提款审批页。
  assert.deepEqual(
    visibleLeafPaths(fundAccountManagementRoutes, financeStaff),
    ['list', 'transactions', 'withdrawal-approvals'],
  )
  // 只授予提款审批码时，分组仍可见（并集包含该码），且只显示审批页。
  assert.deepEqual(
    visibleLeafPaths(fundAccountManagementRoutes, ['fund-withdrawals:review']),
    ['withdrawal-approvals'],
  )
  assert.deepEqual(visibleLeafPaths(fundAccountManagementRoutes, ['fund-accounts:read']), ['list', 'transactions'])
  assert.deepEqual(visibleLeafPaths(fundAccountManagementRoutes, []), [])
})

test('直接 URL 准入与菜单一致：跨工作台被拦截，本工作台可进入', () => {
  for (const path of [
    '/qs-operations/personal-finance/fund-accounts',
    '/qs-operations/personal-finance/withdrawals',
  ]) {
    assert.equal(canEnter(operationsStaff, path), true, `运营角色应能进入 ${path}`)
    assert.equal(canEnter(financeStaff, path), false, `财务角色不应进入 ${path}`)
    assert.equal(canEnter([], path), false, `无准入码不得进入 ${path}`)
    assert.equal(
      canEnter([OPERATIONS_WORKBENCH_PERMISSION], path),
      false,
      `缺少业务码不得进入 ${path}`,
    )
  }
  for (const path of [
    '/qs-finance/fund-accounts/withdrawal-approvals',
    '/qs-finance/fund-accounts/withdrawal-approvals/6f2d0f7a-21c4-4b68-8c82-9a5fe2ac4cf5',
  ]) {
    assert.equal(
      canEnter(financeStaff, path),
      true,
      `财务角色应能进入账户提款审批：${path}`,
    )
    for (const permissions of [
      operationsStaff,
      [FINANCE_WORKBENCH_PERMISSION],
      ['fund-withdrawals:review'],
      [],
    ]) {
      assert.equal(
        canEnter(permissions, path),
        false,
        `非财务角色不得进入账户提款审批：${permissions.join(',') || '无权限'}`,
      )
    }
  }
})

test('个人资金账户页面接入页头、账户卡片、流水表与本人接口', () => {
  const source = readFileSync(
    new URL('../../src/views/operations/personal-finance/fund-accounts/index.vue', import.meta.url),
    'utf8',
  )
  assert.match(source, /defineOptions\(\{ name: 'OperationsPersonalFinanceFundAccounts' \}\)/u)
  assert.match(source, /<FaPageHeader/u)
  assert.match(source, /<FaPageMain/u)
  assert.match(source, /<QsPersonalFundAccountCard/u)
  assert.match(source, /fundAccountsApi\.accounts\.self\(/u)
  assert.match(source, /fundAccountsApi\.transactions\.listSelf\(/u)
  assert.match(source, /:account="account"/u)
  assert.match(source, /:loading="accountLoading"/u)
  assert.match(source, /@retry="loadAccount"/u)
  // 记账时间列改为编号列，序号列已移除。
  assert.match(source, /personalFinanceLedger\.column\.number/u)
  assert.match(source, /personalFinanceLedger\.column\.amount/u)
})

test('提款申请与审批页面接入状态切换、序号和业务表格', () => {
  for (const [relativePath, componentName, requiredMarkers] of [
    [
      '../../src/views/operations/personal-finance/withdrawals/index.vue',
      'OperationsPersonalFinanceWithdrawals',
      [
        'ApplyWithdrawalModal',
        'FundWithdrawalDetailDrawer',
        'ImageGroup',
        'QsPersonDisplay',
        'fundAccountsApi.accounts.self(',
        'fundWithdrawalsApi.listSelf(',
        'fundWithdrawal.action.create',
        'fundWithdrawal.column.paymentProof',
      ],
    ],
    [
      '../../src/views/admin/fund-account-management/withdrawal-approvals/index.vue',
      'FinanceFundWithdrawalApprovals',
      [
        'qsFinanceFundWithdrawalApproval',
        'QsPersonDisplay',
        'fundWithdrawalsApi.list(',
      ],
    ],
  ] as const) {
    const source = readFileSync(new URL(relativePath, import.meta.url), 'utf8')
    assert.match(source, new RegExp(`defineOptions\\(\\{ name: '${componentName}' \\}\\)`, 'u'))
    for (const marker of requiredMarkers) {
      assert.ok(source.includes(marker), `${componentName} missing ${marker}`)
    }
    if (componentName === 'FinanceFundWithdrawalApprovals') {
      assert.doesNotMatch(source, /applicantUsername/u)
    }
    assert.match(source, /<FaPageHeader/u)
    assert.match(source, /<FaPageMain/u)
    assert.match(source, /<QsGenericTable/u)
    assert.match(source, /<QsStatusSwitchToolbar/u)
    // 两侧计数都由列表响应的 statusCounts 一次带回，不再逐状态补发列表请求。
    assert.match(source, /statusCounts/u)
    assert.doesNotMatch(source, /pageSize: 1/u)
    assert.match(source, /详情/u)
    assert.doesNotMatch(source, /FundWithdrawalDetailModal|fund-withdrawal-detail-modal/u)
    assert.doesNotMatch(source, /:show-row-number="false"/u)
    assert.doesNotMatch(source, /<FaSelect/u)
    assert.doesNotMatch(source, /i-lucide:refresh-cw/u)
  }
})
