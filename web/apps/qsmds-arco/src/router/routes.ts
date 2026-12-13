import type { RouteRecordMainRaw } from '@fantastic-admin/types'
import type { RouteRecordRaw } from 'vue-router'
import { $t } from '@/locales'
import pinia from '@/store'
import UserRoles from './modules/admin.user-roles'
import Announcements from './modules/announcements'
import ApplicationSettings from './modules/application.settings'
import BasicData from './modules/basic.data'
import CommunityManagement from './modules/community.management'
import ComponentLibraryRoutes, {
  createRegionSelectorBrowserE2eRoutes,
  shouldEnableComponentLibrary,
} from './modules/component.library'
import { externalLinkViewerRoute } from './modules/external-link-viewer'
import { financeLegacyRedirects } from './modules/finance-legacy-redirects'
import { managementLegacyRedirects } from './modules/management-legacy-redirects'
import NotificationCenter from './modules/notification.center'
import { operationsReportWorkbench } from './modules/operations.report'
import OperationsWorkbenchRoutes from './modules/operations.workbench'
import ProductManagement from './modules/product.management'
import ReleaseNotes from './modules/release.notes'
import { financeWorkbench, purchaseTransportWorkbench } from './modules/role.workbenches'
import SalesPerformance from './modules/sales.performance'
import SupplierPaymentProfiles from './modules/supplier.payment.profiles'
import SystemAudit from './modules/system.audit'
import SystemNotifications from './modules/system.notifications'
import SystemStatus from './modules/system.status'
import {
  ADMIN_WORKBENCH_PERMISSION,
  OPERATIONS_WORKBENCH_PERMISSION,
  SYSTEM_MANAGEMENT_PERMISSION,
} from './modules/workbench-access'

// 固定路由（默认路由）
const constantRoutes: RouteRecordRaw[] = [
  ...financeLegacyRedirects,
  ...managementLegacyRedirects,
  {
    path: '/login',
    name: 'login',
    component: () => import('@/views/login-collage.vue'),
    meta: {
      whiteList: true,
      title: $t('app.route.login'),
    },
  },
  {
    path: '/:all(.*)*',
    name: 'notFound',
    component: () => import('@/views/[...all].vue'),
    meta: {
      title: '找不到页面',
    },
  },
]

// 系统路由
const systemRoutes: RouteRecordRaw[] = [
  {
    path: '/',
    component: () => import('@/layouts/index.vue'),
    meta: {
      breadcrumb: false,
    },
    children: [
      {
        path: '',
        component: () => import('@/views/index.vue'),
        meta: {
          title: $t(useAppSettingsStore(pinia).settings.app.home.title),
          icon: 'qs-home',
          breadcrumb: false,
          // 首页是登录后的默认落点：此处不设置权限门槛，任一已登录身份都可进入而不落入 403 拦截。
        },
      },
      {
        path: 'reload',
        name: 'reload',
        component: () => import('@/views/reload.vue'),
        meta: {
          title: $t('app.route.reload'),
          breadcrumb: false,
        },
      },
      NotificationCenter,
      ReleaseNotes,
      externalLinkViewerRoute,
      {
        path: 'community',
        meta: {
          title: '社群帖子',
          menu: false,
        },
        children: [
          {
            path: '',
            redirect: '/',
          },
          {
            path: 'posts/new',
            name: 'communityPostCreate',
            component: () => import('@/views/community/post-editor.vue'),
            meta: {
              title: '新建帖子',
              menu: false,
            },
          },
          {
            path: 'posts/:id/edit',
            name: 'communityPostEdit',
            component: () => import('@/views/community/post-editor.vue'),
            meta: {
              title: '编辑帖子',
              menu: false,
            },
          },
          {
            path: 'posts/:id',
            name: 'communityPostDetail',
            component: () => import('@/views/community/post-detail.vue'),
            meta: {
              title: '贴文详情',
              menu: false,
            },
          },
        ],
      },
    ],
  },
]

// 动态路由（异步路由、导航菜单路由）
const componentLibraryMainRoute: RouteRecordMainRaw = {
  meta: {
    title: '组件库',
    icon: 'qs-library',
  },
  children: [
    ...ComponentLibraryRoutes,
    ...createRegionSelectorBrowserE2eRoutes(import.meta.env),
  ],
}

const asyncRoutes: RouteRecordMainRaw[] = [
  {
    meta: {
      title: '千树运营工作台',
      icon: 'qs-workbench-operations',
      auth: [OPERATIONS_WORKBENCH_PERMISSION],
    },
    children: [
      ...OperationsWorkbenchRoutes,
    ],
  },
  // 报表工作台紧跟在运营工作台之后：既保证运营工作台仍是最左侧入口，
  // 又让个人首页成为第二位的日常入口。
  operationsReportWorkbench,
  financeWorkbench,
  purchaseTransportWorkbench,
  {
    meta: {
      title: '管理员工作台',
      icon: 'qs-workbench-admin',
      auth: [ADMIN_WORKBENCH_PERMISSION],
    },
    children: [
      BasicData,
      ProductManagement,
      UserRoles,
      SupplierPaymentProfiles,
      SalesPerformance,
      Announcements,
      CommunityManagement,
    ],
  },
  {
    meta: {
      title: '系统管理',
      icon: 'qs-system',
      auth: [SYSTEM_MANAGEMENT_PERMISSION],
    },
    children: [
      SystemAudit,
      SystemStatus,
      ApplicationSettings,
      SystemNotifications,
    ],
  },
  ...(shouldEnableComponentLibrary(import.meta.env)
    ? [componentLibraryMainRoute]
    : []),
]

export {
  asyncRoutes,
  constantRoutes,
  systemRoutes,
}
