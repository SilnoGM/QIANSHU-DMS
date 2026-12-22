const MOBILE_PRE_AUTH_PATHS = new Set(['/api/mobile/auth/login'])

function readRequestPath(request: unknown): string | null {
  if (typeof request !== 'object' || request === null) {
    return null
  }

  for (const key of ['url', 'originalUrl'] as const) {
    try {
      const value: unknown = Reflect.get(request, key)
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
 * 移动端预登录接口判定：只认精确路径 `/api/mobile/auth/login`（大小写不敏感），
 * 不做 URL 解码；编码或大小写变体无法命中时回到完整 CSRF 校验。
 */
export function isMobilePreAuthRequest(request: unknown): boolean {
  const path = readRequestPath(request)
  return path !== null && MOBILE_PRE_AUTH_PATHS.has(path.toLowerCase())
}
