import type { RouteRecordMainRaw } from '@fantastic-admin/types'
import { OPERATIONS_REPORT_PERMISSION } from './workbench-access'

/**
 * 千树运营报表：原首页六区块仪表盘迁入「个人首页」后的独立顶部工作台。
 *
 * 访问范围由独立准入码收敛（运营、财务、采运与系统管理员），不复用运营工作台的
 * 业务权限；组内页面继续按各自业务码渲染数据，缺少读取权限的卡片自行降级。
 * 分组与叶子都声明准入码：前者约束顶部菜单过滤，后者保留直接 URL 的显式契约。
 *
 * 叶子必须标记 `singleMenu`：路由生成器会把它包进 `layouts/index.vue`，否则页面会
 * 直接挂在根路由上渲染全屏内容，绕过顶部导航、侧边栏与标签栏。包装后每个叶子仍是
 * 侧边栏中的一个独立菜单项。
 */
export const operationsReportWorkbench: RouteRecordMainRaw = {
  meta: {
    title: '千树运营报表',
    icon: 'qs-operations-report',
    auth: [OPERATIONS_REPORT_PERMISSION],
  },
  children: [
    {
      path: '/qs-operations-report/personal-home',
      name: 'qsOperationsReportPersonalHome',
      component: () => import('@/views/operations-report/personal-home/index.vue'),
      meta: {
        title: '个人首页',
        icon: 'qs-personal-home',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
    {
      path: '/qs-operations-report/sales-report',
      name: 'qsOperationsReportSalesReport',
      component: () => import('@/views/operations-report/sales-report/index.vue'),
      meta: {
        title: '销售报表',
        icon: 'qs-sales-report',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
    {
      path: '/qs-operations-report/purchase-report',
      name: 'qsOperationsReportPurchaseReport',
      component: () => import('@/views/operations-report/purchase-report/index.vue'),
      meta: {
        title: '采购报表',
        icon: 'qs-purchase-report',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
    {
      path: '/qs-operations-report/shipment-report',
      name: 'qsOperationsReportShipmentReport',
      component: () => import('@/views/operations-report/shipment-report/index.vue'),
      meta: {
        title: '货件仓运报表',
        icon: 'qs-shipment-report',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
    {
      path: '/qs-operations-report/order-profit-report',
      name: 'qsOperationsReportOrderProfitReport',
      component: () => import('@/views/operations-report/order-profit-report/index.vue'),
      meta: {
        title: '订单利润报表',
        icon: 'qs-order-profit-report',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
    {
      path: '/qs-operations-report/daily-operations-report',
      name: 'qsOperationsReportDailyOperationsReport',
      component: () => import('@/views/operations-report/daily-operations-report/index.vue'),
      meta: {
        title: '日常运营报表',
        icon: 'qs-daily-operations-report',
        auth: OPERATIONS_REPORT_PERMISSION,
        singleMenu: true,
      },
    },
  ],
}
