import { AuditEventType, SessionRevokedReason } from '../../generated/prisma/enums'
import { maskOpenid } from './mp-identity.mask'
import {
  MpAuthService,
} from './mp-auth.service'
import {
  WechatClientError,
} from './wechat/wechat-code2session.client'

const APP_ID = 'wxc777a586ba953fbb'
const OPENID = 'o6_bmjrPTlm6_2sgVt7hMZOPfL2M'
const USER_ID = '8ac94425-c78c-4b32-ae2d-e3ce808b0275'
const OTHER_USER_ID = '3b0e0a8e-7f4f-4a1d-9f7e-2f0c4a9f6d11'
const BINDING_ID = 'e8acf4bf-51b9-4fbf-a2eb-4b107fbec1e1'
const REQUEST_ID = 'req_00000000-0000-4000-8000-000000000000'
const SOURCE_IP = '203.0.113.10'
const NOW = new Date('2026-11-24T00:00:00.000Z')
const TX = { kind: 'transaction' }

const SESSION = {
  id: 'session-1',
  userId: USER_ID,
  username: 'mp-admin',
  displayName: '小程序测试管理员',
  channel: 'MP' as const,
  mpIdentityId: BINDING_ID,
  mustChangePassword: false,
  createdAt: NOW,
  lastActivityAt: NOW,
  idleExpiresAt: NOW,
  absoluteExpiresAt: NOW,
}

const BINDING = {
  id: BINDING_ID,
  appid: APP_ID,
  openid: OPENID,
  userId: USER_ID,
  lastLoginAt: NOW,
  createdAt: NOW,
}

const PROFILE_SNAPSHOT = {
  lastLoginAt: NOW,
  mobileE164: '886912345678',
  email: 'mp@example.com',
  avatarAssetId: '7c1f2b3a-4d5e-4f60-8a91-b2c3d4e5f601',
}

const AUTH_CONTEXT = {
  sessionId: SESSION.id,
  userId: USER_ID,
  username: SESSION.username,
  displayName: SESSION.displayName,
  channel: 'MP' as const,
  mpIdentityId: BINDING_ID,
  mustChangePassword: false,
  createdAt: NOW.toISOString(),
  lastActivityAt: NOW.toISOString(),
  idleExpiresAt: NOW.toISOString(),
  absoluteExpiresAt: NOW.toISOString(),
}

type BoundLoginInput = {
  onSessionIssued?: (
    transaction: unknown,
    userId: string,
  ) => Promise<void>
}

type BindingLoginInput = {
  writeBinding: (
    transaction: unknown,
    user: { id: string },
  ) => Promise<{ mpIdentityId: string, addedBinding: boolean }>
}

function createFixture() {
  const wechat = { exchangeCode: jest.fn() }
  const auth = {
    loginWithBoundIdentity: jest.fn(),
    loginWithWechatBinding: jest.fn(),
  }
  const identities = {
    findByOpenId: jest.fn(),
    findByOpenIdInTransaction: jest.fn(),
    countForUserInTransaction: jest.fn(),
    createInTransaction: jest.fn(),
    touchLastLoginInTransaction: jest.fn(),
    listForUser: jest.fn(),
    findUserProfileSnapshot: jest.fn().mockResolvedValue(PROFILE_SNAPSHOT),
    findForUserInTransaction: jest.fn(),
    deleteForUserInTransaction: jest.fn(),
    transaction: jest.fn(async (run: (tx: unknown) => Promise<unknown>) => run(TX)),
  }
  const sessions = { revokeAllForBindingInTransaction: jest.fn() }
  const accessControl = { getPermissionCodes: jest.fn() }
  const audit = { record: jest.fn() }

  const service = new MpAuthService(
    wechat as never,
    { appId: APP_ID, appSecret: 'test-secret' },
    auth as never,
    identities as never,
    sessions as never,
    accessControl as never,
    audit,
  )

  return { service, wechat, auth, identities, sessions, accessControl, audit }
}

describe('MpAuthService', () => {
  it('未绑定微信时返回 UNBOUND 且不签发会话', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenId.mockResolvedValue(null)

    await expect(fixture.service.login({
      code: 'code',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })).resolves.toEqual({ status: 'UNBOUND' })

    expect(fixture.auth.loginWithBoundIdentity).not.toHaveBeenCalled()
  })

  it('已绑定微信时签发 MP 会话并刷新绑定最近登录', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenId.mockResolvedValue(BINDING)
    fixture.identities.listForUser.mockResolvedValue([BINDING])
    fixture.auth.loginWithBoundIdentity.mockImplementation(
      async (input: BoundLoginInput) => {
        await input.onSessionIssued?.(TX, USER_ID)
        return {
          issuedSession: { session: SESSION, tokenValue: 'token-value' },
          permissions: ['mp'],
        }
      },
    )

    const result = await fixture.service.login({
      code: 'code',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })

    expect(result).toMatchObject({
      status: 'BOUND',
      token: 'token-value',
      me: { currentBindingId: BINDING_ID },
    })
    expect(fixture.identities.touchLastLoginInTransaction)
      .toHaveBeenCalledWith(TX, BINDING_ID, expect.any(Date))
  })

  it('首次绑定创建绑定并写 MP_IDENTITY_BOUND 审计', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenIdInTransaction.mockResolvedValue(null)
    fixture.identities.countForUserInTransaction.mockResolvedValue(0)
    fixture.identities.createInTransaction.mockResolvedValue(BINDING)
    fixture.identities.listForUser.mockResolvedValue([BINDING])
    fixture.auth.loginWithWechatBinding.mockImplementation(
      async (input: BindingLoginInput) => {
        const binding = await input.writeBinding(TX, { id: USER_ID })
        return {
          issuedSession: { session: SESSION, tokenValue: 'token-value' },
          permissions: ['mp'],
          addedBinding: binding.addedBinding,
        }
      },
    )

    const result = await fixture.service.bind({
      code: 'code',
      username: 'mp-admin',
      password: 'password',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })

    expect(result.addedBinding).toBe(true)
    expect(fixture.audit.record).toHaveBeenCalledWith(
      TX,
      expect.objectContaining({
        eventType: AuditEventType.MP_IDENTITY_BOUND,
        clientChannel: 'MP',
        metadata: { source: 'SELF' },
      }),
    )
  })

  it('同一微信重复绑定不新增记录也不重复写审计', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenIdInTransaction.mockResolvedValue(BINDING)
    fixture.identities.listForUser.mockResolvedValue([BINDING])
    fixture.auth.loginWithWechatBinding.mockImplementation(
      async (input: BindingLoginInput) => {
        const binding = await input.writeBinding(TX, { id: USER_ID })
        return {
          issuedSession: { session: SESSION, tokenValue: 'token-value' },
          permissions: ['mp'],
          addedBinding: binding.addedBinding,
        }
      },
    )

    const result = await fixture.service.bind({
      code: 'code',
      username: 'mp-admin',
      password: 'password',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })

    expect(result.addedBinding).toBe(false)
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('微信已绑定其他账号时拒绝', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenIdInTransaction.mockResolvedValue({
      ...BINDING,
      userId: OTHER_USER_ID,
    })
    fixture.auth.loginWithWechatBinding.mockImplementation(
      async (input: BindingLoginInput) => {
        await input.writeBinding(TX, { id: USER_ID })
        throw new Error('unreachable')
      },
    )

    await expect(fixture.service.bind({
      code: 'code',
      username: 'mp-admin',
      password: 'password',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })).rejects.toMatchObject({ code: 'MP_IDENTITY_ALREADY_BOUND' })
  })

  it('同一账号达到绑定上限时拒绝', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockResolvedValue({ openid: OPENID, unionid: null })
    fixture.identities.findByOpenIdInTransaction.mockResolvedValue(null)
    fixture.identities.countForUserInTransaction.mockResolvedValue(3)
    fixture.auth.loginWithWechatBinding.mockImplementation(
      async (input: BindingLoginInput) => {
        await input.writeBinding(TX, { id: USER_ID })
        throw new Error('unreachable')
      },
    )

    await expect(fixture.service.bind({
      code: 'code',
      username: 'mp-admin',
      password: 'password',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })).rejects.toMatchObject({ code: 'MP_BINDING_LIMIT_REACHED' })
  })

  it('微信 code 失效映射为稳定的 400 契约', async () => {
    const fixture = createFixture()
    fixture.wechat.exchangeCode.mockRejectedValue(
      new WechatClientError('INVALID_CODE'),
    )

    await expect(fixture.service.login({
      code: 'code',
      requestId: REQUEST_ID,
      sourceIp: SOURCE_IP,
    })).rejects.toMatchObject({ code: 'WECHAT_CODE_INVALID' })
  })

  it('me 返回权限与当前绑定标记', async () => {
    const fixture = createFixture()
    fixture.accessControl.getPermissionCodes.mockResolvedValue(['mp:read'])
    fixture.identities.listForUser.mockResolvedValue([BINDING])

    const result = await fixture.service.me(AUTH_CONTEXT)

    expect(result).toEqual({
      user: {
        id: USER_ID,
        username: 'mp-admin',
        displayName: '小程序测试管理员',
        mustChangePassword: false,
        mobileE164: '886912345678',
        email: 'mp@example.com',
        avatarAssetId: '7c1f2b3a-4d5e-4f60-8a91-b2c3d4e5f601',
        lastLoginAt: NOW.toISOString(),
      },
      permissions: ['mp:read'],
      bindings: [
        {
          id: BINDING_ID,
          maskedOpenid: 'o6_b…fL2M',
          boundAt: NOW.toISOString(),
          lastLoginAt: NOW.toISOString(),
          current: true,
        },
      ],
      currentBindingId: BINDING_ID,
    })
  })

  it('资料快照缺失时返回可空字段而不是报错', async () => {
    const fixture = createFixture()
    fixture.accessControl.getPermissionCodes.mockResolvedValue([])
    fixture.identities.listForUser.mockResolvedValue([])
    fixture.identities.findUserProfileSnapshot.mockResolvedValue(null)

    const result = await fixture.service.me(AUTH_CONTEXT)

    expect(result.user).toMatchObject({
      mobileE164: null,
      email: null,
      avatarAssetId: null,
      lastLoginAt: null,
    })
  })

  it('移除绑定时撤销该绑定的会话并写审计', async () => {
    const fixture = createFixture()
    fixture.identities.findForUserInTransaction.mockResolvedValue(BINDING)
    fixture.identities.deleteForUserInTransaction.mockResolvedValue(1)

    await fixture.service.removeBinding(AUTH_CONTEXT, BINDING_ID, REQUEST_ID)

    expect(fixture.sessions.revokeAllForBindingInTransaction).toHaveBeenCalledWith(
      TX,
      USER_ID,
      BINDING_ID,
      SessionRevokedReason.LOGOUT,
    )
    expect(fixture.audit.record).toHaveBeenCalledWith(
      TX,
      expect.objectContaining({
        eventType: AuditEventType.MP_IDENTITY_UNBOUND,
        targetId: BINDING_ID,
        clientChannel: 'MP',
      }),
    )
  })

  it('移除不存在的绑定返回 404', async () => {
    const fixture = createFixture()
    fixture.identities.findForUserInTransaction.mockResolvedValue(null)

    await expect(
      fixture.service.removeBinding(AUTH_CONTEXT, BINDING_ID, REQUEST_ID),
    ).rejects.toMatchObject({ code: 'MP_BINDING_NOT_FOUND' })
  })

  it('openid 掩码只保留前后各四位', () => {
    expect(maskOpenid(OPENID)).toBe('o6_b…fL2M')
    expect(maskOpenid('short')).toBe('…')
  })
})
