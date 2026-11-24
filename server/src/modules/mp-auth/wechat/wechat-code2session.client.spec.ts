import {
  WechatClientError,
  WechatCode2SessionClient,
  type WechatFetch,
} from './wechat-code2session.client'

const APP_ID = 'wxc777a586ba953fbb'
const APP_SECRET = 'test-app-secret'
const CODE = 'test-login-code'
const OPENID = 'o6_bmjrPTlm6_2sgVt7hMZOPfL2M'

function createClient(fetchImpl: WechatFetch): WechatCode2SessionClient {
  return new WechatCode2SessionClient(fetchImpl, {
    appId: APP_ID,
    appSecret: APP_SECRET,
  })
}

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response
}

describe('WechatCode2SessionClient', () => {
  it('只返回 openid/unionid，并固定请求微信 host', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue(jsonResponse({
        openid: OPENID,
        unionid: 'u6_bmjrPTlm6_2sgVt7hMZOPfL2M',
        session_key: 'must-not-leave-the-client',
        errcode: 0,
      }))

    const session = await createClient(fetchImpl).exchangeCode(CODE)

    expect(session).toEqual({
      openid: OPENID,
      unionid: 'u6_bmjrPTlm6_2sgVt7hMZOPfL2M',
    })
    expect(session).not.toHaveProperty('session_key')

    const url = new URL(fetchImpl.mock.calls[0]?.[0] ?? '')
    expect(url.origin).toBe('https://api.weixin.qq.com')
    expect(url.pathname).toBe('/sns/jscode2session')
    expect(url.searchParams.get('appid')).toBe(APP_ID)
    expect(url.searchParams.get('js_code')).toBe(CODE)
    expect(url.searchParams.get('grant_type')).toBe('authorization_code')
  })

  it('unionid 缺省时返回 null', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue(jsonResponse({ openid: OPENID }))

    await expect(createClient(fetchImpl).exchangeCode(CODE)).resolves.toEqual({
      openid: OPENID,
      unionid: null,
    })
  })

  it.each([
    [40029, 'INVALID_CODE'],
    [40163, 'CODE_USED'],
    [40013, 'CREDENTIALS_INVALID'],
    [40125, 'CREDENTIALS_INVALID'],
    [45011, 'RATE_LIMITED'],
    [-1, 'UNAVAILABLE'],
    [99999, 'INVALID_RESPONSE'],
  ] as const)('errcode %s 映射为 %s', async (errcode, kind) => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue(jsonResponse({ errcode, errmsg: 'vendor message' }))

    await expect(createClient(fetchImpl).exchangeCode(CODE)).rejects.toMatchObject({
      kind,
    })
  })

  it('非 2xx 响应映射为 UNAVAILABLE', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue(jsonResponse({}, 502))

    await expect(createClient(fetchImpl).exchangeCode(CODE)).rejects.toMatchObject({
      kind: 'UNAVAILABLE',
    })
  })

  it('网络失败映射为 UNAVAILABLE，且错误不含 appsecret', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockRejectedValue(new Error(`socket failed ${APP_SECRET}`))

    const error = await createClient(fetchImpl)
      .exchangeCode(CODE)
      .catch((caught: unknown) => caught)

    expect(error).toBeInstanceOf(WechatClientError)
    expect((error as WechatClientError).kind).toBe('UNAVAILABLE')
    expect((error as Error).message).not.toContain(APP_SECRET)
  })

  it('响应不是合法 JSON 时映射为 INVALID_RESPONSE', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue({
        ok: true,
        status: 200,
        json: async () => {
          throw new Error('invalid json')
        },
      } as unknown as Response)

    await expect(createClient(fetchImpl).exchangeCode(CODE)).rejects.toMatchObject({
      kind: 'INVALID_RESPONSE',
    })
  })

  it('缺少或非法 openid 时映射为 INVALID_RESPONSE', async () => {
    const missing = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
      .mockResolvedValue(jsonResponse({ openid: 'short' }))

    await expect(createClient(missing).exchangeCode(CODE)).rejects.toMatchObject({
      kind: 'INVALID_RESPONSE',
    })
  })

  it('未配置 appid/appsecret 时不发起请求', async () => {
    const fetchImpl = jest.fn<Promise<Response>, Parameters<WechatFetch>>()
    const client = new WechatCode2SessionClient(fetchImpl, {
      appId: null,
      appSecret: null,
    })

    await expect(client.exchangeCode(CODE)).rejects.toMatchObject({
      kind: 'NOT_CONFIGURED',
    })
    expect(fetchImpl).not.toHaveBeenCalled()
  })
})
