import { randomUUID } from 'node:crypto'

import type { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import request from 'supertest'

import { AppModule } from '../src/app.module'
import { configureApplication } from '../src/app.setup'
import {
  AuditEventType,
  AuthChannel,
  UserStatus,
} from '../src/generated/prisma/enums'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { AuthSessionService } from '../src/modules/auth/auth-session.service'
import { PasswordProvider } from '../src/modules/auth/providers/password.provider'

const APP_ORIGIN = 'http://127.0.0.1:9000'
const CSRF_HEADERS = {
  Origin: APP_ORIGIN,
  'X-Qianshu-CSRF': '1',
  'Sec-Fetch-Site': 'same-origin',
} as const

interface MobileAuthBody {
  token: string
  tokenType: 'Bearer'
  user: {
    id: string
    username: string
    displayName: string
    mustChangePassword: boolean
  }
  permissions: string[]
  session: {
    createdAt: string
    lastActivityAt: string
    idleExpiresAt: string
    absoluteExpiresAt: string
  }
}

interface ApiErrorBody {
  code: string
  message: string
}

function createTestPassword(label: string): string {
  return `${label}-${randomUUID().slice(0, 8)}`
}

function bearer(token: string): string {
  return `Bearer ${token}`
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

describe('Mobile auth API with Bearer sessions and PostgreSQL', () => {
  let application: INestApplication
  let prisma: PrismaService
  let passwordProvider: PasswordProvider
  let sessionService: AuthSessionService
  const createdUserIds: string[] = []

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile()
    application = moduleRef.createNestApplication()
    configureApplication(application, { nodeEnvironment: 'test' })
    await application.init()
    prisma = application.get(PrismaService)
    passwordProvider = application.get(PasswordProvider)
    sessionService = application.get(AuthSessionService)
  })

  afterEach(async () => {
    await prisma.authRateLimit.deleteMany()
    if (createdUserIds.length > 0) {
      const userIds = createdUserIds.splice(0)
      await prisma.auditEvent.deleteMany({
        where: { actorUserId: { in: userIds } },
      })
      await prisma.user.updateMany({
        where: { id: { in: userIds } },
        data: {
          status: UserStatus.ACTIVE,
          disabledAt: null,
          disabledByUserId: null,
        },
      })
      await prisma.user.deleteMany({ where: { id: { in: userIds } } })
    }
  })

  afterAll(async () => {
    await application.close()
  })

  async function createUser(options: { mustChangePassword?: boolean } = {}) {
    const suffix = randomUUID()
    const password = createTestPassword('Init')
    const user = await prisma.user.create({
      data: {
        username: `mobile-e2e-${suffix}`,
        usernameNormalized: `mobile-e2e-${suffix}`,
        displayName: 'Mobile E2E',
        passwordHash: await passwordProvider.hash(password),
        passwordChangedAt: new Date(),
        mustChangePassword: options.mustChangePassword ?? false,
        profile: { create: {} },
      },
    })
    const systemRole = await prisma.role.findUniqueOrThrow({
      where: { code: 'system_admin' },
    })
    await prisma.userRole.create({
      data: { userId: user.id, roleId: systemRole.id },
    })
    createdUserIds.push(user.id)
    return { password, user }
  }

  async function loginMobile(username: string, password: string) {
    const response = await request(application.getHttpServer())
      .post('/api/mobile/auth/login')
      .send({ username, password })
      .expect(200)
    return {
      body: response.body as MobileAuthBody,
      response,
    }
  }

  it('logs in without Cookie/CSRF, returns a MOBILE bearer token and uses existing business routes', async () => {
    const { password, user } = await createUser()
    const { body, response } = await loginMobile(user.username, password)

    expect(response.headers['cache-control']).toBe('private, no-store')
    expect(response.headers['set-cookie']).toBeUndefined()
    expect(body.tokenType).toBe('Bearer')
    expect(body.token).toMatch(/^[0-9a-f-]{36}\.[A-Za-z0-9_-]{43}$/u)
    expect(body.user).toEqual({
      id: user.id,
      username: user.username,
      displayName: user.displayName,
      mustChangePassword: false,
    })
    expect(body.permissions).toContain('users:read')

    const me = await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(body.token))
      .expect(200)
    expect((me.body as { user: { id: string } }).user.id).toBe(user.id)

    // 验证全局 Bearer 支持：现有业务接口不复制 BFF，也能用 MOBILE 会话访问。
    const users = await request(application.getHttpServer())
      .get('/api/users?page=1&pageSize=20')
      .set('Authorization', bearer(body.token))
      .expect(200)
    expect((users.body as { page: number; pageSize: number }).page).toBe(1)

    const session = await prisma.authSession.findFirstOrThrow({
      where: { userId: user.id, revokedAt: null },
    })
    expect(session.channel).toBe(AuthChannel.MOBILE)

    const audit = await prisma.auditEvent.findFirstOrThrow({
      where: {
        actorUserId: user.id,
        eventType: AuditEventType.AUTH_LOGIN_SUCCEEDED,
      },
    })
    expect(audit.clientChannel).toBe(AuthChannel.MOBILE)
  })

  it('rejects cross-channel tokens and does not treat a mobile token as a web cookie', async () => {
    const { password, user } = await createUser()
    const { body: mobile } = await loginMobile(user.username, password)

    const webLogin = await request(application.getHttpServer())
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: user.username, password })
      .expect(200)
    const webToken = /^qianshu_session_dev=([^;]+)/u
      .exec(readSetCookie(webLogin))?.[1]
    expect(webToken).toBeDefined()

    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(webToken ?? ''))
      .expect(401)

    await request(application.getHttpServer())
      .get('/api/auth/me')
      .set('Cookie', `qianshu_session_dev=${mobile.token}`)
      .expect(401)

    const mpSession = await prisma.$transaction(transaction =>
      sessionService.createInTransaction(
        transaction,
        {
          id: user.id,
          username: user.username,
          displayName: user.displayName,
          mustChangePassword: false,
          authVersion: user.authVersion,
        },
        { channel: 'MP' },
      ),
    )
    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(mpSession.tokenValue))
      .expect(401)
  })

  it('logs out only the current session and rejects a revoked token afterwards', async () => {
    const { password, user } = await createUser()
    const { body: first } = await loginMobile(user.username, password)
    const { body: second } = await loginMobile(user.username, password)

    await request(application.getHttpServer())
      .post('/api/mobile/auth/logout')
      .set('Authorization', bearer(first.token))
      .expect(204)

    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(first.token))
      .expect(401)
    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(second.token))
      .expect(200)

    await request(application.getHttpServer())
      .post('/api/mobile/auth/logout')
      .set('Authorization', bearer(first.token))
      .expect(401)
  })

  it('logs out all sessions and invalidates existing web sessions', async () => {
    const { password, user } = await createUser()
    const { body: first } = await loginMobile(user.username, password)
    const { body: second } = await loginMobile(user.username, password)
    const webLogin = await request(application.getHttpServer())
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username: user.username, password })
      .expect(200)
    const cookie = readSetCookie(webLogin).split(';', 1)[0]
    expect(cookie).toMatch(/^qianshu_session_dev=/u)

    await request(application.getHttpServer())
      .post('/api/mobile/auth/logout-all')
      .set('Authorization', bearer(first.token))
      .expect(204)

    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(second.token))
      .expect(401)
    await request(application.getHttpServer())
      .get('/api/auth/me')
      .set('Cookie', cookie ?? '')
      .expect(401)
  })

  it('enforces mustChangePassword and returns a new MOBILE token after password change', async () => {
    const { password, user } = await createUser({ mustChangePassword: true })
    const { body: login } = await loginMobile(user.username, password)
    expect(login.user.mustChangePassword).toBe(true)

    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(login.token))
      .expect(200)

    await request(application.getHttpServer())
      .get('/api/users?page=1&pageSize=20')
      .set('Authorization', bearer(login.token))
      .expect(403)
      .expect((response) => {
        expect((response.body as ApiErrorBody).code).toBe('PASSWORD_CHANGE_REQUIRED')
      })

    const newPassword = createTestPassword('Next')
    const changed = await request(application.getHttpServer())
      .post('/api/mobile/auth/password/change')
      .set('Authorization', bearer(login.token))
      .send({ newPassword })
      .expect(200)
    const changedBody = changed.body as MobileAuthBody
    expect(changedBody.token).not.toBe(login.token)
    expect(changedBody.user.mustChangePassword).toBe(false)

    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(login.token))
      .expect(401)
    await request(application.getHttpServer())
      .get('/api/mobile/auth/me')
      .set('Authorization', bearer(changedBody.token))
      .expect(200)

    const newSession = await prisma.authSession.findFirstOrThrow({
      where: { userId: user.id, revokedAt: null },
    })
    expect(newSession.channel).toBe(AuthChannel.MOBILE)

    const audit = await prisma.auditEvent.findFirstOrThrow({
      where: {
        actorUserId: user.id,
        eventType: AuditEventType.USER_PASSWORD_CHANGED,
      },
    })
    expect(audit.clientChannel).toBe(AuthChannel.MOBILE)
  })
})
