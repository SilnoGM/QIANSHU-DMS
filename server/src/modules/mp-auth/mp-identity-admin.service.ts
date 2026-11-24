import { HttpStatus, Injectable } from '@nestjs/common'

import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
  SessionRevokedReason,
} from '../../generated/prisma/enums'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import { AuthSessionService } from '../auth/auth-session.service'
import { normalizeUsername } from '../auth/providers/username-normalizer'
import { maskOpenid } from './mp-identity.mask'
import {
  MpIdentityRepository,
  type MpIdentityUserSummary,
  type MpIdentityWithUserRecord,
} from './mp-identity.repository'

export type MpIdentityAdminRecord = Readonly<{
  id: string
  userId: string
  username: string
  displayName: string
  maskedOpenid: string
  boundAt: string
  lastLoginAt: string | null
  activeSessionCount: number
}>

export type MpIdentityListOptions = Readonly<{
  username?: string
  openid?: string
}>

export type MpIdentityResetOptions = MpIdentityListOptions & Readonly<{
  bindingId?: string
  apply: boolean
}>

export type MpIdentityResetResult = Readonly<{
  bindings: MpIdentityAdminRecord[]
  revokedSessions: number
  deletedBindings: number
}>

type ResolvedTarget = Readonly<{
  binding: MpIdentityWithUserRecord
}>

/**
 * 绑定管理的应用服务，CLI 与后续管理后台共用。
 *
 * 预览只读；apply 在单一事务内锁用户、按绑定撤销会话、删除绑定并逐条审计。
 */
@Injectable()
export class MpIdentityAdminService {
  constructor(
    private readonly identities: MpIdentityRepository,
    private readonly sessions: AuthSessionService,
    private readonly audit: AuditService,
  ) {}

  async list(options: MpIdentityListOptions): Promise<MpIdentityAdminRecord[]> {
    const targets = await this.resolveTargets(options)
    return Promise.all(targets.map(target => this.toRecord(target)))
  }

  async reset(options: MpIdentityResetOptions): Promise<MpIdentityResetResult> {
    const targets = await this.resolveTargets(options)
    const records = await Promise.all(targets.map(target => this.toRecord(target)))

    if (!options.apply) {
      return {
        bindings: records,
        revokedSessions: records.reduce((sum, record) => sum + record.activeSessionCount, 0),
        deletedBindings: 0,
      }
    }

    const userIds = [...new Set(targets.map(target => target.binding.userId))].sort()
    let revokedSessions = 0

    await this.identities.transaction(async (transaction) => {
      for (const userId of userIds) {
        await this.identities.lockUserInTransaction(transaction, userId)
      }

      for (const target of targets) {
        revokedSessions += await this.sessions.revokeAllForBindingInTransaction(
          transaction,
          target.binding.userId,
          target.binding.id,
          SessionRevokedReason.ADMIN_RECOVERY,
        )
        const deleted = await this.identities.deleteForUserInTransaction(
          transaction,
          target.binding.userId,
          target.binding.id,
        )
        if (deleted !== 1) {
          throw new ApiException(
            HttpStatus.CONFLICT,
            'MP_BINDING_NOT_FOUND',
            '微信绑定已被其他操作删除',
          )
        }

        await this.audit.record(transaction, {
          eventType: AuditEventType.MP_IDENTITY_UNBOUND,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.SYSTEM,
          targetType: 'MpIdentity',
          targetId: target.binding.id,
          clientChannel: 'WEB',
          metadata: { source: 'CLI' },
        })
      }
    })

    return {
      bindings: records,
      revokedSessions,
      deletedBindings: targets.length,
    }
  }

  private async resolveTargets(
    options: MpIdentityListOptions & { bindingId?: string },
  ): Promise<ResolvedTarget[]> {
    if (options.bindingId !== undefined) {
      const binding = await this.identities.findByIdWithUser(options.bindingId)
      if (binding === null) {
        throw this.notFound()
      }
      return [{ binding }]
    }

    if (options.username !== undefined) {
      const user = await this.findUserByUsername(options.username)
      const bindings = await this.identities.listForUser(user.id)
      return bindings.map(binding => ({
        binding: { ...binding, user },
      }))
    }

    if (options.openid !== undefined) {
      const bindings = await this.identities.listByOpenid(options.openid)
      if (bindings.length === 0) {
        throw this.notFound()
      }
      return bindings.map(binding => ({ binding }))
    }

    throw new ApiException(
      HttpStatus.BAD_REQUEST,
      'MP_IDENTITY_CLI_ARGUMENT_INVALID',
      '必须指定绑定、用户名或 openid',
    )
  }

  private async findUserByUsername(
    username: string,
  ): Promise<MpIdentityUserSummary> {
    let usernameNormalized: string
    try {
      usernameNormalized = normalizeUsername(username).usernameNormalized
    }
    catch {
      throw new ApiException(
        HttpStatus.BAD_REQUEST,
        'MP_IDENTITY_CLI_ARGUMENT_INVALID',
        '用户名格式无效',
      )
    }

    const user = await this.identities.findUserByUsernameNormalized(
      usernameNormalized,
    )
    if (user === null) {
      throw this.notFound()
    }
    return user
  }

  private async toRecord(target: ResolvedTarget): Promise<MpIdentityAdminRecord> {
    const { binding } = target
    return {
      id: binding.id,
      userId: binding.userId,
      username: binding.user.username,
      displayName: binding.user.displayName,
      maskedOpenid: maskOpenid(binding.openid),
      boundAt: binding.createdAt.toISOString(),
      lastLoginAt: binding.lastLoginAt?.toISOString() ?? null,
      activeSessionCount: await this.sessions.countActiveForBinding(binding.id),
    }
  }

  private notFound(): ApiException {
    return new ApiException(
      HttpStatus.NOT_FOUND,
      'MP_BINDING_NOT_FOUND',
      '未找到匹配的微信绑定',
    )
  }
}
