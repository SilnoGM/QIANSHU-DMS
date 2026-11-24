import {
  AuditEventType,
  SessionRevokedReason,
} from '../../generated/prisma/enums'
import {
  parseMpIdentityListArguments,
} from '../../commands/mp-identity-list'
import {
  parseMpIdentityResetArguments,
} from '../../commands/mp-identity-reset'
import {
  MpIdentityAdminService,
} from './mp-identity-admin.service'

const APP_ID = 'wxc777a586ba953fbb'
const OPENID = 'o6_bmjrPTlm6_2sgVt7hMZOPfL2M'
const OTHER_OPENID = 'o6_otherPTlm6_2sgVt7hMZOPfL2M'
const USER_ID = '8ac94425-c78c-4b32-ae2d-e3ce808b0275'
const BINDING_ID = 'e8acf4bf-51b9-4fbf-a2eb-4b107fbec1e1'
const SECOND_BINDING_ID = '3b0e0a8e-7f4f-4a1d-9f7e-2f0c4a9f6d11'
const NOW = new Date('2026-11-24T00:00:00.000Z')
const TX = { kind: 'transaction' }

const USER = {
  id: USER_ID,
  username: 'mp-admin',
  displayName: '小程序测试管理员',
}

const BINDING = {
  id: BINDING_ID,
  appid: APP_ID,
  openid: OPENID,
  userId: USER_ID,
  lastLoginAt: NOW,
  createdAt: NOW,
}

const BINDING_WITH_USER = {
  ...BINDING,
  user: USER,
}

function createFixture() {
  const identities = {
    findByIdWithUser: jest.fn(),
    findUserByUsernameNormalized: jest.fn(),
    listForUser: jest.fn(),
    listByOpenid: jest.fn(),
    deleteForUserInTransaction: jest.fn(),
    lockUserInTransaction: jest.fn(),
    transaction: jest.fn(async (run: (tx: unknown) => Promise<unknown>) => run(TX)),
  }
  const sessions = {
    revokeAllForBindingInTransaction: jest.fn(),
    countActiveForBinding: jest.fn(),
  }
  const audit = { record: jest.fn() }

  const service = new MpIdentityAdminService(
    identities as never,
    sessions as never,
    audit as never,
  )

  return { service, identities, sessions, audit }
}

describe('MpIdentityAdminService', () => {
  it('按用户名列出绑定并脱敏 openid', async () => {
    const fixture = createFixture()
    fixture.identities.findUserByUsernameNormalized.mockResolvedValue(USER)
    fixture.identities.listForUser.mockResolvedValue([BINDING])
    fixture.sessions.countActiveForBinding.mockResolvedValue(2)

    const records = await fixture.service.list({ username: 'mp-admin' })

    expect(fixture.identities.findUserByUsernameNormalized)
      .toHaveBeenCalledWith('mp-admin')
    expect(records).toEqual([
      {
        id: BINDING_ID,
        userId: USER_ID,
        username: USER.username,
        displayName: USER.displayName,
        maskedOpenid: 'o6_b…fL2M',
        boundAt: NOW.toISOString(),
        lastLoginAt: NOW.toISOString(),
        activeSessionCount: 2,
      },
    ])
  })

  it('按 openid 列出绑定', async () => {
    const fixture = createFixture()
    fixture.identities.listByOpenid.mockResolvedValue([BINDING_WITH_USER])
    fixture.sessions.countActiveForBinding.mockResolvedValue(0)

    const records = await fixture.service.list({ openid: OPENID })

    expect(fixture.identities.listByOpenid).toHaveBeenCalledWith(OPENID)
    expect(records[0]).toMatchObject({
      id: BINDING_ID,
      maskedOpenid: 'o6_b…fL2M',
    })
  })

  it('用户名不存在时返回 MP_BINDING_NOT_FOUND', async () => {
    const fixture = createFixture()
    fixture.identities.findUserByUsernameNormalized.mockResolvedValue(null)

    await expect(
      fixture.service.list({ username: 'missing' }),
    ).rejects.toMatchObject({ code: 'MP_BINDING_NOT_FOUND' })
  })

  it('预览不写库，只统计将撤销的会话', async () => {
    const fixture = createFixture()
    fixture.identities.findByIdWithUser.mockResolvedValue(BINDING_WITH_USER)
    fixture.sessions.countActiveForBinding.mockResolvedValue(3)

    const result = await fixture.service.reset({
      bindingId: BINDING_ID,
      apply: false,
    })

    expect(result.deletedBindings).toBe(0)
    expect(result.revokedSessions).toBe(3)
    expect(fixture.identities.transaction).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })

  it('执行时锁用户、按绑定撤销会话、删除绑定并写 SYSTEM 审计', async () => {
    const fixture = createFixture()
    fixture.identities.findByIdWithUser.mockResolvedValue(BINDING_WITH_USER)
    fixture.sessions.countActiveForBinding.mockResolvedValue(3)
    fixture.sessions.revokeAllForBindingInTransaction.mockResolvedValue(2)
    fixture.identities.deleteForUserInTransaction.mockResolvedValue(1)

    const result = await fixture.service.reset({
      bindingId: BINDING_ID,
      apply: true,
    })

    expect(fixture.identities.lockUserInTransaction)
      .toHaveBeenCalledWith(TX, USER_ID)
    expect(fixture.sessions.revokeAllForBindingInTransaction)
      .toHaveBeenCalledWith(
        TX,
        USER_ID,
        BINDING_ID,
        SessionRevokedReason.ADMIN_RECOVERY,
      )
    expect(fixture.identities.deleteForUserInTransaction)
      .toHaveBeenCalledWith(TX, USER_ID, BINDING_ID)
    expect(fixture.audit.record).toHaveBeenCalledWith(
      TX,
      expect.objectContaining({
        eventType: AuditEventType.MP_IDENTITY_UNBOUND,
        actorType: 'SYSTEM',
        targetId: BINDING_ID,
        clientChannel: 'WEB',
        metadata: { source: 'CLI' },
      }),
    )
    expect(result.deletedBindings).toBe(1)
    expect(result.revokedSessions).toBe(2)
  })

  it('按用户名清空该用户的全部绑定', async () => {
    const fixture = createFixture()
    fixture.identities.findUserByUsernameNormalized.mockResolvedValue(USER)
    fixture.identities.listForUser.mockResolvedValue([
      BINDING,
      {
        ...BINDING,
        id: SECOND_BINDING_ID,
        openid: OTHER_OPENID,
      },
    ])
    fixture.sessions.countActiveForBinding.mockResolvedValue(1)
    fixture.sessions.revokeAllForBindingInTransaction.mockResolvedValue(1)
    fixture.identities.deleteForUserInTransaction.mockResolvedValue(1)

    const result = await fixture.service.reset({
      username: 'mp-admin',
      apply: true,
    })

    expect(fixture.sessions.revokeAllForBindingInTransaction).toHaveBeenCalledTimes(2)
    expect(fixture.identities.deleteForUserInTransaction).toHaveBeenCalledTimes(2)
    expect(fixture.audit.record).toHaveBeenCalledTimes(2)
    expect(result.deletedBindings).toBe(2)
    expect(result.revokedSessions).toBe(2)
  })

  it('绑定不存在时返回 404', async () => {
    const fixture = createFixture()
    fixture.identities.findByIdWithUser.mockResolvedValue(null)

    await expect(
      fixture.service.reset({ bindingId: BINDING_ID, apply: true }),
    ).rejects.toMatchObject({ code: 'MP_BINDING_NOT_FOUND' })
  })
})

describe('mp-identity CLI 参数', () => {
  it('list 只接受用户名或 openid 二选一', () => {
    expect(parseMpIdentityListArguments(['--username', 'mp-admin']))
      .toEqual({ username: 'mp-admin', openid: undefined })
    expect(parseMpIdentityListArguments(['--openid', OPENID]))
      .toEqual({ username: undefined, openid: OPENID })
    expect(() => parseMpIdentityListArguments([])).toThrow()
    expect(() =>
      parseMpIdentityListArguments(['--username', 'a', '--openid', 'b']),
    ).toThrow()
  })

  it('reset 默认预览，--all 只能配用户名', () => {
    expect(
      parseMpIdentityResetArguments(['--username', 'mp-admin', '--all']),
    ).toMatchObject({ username: 'mp-admin', apply: false })
    expect(
      parseMpIdentityResetArguments(['--binding-id', BINDING_ID, '--apply']),
    ).toMatchObject({ bindingId: BINDING_ID, apply: true })
    expect(() =>
      parseMpIdentityResetArguments(['--username', 'mp-admin']),
    ).toThrow()
    expect(() =>
      parseMpIdentityResetArguments(['--binding-id', BINDING_ID, '--all']),
    ).toThrow()
    expect(() =>
      parseMpIdentityResetArguments(['--binding-id', 'not-a-uuid']),
    ).toThrow()
  })
})
