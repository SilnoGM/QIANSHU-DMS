const TOKEN_KEY = 'qianshu_mp_token'
const LOGGED_OUT_KEY = 'qianshu_mp_logged_out'

let memoryToken: string | null = null

export function getToken(): string | null {
  if (memoryToken !== null) {
    return memoryToken
  }

  try {
    const value: unknown = wx.getStorageSync(TOKEN_KEY)
    if (typeof value === 'string' && value.length > 0) {
      memoryToken = value
      return value
    }
  }
  catch {
    // 存储不可用时按未登录处理，调用方会走绑定流程。
  }

  return null
}

export function setToken(token: string): void {
  memoryToken = token
  try {
    wx.setStorageSync(TOKEN_KEY, token)
  }
  catch {
    // 仅保留内存 token；本次运行仍可用，重启后需要重新登录。
  }
}

export function clearToken(): void {
  memoryToken = null
  try {
    wx.removeStorageSync(TOKEN_KEY)
  }
  catch {
    // 忽略存储清理失败；内存 token 已清空。
  }
}

export function isLoggedOut(): boolean {
  try {
    return wx.getStorageSync(LOGGED_OUT_KEY) === '1'
  }
  catch {
    return false
  }
}

export function markLoggedOut(): void {
  try {
    wx.setStorageSync(LOGGED_OUT_KEY, '1')
  }
  catch {
    // 忽略存储失败；本次运行仍会回到登录页。
  }
}

export function clearLoggedOut(): void {
  try {
    wx.removeStorageSync(LOGGED_OUT_KEY)
  }
  catch {
    // 忽略存储失败；不影响登录结果。
  }
}
