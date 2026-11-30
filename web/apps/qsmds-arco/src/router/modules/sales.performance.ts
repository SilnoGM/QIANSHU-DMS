import type { RouteRecordRaw } from 'vue-router'

/**
 * 管理员工作台的单页目标配置。
 *
 * 页面准入只认 `sales-performance:manage`；该权限 system_only，只授予内置系统管理员。
 */
const route: RouteRecordRaw = {
  path: '/admin/sales-performance',
  name: 'adminSalesPerformanceTargets',
  component: () => import('@/views/system/sales-performance/index.vue'),
  meta: {
    title: '业绩目标配置',
    icon: 'qs-application-settings',
    auth: 'sales-performance:manage',
    singleMenu: true,
  },
}

export default route
