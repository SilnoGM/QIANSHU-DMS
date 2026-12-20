import { Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import {
  ProxyIpType,
  ProxyNodeSource,
  ProxyProtocol,
  UserStatus,
} from '../../generated/prisma/enums'
import {
  hasPersistenceCode,
  hasPersistenceConstraint,
  hasPersistenceTarget,
  readPersistenceErrorFacts,
} from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService, AuditWriteFailedError } from '../audit/audit.service'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import type {
  AssignProxyNodeRequestDto,
  CreateManualProxyNodeRequestDto,
  ProxyNodeAssignmentResultDto,
  ProxyNodeMutationResultDto,
  ProxyNodeReleaseResultDto,
  SyncProxyNodesResultDto,
  UpdateManualProxyNodeRequestDto,
} from './proxy-node.dto'
import {
  IpfoxyClient,
  IpfoxyClientError,
  type RawIpfoxyAreaRecord,
} from './ipfoxy.client'
import {
  buildAreaCountryMap,
  mapIpfoxyProxy,
  ProxyNodeRecordError,
  type NormalizedProxyNode,
} from './proxy-node.mapper'
import {
  ProxyNodeSecretService,
  ProxyNodeSecretUnavailableError,
} from './proxy-node-secret.service'

export interface ProxyNodeCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface LockedProxyNodeRow {
  readonly id: string
  readonly provider_proxy_id: string
  readonly assigned_user_id: string | null
  readonly assigned_at: Date | null
  readonly expires_at: Date
  readonly vendor_missing: boolean
}

interface LockedManualProxyNodeRow {
  readonly id: string
  readonly source: ProxyNodeSource
  readonly provider_proxy_id: string
  readonly host: string
  readonly port: number
  readonly protocol: ProxyProtocol
  readonly public_ip: string | null
  readonly country_code: string | null
  readonly vendor_country: string | null
  readonly username: string | null
  readonly password_ciphertext: string | null
  readonly credential_uri_ciphertext: string | null
  readonly remark: string | null
  readonly bought_at: Date | null
  readonly expires_at: Date
  readonly assigned_user_id: string | null
}

interface ManualNodeDraft {
  readonly host: string
  readonly port: number
  readonly protocol: ProxyProtocol
  readonly publicIp: string | null
  readonly countryCode: string | null
  readonly countryName: string | null
  readonly boughtAt: Date | null
  readonly expiresAt: Date
  readonly username: string | null
  readonly password: string | null
  readonly credentialUri: string | null
  readonly remark: string | null
}

const CONFLICT_CODES = ['P2034', '40001', '40P01', '55P03', '57014'] as const
const MAX_WARNINGS = 10
const MANUAL_PROVIDER_PREFIX = 'manual:'
const PROVIDER_PROXY_ID_MAX_LENGTH = 191
const CREDENTIAL_URI_PREFIX = 'vless://'

function mapIpfoxyFailure(error: IpfoxyClientError): ApiException {
  switch (error.kind) {
    case 'NOT_CONFIGURED':
      return new ApiException(
        503,
        'PROXY_PROVIDER_NOT_CONFIGURED',
        '尚未配置 IPFoxy 凭据，请联系管理员',
      )
    case 'UNAUTHORIZED':
      return new ApiException(
        503,
        'PROXY_PROVIDER_UNAUTHORIZED',
        'IPFoxy 授权失败，请检查 API 凭据',
      )
    case 'RATE_LIMITED':
      return new ApiException(
        503,
        'PROXY_PROVIDER_RATE_LIMITED',
        'IPFoxy 请求过于频繁，请稍后重试',
      )
    case 'INVALID_RESPONSE':
      return new ApiException(
        503,
        'PROXY_PROVIDER_INVALID_RESPONSE',
        'IPFoxy 返回数据异常，请稍后重试',
      )
    default:
      return new ApiException(
        503,
        'PROXY_PROVIDER_UNAVAILABLE',
        'IPFoxy 暂时不可用，请稍后重试',
      )
  }
}

function mapManualMutationConflict(error: unknown): unknown {
  if (error instanceof ApiException) {
    return error
  }

  const facts = readPersistenceErrorFacts(error)
  // Prisma Client 用 P2002 + meta.target，driver adapter 用 23505 + 约束名；
  // 两种形状都要收敛到同一个业务错误码。
  const uniqueViolation = hasPersistenceCode(facts, '23505')
    || hasPersistenceCode(facts, 'P2002')
  const providerIdentity = hasPersistenceConstraint(
    facts,
    'proxy_nodes_provider_proxy_id_key',
  ) || hasPersistenceTarget(facts, 'providerProxyId')
  if (uniqueViolation && providerIdentity) {
    return new ApiException(
      409,
      'PROXY_NODE_ALREADY_EXISTS',
      '相同连接地址和端口的节点已存在',
    )
  }

  return mapStateConflict(error)
}

function mapManualSecretError(error: unknown): unknown {
  if (error instanceof ProxyNodeSecretUnavailableError) {
    return new ApiException(
      503,
      'PROXY_NODE_SECRET_UNAVAILABLE',
      '静态节点加密密钥未配置',
    )
  }
  return mapManualMutationConflict(error)
}

function normalizeOptionalText(value: string | undefined): string | null {
  if (value === undefined) {
    return null
  }
  const text = value.trim()
  return text === '' ? null : text
}

function buildManualProviderId(host: string, port: number): string {
  const providerProxyId = `${MANUAL_PROVIDER_PREFIX}${host}:${port}`
  if (providerProxyId.length > PROVIDER_PROXY_ID_MAX_LENGTH) {
    throw new ApiException(
      422,
      'PROXY_NODE_INVALID_INPUT',
      '连接地址过长，无法生成节点标识',
    )
  }
  return providerProxyId
}

function readManualDate(value: string, field: string): Date {
  const date = new Date(value)
  if (!Number.isFinite(date.getTime())) {
    throw new ApiException(
      422,
      'PROXY_NODE_INVALID_INPUT',
      `${field} 不是有效时间`,
    )
  }
  return date
}

/**
 * 凭据组合校验：VLESS 必须带专用链接，其余协议至少要有成对的账号密码。
 * 同时提供账号密码和链接是允许的（部分供应商两种接入方式并存）。
 */
function assertManualCredentials(
  protocol: ProxyProtocol,
  hasUsername: boolean,
  hasPassword: boolean,
  hasCredentialUri: boolean,
  providedCredentialUri: string | null,
): void {
  if (hasUsername !== hasPassword) {
    throw new ApiException(
      422,
      'PROXY_NODE_INVALID_INPUT',
      '账号和密码必须同时提供',
    )
  }

  if (
    providedCredentialUri !== null
    && !providedCredentialUri.startsWith(CREDENTIAL_URI_PREFIX)
  ) {
    throw new ApiException(
      422,
      'PROXY_NODE_INVALID_INPUT',
      '专用链接必须是 vless:// 开头',
    )
  }

  if (protocol === ProxyProtocol.VLESS) {
    if (!hasCredentialUri) {
      throw new ApiException(
        422,
        'PROXY_NODE_INVALID_INPUT',
        'VLESS 节点必须提供 VLESS 专用链接',
      )
    }
    return
  }

  if (!hasUsername && !hasCredentialUri) {
    throw new ApiException(
      422,
      'PROXY_NODE_INVALID_INPUT',
      '至少提供账号密码或专用链接中的一种凭据',
    )
  }
}

function buildManualDraft(
  input: CreateManualProxyNodeRequestDto,
): ManualNodeDraft {
  const host = input.host.trim()
  if (host === '') {
    throw new ApiException(422, 'PROXY_NODE_INVALID_INPUT', '连接地址不能为空')
  }

  const protocol = input.protocol ?? ProxyProtocol.VLESS
  const username = normalizeOptionalText(input.username)
  // 密码与供应商同步口径一致：不做 trim，仅把空串视为未提供。
  const password = input.password === undefined || input.password === ''
    ? null
    : input.password
  const credentialUri = normalizeOptionalText(input.credentialUri)
  assertManualCredentials(
    protocol,
    username !== null,
    password !== null,
    credentialUri !== null,
    credentialUri,
  )

  return {
    host,
    port: input.port,
    protocol,
    publicIp: normalizeOptionalText(input.publicIp),
    countryCode: normalizeOptionalText(input.countryCode)?.toUpperCase() ?? null,
    countryName: normalizeOptionalText(input.countryName),
    boughtAt: input.boughtAt === undefined
      ? null
      : readManualDate(input.boughtAt, '购买时间'),
    expiresAt: readManualDate(input.expiresAt, '到期时间'),
    username,
    password,
    credentialUri,
    remark: normalizeOptionalText(input.remark),
  }
}

interface ManualUpdateDraft {
  readonly host: string
  readonly port: number
  readonly protocol: ProxyProtocol
  readonly publicIp: string | null
  readonly countryCode: string | null
  readonly countryName: string | null
  readonly boughtAt: Date | null
  readonly expiresAt: Date
  readonly username: string | null
  readonly passwordCiphertext: string | null
  readonly credentialUriCiphertext: string | null
  readonly remark: string | null
}

function buildManualUpdateDraft(
  node: LockedManualProxyNodeRow,
  input: UpdateManualProxyNodeRequestDto,
  encrypt: (plaintext: string) => string,
): ManualUpdateDraft {
  const host = input.host === undefined ? node.host : input.host.trim()
  if (host === '') {
    throw new ApiException(422, 'PROXY_NODE_INVALID_INPUT', '连接地址不能为空')
  }

  const protocol = input.protocol ?? node.protocol
  const username = input.username === undefined
    ? node.username
    : normalizeOptionalText(input.username)
  const password = input.password === undefined || input.password === ''
    ? null
    : input.password
  const hasPassword = password !== null || node.password_ciphertext !== null
  const credentialUri = normalizeOptionalText(input.credentialUri)
  const hasCredentialUri = credentialUri !== null
    || node.credential_uri_ciphertext !== null

  // 只有本次提供了新链接时才校验格式；沿用旧链接时它已在入库时校验过。
  assertManualCredentials(
    protocol,
    username !== null,
    hasPassword,
    hasCredentialUri,
    credentialUri,
  )

  return {
    host,
    port: input.port ?? node.port,
    protocol,
    publicIp: input.publicIp === undefined
      ? node.public_ip
      : normalizeOptionalText(input.publicIp),
    countryCode: input.countryCode === undefined
      ? node.country_code
      : input.countryCode.trim().toUpperCase(),
    countryName: input.countryName === undefined
      ? node.vendor_country
      : normalizeOptionalText(input.countryName),
    boughtAt: input.boughtAt === undefined
      ? node.bought_at
      : readManualDate(input.boughtAt, '购买时间'),
    expiresAt: input.expiresAt === undefined
      ? node.expires_at
      : readManualDate(input.expiresAt, '到期时间'),
    username,
    passwordCiphertext: password === null
      ? node.password_ciphertext
      : encrypt(password),
    credentialUriCiphertext: credentialUri === null
      ? node.credential_uri_ciphertext
      : encrypt(credentialUri),
    remark: input.remark === undefined
      ? node.remark
      : normalizeOptionalText(input.remark),
  }
}

function mapStateConflict(error: unknown): unknown {
  if (error instanceof ApiException) {
    return error
  }

  if (error instanceof AuditWriteFailedError) {
    if (error.transactionConflict) {
      return new ApiException(
        409,
        'PROXY_NODE_STATE_CHANGED',
        '节点状态已变化，请刷新后重试',
      )
    }
    return error
  }

  const facts = readPersistenceErrorFacts(error)
  if (CONFLICT_CODES.some(code => hasPersistenceCode(facts, code))) {
    return new ApiException(
      409,
      'PROXY_NODE_STATE_CHANGED',
      '节点状态已变化，请刷新后重试',
    )
  }

  return error
}

@Injectable()
export class ProxyNodeCommandService {
  private syncing = false

  constructor(
    private readonly prisma: PrismaService,
    private readonly client: IpfoxyClient,
    private readonly secret: ProxyNodeSecretService,
    private readonly audit: AuditService,
  ) {}

  async sync(context: ProxyNodeCommandContext): Promise<SyncProxyNodesResultDto> {
    if (this.syncing) {
      throw new ApiException(409, 'PROXY_SYNC_IN_PROGRESS', '正在同步，请稍后重试')
    }

    this.syncing = true
    const warnings: string[] = []
    let skipped = 0

    try {
      const proxies = await this.client.listProxies()

      // 供应商偶尔会返回空的成功响应；在已有本地节点时不能把整表标记为缺失。
      if (proxies.length === 0) {
        const existingCount = await this.prisma.proxyNode.count({
          where: { source: ProxyNodeSource.IPFOXY },
        })
        if (existingCount > 0) {
          throw new ApiException(
            503,
            'PROXY_PROVIDER_INVALID_RESPONSE',
            'IPFoxy 未返回任何节点，已保留本地数据',
          )
        }
      }

      let areas: RawIpfoxyAreaRecord[] = []
      try {
        areas = await this.client.listAreas()
      }
      catch (error) {
        if (error instanceof IpfoxyClientError) {
          warnings.push(`地区列表查询失败（${error.kind}），国家名可能不完整`)
        }
        else {
          throw error
        }
      }

      const areaCountryById = buildAreaCountryMap(areas)
      const normalized: NormalizedProxyNode[] = []

      for (const proxy of proxies) {
        try {
          normalized.push(mapIpfoxyProxy(proxy, areaCountryById))
        }
        catch (error) {
          if (error instanceof ProxyNodeRecordError) {
            skipped += 1
            warnings.push(`${error.providerProxyId}: ${error.reason}`)
            continue
          }
          throw error
        }
      }

      if (proxies.length > 0 && normalized.length === 0) {
        throw new ApiException(
          503,
          'PROXY_PROVIDER_INVALID_RESPONSE',
          'IPFoxy 返回的节点均无法识别，请检查供应商接口',
        )
      }

      const now = new Date()
      const result = await this.prisma.$transaction(async (transaction) => {
        // 事务级 advisory lock 只保护短写入阶段；网络请求已在事务外完成。
        // 必须 SELECT 出布尔列，直接 SELECT pg_try_advisory_xact_lock() 在 Prisma
        // 下会把 void 结果当成异常。
        const lockRows = await transaction.$queryRaw<Array<{ locked: boolean }>>`
          SELECT pg_try_advisory_xact_lock(hashtext('qianshu.proxy_nodes.sync')) AS locked
        `
        if (!lockRows[0]?.locked) {
          throw new ApiException(
            409,
            'PROXY_SYNC_IN_PROGRESS',
            '正在同步，请稍后重试',
          )
        }

        // 只标记 IPFoxy 同步源；手动维护节点永远不参与供应商缺失判定。
        await transaction.proxyNode.updateMany({
          where: { source: ProxyNodeSource.IPFOXY },
          data: { vendorMissing: true },
        })

        const existing = await transaction.proxyNode.findMany({
          where: {
            source: ProxyNodeSource.IPFOXY,
            providerProxyId: {
              in: normalized.map(node => node.providerProxyId),
            },
          },
          select: { providerProxyId: true },
        })
        const existingIds = new Set(
          existing.map(row => row.providerProxyId),
        )

        for (const node of normalized) {
          const passwordCiphertext = this.secret.encrypt(node.password)
          const base = {
            host: node.host,
            publicIp: node.publicIp,
            port: node.port,
            protocol: node.protocol,
            countryCode: node.countryCode,
            areaId: node.areaId,
            ipType: node.ipType,
            ipVersion: node.ipVersion,
            autoExtend: node.autoExtend,
            boughtAt: node.boughtAt,
            expiresAt: node.expiresAt,
            lastRenewedAt: node.lastRenewedAt,
            username: node.username,
            passwordCiphertext,
            vendorMissing: false,
            lastSyncedAt: now,
          } satisfies Omit<
            Prisma.ProxyNodeUncheckedCreateInput,
            'id' | 'providerProxyId' | 'vendorCountry' | 'createdAt' | 'updatedAt'
          >

          await transaction.proxyNode.upsert({
            where: { providerProxyId: node.providerProxyId },
            create: {
              ...base,
              source: ProxyNodeSource.IPFOXY,
              providerProxyId: node.providerProxyId,
              vendorCountry: node.vendorCountry,
            },
            // area-list 失败时保留旧国家名，避免一次地区查询异常把已有展示清空。
            update: node.vendorCountry === null
              ? base
              : { ...base, vendorCountry: node.vendorCountry },
          })
        }

        const vendorMissing = await transaction.proxyNode.count({
          where: {
            source: ProxyNodeSource.IPFOXY,
            vendorMissing: true,
          },
        })
        const created = normalized.filter(
          node => !existingIds.has(node.providerProxyId),
        ).length

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_SYNCED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          metadata: {
            created,
            updated: normalized.length - created,
            skipped,
            vendorMissing,
          },
        })

        return {
          created,
          updated: normalized.length - created,
          vendorMissing,
        }
      }, { timeout: 30_000 })

      if (normalized.length < proxies.length && warnings.length >= MAX_WARNINGS) {
        warnings.push('其余无法识别的节点已跳过')
      }

      return {
        ...result,
        skipped,
        lastSyncedAt: now.toISOString(),
        warnings: warnings.slice(0, MAX_WARNINGS),
      }
    }
    catch (error) {
      if (error instanceof IpfoxyClientError) {
        throw mapIpfoxyFailure(error)
      }
      if (error instanceof ProxyNodeSecretUnavailableError) {
        throw new ApiException(
          503,
          'PROXY_NODE_SECRET_UNAVAILABLE',
          '静态节点加密密钥未配置',
        )
      }
      throw error
    }
    finally {
      this.syncing = false
    }
  }

  async assign(
    id: string,
    input: AssignProxyNodeRequestDto,
    context: ProxyNodeCommandContext,
  ): Promise<ProxyNodeAssignmentResultDto> {
    const now = new Date()

    try {
      return await this.prisma.$transaction(async (transaction) => {
        const rows = await transaction.$queryRaw<LockedProxyNodeRow[]>`
          SELECT id, provider_proxy_id, assigned_user_id, assigned_at,
                 expires_at, vendor_missing
          FROM proxy_nodes
          WHERE id = ${id}::uuid
          FOR UPDATE
        `
        const node = rows[0]
        if (node === undefined) {
          throw new ApiException(404, 'PROXY_NODE_NOT_FOUND', '静态节点不存在')
        }
        if (node.vendor_missing) {
          throw new ApiException(
            409,
            'PROXY_NODE_UNAVAILABLE',
            '该节点在供应商侧已不可见，请先同步',
          )
        }
        if (node.expires_at.getTime() <= now.getTime()) {
          throw new ApiException(
            409,
            'PROXY_NODE_EXPIRED',
            '该节点已过期，不能绑定',
          )
        }

        const user = await transaction.user.findUnique({
          where: { id: input.userId },
          select: { status: true },
        })
        if (user === null || user.status !== UserStatus.ACTIVE) {
          throw new ApiException(
            422,
            'PROXY_NODE_ASSIGNEE_INVALID',
            '目标用户不存在或已停用',
          )
        }

        if (node.assigned_user_id === input.userId) {
          return {
            id: node.id,
            assignedUserId: input.userId,
            assignedAt: (node.assigned_at ?? now).toISOString(),
          }
        }

        if (node.assigned_user_id !== null && input.replace !== true) {
          throw new ApiException(
            409,
            'PROXY_NODE_ALREADY_ASSIGNED',
            '该节点已绑定其他用户，请确认后改绑',
          )
        }

        await transaction.proxyNode.update({
          where: { id: node.id },
          data: {
            assignedUserId: input.userId,
            assignedAt: now,
            assignedByUserId: context.actorUserId,
          },
        })

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_ASSIGNED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          targetId: node.id,
          metadata: {
            providerProxyId: node.provider_proxy_id,
            assignedUserId: input.userId,
            previousAssignedUserId: node.assigned_user_id ?? null,
          },
        })

        return {
          id: node.id,
          assignedUserId: input.userId,
          assignedAt: now.toISOString(),
        }
      }, { timeout: 15_000 })
    }
    catch (error) {
      throw mapStateConflict(error)
    }
  }

  async release(
    id: string,
    context: ProxyNodeCommandContext,
  ): Promise<ProxyNodeReleaseResultDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        const rows = await transaction.$queryRaw<LockedProxyNodeRow[]>`
          SELECT id, provider_proxy_id, assigned_user_id, assigned_at,
                 expires_at, vendor_missing
          FROM proxy_nodes
          WHERE id = ${id}::uuid
          FOR UPDATE
        `
        const node = rows[0]
        if (node === undefined) {
          throw new ApiException(404, 'PROXY_NODE_NOT_FOUND', '静态节点不存在')
        }
        if (node.assigned_user_id === null) {
          throw new ApiException(
            409,
            'PROXY_NODE_NOT_ASSIGNED',
            '该节点尚未绑定用户',
          )
        }

        await transaction.proxyNode.update({
          where: { id: node.id },
          data: {
            assignedUserId: null,
            assignedAt: null,
            assignedByUserId: null,
          },
        })

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_RELEASED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          targetId: node.id,
          metadata: {
            providerProxyId: node.provider_proxy_id,
            previousAssignedUserId: node.assigned_user_id,
          },
        })

        return { id: node.id }
      }, { timeout: 15_000 })
    }
    catch (error) {
      throw mapStateConflict(error)
    }
  }

  async createManual(
    input: CreateManualProxyNodeRequestDto,
    context: ProxyNodeCommandContext,
  ): Promise<ProxyNodeMutationResultDto> {
    const now = new Date()
    const draft = buildManualDraft(input)
    const providerProxyId = buildManualProviderId(draft.host, draft.port)

    try {
      const passwordCiphertext = draft.password === null
        ? null
        : this.secret.encrypt(draft.password)
      const credentialUriCiphertext = draft.credentialUri === null
        ? null
        : this.secret.encrypt(draft.credentialUri)

      return await this.prisma.$transaction(async (transaction) => {
        const node = await transaction.proxyNode.create({
          data: {
            providerProxyId,
            source: ProxyNodeSource.MANUAL,
            host: draft.host,
            publicIp: draft.publicIp,
            port: draft.port,
            protocol: draft.protocol,
            countryCode: draft.countryCode,
            vendorCountry: draft.countryName,
            ipType: ProxyIpType.MANUAL,
            ipVersion: draft.host.includes(':') ? 'IPv6' : 'IPv4',
            autoExtend: false,
            boughtAt: draft.boughtAt,
            expiresAt: draft.expiresAt,
            username: draft.username,
            passwordCiphertext,
            credentialUriCiphertext,
            remark: draft.remark,
            vendorMissing: false,
            lastSyncedAt: now,
          },
          select: { id: true },
        })

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_CREATED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          targetId: node.id,
          metadata: {
            providerProxyId,
            host: draft.host,
            port: draft.port,
            protocol: draft.protocol,
            expiresAt: draft.expiresAt.toISOString(),
          },
        })

        return { id: node.id }
      }, { timeout: 15_000 })
    }
    catch (error) {
      throw mapManualSecretError(error)
    }
  }

  async updateManual(
    id: string,
    input: UpdateManualProxyNodeRequestDto,
    context: ProxyNodeCommandContext,
  ): Promise<ProxyNodeMutationResultDto> {
    const now = new Date()

    try {
      return await this.prisma.$transaction(async (transaction) => {
        const rows = await transaction.$queryRaw<LockedManualProxyNodeRow[]>`
          SELECT id, source, provider_proxy_id, host, port, protocol,
                 public_ip, country_code, vendor_country, username,
                 password_ciphertext, credential_uri_ciphertext, remark,
                 bought_at, expires_at, assigned_user_id
          FROM proxy_nodes
          WHERE id = ${id}::uuid
          FOR UPDATE
        `
        const node = rows[0]
        if (node === undefined) {
          throw new ApiException(404, 'PROXY_NODE_NOT_FOUND', '静态节点不存在')
        }
        if (node.source !== ProxyNodeSource.MANUAL) {
          throw new ApiException(
            409,
            'PROXY_NODE_READONLY',
            'IPFoxy 节点由供应商同步维护，不能手动修改',
          )
        }

        const draft = buildManualUpdateDraft(
          node,
          input,
          plaintext => this.secret.encrypt(plaintext),
        )
        const providerProxyId = buildManualProviderId(draft.host, draft.port)

        await transaction.proxyNode.update({
          where: { id: node.id },
          data: {
            providerProxyId,
            host: draft.host,
            publicIp: draft.publicIp,
            port: draft.port,
            protocol: draft.protocol,
            countryCode: draft.countryCode,
            vendorCountry: draft.countryName,
            ipVersion: draft.host.includes(':') ? 'IPv6' : 'IPv4',
            boughtAt: draft.boughtAt,
            expiresAt: draft.expiresAt,
            username: draft.username,
            passwordCiphertext: draft.passwordCiphertext,
            credentialUriCiphertext: draft.credentialUriCiphertext,
            remark: draft.remark,
            lastSyncedAt: now,
          },
        })

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_UPDATED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          targetId: node.id,
          metadata: {
            providerProxyId,
            previousProviderProxyId: node.provider_proxy_id,
            host: draft.host,
            port: draft.port,
            protocol: draft.protocol,
            expiresAt: draft.expiresAt.toISOString(),
          },
        })

        return { id: node.id }
      }, { timeout: 15_000 })
    }
    catch (error) {
      throw mapManualSecretError(error)
    }
  }

  async deleteManual(
    id: string,
    context: ProxyNodeCommandContext,
  ): Promise<ProxyNodeMutationResultDto> {
    try {
      return await this.prisma.$transaction(async (transaction) => {
        const rows = await transaction.$queryRaw<Array<{
          readonly id: string
          readonly source: ProxyNodeSource
          readonly provider_proxy_id: string
          readonly host: string
          readonly port: number
          readonly assigned_user_id: string | null
        }>>`
          SELECT id, source, provider_proxy_id, host, port, assigned_user_id
          FROM proxy_nodes
          WHERE id = ${id}::uuid
          FOR UPDATE
        `
        const node = rows[0]
        if (node === undefined) {
          throw new ApiException(404, 'PROXY_NODE_NOT_FOUND', '静态节点不存在')
        }
        if (node.source !== ProxyNodeSource.MANUAL) {
          throw new ApiException(
            409,
            'PROXY_NODE_READONLY',
            'IPFoxy 节点由供应商同步维护，不能手动删除',
          )
        }
        if (node.assigned_user_id !== null) {
          throw new ApiException(
            409,
            'PROXY_NODE_ASSIGNED',
            '该节点已绑定用户，请先解绑再删除',
          )
        }
        // 续费申请通过外键 RESTRICT 保留历史；提前检查可给出业务可读原因而不是外键 500。
        const renewalCount = await transaction.proxyNodeRenewalRequest.count({
          where: { proxyNodeId: node.id },
        })
        if (renewalCount > 0) {
          throw new ApiException(
            409,
            'PROXY_NODE_RENEWAL_HISTORY_EXISTS',
            '该节点存在续费申请记录，不能删除',
          )
        }

        await transaction.proxyNode.delete({ where: { id: node.id } })

        await this.audit.record(transaction, {
          eventType: 'PROXY_NODE_DELETED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE',
          targetId: node.id,
          metadata: {
            providerProxyId: node.provider_proxy_id,
            host: node.host,
            port: node.port,
          },
        })

        return { id: node.id }
      }, { timeout: 15_000 })
    }
    catch (error) {
      throw mapManualMutationConflict(error)
    }
  }
}
