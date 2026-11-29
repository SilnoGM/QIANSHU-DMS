import type { RouteRecordRaw } from 'vue-router'

/** 管理员工作台首页公告维护；读取 active 列表不依赖本权限。 */
const route: RouteRecordRaw = {
  path: '/admin/announcements',
  name: 'adminAnnouncements',
  component: () => import('@/views/system/announcements/index.vue'),
  meta: {
    title: '通知公告',
    icon: 'qs-notification',
    auth: 'announcements:manage',
    singleMenu: true,
  },
}

export default route
