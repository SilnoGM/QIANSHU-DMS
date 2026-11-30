import { HttpStatus, Inject, Injectable } from '@nestjs/common'

import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import type { RequestAuthContext } from '../auth/auth-context'
import type { AuthenticatedSession } from '../auth/auth-session.service'
import { AuthSessionService } from '../auth/auth-session.service'
import { AuthService } from '../auth/auth.service'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
  SessionRevokedReason,
} from '../../generated/prisma/enums'
import { ApiException } from '../../infrastructure/http/api.exception'
import {
  type MpBindingDto,
  type MpMeDto,
  type MpUserDto,
} from './dto/mp-auth.dto'
import {
  MpIdentityRepository,
  type MpIdentityRecord,
  type MpUserProfileSnapshot,
} from './mp-identity.repository'
import { maskOpenid } from './mp-identity.mask'
import {
  WECHAT_CONFIG,
  WechatClientError,
  WechatCode2SessionClient,
  type WechatConfig,
  type WechatSession,
} from './wechat/wechat-code2session.client'

export const MAX_MP_BINDINGS = 3
const AUTH_SERVICE_UNAVAILABLE_CODE = 'AUTH_SERVICE_UNAVAILABLE'

export type MpLoginResult =
  | Readonly<{ status: 'UNBOUND' }>
  | Readonly<{ status: 'BOUND', token: string, me: MpMeDto }>

export type MpBindResult = Readonly<{
  token: string
  me: MpMeDto
  addedBinding: boolean
}>

/**
 * 小程序认证应用服务。
 *
 * 身份校验与 Web 共用 AuthService；这里只负责 openid 绑定编排、
 * 小程序会话签发参数以及绑定生命周期审计。
 */
@Injectable()
export class MpAuthService {
  constructor(
    private readonly wechat: WechatCode2SessionClient,
    @Inject(WECHAT_CONFIG) private readonly config: WechatConfig,
    private readonly auth: AuthService,
    private readonly identities: MpIdentityRepository,
    private readonly sessions: AuthSessionService,
    private readonly accessControl: AccessControlService,
    private readonly audit: AuditService,
  ) {}

  async login(input: {
    code: string
    requestId: string
    sourceIp: string
  }): Promise<MpLoginResult> {
    const appId = this.requireAppId()
    const session = await this.exchangeCode(input.code)
    const binding = await this.identities.findByOpenId(appId, session.openid)

    if (binding === null) {
      return { status: 'UNBOUND' }
    }

    const result = await this.auth.loginWithBoundIdentity({
      userId: binding.userId,
      requestId: input.requestId,
      sourceIp: input.sourceIp,
      mpIdentityId: binding.id,
      onSessionIssued: transaction =>
        this.identities.touchLastLoginInTransaction(
          transaction,
          binding.id,
          new Date(),
        ),
    })

    return {
      status: 'BOUND',
      token: result.issuedSession.tokenValue,
      me: await this.buildMeForSession(
        result.issuedSession.session,
        result.permissions,
        binding.id,
      ),
    }
  }

  async bind(input: {
    code: string
    username: string
    password: string
    requestId: string
    sourceIp: string
  }): Promise<MpBindResult> {
    const appId = this.requireAppId()
    const session = await this.exchangeCode(input.code)

    const result = await this.auth.loginWithWechatBinding({
      username: input.username,
      password: input.password,
      requestId: input.requestId,
      sourceIp: input.sourceIp,
      writeBinding: async (transaction, user) => {
        const existing = await this.identities.findByOpenIdInTransaction(
          transaction,
          appId,
          session.openid,
        )

        if (existing !== null) {
          if (existing.userId !== user.id) {
            throw new ApiException(
              HttpStatus.CONFLICT,
              'MP_IDENTITY_ALREADY_BOUND',
              '该微信已绑定其他账号',
            )
          }
          await this.identities.touchLastLoginInTransaction(
            transaction,
            existing.id,
            new Date(),
          )
          return { mpIdentityId: existing.id, addedBinding: false }
        }

        const bindingCount = await this.identities.countForUserInTransaction(
          transaction,
          user.id,
          appId,
        )
        if (bindingCount >= MAX_MP_BINDINGS) {
          throw new ApiException(
            HttpStatus.CONFLICT,
            'MP_BINDING_LIMIT_REACHED',
            `每个账号最多绑定 ${MAX_MP_BINDINGS} 个微信`,
          )
        }

        const created = await this.identities.createInTransaction(
          transaction,
          {
            appid: appId,
            openid: session.openid,
            userId: user.id,
            lastLoginAt: new Date(),
          },
        )

        await this.audit.record(transaction, {
          eventType: AuditEventType.MP_IDENTITY_BOUND,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: user.id,
          targetType: 'MpIdentity',
          targetId: created.id,
          requestId: input.requestId,
          clientChannel: 'MP',
          metadata: { source: 'SELF' },
        })

        return { mpIdentityId: created.id, addedBinding: true }
      },
    })

    return {
      token: result.issuedSession.tokenValue,
      me: await this.buildMeForSession(
        result.issuedSession.session,
        result.permissions,
        result.issuedSession.session.mpIdentityId ?? null,
      ),
      addedBinding: result.addedBinding,
    }
  }

  async me(auth: RequestAuthContext): Promise<MpMeDto> {
    const permissions = await this.readPermissions(auth.userId)
    const [bindings, snapshot] = await Promise.all([
      this.identities.listForUser(auth.userId),
      this.identities.findUserProfileSnapshot(auth.userId),
    ])

    return {
      user: this.toUserDto({
        id: auth.userId,
        username: auth.username,
        displayName: auth.displayName,
        mustChangePassword: auth.mustChangePassword,
      }, snapshot),
      permissions,
      bindings: bindings.map(binding =>
        this.toBindingDto(binding, auth.mpIdentityId),
      ),
      currentBindingId: auth.mpIdentityId,
    }
  }

  async listBindings(auth: RequestAuthContext): Promise<MpBindingDto[]> {
    const bindings = await this.identities.listForUser(auth.userId)
    return bindings.map(binding =>
      this.toBindingDto(binding, auth.mpIdentityId),
    )
  }

  async removeBinding(
    auth: RequestAuthContext,
    bindingId: string,
    requestId: string,
  ): Promise<void> {
    await this.identities.transaction(async (transaction) => {
      const binding = await this.identities.findForUserInTransaction(
        transaction,
        auth.userId,
        bindingId,
      )
      if (binding === null) {
        throw new ApiException(
          HttpStatus.NOT_FOUND,
          'MP_BINDING_NOT_FOUND',
          '未找到该微信绑定',
        )
      }

      await this.sessions.revokeAllForBindingInTransaction(
        transaction,
        auth.userId,
        bindingId,
        SessionRevokedReason.LOGOUT,
      )
      const deleted = await this.identities.deleteForUserInTransaction(
        transaction,
        auth.userId,
        bindingId,
      )
      if (deleted !== 1) {
        throw new ApiException(
          HttpStatus.NOT_FOUND,
          'MP_BINDING_NOT_FOUND',
          '未找到该微信绑定',
        )
      }

      await this.audit.record(transaction, {
        eventType: AuditEventType.MP_IDENTITY_UNBOUND,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: auth.userId,
        targetType: 'MpIdentity',
        targetId: bindingId,
        requestId,
        clientChannel: 'MP',
        metadata: { source: 'SELF' },
      })
    })
  }

  private async buildMeForSession(
    session: AuthenticatedSession,
    permissions: string[],
    currentBindingId: string | null,
  ): Promise<MpMeDto> {
    const [bindings, snapshot] = await Promise.all([
      this.identities.listForUser(session.userId),
      this.identities.findUserProfileSnapshot(session.userId),
    ])

    return {
      user: this.toUserDto({
        id: session.userId,
        username: session.username,
        displayName: session.displayName,
        mustChangePassword: session.mustChangePassword,
      }, snapshot),
      permissions,
      bindings: bindings.map(binding =>
        this.toBindingDto(binding, currentBindingId),
      ),
      currentBindingId,
    }
  }

  private toUserDto(
    user: {
      id: string
      username: string
      displayName: string
      mustChangePassword: boolean
    },
    snapshot: MpUserProfileSnapshot | null,
  ): MpUserDto {
    return {
      id: user.id,
      username: user.username,
      displayName: user.displayName,
      mustChangePassword: user.mustChangePassword,
      mobileE164: snapshot?.mobileE164 ?? null,
      email: snapshot?.email ?? null,
      avatarAssetId: snapshot?.avatarAssetId ?? null,
      lastLoginAt: snapshot?.lastLoginAt?.toISOString() ?? null,
    }
  }

  private async readPermissions(userId: string): Promise<string[]> {
    try {
      return await this.accessControl.getPermissionCodes(userId)
    }
    catch {
      throw new ApiException(
        HttpStatus.SERVICE_UNAVAILABLE,
        AUTH_SERVICE_UNAVAILABLE_CODE,
        '认证服务暂时不可用',
      )
    }
  }

  private toBindingDto(
    binding: MpIdentityRecord,
    currentBindingId: string | null,
  ): MpBindingDto {
    return {
      id: binding.id,
      maskedOpenid: maskOpenid(binding.openid),
      boundAt: binding.createdAt.toISOString(),
      lastLoginAt: binding.lastLoginAt?.toISOString() ?? null,
      current: binding.id === currentBindingId,
    }
  }

  private requireAppId(): string {
    const appId = this.config.appId
    if (!appId) {
      throw new ApiException(
        HttpStatus.SERVICE_UNAVAILABLE,
        'MP_AUTH_UNAVAILABLE',
        '小程序登录暂不可用',
      )
    }
    return appId
  }

  private async exchangeCode(code: string): Promise<WechatSession> {
    try {
      return await this.wechat.exchangeCode(code)
    }
    catch (error) {
      return this.throwWechatError(error)
    }
  }

  private throwWechatError(error: unknown): never {
    if (error instanceof WechatClientError) {
      switch (error.kind) {
        case 'NOT_CONFIGURED':
        case 'CREDENTIALS_INVALID':
          throw new ApiException(
            HttpStatus.SERVICE_UNAVAILABLE,
            'MP_AUTH_UNAVAILABLE',
            '小程序登录暂不可用',
          )
        case 'INVALID_CODE':
        case 'CODE_USED':
          throw new ApiException(
            HttpStatus.BAD_REQUEST,
            'WECHAT_CODE_INVALID',
            '微信登录凭证已失效，请重试',
          )
        case 'RATE_LIMITED':
        case 'UNAVAILABLE':
        case 'INVALID_RESPONSE':
          throw new ApiException(
            HttpStatus.SERVICE_UNAVAILABLE,
            'WECHAT_UNAVAILABLE',
            '微信服务暂时不可用，请稍后重试',
          )
      }
    }

    throw error
  }
}
