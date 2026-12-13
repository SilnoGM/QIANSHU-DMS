import type { Router } from 'vue-router'
import { useNProgress } from '@vueuse/integrations/useNProgress'
import { warnKeepAliveComponentNameMissing } from 'virtual:fantastic-admin/turbo-console'
import { guardExternalLinkViewer } from './modules/external-link-viewer'
import { asyncRoutes } from './routes'
import '@/assets/styles/nprogress.css'

function setupRoutes(router: Router) {
  router.beforeEach(async (to) => {
    const appSettingsStore = useAppSettingsStore()
    const appAccountStore = useAppAccountStore()
    const appPreferencesStore = useAppPreferencesStore()
    const appRouteStore = useAppRouteStore()
    const appMenuStore = useAppMenuStore()
    const appTabbarStore = useAppTabbarStore()
    // 首屏必须先由共享 /me 建立身份，禁止根据旧 Storage 猜测登录状态。
    if (appAccountStore.authState === 'loading') {
      try {
        await appAccountStore.initializeAuth()
      }
      catch {
        // 被新身份边界作废的 passive 请求由后续导航重新读取当前 Store。
      }
    }

    if (appAccountStore.authState === 'unavailable') {
      // 根组件展示稳定故障态；保留当前 URL，避免错误跳到登录页。
      return false
    }

    if (appAccountStore.authState === 'logging_out') {
      return false
    }

    if (appAccountStore.authState === 'password_change_required') {
      // 根组件只挂载不可关闭的改密 Modal，不生成业务路由或业务 Shell。
      return true
    }

    if (appAccountStore.authState === 'authenticated') {
      // 是否已根据权限动态生成并注册路由
      if (appRouteStore.isGenerate) {
        // 导航菜单如果不是 single 模式，则需要根据 path 定位主导航菜单的选中状态
        appSettingsStore.settings.menu.mode !== 'single' && appMenuStore.setActived(to.path)
        // 如果已登录状态下，进入登录页会强制跳转到主页
        if (to.name === 'login') {
          return {
            path: appSettingsStore.settings.app.home.fullPath,
            replace: true,
          }
        }
        // 如果未开启主页，但进入的是主页，则会进入第一个固定标签页或者侧边栏导航第一个模块
        else if (!appSettingsStore.settings.app.home.enable && to.fullPath === appSettingsStore.settings.app.home.fullPath) {
          const firstPin = appTabbarStore.list.find(v => v.isPin)
          if (appSettingsStore.settings.topbar.tabbar && firstPin) {
            return {
              path: firstPin.fullPath,
              replace: true,
            }
          }
          else if (appMenuStore.sidebarMenus.length > 0) {
            return {
              path: appMenuStore.sidebarMenusFirstDeepestPath,
              replace: true,
            }
          }
        }
      }
      else {
        try {
          // 获取用户偏好设置
          appPreferencesStore.isEnabled && await appPreferencesStore.getPreferences()
          // 生成动态路由
          switch (appSettingsStore.settings.app.routeBaseOn) {
            case 'frontend':
              appRouteStore.generateRoutesAtFront(asyncRoutes)
              break
            case 'backend':
              await appRouteStore.generateRoutesAtBack()
              break
          }
          // 注册并记录路由数据
          // 记录的数据会在登出时会使用到，不使用 router.removeRoute 是考虑配置的路由可能不一定有设置 name ，则通过调用 router.addRoute() 返回的回调进行删除
          const removeRoutes: (() => void)[] = []
          appRouteStore.routes.forEach((route) => {
            if (!/^(?:https?:|mailto:|tel:)/.test(route.path)) {
              removeRoutes.push(router.addRoute(route))
            }
          })
          appRouteStore.systemRoutes.forEach((route) => {
            removeRoutes.push(router.addRoute(route))
          })
          appRouteStore.setCurrentRemoveRoutes(removeRoutes)
          // 复原标签页
          appSettingsStore.settings.topbar.tabbar && await appTabbarStore.recoveryStorage()
        }
        catch {}
        // 动态路由生成并注册后，重新进入当前路由
        return {
          path: to.path,
          query: to.query,
          replace: true,
        }
      }
    }
    else {
      if (!to?.meta?.whiteList) {
        return {
          name: 'login',
          query: {
            redirect: to.fullPath !== appSettingsStore.settings.app.home.fullPath ? to.fullPath : undefined,
          },
        }
      }
    }
  })
}

// 当父级路由未配置重定向时，自动重定向到有访问权限的子路由
function setupRedirectAuthChildrenRoute(router: Router) {
  router.beforeEach((to) => {
    const { auth } = useAppAuth()
    const currentRoute = router.getRoutes().find(route => route.path === (to.matched.at(-1)?.path ?? ''))
    if (!currentRoute?.redirect) {
      const findAuthRoute = currentRoute?.children?.find(route => route.meta?.menu !== false && auth(route.meta?.auth ?? ''))
      if (findAuthRoute) {
        return findAuthRoute
      }
    }
  })
}

// 最大化
function setupMaximize(router: Router) {
  router.afterEach((to, from) => {
    const appSettingsStore = useAppSettingsStore()
    if ((typeof to.meta.maximize === 'boolean' && to.meta.maximize) || (Array.isArray(to.meta.maximize) && to.meta.maximize[0])) {
      appSettingsStore.setMainPageMaximize(true)
    }
    else if ((typeof from.meta.maximize === 'boolean' && from.meta.maximize) || (Array.isArray(from.meta.maximize) && from.meta.maximize[0])) {
      appSettingsStore.setMainPageMaximize(false)
    }
  })
}

// 进度条
function setupProgress(router: Router) {
  const { isLoading } = useNProgress()
  router.beforeEach(() => {
    const appSettingsStore = useAppSettingsStore()
    if (appSettingsStore.settings.page.progress) {
      isLoading.value = true
    }
  })
  router.afterEach(() => {
    const appSettingsStore = useAppSettingsStore()
    if (appSettingsStore.settings.page.progress) {
      isLoading.value = false
    }
  })
}

// 布局
function setupLayout(router: Router) {
  router.afterEach((to) => {
    const appSettingsStore = useAppSettingsStore()
    if (to.meta.layout?.center ?? appSettingsStore.settings.app.layout.center) {
      document.body.setAttribute('data-app-layout-center', '')
    }
    else {
      document.body.removeAttribute('data-app-layout-center')
    }
    document.body.setAttribute('data-app-layout-center-scope', to.meta.layout?.centerScope ?? appSettingsStore.settings.app.layout.centerScope)
    document.body.style.setProperty('--g-app-layout-center-width', `${to.meta.layout?.centerWidth ?? appSettingsStore.settings.app.layout.centerWidth}px`)
  })
}

// 标题
function setupTitle(router: Router) {
  router.afterEach((to) => {
    const appSettingsStore = useAppSettingsStore()
    appSettingsStore.setTitle(to.matched?.at(-1)?.meta?.title ?? to.meta.title)
  })
}

// 页面保活
function setupKeepAlive(router: Router) {
  router.afterEach(async (to, from) => {
    const appKeepAliveStore = useAppKeepAliveStore()
    if (to.meta.keepAlive && !to.meta.iframe) {
      const componentName = to.matched.at(-1)?.components?.default.name
      if (componentName) {
        // 保活当前页面前，先判断是否需要清除保活，判断依据：
        // 1. 如果 to.meta.keepAlive 为 boolean 类型，并且不为 true，则需要清除保活
        // 2. 如果 to.meta.keepAlive 为 string 类型，并且与 from.name 不一致，则需要清除保活
        // 3. 如果 to.meta.keepAlive 为 array 类型，并且不包含 from.name，则需要清除保活
        // 4. 如果 to.meta.noKeepAlive 为 string 类型，并且与 from.name 一致，则需要清除保活
        // 5. 如果 to.meta.noKeepAlive 为 array 类型，并且包含 from.name，则需要清除保活
        // 6. 如果是刷新页面，则需要清除保活
        let shouldClear = false
        if (typeof to.meta.keepAlive === 'boolean') {
          shouldClear = !to.meta.keepAlive
        }
        else if (typeof to.meta.keepAlive === 'string') {
          shouldClear = to.meta.keepAlive !== from.name
        }
        else if (Array.isArray(to.meta.keepAlive)) {
          shouldClear = !to.meta.keepAlive.includes(from.name as string)
        }
        if (to.meta.noKeepAlive) {
          if (typeof to.meta.noKeepAlive === 'string') {
            shouldClear = to.meta.noKeepAlive === from.name
          }
          else if (Array.isArray(to.meta.noKeepAlive)) {
            shouldClear = to.meta.noKeepAlive.includes(from.name as string)
          }
        }
        if (from.name === 'reload') {
          shouldClear = true
        }
        if (shouldClear) {
          appKeepAliveStore.remove(componentName)
          await nextTick()
        }
        appKeepAliveStore.add(componentName)
      }
      else if (import.meta.env.DEV) {
        warnKeepAliveComponentNameMissing((to.matched.at(-1)?.components?.default as any).__file)
      }
    }
  })
}

// iframe 保活
function setupIframeCache(router: Router) {
  router.afterEach((to, from) => {
    const appIframeStore = useAppIframeStore()
    if (to.fullPath !== from.fullPath) {
      if (to.meta.iframe) {
        appIframeStore.open({
          path: to.fullPath,
          src: (to.query.iframe as string) ?? to.meta.iframe,
          title: (to.query.title as string) ?? to.meta.title,
        })
      }
      if (from.meta.iframe) {
        if (from.meta.keepAlive) {
          switch (typeof from.meta.keepAlive) {
            case 'string':
              if (from.meta.keepAlive !== to.name) {
                appIframeStore.close(from.fullPath)
              }
              break
            case 'object':
              if (!from.meta.keepAlive.includes(to.name as string)) {
                appIframeStore.close(from.fullPath)
              }
              break
          }
          if (from.meta.noKeepAlive) {
            switch (typeof from.meta.noKeepAlive) {
              case 'string':
                if (from.meta.noKeepAlive === to.name) {
                  appIframeStore.close(from.fullPath)
                }
                break
              case 'object':
                if (from.meta.noKeepAlive.includes(to.name as string)) {
                  appIframeStore.close(from.fullPath)
                }
                break
            }
          }
          if (to.name === 'reload') {
            appIframeStore.close(from.fullPath)
          }
        }
        else {
          appIframeStore.close(from.fullPath)
        }
      }
    }
  })
}

// 外链 iframe：全局校验，覆盖首次进入与 viewer 内直接修改 query 两种情况
function setupExternalLinkViewer(router: Router) {
  router.beforeEach((to) => {
    if (to.name !== 'externalLinkViewer') {
      return true
    }
    return guardExternalLinkViewer(to)
  })
}

// 其他
function setupOther(router: Router) {
  router.afterEach(() => {
    document.documentElement.scrollTop = 0
  })
}

export default function setupGuards(router: Router) {
  setupRoutes(router)
  setupExternalLinkViewer(router)
  setupRedirectAuthChildrenRoute(router)
  setupMaximize(router)
  setupProgress(router)
  setupLayout(router)
  setupTitle(router)
  setupKeepAlive(router)
  setupIframeCache(router)
  setupOther(router)
}
