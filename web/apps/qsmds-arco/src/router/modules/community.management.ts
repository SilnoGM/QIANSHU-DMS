import type { RouteRecordRaw } from 'vue-router'

/** 管理员工作台社群帖子列表；发帖与作者删除在首页完成。 */
const route: RouteRecordRaw = {
  path: '/admin/community-posts',
  name: 'adminCommunityPosts',
  component: () => import('@/views/system/community-posts/index.vue'),
  meta: {
    title: '社群帖子',
    icon: 'qs-notification-records',
    auth: 'community:manage',
    singleMenu: true,
  },
}

export default route
