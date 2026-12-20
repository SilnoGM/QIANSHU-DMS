import { Injectable } from '@nestjs/common'
import { ConfigService } from '@nestjs/config'

import type { AuthConfiguration } from '../../config/auth.config'
import { Prisma } from '../../generated/prisma/client'
import {
  AuditEventType,
  ProxyIpType,
  ProxyNodeSource,
  ProxyProtocol,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { AuditService } from '../audit/audit.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  formatNotificationDateTime,
  proxyNodeRenewalStatusLabel,
} from '../notifications/notification-display-labels'
import {
  PROXY_NODE_RENEWAL_FUND_SOURCE,
  PROXY_NODE_RENEWAL_PAY_CONSUMER,
  PROXY_NODE_RENEWAL_POSTING_TYPE,
  PROXY_NODE_RENEWAL_SUMMARY,
  PROXY_NODE_RENEWAL_VOID_CONSUMER,
} from '../fund-accounts/application/fund-proxy-node-renewal'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { resolveProxyCountryLabel } from '../proxy-nodes/proxy-node.mapper'
import {
  PROXY_NODE_RENEWAL_ERROR_CODES,
  mapProxyNodeRenewalError,
  proxyNodeRenewalFailure,
} from './proxy-node-renewal.errors'
import {
  PROXY_NODE_RENEWAL_NO_CONSUMER_CODE,
  PROXY_NODE_RENEWAL_NO_RULE_CODE,
  PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE,
  PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE,
} from './proxy-node-renewal.contract'
import type {
  CreateProxyNodeRenewalDto,
  PayProxyNodeRenewalDto,
  ProxyNodeRenewalDto,
  RejectProxyNodeRenewalDto,
  SupplementProxyNodeRenewalPaymentCodeDto,
  VoidProxyNodeRenewalDto,
} from './proxy-node-renewal.dto'
import { ProxyNodeRenewalDocumentService } from './proxy-node-renewal-document.service'
import { ProxyNodeRenewalQueryService } from './proxy-node-renewal-query.service'
import {
  buildProxyNodeRenewalDetailUrl,
  hashProxyNodeRenewalNumberFingerprint,
  hashProxyNodeRenewalRequestKey,
  normalizeProxyNodeRenewalCost,
  normalizeProxyNodeRenewalReason,
  requireProxyNodeRenewalMediaId,
  requireProxyNodeRenewalRequestKey,
} from './proxy-node-renewal.logic'

export interface ProxyNodeRenewalCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const NOTIFICATION_TIME_FORMAT = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  day: '2-digit', hour: '2-digit', hourCycle: 'h23', minute: '2-digit', month: '2-digit', timeZone: 'Asia/Shanghai', year: 'numeric',
})
function notificationTime(value: Date): string {
  const parts = new Map(NOTIFICATION_TIME_FORMAT.formatToParts(value).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}

function nodeSourceLabel(value: ProxyNodeSource): string {
  return value === ProxyNodeSource.IPFOXY ? 'IPFoxy' : '手动维护'
}

interface LockedRow {
  readonly id: string
  readonly renewalNo: string
  readonly status: string
  readonly version: number
  readonly applicantUserId: string
  readonly applicantName: string
  readonly proxyNodeId: string
  readonly nodeSource: ProxyNodeSource
  readonly nodeHost: string
  readonly nodePort: number
  readonly nodeCountryName: string | null
  readonly paymentQrMediaAssetId: string | null
  readonly renewalCostCny: Prisma.Decimal | null
  readonly paymentProofMediaAssetId: string | null
  readonly fundPostingBatchId: string | null
}

interface LockedProxyNodeRow {
  readonly id: string
  readonly source: ProxyNodeSource
  readonly provider_proxy_id: string
  readonly host: string
  readonly port: number
  readonly protocol: ProxyProtocol
  readonly country_code: string | null
  readonly vendor_country: string | null
  readonly ip_type: ProxyIpType
  readonly ip_version: string
  readonly expires_at: Date
  readonly assigned_user_id: string | null
  readonly vendor_missing: boolean
}

interface PendingNotificationInput {
  readonly id: string
  readonly renewalNo: string
  readonly version: number
  readonly applicantUserId: string
  readonly applicantName: string
  readonly nodeHost: string
  readonly nodePort: number
  readonly nodeCountryName: string | null
  readonly nodeSource: ProxyNodeSource
  readonly qrMediaAssetId: string | null
}

type PaymentCodeRequiredNotificationInput = Omit<PendingNotificationInput, 'qrMediaAssetId'>

@Injectable()
export class ProxyNodeRenewalService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: ProxyNodeRenewalQueryService,
    private readonly documents: ProxyNodeRenewalDocumentService,
    private readonly funds: FundPostingService,
    private readonly numbering: NumberingGeneratorService,
    private readonly audit: AuditService,
    private readonly config: ConfigService,
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {}

  private get appOrigin(): string {
    return this.config.getOrThrow<AuthConfiguration>('auth').appOrigin
  }

  /**
   * 提交只产生申请，不动资金。手动维护节点直接待付款并触发申请事件；
   * IPFoxy 节点先待补收款码并触发补码事件，补码成功后才进入待付款。
   */
  async submit(
    context: ProxyNodeRenewalCommandContext,
    input: CreateProxyNodeRenewalDto,
    key: unknown,
  ): Promise<ProxyNodeRenewalDto> {
    let requestKey: string
    let proxyNodeId: string
    try {
      requestKey = requireProxyNodeRenewalRequestKey(key)
      proxyNodeId = requireProxyNodeRenewalMediaId(input.proxyNodeId)
    }
    catch {
      proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.VALIDATION_FAILED,
        '续费申请内容无效，请重新选择节点',
      )
    }

    try {
      const id = await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        await transaction.$executeRaw(Prisma.sql`
          SELECT pg_advisory_xact_lock(
            hashtextextended(${['proxy-node-renewal.create:', context.actorUserId, ':', requestKey].join('')}, 0)
          )
        `)
        const requestKeyHash = hashProxyNodeRenewalRequestKey(requestKey)
        const previous = await transaction.proxyNodeRenewalRequest.findUnique({
          where: { applicantUserId_requestKeyHash: { applicantUserId: context.actorUserId, requestKeyHash } },
          select: { id: true, proxyNodeId: true },
        })
        if (previous !== null) {
          if (previous.proxyNodeId !== proxyNodeId) {
            proxyNodeRenewalFailure(
              PROXY_NODE_RENEWAL_ERROR_CODES.IDEMPOTENCY_CONFLICT,
              '同一个提交标识已用于不同的续费申请',
              409,
            )
          }
          return previous.id
        }

        const nodeRows = await transaction.$queryRaw<LockedProxyNodeRow[]>(Prisma.sql`
          SELECT id, source, provider_proxy_id, host, port, protocol, country_code,
                 vendor_country, ip_type, ip_version, expires_at, assigned_user_id,
                 vendor_missing
          FROM proxy_nodes
          WHERE id = CAST(${proxyNodeId} AS uuid)
          FOR UPDATE
        `)
        const node = nodeRows[0]
        if (node === undefined || node.assigned_user_id !== context.actorUserId) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.NODE_UNAVAILABLE,
            '该静态节点不存在或未绑定到当前用户，不能提交续费申请',
            409,
          )
        }
        if (node.vendor_missing) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.NODE_UNAVAILABLE,
            '该节点在供应商侧已不可见，不能提交续费申请',
            409,
          )
        }
        const now = new Date()
        if (node.expires_at.getTime() <= now.getTime()) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.NODE_UNAVAILABLE,
            '该节点已过期，不能提交续费申请',
            409,
          )
        }
        const active = await transaction.proxyNodeRenewalRequest.findFirst({
          where: { proxyNodeId, status: { in: ['PENDING_PAYMENT_CODE', 'PENDING'] } },
          select: { id: true },
        })
        if (active !== null) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.ALREADY_ACTIVE,
            '该节点已有进行中的续费申请，请先完成或撤回后再提交',
            409,
          )
        }

        const account = await transaction.fundAccount.findFirst({
          where: { ownerType: 'USER', userId: context.actorUserId },
          select: { id: true, userShareRate: true },
        })
        if (account === null || account.userShareRate === null) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.ACCOUNT_UNAVAILABLE,
            '当前用户还没有可参与分摊的资金账户或分成比例，请联系财务开户',
            409,
          )
        }
        const applicant = await transaction.user.findUnique({
          where: { id: context.actorUserId },
          select: { displayName: true },
        })

        const issuance = await this.numbering.generateScopedInTransaction(transaction, {
          ruleCode: PROXY_NODE_RENEWAL_NO_RULE_CODE,
          consumerCode: PROXY_NODE_RENEWAL_NO_CONSUMER_CODE,
          idempotencyKey: [context.actorUserId, ':', requestKey].join(''),
          requestFingerprint: hashProxyNodeRenewalNumberFingerprint({
            applicantUserId: context.actorUserId,
            proxyNodeId,
            requestKey,
          }),
        })
        const initialStatus = node.source === ProxyNodeSource.MANUAL
          ? 'PENDING'
          : 'PENDING_PAYMENT_CODE'
        const created = await transaction.proxyNodeRenewalRequest.create({
          data: {
            renewalNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            applicantUserId: context.actorUserId,
            proxyNodeId,
            nodeSource: node.source,
            providerProxyId: node.provider_proxy_id,
            nodeHost: node.host,
            nodePort: node.port,
            nodeProtocol: node.protocol,
            nodeCountryCode: node.country_code,
            nodeCountryName: resolveProxyCountryLabel(node.country_code, node.vendor_country, node.source),
            nodeIpType: node.ip_type,
            nodeIpVersion: node.ip_version,
            nodeExpiresAt: node.expires_at,
            status: initialStatus,
            requestKeyHash,
          },
          select: { id: true, renewalNo: true, version: true },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_SUBMITTED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: created.id,
          metadata: {
            renewalNo: created.renewalNo,
            proxyNodeId,
            nodeSource: node.source,
            nodeHost: node.host,
            nodePort: node.port,
            nodeExpiresAt: node.expires_at.toISOString(),
          },
        })
        const notificationInput = {
          id: created.id,
          renewalNo: created.renewalNo,
          version: created.version,
          applicantUserId: context.actorUserId,
          applicantName: applicant?.displayName ?? '—',
          nodeHost: node.host,
          nodePort: node.port,
          nodeCountryName: resolveProxyCountryLabel(node.country_code, node.vendor_country, node.source),
          nodeSource: node.source,
        }
        if (node.source === ProxyNodeSource.MANUAL) {
          await this.publishPending(transaction, { ...notificationInput, qrMediaAssetId: null })
        }
        else {
          await this.publishPaymentCodeRequired(transaction, notificationInput)
        }
        return created.id
      }, { timeout: 60_000 })
      return await this.queries.getOwn(context.actorUserId, id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /**
   * IPFoxy 节点：管理员补收款码后转入待付款，并触发「静态节点续费申请」事件。
   * 数据库触发器只允许这条边回填一次收款码，且必须带上图片。
   */
  async supplementPaymentCode(
    context: ProxyNodeRenewalCommandContext,
    id: string,
    input: SupplementProxyNodeRenewalPaymentCodeDto,
  ): Promise<ProxyNodeRenewalDto> {
    let qrMediaAssetId: string
    try {
      qrMediaAssetId = requireProxyNodeRenewalMediaId(input.paymentQrMediaAssetId)
    }
    catch {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.QR_INVALID, '收款码图片无效，请重新上传')
    }

    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const row = await this.lock(transaction, id)

        if (row.version !== input.expectedVersion) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
            '静态续费申请已被其他人处理，请刷新后重试',
            409,
          )
        }
        if (row.status !== 'PENDING_PAYMENT_CODE' || row.nodeSource !== ProxyNodeSource.IPFOXY) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATUS_NOT_ALLOWED,
            '只有待补收款码的 IPFoxy 节点申请可以上传收款码',
            409,
          )
        }
        if (row.paymentQrMediaAssetId !== null) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.QR_INVALID,
            '该申请已有收款码，不能重复上传',
            409,
          )
        }

        await this.documents.attach(transaction, {
          actorUserId: context.actorUserId,
          mediaAssetId: qrMediaAssetId,
          purpose: PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE,
          unavailableCode: PROXY_NODE_RENEWAL_ERROR_CODES.QR_UNAVAILABLE,
          label: '收款码',
        })

        await transaction.proxyNodeRenewalRequest.update({
          where: { id },
          data: {
            paymentQrMediaAssetId: qrMediaAssetId,
            status: 'PENDING',
            version: { increment: 1 },
          },
        })

        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_PAYMENT_CODE_SUPPLEMENTED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: id,
          metadata: {
            renewalNo: row.renewalNo,
            applicantUserId: row.applicantUserId,
            paymentQrMediaAssetId: qrMediaAssetId,
          },
        })

        await this.publishPending(transaction, {
          id,
          renewalNo: row.renewalNo,
          version: row.version + 1,
          applicantUserId: row.applicantUserId,
          applicantName: row.applicantName,
          nodeHost: row.nodeHost,
          nodePort: row.nodePort,
          nodeCountryName: row.nodeCountryName,
          nodeSource: row.nodeSource,
          qrMediaAssetId,
        })
      }, { timeout: 60_000 })
      return await this.queries.getAll(id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /** 撤回允许在待补收款码或待付款阶段由申请人本人操作，不触碰资金。 */
  async withdraw(
    context: ProxyNodeRenewalCommandContext,
    id: string,
    expectedVersion: number,
  ): Promise<ProxyNodeRenewalDto> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const row = await this.lock(transaction, id)
        if (row.applicantUserId !== context.actorUserId) {
          proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '静态续费申请不存在', 404)
        }
        if (row.version !== expectedVersion) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
            '静态续费申请已被其他人处理，请刷新后重试',
            409,
          )
        }
        if (row.status !== 'PENDING_PAYMENT_CODE' && row.status !== 'PENDING') {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATUS_NOT_ALLOWED,
            '只有待付款前的申请可以撤回',
            409,
          )
        }
        const withdrawnAt = new Date()
        await transaction.proxyNodeRenewalRequest.update({
          where: { id },
          data: { status: 'WITHDRAWN', withdrawnAt, version: { increment: 1 } },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_WITHDRAWN,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: id,
          metadata: { renewalNo: row.renewalNo },
        })
      }, { timeout: 60_000 })
      return await this.queries.getOwn(context.actorUserId, id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /** 驳回只改状态与原因，不触碰资金；本期不发通知。 */
  async reject(
    context: ProxyNodeRenewalCommandContext,
    id: string,
    input: RejectProxyNodeRenewalDto,
  ): Promise<ProxyNodeRenewalDto> {
    let reason: string
    try {
      reason = normalizeProxyNodeRenewalReason(input.reason)
    }
    catch {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.VALIDATION_FAILED, '请填写驳回原因')
    }
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const row = await this.lock(transaction, id)
        this.assertPendingVersion(row, input.expectedVersion)
        const reviewedAt = new Date()
        await transaction.proxyNodeRenewalRequest.update({
          where: { id },
          data: {
            status: 'REJECTED',
            reviewedAt,
            reviewedByUserId: context.actorUserId,
            rejectReason: reason,
            version: { increment: 1 },
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_REJECTED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: id,
          metadata: { reason, renewalNo: row.renewalNo },
        })
      }, { timeout: 60_000 })
      return await this.queries.getAll(id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /**
   * 付款：认领付款截图、按 NETWORK_IP_VPN_FEE 规则和财务回填金额过账、状态流转三者同一事务。
   * 个人与公司的分摊金额由资金域按申请人当时的分成比例计算，业务侧只传回填的续费花费金额。
   */
  async pay(
    context: ProxyNodeRenewalCommandContext,
    id: string,
    input: PayProxyNodeRenewalDto,
  ): Promise<ProxyNodeRenewalDto> {
    let renewalCost: string
    let proofMediaAssetId: string
    try {
      renewalCost = normalizeProxyNodeRenewalCost(input.renewalCostCny)
      proofMediaAssetId = requireProxyNodeRenewalMediaId(input.paymentProofMediaAssetId)
    }
    catch {
      proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.VALIDATION_FAILED,
        '续费花费金额或付款截图无效',
      )
    }
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const row = await this.lock(transaction, id)
        this.assertPendingVersion(row, input.expectedVersion)
        await this.documents.attach(transaction, {
          actorUserId: context.actorUserId,
          mediaAssetId: proofMediaAssetId,
          purpose: PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE,
          unavailableCode: PROXY_NODE_RENEWAL_ERROR_CODES.PROOF_UNAVAILABLE,
          label: '付款截图',
        })

        const fundContext = {
          actorUserId: context.actorUserId,
          consumerCode: PROXY_NODE_RENEWAL_PAY_CONSUMER,
          requestId: context.requestId,
          sourceCode: PROXY_NODE_RENEWAL_FUND_SOURCE,
        }
        const fundInput = {
          postingTypeCode: PROXY_NODE_RENEWAL_POSTING_TYPE,
          userId: row.applicantUserId,
          amount: renewalCost,
          businessId: id,
          businessNo: row.renewalNo,
          summary: PROXY_NODE_RENEWAL_SUMMARY,
          source: {
            headline: `${row.applicantName} · ${PROXY_NODE_RENEWAL_SUMMARY}`,
            subject: row.applicantName,
            action: PROXY_NODE_RENEWAL_SUMMARY,
            documentNo: row.renewalNo,
            link: { kind: 'PROXY_NODE_RENEWAL' as const, id },
            detail: [
              { label: '节点', value: `${row.nodeHost}:${row.nodePort}` },
              { label: '节点来源', value: nodeSourceLabel(row.nodeSource) },
            ],
          },
          metadata: {
            proxyNodeRenewalId: id,
            proxyNodeId: row.proxyNodeId,
            nodeSource: row.nodeSource,
            renewalCostCny: renewalCost,
          },
          idempotencyKey: `proxy-node-renewal:${id}:pay`,
        }
        await this.funds.lockBusinessEventAccountsInTransaction(transaction, [{ context: fundContext, input: fundInput }])
        const preview = await this.funds.previewBusinessEventInTransaction(transaction, fundContext, fundInput)
        const posting = await this.funds.postBusinessEventInTransaction(transaction, fundContext, fundInput, preview)
        const paidAt = new Date()
        await transaction.proxyNodeRenewalRequest.update({
          where: { id },
          data: {
            status: 'COMPLETED',
            renewalCostCny: new Prisma.Decimal(renewalCost),
            paymentProofMediaAssetId: proofMediaAssetId,
            paidAt,
            paidByUserId: context.actorUserId,
            fundPostingBatchId: posting.batchId,
            version: { increment: 1 },
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_COMPLETED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: id,
          metadata: {
            renewalNo: row.renewalNo,
            renewalCostCny: renewalCost,
            paymentProofMediaAssetId: proofMediaAssetId,
            fundPostingBatchId: posting.batchId,
            userShareRate: posting.userShareRateSnapshot,
            companyShareRate: posting.companyShareRateSnapshot,
          },
        })
        await this.notifications.publish({
          eventType: 'PROXY_NODE_RENEWAL_COMPLETED',
          source: { type: 'PROXY_NODE_RENEWAL_REQUEST', id },
          target: { kind: 'USERS', userIds: [row.applicantUserId] },
          variables: {
            applicantName: row.applicantName,
            countryName: row.nodeCountryName ?? '—',
            nodeHost: row.nodeHost,
            nodePort: String(row.nodePort),
            nodeSource: nodeSourceLabel(row.nodeSource),
            occurredAt: notificationTime(paidAt),
            paidAt: formatNotificationDateTime(paidAt),
            renewalCostCny: renewalCost,
            renewalNo: row.renewalNo,
            renewalUrl: buildProxyNodeRenewalDetailUrl(this.appOrigin, id),
            status: proxyNodeRenewalStatusLabel('COMPLETED'),
          },
          media: [{ assetId: proofMediaAssetId, sourceKey: 'proxyNodeRenewal.proof' }],
          dedupeKey: `proxy-node-renewal-completed:${id}:v${row.version + 1}`,
          priority: 'NORMAL',
          requestedByUserId: context.actorUserId,
        }, { transaction })
      }, { timeout: 60_000 })
      return await this.queries.getAll(id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /** 作废：整单反向冲正，申请保留原付款事实，只追加作废与冲正批次；本期不发通知。 */
  async void(
    context: ProxyNodeRenewalCommandContext,
    id: string,
    input: VoidProxyNodeRenewalDto,
  ): Promise<ProxyNodeRenewalDto> {
    let reason: string
    try {
      reason = normalizeProxyNodeRenewalReason(input.reason)
    }
    catch {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.VALIDATION_FAILED, '请填写作废原因')
    }
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const row = await this.lock(transaction, id)
        if (row.status !== 'COMPLETED') {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATUS_NOT_ALLOWED,
            '只有已完成的申请可以作废',
            409,
          )
        }
        if (row.version !== input.expectedVersion) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
            '静态续费申请已被其他人处理，请刷新后重试',
            409,
          )
        }
        if (row.renewalCostCny === null || row.fundPostingBatchId === null) {
          proxyNodeRenewalFailure(
            PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
            '申请缺少付款事实，无法作废，请刷新后核对',
            409,
          )
        }
        const reversal = await this.funds.reverseBusinessEventInTransaction(
          transaction,
          {
            actorUserId: context.actorUserId,
            consumerCode: PROXY_NODE_RENEWAL_VOID_CONSUMER,
            requestId: context.requestId,
            sourceCode: PROXY_NODE_RENEWAL_FUND_SOURCE,
          },
          {
            originalBatchId: row.fundPostingBatchId,
            amount: row.renewalCostCny.toFixed(2),
            reason,
            idempotencyKey: `proxy-node-renewal:${id}:void`,
          },
        )
        const voidedAt = new Date()
        await transaction.proxyNodeRenewalRequest.update({
          where: { id },
          data: {
            status: 'VOIDED',
            voidedAt,
            voidedByUserId: context.actorUserId,
            voidReason: reason,
            fundReversalBatchId: reversal.batchId,
            version: { increment: 1 },
          },
        })
        await this.audit.record(transaction, {
          eventType: AuditEventType.PROXY_NODE_RENEWAL_VOIDED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'PROXY_NODE_RENEWAL_REQUEST',
          targetId: id,
          metadata: {
            reason,
            renewalNo: row.renewalNo,
            fundReversalBatchId: reversal.batchId,
          },
        })
      }, { timeout: 60_000 })
      return await this.queries.getAll(id)
    }
    catch (error) {
      return mapProxyNodeRenewalError(error)
    }
  }

  /** 「静态节点续费申请」：手动节点提交后或 IPFoxy 节点补码成功后提醒付款权限。 */
  private async publishPending(
    transaction: Prisma.TransactionClient,
    input: PendingNotificationInput,
  ): Promise<void> {
    await this.notifications.publish({
      eventType: 'PROXY_NODE_RENEWAL_PENDING',
      source: { type: 'PROXY_NODE_RENEWAL_REQUEST', id: input.id },
      target: { kind: 'PERMISSION', permissionCode: 'proxy-node-renewals:pay' },
      variables: {
        applicantName: input.applicantName,
        countryName: input.nodeCountryName ?? '—',
        nodeHost: input.nodeHost,
        nodePort: String(input.nodePort),
        nodeSource: nodeSourceLabel(input.nodeSource),
        renewalNo: input.renewalNo,
        renewalUrl: buildProxyNodeRenewalDetailUrl(this.appOrigin, input.id),
        status: proxyNodeRenewalStatusLabel('PENDING'),
      },
      media: input.qrMediaAssetId === null ? [] : [{ assetId: input.qrMediaAssetId, sourceKey: 'proxyNodeRenewal.qr' }],
      dedupeKey: `proxy-node-renewal-pending:${input.id}:v${input.version}`,
      requestedByUserId: input.applicantUserId,
    }, { transaction })
  }

  /** 「静态节点续费补收款码」：只发给超级管理员，提示 IPFoxy 节点补码。 */
  private async publishPaymentCodeRequired(
    transaction: Prisma.TransactionClient,
    input: PaymentCodeRequiredNotificationInput,
  ): Promise<void> {
    await this.notifications.publish({
      eventType: 'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED',
      source: { type: 'PROXY_NODE_RENEWAL_REQUEST', id: input.id },
      target: { kind: 'ROLE', roleCodes: ['system_admin'] },
      variables: {
        applicantName: input.applicantName,
        countryName: input.nodeCountryName ?? '—',
        nodeHost: input.nodeHost,
        nodePort: String(input.nodePort),
        nodeSource: nodeSourceLabel(input.nodeSource),
        renewalNo: input.renewalNo,
        renewalUrl: buildProxyNodeRenewalDetailUrl(this.appOrigin, input.id),
        status: proxyNodeRenewalStatusLabel('PENDING_PAYMENT_CODE'),
      },
      dedupeKey: `proxy-node-renewal-payment-code:${input.id}:v${input.version}`,
      requestedByUserId: input.applicantUserId,
    }, { transaction })
  }

  private async lock(transaction: Prisma.TransactionClient, id: string): Promise<LockedRow> {
    const locks = await transaction.$queryRaw<Array<{ readonly id: string }>>(Prisma.sql`
      SELECT id FROM proxy_node_renewal_requests WHERE id = CAST(${id} AS uuid) FOR UPDATE
    `)
    if (locks.length !== 1) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '静态续费申请不存在', 404)
    }
    const row = await transaction.proxyNodeRenewalRequest.findUnique({
      where: { id },
      select: {
        id: true,
        renewalNo: true,
        status: true,
        version: true,
        applicantUserId: true,
        proxyNodeId: true,
        nodeSource: true,
        nodeHost: true,
        nodePort: true,
        nodeCountryName: true,
        paymentQrMediaAssetId: true,
        renewalCostCny: true,
        paymentProofMediaAssetId: true,
        fundPostingBatchId: true,
        applicant: { select: { displayName: true } },
      },
    })
    if (row === null) {
      proxyNodeRenewalFailure(PROXY_NODE_RENEWAL_ERROR_CODES.NOT_FOUND, '静态续费申请不存在', 404)
    }
    return {
      id: row.id,
      renewalNo: row.renewalNo,
      status: row.status,
      version: row.version,
      applicantUserId: row.applicantUserId,
      applicantName: row.applicant.displayName,
      proxyNodeId: row.proxyNodeId,
      nodeSource: row.nodeSource,
      nodeHost: row.nodeHost,
      nodePort: row.nodePort,
      nodeCountryName: row.nodeCountryName,
      paymentQrMediaAssetId: row.paymentQrMediaAssetId,
      renewalCostCny: row.renewalCostCny,
      paymentProofMediaAssetId: row.paymentProofMediaAssetId,
      fundPostingBatchId: row.fundPostingBatchId,
    }
  }

  private assertPendingVersion(row: { readonly status: string, readonly version: number }, expectedVersion: number): void {
    if (row.version !== expectedVersion) {
      proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.STATE_CHANGED,
        '静态续费申请已被其他人处理，请刷新后重试',
        409,
      )
    }
    if (row.status !== 'PENDING') {
      proxyNodeRenewalFailure(
        PROXY_NODE_RENEWAL_ERROR_CODES.STATUS_NOT_ALLOWED,
        '只有待付款的申请可以执行该操作',
        409,
      )
    }
  }
}
