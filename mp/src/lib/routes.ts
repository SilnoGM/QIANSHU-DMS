/**
 * 小程序页面路由的唯一常量表。
 *
 * app.json 的 pages 与 tabBar 仍是框架真相源，这里只避免页面代码散落字符串；
 * `scripts/check-pages.mjs` 会校验 tabBar 页面确实在 pages 中声明。
 */
export const ROUTES = {
  login: '/pages/login/index',
  business: '/pages/business/index',
  profile: '/pages/profile/index',
  todos: '/pages/todos/index',
  invoice: '/pages/invoice/index',
  purchase: '/pages/purchase/index',
  sales: '/pages/sales/index',
  finance: '/pages/finance/index',
  myProfile: '/pages/my-profile/index',
  bindings: '/pages/bindings/index',
  security: '/pages/security/index',
  about: '/pages/about/index',
} as const

export type RoutePath = (typeof ROUTES)[keyof typeof ROUTES]

const TAB_ROUTES: ReadonlySet<string> = new Set([
  ROUTES.business,
  ROUTES.todos,
  ROUTES.profile,
])

/**
 * tabBar 页面只能 switchTab，普通页面只能 navigateTo；
 * 调用方统一走这里，避免新增入口时选错 API 导致跳转静默失败。
 */
export function openRoute(route: RoutePath): void {
  if (TAB_ROUTES.has(route)) {
    wx.switchTab({ url: route })
    return
  }

  wx.navigateTo({ url: route })
}
