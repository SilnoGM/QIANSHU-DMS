import { resolveApiBaseUrl } from './env'
import { getToken } from './token'

export class MpApiError extends Error {
  constructor(
    readonly statusCode: number,
    readonly code: string,
    message: string,
  ) {
    super(message)
    this.name = 'MpApiError'
  }
}

export class MpUnauthorizedError extends MpApiError {
  constructor(code = 'AUTHENTICATION_REQUIRED') {
    super(401, code, '登录已失效，请重新登录')
    this.name = 'MpUnauthorizedError'
  }
}

export interface RequestOptions {
  method?: 'GET' | 'POST' | 'DELETE'
  path: string
  data?: Record<string, unknown>
  auth?: boolean
}

type ErrorBody = {
  code?: unknown
  message?: unknown
}

export function request<T>(options: RequestOptions): Promise<T> {
  return new Promise<T>((resolve, reject) => {
    const header: Record<string, string> = {
      'content-type': 'application/json',
    }
    if (options.auth !== false) {
      const token = getToken()
      if (token !== null) {
        header.authorization = `Bearer ${token}`
      }
    }

    wx.request({
      url: `${resolveApiBaseUrl()}${options.path}`,
      method: options.method ?? 'GET',
      data: options.data,
      header,
      timeout: 15_000,
      success: (response) => {
        const statusCode = response.statusCode
        if (statusCode >= 200 && statusCode < 300) {
          resolve(response.data as unknown as T)
          return
        }

        const body = response.data as unknown as ErrorBody | undefined
        const code = typeof body?.code === 'string'
          ? body.code
          : 'REQUEST_FAILED'
        const message = typeof body?.message === 'string'
          ? body.message
          : '请求失败，请稍后重试'

        if (statusCode === 401) {
          reject(new MpUnauthorizedError(code))
          return
        }

        reject(new MpApiError(statusCode, code, message))
      },
      fail: (error) => {
        reject(new MpApiError(
          0,
          'NETWORK_ERROR',
          error.errMsg || '网络连接失败，请检查网络',
        ))
      },
    })
  })
}
