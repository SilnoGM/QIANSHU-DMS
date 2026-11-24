import { MpApiError, MpUnauthorizedError, request } from './request'
import {
  clearLoggedOut,
  clearToken,
  getToken,
  markLoggedOut,
  setToken,
} from './token'
import type {
  MpBindingsResponse,
  MpBindResponse,
  MpBinding,
  MpLoginResponse,
  MpMe,
} from './types'

const ERROR_MESSAGES = new Map<string, string>([
  ['WECHAT_CODE_INVALID', '微信登录凭证已失效，请重试'],
  ['INVALID_CREDENTIALS', '工号或密码错误'],
  ['MP_IDENTITY_ALREADY_BOUND', '该微信已绑定其他账号，请联系管理员'],
  ['MP_BINDING_LIMIT_REACHED', '每个账号最多绑定 3 个微信'],
  ['MP_ACCOUNT_UNAVAILABLE', '账号已停用，请联系管理员'],
  ['MP_BINDING_REQUIRED', '当前微信尚未绑定，请先用工号密码绑定'],
  ['MP_BINDING_NOT_FOUND', '该微信绑定已不存在'],
  ['AUTH_RATE_LIMITED', '尝试次数过多，请稍后再试'],
  ['MP_AUTH_UNAVAILABLE', '小程序登录暂不可用，请联系管理员'],
  ['WECHAT_UNAVAILABLE', '微信服务暂时不可用，请稍后重试'],
  ['AUTHENTICATION_REQUIRED', '登录已失效，请重新登录'],
  ['NETWORK_ERROR', '网络连接失败，请检查网络'],
])

let cachedMe: MpMe | null = null

export function getCachedMe(): MpMe | null {
  return cachedMe
}

function wxLogin(): Promise<string> {
  return new Promise<string>((resolve, reject) => {
    wx.login({
      success: (result) => {
        if (typeof result.code === 'string' && result.code.length > 0) {
          resolve(result.code)
          return
        }
        reject(new Error('微信登录失败，请重试'))
      },
      fail: () => reject(new Error('微信登录失败，请重试')),
    })
  })
}

export async function loginSilently(): Promise<MpLoginResponse> {
  const code = await wxLogin()
  const result = await request<MpLoginResponse>({
    method: 'POST',
    path: '/mp/auth/login',
    data: { code },
    auth: false,
  })

  if (result.status === 'BOUND') {
    setToken(result.token)
    clearLoggedOut()
    cachedMe = result.me
  }

  return result
}

export async function bind(
  username: string,
  password: string,
): Promise<MpBindResponse> {
  const code = await wxLogin()
  const result = await request<MpBindResponse>({
    method: 'POST',
    path: '/mp/auth/bind',
    data: { code, username, password },
    auth: false,
  })

  setToken(result.token)
  clearLoggedOut()
  cachedMe = result.me
  return result
}

/**
 * 读取当前身份；401 时清空 token 并静默重登一次。
 * 微信绑定仍存在时直接使用重登结果；绑定已被移除则抛 MP_BINDING_REQUIRED。
 */
export async function loadMe(): Promise<MpMe> {
  try {
    const me = await request<MpMe>({ path: '/mp/auth/me' })
    cachedMe = me
    return me
  }
  catch (error) {
    if (!(error instanceof MpUnauthorizedError) && !(error instanceof MpApiError && error.statusCode === 401)) {
      throw error
    }

    clearToken()
    const relogin = await loginSilently()
    if (relogin.status === 'UNBOUND') {
      throw new MpUnauthorizedError('MP_BINDING_REQUIRED')
    }
    return relogin.me
  }
}

export async function listBindings(): Promise<MpBinding[]> {
  const response = await request<MpBindingsResponse>({
    path: '/mp/auth/bindings',
  })
  return response.items
}

export async function removeBinding(bindingId: string): Promise<void> {
  await request<void>({
    method: 'DELETE',
    path: `/mp/auth/bindings/${encodeURIComponent(bindingId)}`,
  })
}

export async function logout(): Promise<void> {
  try {
    if (getToken() !== null) {
      await request<void>({
        method: 'POST',
        path: '/mp/auth/logout',
        data: {},
      })
    }
  }
  catch {
    // 会话已失效也视为退出成功；本地状态必须清空。
  }
  finally {
    clearToken()
    cachedMe = null
    markLoggedOut()
  }
}

export function errorMessage(error: unknown): string {
  if (error instanceof MpApiError) {
    return ERROR_MESSAGES.get(error.code) ?? error.message
  }
  if (error instanceof Error && error.message.length > 0) {
    return error.message
  }
  return '操作失败，请稍后重试'
}
