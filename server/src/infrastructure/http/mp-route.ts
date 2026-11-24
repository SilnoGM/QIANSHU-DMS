const MP_ROUTE_PREFIX = '/api/mp/'
const MP_PRE_AUTH_PATHS = new Set([
  '/api/mp/auth/login',
  '/api/mp/auth/bind',
])

type RequestWithPath = {
  url?: unknown
  originalUrl?: unknown
}

function readRequestPath(request: unknown): string | null {
  if (typeof request !== 'object' || request === null) {
    return null
  }

  for (const key of ['url', 'originalUrl'] as const) {
    try {
      const value = Reflect.get(request as RequestWithPath, key)
      if (typeof value === 'string' && value.length > 0) {
        return value.split('?')[0] ?? ''
      }
    }
    catch {
      return null
    }
  }

  return null
}

/**
 * 小程序路由判定只认 `/api/mp/` 前缀，且大小写不敏感。
 *
 * 不做 URL 解码：编码或大小写变体无法命中前缀时会回到 Web 的 Cookie 校验，
 * 失败方向是拒绝而不是放行。
 */
export function isMpRoutePath(path: unknown): boolean {
  return typeof path === 'string'
    && path.toLowerCase().startsWith(MP_ROUTE_PREFIX)
}

export function isMpRequest(request: unknown): boolean {
  const path = readRequestPath(request)
  return path !== null && isMpRoutePath(path)
}

/**
 * 预登录接口：小程序尚未取得 Bearer 时必须能调用这两个公开端点。
 * 它们仍只接受微信一次性 code，且返回内容不包含任何现有会话数据。
 */
export function isMpPreAuthRequest(request: unknown): boolean {
  const path = readRequestPath(request)
  return path !== null && MP_PRE_AUTH_PATHS.has(path.toLowerCase())
}
