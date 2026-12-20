import type { RouteRecordMainRaw } from '@fantastic-admin/types'
import { adAccountBadgeCounts } from '../../store/modules/app/ad-account-badge-counts'
import { proxyNodeBadgeCounts } from '../../store/modules/app/proxy-node-badge-counts'
import FundAccountManagement from './fund-account.management'
import {
  FINANCE_WORKBENCH_PERMISSION,
  PURCHASE_TRANSPORT_WORKBENCH_PERMISSION,
} from './workbench-access'

/**
 * 顺联航账单首期只有两个空白入口，权限随迁移授予内置 system_admin。
 * 父分组与叶子分别声明权限：前者约束菜单过滤，后者约束直接 URL 访问。
 */
export const SLH_BILL_PERMISSION_CODES = [
  'slh-bills:read',
  'slh-bills:reconcile',
] as const

// 工作台可见与准入由独立准入码决定（见 workbench-access.ts），不依赖角色名称，
// 也不再由组内业务码并集决定；组内页面继续按各自业务码收敛。
export const financeWorkbench: RouteRecordMainRaw = {
  meta: {
    title: 'workbench.finance',
    icon: 'qs-workbench-finance',
    auth: [FINANCE_WORKBENCH_PERMISSION],
  },
  children: [
    {
      path: '/qs-finance/realtime-payments',
      name: 'qsFinanceRealtimePayments',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.realtimePayments',
        icon: 'qs-realtime-payments',
        auth: ['sales-receipts:read', 'purchase-orders:payment', 'packaging-costs:read', 'advertising-recharges:read', 'proxy-node-renewals:read', 'operating-misc-expenses:read'],
      },
      children: [
        {
          path: 'sales-receipts',
          name: 'qsFinanceRealtimeSalesReceipts',
          component: () => import('@/views/workbenches/sales-receipts/index.vue'),
          meta: {
            title: 'workbench.salesReceipts',
            icon: 'qs-sales-receipts',
            auth: 'sales-receipts:read',
          },
        },
        {
          path: 'purchase-payments',
          name: 'qsFinanceRealtimePurchasePayments',
          component: () => import('@/views/workbenches/purchase-payments/index.vue'),
          meta: {
            title: 'workbench.purchasePayments',
            icon: 'qs-purchase-payments',
            auth: 'purchase-orders:payment',
          },
        },
        {
          path: 'purchase-payment-records',
          name: 'qsFinanceRealtimePurchasePaymentRecords',
          component: () => import('@/views/workbenches/purchase-payments/payment-records-page.vue'),
          meta: {
            title: 'purchasePayment.records.title',
            icon: 'qs-purchase-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/purchase-payments',
            auth: 'purchase-orders:payment',
          },
        },
        {
          path: 'purchase-payments/batch',
          name: 'qsFinanceRealtimePurchaseBatchPayment',
          component: () => import('@/views/workbenches/purchase-payments/batch-payment-page.vue'),
          meta: {
            title: 'purchasePayment.batch.pageTitle',
            icon: 'qs-purchase-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/purchase-payments',
            auth: 'purchase-orders:payment',
          },
        },
        {
          path: 'purchase-payments/orders/:id',
          name: 'qsFinanceRealtimePurchaseOrderPayment',
          component: () => import('@/views/workbenches/purchase-payments/payment-page.vue'),
          meta: {
            title: 'purchasePayment.payTitle',
            icon: 'qs-purchase-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/purchase-payments',
            auth: 'purchase-orders:payment',
          },
        },
        {
          path: 'purchase-payments/:id',
          name: 'qsFinanceRealtimePurchasePayablePayment',
          component: () => import('@/views/workbenches/purchase-payments/payment-page.vue'),
          meta: {
            title: 'purchasePayment.payTitle',
            icon: 'qs-purchase-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/purchase-payments',
            auth: 'purchase-orders:payment',
          },
        },
        {
          path: 'packaging-payments',
          name: 'qsFinanceRealtimePackagingPayments',
          component: () => import('@/views/workbenches/packaging-payments/index.vue'),
          meta: {
            title: 'workbench.packagingPayments',
            icon: 'qs-packaging-payments',
            auth: 'packaging-costs:read',
          },
        },
        {
          path: 'packaging-payments/:requestId/payment',
          name: 'qsFinanceRealtimePackagingPayment',
          component: () => import('@/views/workbenches/packaging-payments/payment-page.vue'),
          meta: {
            title: 'packagingPayment.payTitle',
            icon: 'qs-packaging-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/packaging-payments',
            auth: 'packaging-costs:read',
          },
        },
        {
          path: 'advertising-recharges',
          name: 'qsFinanceRealtimeAdvertisingRecharges',
          component: () => import('@/views/workbenches/advertising-recharges/index.vue'),
          meta: {
            title: 'advertisingRecharge.financePageTitle',
            icon: 'qs-advertising-recharge',
            auth: 'advertising-recharges:read',
          },
        },
        {
          // 运营复制给财务的就是这条隐藏详情链接；菜单不展示，面包屑回到列表。
          path: 'advertising-recharges/:id',
          name: 'qsFinanceRealtimeAdvertisingRechargeDetail',
          component: () => import('@/views/workbenches/advertising-recharges/detail.vue'),
          meta: {
            title: 'advertisingRecharge.detail.financeTitle',
            icon: 'qs-advertising-recharge',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/advertising-recharges',
            auth: 'advertising-recharges:read',
          },
        },
        {
          path: 'proxy-node-renewals',
          name: 'qsFinanceRealtimeProxyNodeRenewals',
          component: () => import('@/views/workbenches/proxy-node-renewals/index.vue'),
          meta: {
            title: 'proxyNodeRenewal.financePageTitle',
            icon: 'qs-static-node',
            auth: 'proxy-node-renewals:read',
          },
        },
        {
          // 隐藏详情页：补收款码、登记付款与作废都在这一页完成。
          path: 'proxy-node-renewals/:id',
          name: 'qsFinanceRealtimeProxyNodeRenewalDetail',
          component: () => import('@/views/workbenches/proxy-node-renewals/detail.vue'),
          meta: {
            title: 'proxyNodeRenewal.detail.financeTitle',
            icon: 'qs-static-node',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/proxy-node-renewals',
            auth: 'proxy-node-renewals:read',
          },
        },
        {
          path: 'operating-misc-expenses',
          name: 'qsFinanceRealtimeOperatingMiscExpenses',
          component: () => import('@/views/workbenches/operating-misc-expenses/index.vue'),
          meta: {
            title: 'operatingMisc.financePageTitle',
            icon: 'qs-realtime-payments',
            auth: 'operating-misc-expenses:read',
          },
        },
        {
          // 新增独立页：从列表页「新增运营杂费」进入，隐藏叶子挂回列表菜单高亮。
          path: 'operating-misc-expenses/create',
          name: 'qsFinanceRealtimeOperatingMiscExpenseCreate',
          component: () => import('@/views/workbenches/operating-misc-expenses/create.vue'),
          meta: {
            title: 'operatingMisc.create.title',
            icon: 'qs-realtime-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/operating-misc-expenses',
            auth: 'operating-misc-expenses:create',
          },
        },
        {
          // 隐藏详情页：查看结算明细、付款截图与作废也在这一页完成。
          path: 'operating-misc-expenses/:id',
          name: 'qsFinanceRealtimeOperatingMiscExpenseDetail',
          component: () => import('@/views/workbenches/operating-misc-expenses/detail.vue'),
          meta: {
            title: 'operatingMisc.detail.title',
            icon: 'qs-realtime-payments',
            menu: false,
            activeMenu: '/qs-finance/realtime-payments/operating-misc-expenses',
            auth: 'operating-misc-expenses:read',
          },
        },
      ],
    },
    {
      path: '/qs-finance/invoices',
      name: 'qsFinanceInvoices',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.invoiceManagement',
        icon: 'qs-invoices',
        // 只用于菜单过滤：组内叶子业务码的并集；直接 URL 准入仍由工作台准入码覆盖。
        auth: ['invoice-requests:read', 'invoice-requests:review'],
      },
      children: [
        {
          path: 'approval',
          name: 'qsFinanceInvoicesApproval',
          component: () => import('@/views/workbenches/invoices/approval/index.vue'),
          meta: {
            title: 'workbench.invoiceApproval',
            icon: 'qs-invoice-approval',
            auth: 'invoice-requests:review',
          },
        },
        {
          // 审核独立页：通知消息里的「千树DMS链接」直达这里；隐藏叶子挂回审批列表高亮。
          path: 'approval/:id',
          name: 'qsFinanceInvoicesApprovalDetail',
          component: () => import('@/views/workbenches/invoices/approval/detail.vue'),
          meta: {
            title: 'workbench.invoiceApproval',
            icon: 'qs-invoice-approval',
            menu: false,
            activeMenu: '/qs-finance/invoices/approval',
            auth: 'invoice-requests:review',
          },
        },
      ],
    },
    FundAccountManagement,
    {
      // 海快对账与海运账单完全分离：独立分组、独立权限、独立行表。
      path: '/qs-finance/sea-express',
      name: 'qsFinanceSeaExpress',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.seaExpressReconciliation',
        icon: 'qs-container-management',
        auth: ['sea-express:reconcile'],
      },
      children: [
        {
          path: 'slh',
          name: 'qsFinanceSeaExpressSlh',
          component: () => import('@/views/workbenches/sea-express/index.vue'),
          meta: {
            title: 'workbench.slhSeaExpressReconciliation',
            icon: 'qs-container-management',
            auth: 'sea-express:reconcile',
          },
        },
        {
          path: 'youji',
          name: 'qsFinanceSeaExpressYouji',
          component: () => import('@/views/workbenches/sea-express/index.vue'),
          meta: {
            title: 'workbench.yujiSeaExpressReconciliation',
            icon: 'qs-container-management',
            auth: 'sea-express:reconcile',
          },
        },
      ],
    },
    {
      path: '/qs-finance/bill-reconciliation',
      name: 'qsFinanceBillReconciliation',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.billReconciliation',
        icon: 'qs-bill-reconciliation',
        auth: [...SLH_BILL_PERMISSION_CODES],
      },
      children: [
        {
          path: 'slh-bill-management',
          name: 'qsFinanceBillReconciliationSlhBillManagement',
          component: () => import('@/views/workbenches/slh-bills/index.vue'),
          meta: {
            title: 'workbench.slhBillManagement',
            icon: 'qs-bill-management',
            auth: 'slh-bills:read',
          },
        },
        {
          // 有 children 的路由会被 Route Store 的 deleteMiddleRouteComponent 删掉自身 component，
          // 因此列表页保持为叶子，导入与详情作为同组隐藏兄弟路由，URL 层级不变。
          path: 'slh-bill-management/import',
          name: 'qsFinanceBillReconciliationSlhBillImport',
          component: () => import('@/views/workbenches/slh-bills/import.vue'),
          meta: {
            title: 'slhBill.importTitle',
            auth: 'slh-bills:create',
            menu: false,
            activeMenu: '/qs-finance/bill-reconciliation/slh-bill-management',
          },
        },
        {
          path: 'slh-bill-management/:id',
          name: 'qsFinanceBillReconciliationSlhBillDetail',
          component: () => import('@/views/workbenches/slh-bills/detail.vue'),
          // 与导入页、柜次详情一致：隐藏菜单但保留面包屑末级（不设 breadcrumb: false），
          // 让用户能看到自己在本页；注意详情是列表的兄弟路由，面包屑里不会出现列表那一级。
          meta: {
            title: 'slhBill.detailTitle',
            auth: 'slh-bills:read',
            menu: false,
            activeMenu: '/qs-finance/bill-reconciliation/slh-bill-management',
          },
        },
        {
          path: 'slh-bill-reconciliation',
          name: 'qsFinanceBillReconciliationSlhBillReconciliation',
          component: () => import('@/views/workbenches/slh-reconciliation/index.vue'),
          meta: {
            title: 'workbench.slhBillReconciliation',
            icon: 'qs-bill-reconciliation-check',
            auth: 'slh-bills:reconcile',
          },
        },
        {
          path: 'slh-bill-reconciliation/:id',
          name: 'qsFinanceBillReconciliationSlhReconciliationDetail',
          component: () => import('@/views/workbenches/slh-reconciliation/detail.vue'),
          // 与账单详情同款：隐藏菜单但保留面包屑末级（不设 breadcrumb: false），
          // 让用户能看到自己在本页；详情是列表的兄弟路由，面包屑里不会出现列表那一级。
          meta: {
            title: 'workbench.slhBillReconciliationDetail',
            auth: 'slh-bills:reconcile',
            menu: false,
            activeMenu: '/qs-finance/bill-reconciliation/slh-bill-reconciliation',
          },
        },
        {
          // 挂起单是跨批次的问题视图，与批次列表同级；独立路径避免与 `:id` 详情路由混淆。
          path: 'slh-reconciliation-issues',
          name: 'qsFinanceBillReconciliationSlhReconciliationIssues',
          component: () => import('@/views/workbenches/slh-reconciliation/issues.vue'),
          meta: {
            title: 'workbench.slhReconciliationIssues',
            icon: 'qs-bill-reconciliation-x',
            auth: 'slh-bills:reconcile',
          },
        },
      ],
    },
  ],
}

export const purchaseTransportWorkbench: RouteRecordMainRaw = {
  meta: {
    title: 'workbench.purchaseTransport',
    icon: 'qs-workbench-purchase',
    auth: [PURCHASE_TRANSPORT_WORKBENCH_PERMISSION],
  },
  children: [
    {
      // 与运营工作台保持两个独立页面文件：本页只读采运关注的预约记录，
      // 后续任一侧调整版式都不会影响另一侧。菜单放在采运工作台最前。
      path: '/qs-purchase-transport/machine-viewings',
      name: 'qsPurchaseTransportMachineViewings',
      component: () => import('@/views/workbenches/machine-viewings/index.vue'),
      meta: {
        title: 'workbench.machineViewings',
        icon: 'qs-date-time',
        singleMenu: true,
        auth: 'machine-viewings:read',
      },
    },
    {
      path: '/qs-purchase-transport/reviews',
      name: 'qsPurchaseTransportReviews',
      component: () => import('@/views/workbenches/purchase-reviews/index.vue'),
      meta: {
        title: 'workbench.purchaseReviews',
        icon: 'qs-purchase-review',
        singleMenu: true,
        auth: 'purchase-orders:review',
      },
    },
    {
      path: '/qs-purchase-transport/shipments',
      name: 'qsPurchaseTransportShipments',
      component: () => import('@/views/workbenches/shipments/index.vue'),
      meta: {
        title: 'workbench.shipments',
        icon: 'qs-factory-shipment',
        singleMenu: true,
        auth: 'purchase-orders:read',
        keepAlive: true,
      },
    },
    {
      // 柜次按渠道分组：分组只承载菜单层级，自身不是可访问页面。
      // 页面沿用既有绝对地址（详情、导入与旧书签都不受影响），分组路径只用于菜单展开与面包屑。
      path: '/qs-purchase-transport/slh-channel',
      name: 'qsPurchaseTransportSlhChannel',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.slhChannel',
        icon: 'qs-container-management',
        // 只用于菜单过滤：取组内页面的并集；直接 URL 准入由工作台准入码加叶子业务码承担。
        auth: ['container-batches:read', 'sea-express:read'],
      },
      children: [
        {
          path: '/qs-purchase-transport/containers',
          name: 'qsPurchaseTransportContainers',
          component: () => import('@/views/workbenches/containers/index.vue'),
          meta: {
            title: 'workbench.containers',
            icon: 'qs-ocean-containers',
            auth: 'container-batches:read',
          },
        },
        {
          path: '/qs-purchase-transport/containers/:id',
          name: 'qsPurchaseTransportContainerDetail',
          component: () => import('@/views/workbenches/containers/detail.vue'),
          meta: {
            title: 'workbench.containerDetail',
            icon: 'qs-ocean-containers',
            menu: false,
            activeMenu: '/qs-purchase-transport/containers',
            auth: 'container-batches:read',
          },
        },
        {
          path: '/qs-purchase-transport/containers/:id/import',
          name: 'qsPurchaseTransportContainerImport',
          component: () => import('@/views/workbenches/containers/import/index.vue'),
          meta: {
            title: 'workbench.containerImport',
            icon: 'qs-ocean-containers',
            menu: false,
            activeMenu: '/qs-purchase-transport/containers',
            auth: 'container-batches:update',
          },
        },
        {
          // 海快没有柜次概念：独立行表与页面，菜单与权限都不复用柜次。
          path: '/qs-purchase-transport/slh-sea-express',
          name: 'qsPurchaseTransportSlhSeaExpress',
          component: () => import('@/views/workbenches/sea-express/index.vue'),
          meta: {
            title: 'workbench.slhSeaExpress',
            icon: 'qs-container-management',
            auth: 'sea-express:read',
          },
        },
      ],
    },
    {
      path: '/qs-purchase-transport/yuji-channel',
      name: 'qsPurchaseTransportYujiChannel',
      component: () => import('@/layouts/index.vue'),
      meta: {
        title: 'workbench.yujiChannel',
        icon: 'qs-container-management',
        auth: ['sea-express:read'],
      },
      children: [
        {
          path: '/qs-purchase-transport/yuji-sea-express',
          name: 'qsPurchaseTransportYujiSeaExpress',
          component: () => import('@/views/workbenches/sea-express/index.vue'),
          meta: {
            title: 'workbench.yujiSeaExpress',
            icon: 'qs-container-management',
            auth: 'sea-express:read',
          },
        },
      ],
    },
    {
      path: '/qs-purchase-transport/storage',
      name: 'qsPurchaseTransportStorage',
      component: () => import('@/views/workbenches/purchase-storage/index.vue'),
      meta: {
        title: '寄仓管理',
        icon: 'qs-overseas-storage',
        singleMenu: true,
        auth: 'shipment-storage:read',
      },
    },
    {
      path: '/qs-purchase-transport/proxy-nodes',
      name: 'qsPurchaseTransportProxyNodes',
      component: () => import('@/views/workbenches/proxy-nodes/index.vue'),
      meta: {
        title: '静态节点',
        icon: 'qs-static-node',
        singleMenu: true,
        auth: 'proxy-nodes:manage',
        badge: [() => proxyNodeBadgeCounts.all.value, 'destructive'],
      },
    },
    {
      path: '/qs-purchase-transport/leopard-ad-accounts',
      name: 'qsPurchaseTransportLeopardAdAccounts',
      component: () => import('@/views/workbenches/leopard-ad-accounts/index.vue'),
      meta: {
        title: '猎豹广告户管理',
        icon: 'qs-ad-account',
        singleMenu: true,
        auth: 'ad-accounts:manage',
        badge: [() => adAccountBadgeCounts.all.value, 'destructive'],
      },
    },
  ],
}
