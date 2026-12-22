import { HttpStatus, Injectable } from '@nestjs/common'

import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { Prisma } from '../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
  AuthRateLimitScope,
  UserStatus,
  type AuthChannel,
  type UserStatus as UserStatusValue,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import {
  AuthMetricLogger,
  NOOP_AUTH_METRIC_LOGGER,
} from '../../infrastructure/observability/auth-metric.logger'
import { AuthSessionService } from './auth-session.service'
import type { LoginInput, LoginResult } from './auth.types'
import {
  type AuthRateLimitReservation,
  AuthRateLimitService,
} from './providers/auth-rate-limit.service'
import { AuthSubjectHasher } from './providers/auth-subject-hasher'
import {
  AuthCapacityUnavailableError,
  PasswordProvider,
} from './providers/password.provider'
import { normalizeUsername } from './providers/username-normalizer'

const INVALID_CREDENTIALS_CODE = 'INVALID_CREDENTIALS'
const AUTH_STATE_CHANGED_CODE = 'AUTH_STATE_CHANGED'
const AUTH_SERVICE_UNAVAILABLE_CODE = 'AUTH_SERVICE_UNAVAILABLE'
const MP_ACCOUNT_UNAVAILABLE_CODE = 'MP_ACCOUNT_UNAVAILABLE'

export type UserCredentialSnapshot = Readonly<{
  id: string
  username: string
  usernameNormalized: string
  displayName: string
  passwordHash: string
  status: UserStatusValue
  mustChangePassword: boolean
  authVersion: number
}>

type LockedUserRow = Readonly<{
  id: string
  username: string
  displayName: string
  passwordHash: string
  status: UserStatusValue
  mustChangePassword: boolean
  authVersion: number
  databaseNow: Date
}>

export type VerifiedCredentials = Readonly<{
  user: UserCredentialSnapshot
  sourceIpHash: Buffer
}>

/**
 * 小程序绑定写入由 mp-auth 提供，在认证服务打开的同一事务里执行。
 * 认证服务只负责事务边界、快照复核、会话签发与审计。
 */
export type WechatBindingWriter = (
  transaction: Prisma.TransactionClient,
  user: UserCredentialSnapshot,
) => Promise<{ mpIdentityId: string, addedBinding: boolean }>

const USER_CREDENTIAL_SELECT = {
  id: true,
  username: true,
  usernameNormalized: true,
  displayName: true,
  passwordHash: true,
  status: true,
  mustChangePassword: true,
  authVersion: true,
} as const

/**
 * 登录应用服务。
 *
 * 该边界只对外暴露稳定错误码；原始 SQL、PHC、username、IP 和密码
 * 都不会进入错误或 Audit metadata。凭证验证成功后使用独立短事务单次释放
 * 限流预占；随后 User 更新、Session 和 Audit 位于同一 PostgreSQL 事务，
 * 任一步失败均不会留下未交付的 Session。
 */
@Injectable()
export class AuthService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly sessions: AuthSessionService,
    private readonly rateLimits: AuthRateLimitService,
    private readonly subjectHasher: AuthSubjectHasher,
    private readonly passwords: PasswordProvider,
    private readonly audit: AuditService,
    private readonly accessControl: AccessControlService,
    private readonly metrics: AuthMetricLogger = NOOP_AUTH_METRIC_LOGGER,
  ) {}

  async login(input: LoginInput): Promise<LoginResult> {
    try {
      await this.assertBrowserIsAnonymous(input.existingSessionToken)
      const verified = await this.authenticateCredentials(input)
      const result = await this.prisma.$transaction(transaction =>
        this.issueSessionInTransaction(transaction, verified.user, {
          requestId: input.requestId,
          sourceIpHash: verified.sourceIpHash,
          channel: 'WEB',
        }),
      )
      // 事务提交后才记录登录与 Session 创建，避免 Audit/COMMIT 失败产生虚假成功指标。
      this.metrics.recordLogin('success')
      this.metrics.recordSession('created')
      return result
    }
    catch (error) {
      this.mapLoginFailure(error)
    }
  }

  /**
   * 移动端账号密码登录：复用登录限流、凭证校验与事务签发，只签发 MOBILE 通道会话。
   * 不执行浏览器的「已登录」互斥检查；移动端允许多设备并存，也不设置 Cookie。
   */
  async loginMobile(input: Pick<LoginInput, 'username' | 'password' | 'sourceIp' | 'requestId'>): Promise<LoginResult> {
    try {
      const verified = await this.authenticateCredentials({
        ...input,
        channel: 'MOBILE',
      })
      const result = await this.prisma.$transaction(transaction =>
        this.issueSessionInTransaction(transaction, verified.user, {
          requestId: input.requestId,
          sourceIpHash: verified.sourceIpHash,
          channel: 'MOBILE',
        }),
      )
      // 与 Web 登录相同，事务提交后才记录成功指标。
      this.metrics.recordLogin('success')
      this.metrics.recordSession('created')
      return result
    }
    catch (error) {
      this.mapLoginFailure(error)
    }
  }

  /**
   * 校验账号密码：双桶限流预占、用户查询、Argon2 校验（含假哈希）、
   * 失败审计与成功后的额度释放。会话签发由调用方在独立事务中完成。
   */
  async authenticateCredentials(
    input: Pick<
      LoginInput,
      'username' | 'password' | 'sourceIp' | 'requestId'
    > & { channel?: AuthChannel },
  ): Promise<VerifiedCredentials> {
    let rateLimitReservation: AuthRateLimitReservation | undefined

    try {
      const { usernameNormalized } = normalizeUsername(input.username)
      const usernameHash = this.subjectHasher.hashUsername(usernameNormalized)
      const sourceIpHash = this.subjectHasher.hashIp(input.sourceIp)

      // 两个桶在同一短事务中预占：任一桶已封禁时，另一桶的写入随事务回滚。
      // 预占提交后才进入 User 查询和 Argon2，事务不会跨昂贵计算持锁。
      rateLimitReservation = await this.rateLimits.reserveAttempts([
        {
          scope: AuthRateLimitScope.LOGIN_USERNAME,
          subjectKeyHash: usernameHash,
        },
        {
          scope: AuthRateLimitScope.LOGIN_IP,
          subjectKeyHash: sourceIpHash,
        },
      ])

      const user = await this.loadCredentialSnapshot(usernameNormalized)
      const passwordMatches = await this.verifyPassword(input.password, user)

      if (
        user === null
        || !passwordMatches
        || user.status !== UserStatus.ACTIVE
      ) {
        // 凭证失败保留预占计数；先清空本地引用，避免 catch 将其误释放。
        rateLimitReservation = undefined
        await this.recordInvalidCredentials(
          sourceIpHash,
          input.requestId,
          input.channel ?? 'WEB',
        )
        throw this.createInvalidCredentialsException()
      }

      // 正确凭证不应占用失败额度。释放使用独立短事务，并在 await 前移交本地
      // 所有权：若 COMMIT 结果未知，绝不能重试并误减同窗口另一条真实失败。
      const verifiedReservation = rateLimitReservation
      rateLimitReservation = undefined
      await this.rateLimits.releaseReservation(verifiedReservation)

      return { user, sourceIpHash }
    }
    catch (caughtError) {
      if (rateLimitReservation !== undefined) {
        // Argon2 capacity、Prisma、权限读取或状态竞争都不是凭证失败。
        await this.rateLimits.releaseReservation(rateLimitReservation)
      }

      throw caughtError
    }
  }

  /**
   * 小程序账密绑定：验凭证通过后，在同一事务内写入微信绑定并签发 MP 会话。
   * 绑定写入（上限、唯一性、归属）由 mp-auth 的 writer 负责。
   */
  async loginWithWechatBinding(input: {
    username: string
    password: string
    sourceIp: string
    requestId: string
    writeBinding: WechatBindingWriter
  }): Promise<LoginResult & { addedBinding: boolean }> {
    try {
      const verified = await this.authenticateCredentials({
        username: input.username,
        password: input.password,
        sourceIp: input.sourceIp,
        requestId: input.requestId,
        channel: 'MP',
      })
      const result = await this.prisma.$transaction(async (transaction) => {
        // 绑定写入会读取/写入业务行，必须先设置 transaction-local 超时。
        await applyTransactionTimeouts(transaction)
        const binding = await input.writeBinding(transaction, verified.user)
        const issued = await this.issueSessionInTransaction(transaction, verified.user, {
          requestId: input.requestId,
          sourceIpHash: verified.sourceIpHash,
          channel: 'MP',
          mpIdentityId: binding.mpIdentityId,
        })
        return { ...issued, addedBinding: binding.addedBinding }
      })
      this.metrics.recordLogin('success')
      this.metrics.recordSession('created')
      return result
    }
    catch (error) {
      this.mapLoginFailure(error)
    }
  }

  /**
   * 已绑定微信的静默登录：openid 归属由 mp-auth 在调用前确认，
   * 这里只复核用户仍为 ACTIVE 并签发 MP 会话。
   */
  async loginWithBoundIdentity(input: {
    userId: string
    requestId: string
    sourceIp: string
    mpIdentityId: string
    onSessionIssued?: (
      transaction: Prisma.TransactionClient,
      userId: string,
    ) => Promise<void>
  }): Promise<LoginResult> {
    try {
      const user = await this.loadCredentialSnapshotById(input.userId)
      if (user === null || user.status !== UserStatus.ACTIVE) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          MP_ACCOUNT_UNAVAILABLE_CODE,
          '账号已停用，请联系管理员',
        )
      }

      const sourceIpHash = this.subjectHasher.hashIp(input.sourceIp)
      const result = await this.prisma.$transaction(async (transaction) => {
        const issued = await this.issueSessionInTransaction(transaction, user, {
          requestId: input.requestId,
          sourceIpHash,
          channel: 'MP',
          mpIdentityId: input.mpIdentityId,
        })
        await input.onSessionIssued?.(transaction, user.id)
        return issued
      })
      this.metrics.recordLogin('success')
      this.metrics.recordSession('created')
      return result
    }
    catch (error) {
      this.mapLoginFailure(error)
    }
  }

  private mapLoginFailure(error: unknown): never {
    this.metrics.recordLogin(
      error instanceof ApiException && error.code === 'AUTH_RATE_LIMITED'
        ? 'rate_limited'
        : 'failure',
    )

    if (error instanceof ApiException) {
      throw error
    }

    if (error instanceof AuthCapacityUnavailableError) {
      throw new ApiException(
        HttpStatus.SERVICE_UNAVAILABLE,
        'AUTH_CAPACITY_UNAVAILABLE',
        '认证服务繁忙，请稍后重试',
      )
    }

    // 所有 provider/Prisma/Audit 原始错误都在这个边界终止。
    throw this.createServiceUnavailableException()
  }

  private async assertBrowserIsAnonymous(
    existingSessionToken: string | undefined,
  ): Promise<void> {
    if (existingSessionToken === undefined || existingSessionToken.length === 0) {
      return
    }

    const existingSession = await this.sessions.validateWithoutTouch(
      existingSessionToken,
    )
    if (existingSession !== null) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        'ALREADY_AUTHENTICATED',
        '当前浏览器已登录，请先退出当前账号',
      )
    }
  }

  private loadCredentialSnapshot(
    usernameNormalized: string,
  ): Promise<UserCredentialSnapshot | null> {
    return this.prisma.user.findUnique({
      where: { usernameNormalized },
      select: USER_CREDENTIAL_SELECT,
    })
  }

  private loadCredentialSnapshotById(
    userId: string,
  ): Promise<UserCredentialSnapshot | null> {
    return this.prisma.user.findUnique({
      where: { id: userId },
      select: USER_CREDENTIAL_SELECT,
    })
  }

  private verifyPassword(
    password: string,
    user: UserCredentialSnapshot | null,
  ): Promise<boolean> {
    if (user === null) {
      return this.passwords.verifyWithDummyHash(password)
    }

    // DISABLED 用户也走真实 Hash verify，避免从工作量区分账号状态。
    return this.passwords.verify(password, user.passwordHash)
  }

  private async recordInvalidCredentials(
    sourceIpHash: Buffer,
    requestId: string,
    channel: AuthChannel,
  ): Promise<void> {
    await this.prisma.$transaction(async (transaction) => {
      // 必须是 callback 内第一项数据库操作，约束失败审计的锁等待和语句耗时。
      await applyTransactionTimeouts(transaction)
      await this.audit.record(transaction, {
        eventType: AuditEventType.AUTH_LOGIN_FAILED,
        outcome: AuditOutcome.FAILURE,
        actorType: AuditActorType.ANONYMOUS,
        requestId,
        reasonCode: INVALID_CREDENTIALS_CODE,
        sourceIpHash,
        clientChannel: channel,
      })
    })
  }

  /**
   * 在调用方事务内完成：锁用户、复核快照、读取实时权限、更新 lastLoginAt、
   * 创建会话并写登录审计。任一步失败都回滚整个事务。
   */
  async issueSessionInTransaction(
    transaction: Prisma.TransactionClient,
    snapshot: UserCredentialSnapshot,
    options: Readonly<{
      requestId: string
      sourceIpHash: Buffer
      channel: AuthChannel
      mpIdentityId?: string | null
    }>,
  ): Promise<LoginResult> {
    // 必须先设置 transaction-local 超时，再读取或锁定任何业务数据。
    await applyTransactionTimeouts(transaction)
    const rows = await transaction.$queryRaw<LockedUserRow[]>(Prisma.sql`
      SELECT
        "id",
        "username",
        "display_name" AS "displayName",
        "password_hash" AS "passwordHash",
        "status",
        "must_change_password" AS "mustChangePassword",
        "auth_version" AS "authVersion",
        clock_timestamp() AS "databaseNow"
      FROM "users"
      WHERE "id" = CAST(${snapshot.id} AS uuid)
      FOR UPDATE
    `)
    const lockedUser = rows[0]

    if (!this.matchesVerifiedSnapshot(snapshot, lockedUser)) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        AUTH_STATE_CHANGED_CODE,
        '认证状态已变化，请重试',
      )
    }

    if (!this.isValidDatabaseDate(lockedUser.databaseNow)) {
      throw new Error('Invalid database clock result')
    }

    // 权限与 User/Session 写入共享事务；读取失败会回滚整次登录，不留下客户端
    // 无法取得 Cookie 的孤立 Session，响应也与该次数据库状态保持一致。
    const permissions = await this.readPermissionsInTransaction(
      transaction,
      lockedUser.id,
    )

    await transaction.user.update({
      where: { id: lockedUser.id },
      data: { lastLoginAt: lockedUser.databaseNow },
    })

    const issuedSession = await this.sessions.createInTransaction(
      transaction,
      {
        id: lockedUser.id,
        authVersion: lockedUser.authVersion,
        username: lockedUser.username,
        displayName: lockedUser.displayName,
        mustChangePassword: lockedUser.mustChangePassword,
      },
      {
        channel: options.channel,
        mpIdentityId: options.mpIdentityId,
      },
    )

    await this.audit.record(transaction, {
      eventType: AuditEventType.AUTH_LOGIN_SUCCEEDED,
      outcome: AuditOutcome.SUCCESS,
      actorType: AuditActorType.USER,
      actorUserId: lockedUser.id,
      targetType: 'User',
      targetId: lockedUser.id,
      requestId: options.requestId,
      sourceIpHash: options.sourceIpHash,
      clientChannel: options.channel,
    })

    return { issuedSession, permissions }
  }

  private matchesVerifiedSnapshot(
    snapshot: UserCredentialSnapshot,
    lockedUser: LockedUserRow | undefined,
  ): lockedUser is LockedUserRow {
    return (
      lockedUser !== undefined
      && lockedUser.passwordHash === snapshot.passwordHash
      && lockedUser.authVersion === snapshot.authVersion
      && lockedUser.status === snapshot.status
      && lockedUser.status === UserStatus.ACTIVE
    )
  }

  private async readPermissionsInTransaction(
    transaction: Prisma.TransactionClient,
    userId: string,
  ): Promise<string[]> {
    try {
      return await this.accessControl.getPermissionCodesInTransaction(
        transaction,
        userId,
      )
    }
    catch {
      // AccessControl 的内部错误统一收口为认证链路的暂时不可用契约。
      throw this.createServiceUnavailableException()
    }
  }

  private isValidDatabaseDate(value: unknown): value is Date {
    return value instanceof Date && Number.isFinite(value.getTime())
  }

  private createInvalidCredentialsException(): ApiException {
    return new ApiException(
      HttpStatus.UNAUTHORIZED,
      INVALID_CREDENTIALS_CODE,
      '用户名或密码错误',
    )
  }

  private createServiceUnavailableException(): ApiException {
    return new ApiException(
      HttpStatus.SERVICE_UNAVAILABLE,
      AUTH_SERVICE_UNAVAILABLE_CODE,
      '认证服务暂时不可用',
    )
  }
}
