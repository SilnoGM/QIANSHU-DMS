import type { ExecutionContext } from '@nestjs/common'
import type { Reflector } from '@nestjs/core'

import { ApiException } from '../../../infrastructure/http/api.exception'
import { getOptionalRequestAuthContext } from '../../auth/auth-context'
import type { AuthSessionService } from '../../auth/auth-session.service'
import { MpAuthenticationGuard } from './mp-authentication.guard'

const NOW = new Date('2026-11-24T00:00:00.000Z')

const MP_SESSION = {
  id: 'session-1',
  userId: '8ac94425-c78c-4b32-ae2d-e3ce808b0275',
  username: 'mp-admin',
  displayName: '小程序测试管理员',
  channel: 'MP' as const,
  mpIdentityId: 'e8acf4bf-51b9-4fbf-a2eb-4b107fbec1e1',
  mustChangePassword: false,
  createdAt: NOW,
  lastActivityAt: NOW,
  idleExpiresAt: NOW,
  absoluteExpiresAt: NOW,
}

function createContext(request: object): ExecutionContext {
  return {
    getHandler: () => ({}),
    getClass: () => ({}),
    switchToHttp: () => ({
      getRequest: <T = unknown>() => request as T,
    }),
  } as unknown as ExecutionContext
}

function createFixture(options: {
  isPublic?: boolean
  session?: unknown
} = {}) {
  const reflector = {
    getAllAndOverride: jest.fn(() => options.isPublic ?? false),
  } as unknown as Reflector
  const sessions = {
    authenticate: jest.fn().mockResolvedValue(options.session ?? null),
  }

  const guard = new MpAuthenticationGuard(
    reflector,
    sessions as unknown as AuthSessionService,
  )
  return { guard, sessions }
}

function expectRejected(run: () => Promise<unknown>): Promise<void> {
  return expect(run()).rejects.toMatchObject({
    status: 401,
    code: 'AUTHENTICATION_REQUIRED',
  })
}

describe('MpAuthenticationGuard', () => {
  it('ignores non-mp routes', async () => {
    const fixture = createFixture()

    await expect(
      fixture.guard.canActivate(createContext({
        url: '/api/invoice-requests',
        headers: { authorization: 'Bearer token' },
      })),
    ).resolves.toBe(true)
    expect(fixture.sessions.authenticate).not.toHaveBeenCalled()
  })

  it('lets public mp routes through without a token', async () => {
    const fixture = createFixture({ isPublic: true })

    await expect(
      fixture.guard.canActivate(createContext({
        url: '/api/mp/auth/login',
        headers: {},
      })),
    ).resolves.toBe(true)
    expect(fixture.sessions.authenticate).not.toHaveBeenCalled()
  })

  it('rejects mp routes without a bearer token', async () => {
    const fixture = createFixture()
    const request = { url: '/api/mp/auth/me', headers: {} }

    await expectRejected(() => fixture.guard.canActivate(createContext(request)))
  })

  it.each([
    'Basic token',
    'Bearer',
    'Bearer ',
    'bearerxtoken',
  ])('rejects malformed authorization: %s', async (authorization) => {
    const fixture = createFixture()
    const request = {
      url: '/api/mp/auth/me',
      headers: { authorization },
    }

    await expectRejected(() => fixture.guard.canActivate(createContext(request)))
  })

  it('rejects web sessions used as bearer', async () => {
    const fixture = createFixture({
      session: { ...MP_SESSION, channel: 'WEB' },
    })
    const request = {
      url: '/api/mp/auth/me',
      headers: { authorization: 'Bearer token' },
    }

    await expectRejected(() => fixture.guard.canActivate(createContext(request)))
  })

  it('attaches an MP session context', async () => {
    const fixture = createFixture({ session: MP_SESSION })
    const request = {
      url: '/api/mp/auth/me',
      headers: { authorization: 'Bearer token' },
    }

    await expect(
      fixture.guard.canActivate(createContext(request)),
    ).resolves.toBe(true)

    expect(getOptionalRequestAuthContext(request)).toMatchObject({
      userId: MP_SESSION.userId,
      channel: 'MP',
      mpIdentityId: MP_SESSION.mpIdentityId,
    })
  })

  it('rejects when header reading throws', async () => {
    const fixture = createFixture()
    const request = {
      url: '/api/mp/auth/me',
      get headers(): never {
        throw new Error('boom')
      },
    }

    await expectRejected(() => fixture.guard.canActivate(createContext(request)))
  })

  it('rejects unknown session service errors as 401 only when no session is returned', async () => {
    const fixture = createFixture()
    fixture.sessions.authenticate.mockResolvedValue(null)
    const request = {
      url: '/api/mp/auth/me',
      headers: { authorization: 'Bearer token' },
    }

    await expectRejected(() => fixture.guard.canActivate(createContext(request)))
  })

  it('reports authentication errors with a stable public message', async () => {
    const fixture = createFixture()
    const request = { url: '/api/mp/auth/me', headers: {} }

    const error = await fixture.guard
      .canActivate(createContext(request))
      .catch((caught: unknown) => caught)

    expect(error).toBeInstanceOf(ApiException)
    expect((error as ApiException).publicMessage).toBe('需要登录')
  })
})
