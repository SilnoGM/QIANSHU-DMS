import { randomUUID } from 'node:crypto'

import type { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import request from 'supertest'

import { AppModule } from '../src/app.module'
import { configureApplication } from '../src/app.setup'
import {
  AuditEventType,
  AuthChannel,
  SessionRevokedReason,
  UserStatus,
} from '../src/generated/prisma/enums'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { PasswordProvider } from '../src/modules/auth/providers/password.provider'
import {
  WECHAT_CONFIG,
  WECHAT_FETCH,
  type WechatFetch,
} from '../src/modules/mp-auth/wechat/wechat-code2session.client'

const APP_ORIGIN = 'http://127.0.0.1:9000'
const CSRF_HEADERS = {
  Origin: APP_ORIGIN,
  'X-Qianshu-CSRF': '1',
  'Sec-Fetch-Site': 'same-origin',
} as const
// 测试固定 appid/secret 只注入被 mock 的 WECHAT_CONFIG，真实 .env 值不进入断言。
const MOCK_APP_ID = 'wx-e2e-app-id'
const MOCK_APP_SECRET = 'wx-e2e-app-secret'
const OPENID_PREFIX = 'o6zAJs7L6fsvm2fL9ttLtzt'

interface MpUserBody {
  id: string
  username: string
  displayName: string
  mustChangePassword: boolean
  mobileE164: string | null
  email: string | null
  avatarAssetId: string | null
  lastLoginAt: string | null
}

interface MpBindingBody {
  id: string
  maskedOpenid: string
  boundAt: string
  lastLoginAt: string | null
  current: boolean
}

interface MpMeBody {
  user: MpUserBody
  permissions: string[]
  bindings: MpBindingBody[]
  currentBindingId: string | null
}

interface MpLoginBody {
  status: 'BOUND' | 'UNBOUND'
  token?: string
  me?: MpMeBody
}

interface MpBindBody {
  token: string
  me: MpMeBody
  addedBinding: boolean
}

interface MpBindingsBody {
  items: MpBindingBody[]
}

interface ApiErrorBody {
  code: string
  message: string
}

function readResponseBody<T>(response: { body: unknown }): T {
  return response.body as T
}

function readSetCookie(response: { headers: Record<string, unknown> }): string {
  const setCookie = response.headers['set-cookie']
  if (!Array.isArray(setCookie)) {
    throw new Error('Expected a Session Set-Cookie header')
  }

  return setCookie
    .filter((value): value is string => typeof value === 'string')
    .join(';')
}

/** 生成落在 8..20 边界内且每次运行不同的密码，避免撞上 DTO 长度校验。 */
function createTestPassword(label: string): string {
  return `${label}-${randomUUID().slice(0, 8)}`
}

function truncateOpenid(openid: string): string {
  return `${openid.slice(0, 4)}…${openid.slice(-4)}`
}

describe('Mini Program auth API with Bearer sessions and PostgreSQL', () => {
  let application: INestApplication
  let prisma: PrismaService
  let passwordProvider: PasswordProvider
  let fetchMock: jest.Mock<Promise<Response>, [string, RequestInit?]>
  let codeToOpenid: Map<string, string>
  const createdUserIds: string[] = []

  beforeAll(async () => {
    codeToOpenid = new Map()
    fetchMock = jest.fn<Promise<Response>, [string, RequestInit?]>()
    fetchMock.mockImplementation((input) => {
      const url = new URL(input)
      const code = url.searchParams.get('js_code')
      const openid = code === null
        ? undefined
        : codeToOpenid.get(code)

      if (openid === undefined) {
        return Promise.resolve(new Response(
          JSON.stringify({ errcode: 40029, errmsg: 'invalid code' }),
          { status: 200, headers: { 'content-type': 'application/json' } },
        ))
      }

      return Promise.resolve(new Response(
        JSON.stringify({ openid, session_key: 'e2e-must-not-leak' }),
        { status: 200, headers: { 'content-type': 'application/json' } },
      ))
    })

    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    })
      .overrideProvider(WECHAT_FETCH)
      .useValue(fetchMock as unknown as WechatFetch)
      .overrideProvider(WECHAT_CONFIG)
      .useValue({ appId: MOCK_APP_ID, appSecret: MOCK_APP_SECRET })
      .compile()

    application = moduleRef.createNestApplication()
    configureApplication(application, { nodeEnvironment: 'test' })
    await application.init()
    prisma = application.get(PrismaService)
    passwordProvider = application.get(PasswordProvider)
  })

  afterEach(async () => {
    // 绑定失败与密码错误都会占用限流桶；每个场景结束后清空，避免相互继承封锁。
    await prisma.authRateLimit.deleteMany()

    if (createdUserIds.length > 0) {
      const userIds = createdUserIds.splice(0)
      // Audit actor 外键为 RESTRICT；先清理本套件产生的事件再删用户。
      await prisma.auditEvent.deleteMany({
        where: { actorUserId: { in: userIds } },
      })
      // 禁用场景包含 User 自关联，恢复为合法状态后才能稳定删除。
      await prisma.user.updateMany({
        where: { id: { in: userIds } },
        data: {
          status: UserStatus.ACTIVE,
          disabledAt: null,
          disabledByUserId: null,
        },
      })
      await prisma.mpIdentity.deleteMany({
        where: { userId: { in: userIds } },
      })
      await prisma.user.deleteMany({
        where: { id: { in: userIds } },
      })
    }
  })

  afterAll(async () => {
    await application.close()
  })

  function newOpenid(): string {
    return `${OPENID_PREFIX}${randomUUID().replaceAll('-', '').slice(0, 8)}`
  }

  function newCode(openid: string): string {
    const code = `e2e-code-${randomUUID()}`
    codeToOpenid.set(code, openid)
    return code
  }

  async function createUser(options: { systemAdmin?: boolean } = {}) {
    const suffix = randomUUID()
    const password = createTestPassword('Mp')
    const user = await prisma.user.create({
      data: {
        username: `mp-e2e-${suffix}`,
        usernameNormalized: `mp-e2e-${suffix}`,
        displayName: 'MP E2E',
        passwordHash: await passwordProvider.hash(password),
        passwordChangedAt: new Date(),
        mustChangePassword: false,
        profile: { create: {} },
      },
    })
    createdUserIds.push(user.id)

    if (options.systemAdmin === true) {
      const systemRole = await prisma.role.findUniqueOrThrow({
        where: { code: 'system_admin' },
      })
      await prisma.userRole.create({
        data: { userId: user.id, roleId: systemRole.id },
      })
    }

    return { user, password }
  }

  function loginMp(openid: string) {
    return request(application.getHttpServer())
      .post('/api/mp/auth/login')
      .send({ code: newCode(openid) })
  }

  function bindMp(input: {
    openid: string
    username: string
    password: string
  }) {
    return request(application.getHttpServer())
      .post('/api/mp/auth/bind')
      .send({
        code: newCode(input.openid),
        username: input.username,
        password: input.password,
      })
  }

  function meWithToken(token: string) {
    return request(application.getHttpServer())
      .get('/api/mp/auth/me')
      .set('Authorization', `Bearer ${token}`)
  }

  function lastWechatRequestUrl(): URL {
    const call = fetchMock.mock.calls.at(-1)
    if (call === undefined) {
      throw new Error('Expected a WeChat code2session request')
    }
    return new URL(call[0])
  }

  it('returns UNBOUND for an unbound openid without issuing any session', async () => {
    const openid = newOpenid()

    const response = await loginMp(openid).expect(200)

    expect(readResponseBody<MpLoginBody>(response)).toEqual({
      status: 'UNBOUND',
    })
    expect(response.headers['cache-control']).toBe('private, no-store')
    expect(response.headers['set-cookie']).toBeUndefined()
    expect(JSON.stringify(response.body)).not.toContain(openid)

    const wechatRequest = lastWechatRequestUrl()
    expect(wechatRequest.protocol).toBe('https:')
    expect(wechatRequest.hostname).toBe('api.weixin.qq.com')
    expect(wechatRequest.searchParams.get('appid')).toBe(MOCK_APP_ID)
    expect(wechatRequest.searchParams.get('secret')).toBe(MOCK_APP_SECRET)
    expect(wechatRequest.searchParams.get('grant_type')).toBe(
      'authorization_code',
    )

    expect(
      await prisma.mpIdentity.count({ where: { openid } }),
    ).toBe(0)
  })

  it('maps an invalid code to the fixed 400 contract', async () => {
    const response = await request(application.getHttpServer())
      .post('/api/mp/auth/login')
      .send({ code: `unknown-${randomUUID()}` })
      .expect(400)

    expect(readResponseBody<ApiErrorBody>(response).code).toBe(
      'WECHAT_CODE_INVALID',
    )
  })

  it('binds the first WeChat and keeps Bearer and Cookie channels separate', async () => {
    const { user, password } = await createUser()
    const openid = newOpenid()

    const bindResponse = await bindMp({
      openid,
      username: user.username,
      password,
    }).expect(200)
    const bindBody = readResponseBody<MpBindBody>(bindResponse)

    expect(bindBody.addedBinding).toBe(true)
    expect(bindBody.token.length).toBeGreaterThan(0)
    expect(JSON.stringify(bindResponse.body)).not.toContain(openid)
    expect(JSON.stringify(bindResponse.body)).not.toContain(
      'e2e-must-not-leak',
    )
    expect(bindResponse.headers['set-cookie']).toBeUndefined()
    expect(Object.keys(bindBody).sort()).toEqual([
      'addedBinding',
      'me',
      'token',
    ])
    expect(bindBody.me.user).toMatchObject({
      id: user.id,
      username: user.username,
      displayName: user.displayName,
      mustChangePassword: false,
      mobileE164: null,
      email: null,
      avatarAssetId: null,
    })
    expect(typeof bindBody.me.user.lastLoginAt).toBe('string')
    expect(bindBody.me.currentBindingId).toBe(bindBody.me.bindings[0]?.id)
    expect(bindBody.me.bindings).toHaveLength(1)
    expect(bindBody.me.bindings[0]?.maskedOpenid).toBe(truncateOpenid(openid))
    expect(typeof bindBody.me.bindings[0]?.lastLoginAt).toBe('string')
    expect(bindBody.me.bindings[0]?.current).toBe(true)

    const meResponse = await meWithToken(bindBody.token).expect(200)
    expect(meResponse.headers['cache-control']).toBe('private, no-store')
    const meBody = readResponseBody<MpMeBody>(meResponse)
    expect(meBody.user.id).toBe(user.id)
    expect(meBody.currentBindingId).toBe(bindBody.me.currentBindingId)
    expect(JSON.stringify(meBody)).not.toContain(openid)

    await request(application.getHttpServer())
      .get('/api/mp/auth/me')
      .expect(401)
      .expect((response) => {
        expect(readResponseBody<ApiErrorBody>(response).code).toBe(
          'AUTHENTICATION_REQUIRED',
        )
      })

    // Web 会话的 token 即使被当作 Bearer 发送，也必须因通道不符被拒绝。
    const webLogin = await request(application.getHttpServer())
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: user.username, password })
      .expect(200)
    const webCookiePair = readSetCookie(webLogin).split(';', 1)[0] ?? ''
    const webToken = webCookiePair.slice('qianshu_session_dev='.length)
    expect(webToken.length).toBeGreaterThan(0)

    await request(application.getHttpServer())
      .get('/api/mp/auth/me')
      .set('Authorization', `Bearer ${webToken}`)
      .expect(401)
      .expect((response) => {
        expect(readResponseBody<ApiErrorBody>(response).code).toBe(
          'AUTHENTICATION_REQUIRED',
        )
      })

    // 小程序前缀同样不接受 Cookie：MpAuthenticationGuard 只认 Bearer。
    await request(application.getHttpServer())
      .get('/api/mp/auth/me')
      .set('Cookie', webCookiePair)
      .expect(401)
  })

  it('returns self profile fields and serves avatar only over Bearer', async () => {
    const { user, password } = await createUser()
    const email = `mp-e2e-${randomUUID()}@example.com`
    const mobileE164 = `+8869${Date.now().toString().slice(-8)}`
    await prisma.userProfile.update({
      where: { userId: user.id },
      data: { email, emailNormalized: email.toLowerCase(), mobileE164 },
    })
    const openid = newOpenid()

    const bindBody = readResponseBody<MpBindBody>(
      await bindMp({ openid, username: user.username, password }).expect(200),
    )
    const meBody = readResponseBody<MpMeBody>(
      await meWithToken(bindBody.token).expect(200),
    )

    expect(meBody.user).toMatchObject({
      mobileE164,
      email,
      avatarAssetId: null,
    })
    expect(typeof meBody.user.lastLoginAt).toBe('string')

    const avatarResponse = await request(application.getHttpServer())
      .get('/api/mp/profile/avatar')
      .set('Authorization', `Bearer ${bindBody.token}`)
      .expect(404)
    expect(readResponseBody<ApiErrorBody>(avatarResponse).code).toBe(
      'MP_AVATAR_NOT_FOUND',
    )
    expect(avatarResponse.headers['cache-control']).toBe('private, no-store')

    await request(application.getHttpServer())
      .get('/api/mp/profile/avatar')
      .expect(401)

    const webLogin = await request(application.getHttpServer())
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: user.username, password })
      .expect(200)
    const webCookiePair = readSetCookie(webLogin).split(';', 1)[0] ?? ''
    const webToken = webCookiePair.slice('qianshu_session_dev='.length)

    await request(application.getHttpServer())
      .get('/api/mp/profile/avatar')
      .set('Authorization', `Bearer ${webToken}`)
      .expect(401)
  })

  it('keeps a repeated bind idempotent and records one MP audit event', async () => {
    const { user, password } = await createUser()
    const openid = newOpenid()

    const first = readResponseBody<MpBindBody>(
      await bindMp({ openid, username: user.username, password }).expect(200),
    )
    const secondResponse = await bindMp({
      openid,
      username: user.username,
      password,
    }).expect(200)
    const second = readResponseBody<MpBindBody>(secondResponse)

    expect(second.addedBinding).toBe(false)
    expect(second.me.bindings).toHaveLength(1)
    expect(second.me.bindings[0]?.id).toBe(first.me.bindings[0]?.id)
    expect(
      await prisma.mpIdentity.count({ where: { userId: user.id } }),
    ).toBe(1)

    const boundEvents = await prisma.auditEvent.findMany({
      where: {
        eventType: AuditEventType.MP_IDENTITY_BOUND,
        actorUserId: user.id,
      },
    })
    expect(boundEvents).toHaveLength(1)
    expect(boundEvents[0]).toMatchObject({
      clientChannel: AuthChannel.MP,
      targetType: 'MpIdentity',
      targetId: first.me.bindings[0]?.id,
      metadata: { source: 'SELF' },
    })

    const loginResponse = await loginMp(openid).expect(200)
    const loginBody = readResponseBody<MpLoginBody>(loginResponse)
    expect(loginBody.status).toBe('BOUND')
    expect(loginBody.token).toEqual(expect.any(String))
    expect(loginBody.me?.currentBindingId).toBe(first.me.bindings[0]?.id)
    expect(Object.keys(loginBody).sort()).toEqual(['me', 'status', 'token'])

    const binding = await prisma.mpIdentity.findUniqueOrThrow({
      where: { id: first.me.bindings[0]?.id ?? '' },
    })
    expect(binding.lastLoginAt).not.toBeNull()

    const loginEvents = await prisma.auditEvent.findMany({
      where: {
        eventType: AuditEventType.AUTH_LOGIN_SUCCEEDED,
        actorUserId: user.id,
      },
    })
    // 每次 bind 与静默登录都签发 MP 会话，因此这里只断言通道，不锁定事件条数。
    expect(loginEvents.length).toBeGreaterThan(0)
    expect(
      loginEvents.every(event => event.clientChannel === AuthChannel.MP),
    ).toBe(true)
  })

  it('rejects binding one WeChat to a second account', async () => {
    const owner = await createUser()
    const other = await createUser()
    const openid = newOpenid()

    await bindMp({
      openid,
      username: owner.user.username,
      password: owner.password,
    }).expect(200)

    const conflict = await bindMp({
      openid,
      username: other.user.username,
      password: other.password,
    }).expect(409)
    expect(readResponseBody<ApiErrorBody>(conflict).code).toBe(
      'MP_IDENTITY_ALREADY_BOUND',
    )

    const bindings = await prisma.mpIdentity.findMany({
      where: { openid },
    })
    expect(bindings).toHaveLength(1)
    expect(bindings[0]?.userId).toBe(owner.user.id)
  })

  it('rejects a bind with wrong credentials without creating a binding', async () => {
    const { user } = await createUser()
    const openid = newOpenid()

    const response = await bindMp({
      openid,
      username: user.username,
      password: createTestPassword('Wrong'),
    }).expect(401)

    expect(readResponseBody<ApiErrorBody>(response).code).toBe(
      'INVALID_CREDENTIALS',
    )
    expect(
      await prisma.mpIdentity.count({ where: { openid } }),
    ).toBe(0)
  })

  it('enforces the per-account binding limit', async () => {
    const { user, password } = await createUser()

    for (let index = 0; index < 3; index += 1) {
      await bindMp({
        openid: newOpenid(),
        username: user.username,
        password,
      }).expect(200)
    }

    const conflict = await bindMp({
      openid: newOpenid(),
      username: user.username,
      password,
    }).expect(409)
    expect(readResponseBody<ApiErrorBody>(conflict).code).toBe(
      'MP_BINDING_LIMIT_REACHED',
    )
    expect(
      await prisma.mpIdentity.count({ where: { userId: user.id } }),
    ).toBe(3)
  })

  it('deletes only the caller binding and revokes its sessions', async () => {
    const first = await createUser()
    const second = await createUser()

    const firstBind = readResponseBody<MpBindBody>(
      await bindMp({
        openid: newOpenid(),
        username: first.user.username,
        password: first.password,
      }).expect(200),
    )
    const secondBind = readResponseBody<MpBindBody>(
      await bindMp({
        openid: newOpenid(),
        username: first.user.username,
        password: first.password,
      }).expect(200),
    )
    const otherBind = readResponseBody<MpBindBody>(
      await bindMp({
        openid: newOpenid(),
        username: second.user.username,
        password: second.password,
      }).expect(200),
    )

    const firstBindingId = firstBind.me.currentBindingId ?? ''

    // 使用另一账号的 Bearer 删除绑定必须返回 404，不能暴露绑定是否存在。
    await request(application.getHttpServer())
      .delete(`/api/mp/auth/bindings/${otherBind.me.currentBindingId ?? ''}`)
      .set('Authorization', `Bearer ${secondBind.token}`)
      .expect(404)

    await request(application.getHttpServer())
      .delete(`/api/mp/auth/bindings/${firstBindingId}`)
      .set('Authorization', `Bearer ${firstBind.token}`)
      .expect(204)

    await meWithToken(firstBind.token).expect(401)
    await meWithToken(secondBind.token).expect(200)
    await meWithToken(otherBind.token).expect(200)

    const bindings = readResponseBody<MpBindingsBody>(
      await request(application.getHttpServer())
        .get('/api/mp/auth/bindings')
        .set('Authorization', `Bearer ${secondBind.token}`)
        .expect(200),
    )
    expect(bindings.items).toHaveLength(1)
    expect(bindings.items[0]?.id).not.toBe(firstBindingId)

    await request(application.getHttpServer())
      .delete(`/api/mp/auth/bindings/${firstBindingId}`)
      .set('Authorization', `Bearer ${secondBind.token}`)
      .expect(404)

    const revoked = await prisma.authSession.findMany({
      where: { userId: first.user.id, mpIdentityId: null },
    })
    expect(revoked.length).toBeGreaterThan(0)
    expect(revoked.every(session =>
      session.revokedAt !== null
      && session.revokedReason === SessionRevokedReason.LOGOUT,
    )).toBe(true)

    const unbindEvents = await prisma.auditEvent.findMany({
      where: {
        eventType: AuditEventType.MP_IDENTITY_UNBOUND,
        actorUserId: first.user.id,
      },
    })
    expect(unbindEvents).toHaveLength(1)
    expect(unbindEvents[0]).toMatchObject({
      clientChannel: AuthChannel.MP,
      targetId: firstBindingId,
      metadata: { source: 'SELF' },
    })
  })

  it('rejects login for a bound account that was disabled', async () => {
    const { user, password } = await createUser()
    const openid = newOpenid()

    await bindMp({ openid, username: user.username, password }).expect(200)
    await prisma.user.update({
      where: { id: user.id },
      data: {
        status: UserStatus.DISABLED,
        disabledAt: new Date(),
        disabledByUserId: user.id,
      },
    })

    const response = await loginMp(openid).expect(403)
    expect(readResponseBody<ApiErrorBody>(response).code).toBe(
      'MP_ACCOUNT_UNAVAILABLE',
    )
  })

  it('clears every binding when an administrator resets the password', async () => {
    const target = await createUser()
    const admin = await createUser({ systemAdmin: true })
    const openid = newOpenid()

    const bindBody = readResponseBody<MpBindBody>(
      await bindMp({
        openid,
        username: target.user.username,
        password: target.password,
      }).expect(200),
    )

    const adminBrowser = request.agent(application.getHttpServer())
    await adminBrowser
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: admin.user.username, password: admin.password })
      .expect(200)

    await adminBrowser
      .post(`/api/users/${target.user.id}/password-reset`)
      .set(CSRF_HEADERS)
      .send({
        newPassword: createTestPassword('Reset'),
        mustChangePassword: false,
      })
      .expect(200)

    // 管理员重置会同时递增 authVersion、吊销会话并删除全部小程序绑定。
    await meWithToken(bindBody.token).expect(401)
    expect(
      await prisma.mpIdentity.count({ where: { userId: target.user.id } }),
    ).toBe(0)

    const relogin = await loginMp(openid).expect(200)
    expect(readResponseBody<MpLoginBody>(relogin)).toEqual({
      status: 'UNBOUND',
    })

    const unbindEvents = await prisma.auditEvent.findMany({
      where: {
        eventType: AuditEventType.MP_IDENTITY_UNBOUND,
        actorUserId: admin.user.id,
      },
    })
    expect(unbindEvents).toHaveLength(1)
    expect(unbindEvents[0]).toMatchObject({
      clientChannel: AuthChannel.WEB,
      targetId: bindBody.me.currentBindingId,
      metadata: { source: 'PASSWORD_RESET' },
    })
  })

  it('still requires CSRF headers when a Cookie session reaches an MP route', async () => {
    const { user, password } = await createUser()
    const browser = request.agent(application.getHttpServer())
    await browser
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: user.username, password })
      .expect(200)

    const openid = newOpenid()
    const response = await browser
      .post('/api/mp/auth/login')
      .send({ code: newCode(openid) })
      .expect(403)

    expect(readResponseBody<ApiErrorBody>(response).code).toBe(
      'CSRF_REJECTED',
    )
    expect(
      await prisma.mpIdentity.count({ where: { openid } }),
    ).toBe(0)
  })

  it('logs out with Bearer only and revokes the session', async () => {
    const { user, password } = await createUser()
    const openid = newOpenid()
    const bindBody = readResponseBody<MpBindBody>(
      await bindMp({ openid, username: user.username, password }).expect(200),
    )

    await request(application.getHttpServer())
      .post('/api/mp/auth/logout')
      .set('Authorization', `Bearer ${bindBody.token}`)
      .send({})
      .expect(204)

    await meWithToken(bindBody.token).expect(401)

    const logoutEvents = await prisma.auditEvent.findMany({
      where: {
        eventType: AuditEventType.AUTH_LOGOUT,
        actorUserId: user.id,
      },
    })
    expect(logoutEvents).toHaveLength(1)
    expect(logoutEvents[0]?.clientChannel).toBe(AuthChannel.MP)
  })
})
