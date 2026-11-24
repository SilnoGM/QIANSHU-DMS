import { Inject, Injectable } from '@nestjs/common'

export const WECHAT_FETCH = Symbol('qianshu.wechat.fetch')
export const WECHAT_CONFIG = Symbol('qianshu.wechat.config')

/** 固定 host：不接受外部传入 baseUrl，避免把 appsecret 发往任意地址。 */
const WECHAT_CODE2SESSION_URL = 'https://api.weixin.qq.com/sns/jscode2session'
const REQUEST_TIMEOUT_MS = 10_000
const OPENID_PATTERN = /^[A-Za-z0-9_-]{10,128}$/u

const WECHAT_ERROR_CODES = {
  SYSTEM_BUSY: -1,
  INVALID_APPID: 40013,
  INVALID_CODE: 40029,
  CODE_USED: 40163,
  INVALID_SECRET: 40125,
  RATE_LIMITED: 45011,
} as const

export interface WechatConfig {
  readonly appId: string | null
  readonly appSecret: string | null
}

export type WechatFetch = (
  input: string,
  init?: RequestInit,
) => Promise<Response>

export type WechatSession = Readonly<{
  openid: string
  unionid: string | null
}>

export type WechatErrorKind =
  | 'NOT_CONFIGURED'
  | 'INVALID_CODE'
  | 'CODE_USED'
  | 'CREDENTIALS_INVALID'
  | 'RATE_LIMITED'
  | 'UNAVAILABLE'
  | 'INVALID_RESPONSE'

export class WechatClientError extends Error {
  constructor(readonly kind: WechatErrorKind) {
    // 错误消息只携带分类，绝不能包含带 appsecret/js_code 的 URL。
    super(`WeChat code2session failed: ${kind}`)
    this.name = 'WechatClientError'
  }
}

/**
 * 小程序登录凭证换取 openid。
 *
 * 只返回 openid/unionid；session_key 不落库、不返回、不进入日志。
 * 出站目标固定为 api.weixin.qq.com，超时 10 秒，错误统一收敛为固定分类。
 */
@Injectable()
export class WechatCode2SessionClient {
  constructor(
    @Inject(WECHAT_FETCH) private readonly fetchImpl: WechatFetch,
    @Inject(WECHAT_CONFIG) private readonly config: WechatConfig,
  ) {}

  async exchangeCode(code: string): Promise<WechatSession> {
    if (!this.config.appId || !this.config.appSecret) {
      throw new WechatClientError('NOT_CONFIGURED')
    }

    const url = new URL(WECHAT_CODE2SESSION_URL)
    url.searchParams.set('appid', this.config.appId)
    url.searchParams.set('secret', this.config.appSecret)
    url.searchParams.set('js_code', code)
    url.searchParams.set('grant_type', 'authorization_code')

    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), REQUEST_TIMEOUT_MS)

    try {
      let response: Response
      try {
        response = await this.fetchImpl(url.toString(), {
          method: 'GET',
          signal: controller.signal,
        })
      }
      catch {
        throw new WechatClientError('UNAVAILABLE')
      }

      if (!response.ok) {
        throw new WechatClientError('UNAVAILABLE')
      }

      let body: unknown
      try {
        body = await response.json()
      }
      catch {
        throw new WechatClientError('INVALID_RESPONSE')
      }

      return parseWechatResponse(body)
    }
    finally {
      clearTimeout(timer)
    }
  }
}

function parseWechatResponse(body: unknown): WechatSession {
  if (typeof body !== 'object' || body === null) {
    throw new WechatClientError('INVALID_RESPONSE')
  }

  const record = body as Record<string, unknown>
  const errcode = record.errcode

  if (typeof errcode === 'number' && errcode !== 0) {
    throw new WechatClientError(classifyErrorCode(errcode))
  }

  const openid = record.openid
  if (typeof openid !== 'string' || !OPENID_PATTERN.test(openid)) {
    throw new WechatClientError('INVALID_RESPONSE')
  }

  const unionid = record.unionid
  if (unionid !== undefined && unionid !== null) {
    if (typeof unionid !== 'string' || !OPENID_PATTERN.test(unionid)) {
      throw new WechatClientError('INVALID_RESPONSE')
    }
  }

  return {
    openid,
    unionid: typeof unionid === 'string' ? unionid : null,
  }
}

function classifyErrorCode(code: number): WechatErrorKind {
  switch (code) {
    case WECHAT_ERROR_CODES.INVALID_CODE:
      return 'INVALID_CODE'
    case WECHAT_ERROR_CODES.CODE_USED:
      return 'CODE_USED'
    case WECHAT_ERROR_CODES.INVALID_APPID:
    case WECHAT_ERROR_CODES.INVALID_SECRET:
      return 'CREDENTIALS_INVALID'
    case WECHAT_ERROR_CODES.RATE_LIMITED:
      return 'RATE_LIMITED'
    case WECHAT_ERROR_CODES.SYSTEM_BUSY:
      return 'UNAVAILABLE'
    default:
      return 'INVALID_RESPONSE'
  }
}
