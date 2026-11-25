import { errorMessage, loadMe } from './auth'
import { MpApiError } from './request'
import { ROUTES } from './routes'

/** 401 与「绑定已被移除」都视为需要重新登录，其余错误只提示不跳转。 */
export function requiresLogin(error: unknown): boolean {
  return error instanceof MpApiError
    && (error.statusCode === 401 || error.code === 'MP_BINDING_REQUIRED')
}

export function redirectToLogin(): void {
  wx.reLaunch({ url: ROUTES.login })
}

/**
 * 受保护页面的统一守卫：复用 loadMe 的静默重登能力，
 * 登录失效时回到登录页，网络等临时错误只提示，避免把用户强制踢出。
 */
export async function guardAuthenticatedPage(): Promise<void> {
  try {
    await loadMe()
  }
  catch (error) {
    if (requiresLogin(error)) {
      redirectToLogin()
      return
    }

    wx.showToast({ title: errorMessage(error), icon: 'none' })
  }
}
