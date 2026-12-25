import { createHash, randomUUID } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { ConfigService } from '@nestjs/config'
import type { AuthConfiguration } from '../../config/auth.config'
import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditService } from '../audit/audit.service'
import { SystemNotificationService } from '../notifications/system-notification.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import { truncateFundSourceText } from '../fund-accounts/application/fund-source-snapshot'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { resolveInvoiceRequestViewer, type InvoiceRequestViewer } from './invoice-request-access'
import {
  INVOICE_REQUEST_BATCH_SETTLE_LIMIT,
  INVOICE_REQUEST_DUPLICATE_POOL_STATUS_VALUES,
  INVOICE_REQUEST_OWNER_CANCEL_STATUS_VALUES,
  INVOICE_REQUEST_TERMINAL_STATUS_VALUES,
  type InvoiceRequestStatusValue,
} from './invoice-request.contract'
import { InvoiceRequestDocumentService } from './invoice-request-document.service'
import type {
  InvoiceRequestBatchSettleDto,
  InvoiceRequestBatchSettleResultDto,
  InvoiceRequestCancelDto,
  InvoiceRequestDto,
  InvoiceRequestNotifyDto,
  InvoiceRequestResubmitDto,
  InvoiceRequestReturnDto,
  InvoiceRequestSalesOrderLinkDto,
  InvoiceRequestSettleDto,
  InvoiceRequestSubmitDto,
} from './invoice-request.dto'
import { INVOICE_REQUEST_ERROR_CODES, invoiceRequestFailure, mapInvoiceRequestError } from './invoice-request.errors'
import {
  INVOICE_REQUEST_FUND_SOURCE,
  INVOICE_REQUEST_POSTING_TYPE,
  INVOICE_REQUEST_SETTLE_CONSUMER,
} from '../fund-accounts/application/fund-invoice-request'
import { calculateSettleAmountCny, INVOICE_MAILING_FEE_CNY, INVOICE_SERVICE_FEE_RATE, INVOICE_TOTAL_TOLERANCE_CENTS, isSettleable, resolveInvoiceAmounts, resolveSettleableAt, sumBatchSettleAmountsCny, sumLineAmounts } from './invoice-request.logic'
import { assertInvoiceRequestVisible, InvoiceRequestQueryService } from './invoice-request-query.service'
import { INVOICE_AUTO_REVIEW_ACTOR_ID } from './auto-review/invoice-auto-review.constants'
import { InvoiceAutoReviewService, noopInvoiceAutoReview } from './auto-review/invoice-auto-review.service'
import { buildInvoiceRequestReviewVariables } from './invoice-request-notification'

export interface InvoiceRequestCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const TWD = 'TWD'
const REQUEST_KEY_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu
/** 幂等键与指纹都以 SHA-256 落库，两者都必须是 32 字节。 */
const digest = (value: string) => Buffer.from(createHash('sha256').update(value).digest('hex'), 'hex')
const hash = (input: unknown) => createHash('sha256').update(JSON.stringify(input)).digest('hex')
const NOTIFICATION_TIME_FORMAT = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  day: '2-digit', hour: '2-digit', hourCycle: 'h23', minute: '2-digit', month: '2-digit', timeZone: 'Asia/Shanghai', year: 'numeric',
})
function notificationTime(value: Date): string {
  const parts = new Map(NOTIFICATION_TIME_FORMAT.formatToParts(value).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}

interface NormalizedLine {
  readonly amount: bigint
  readonly productName: string
  readonly quantity: number
  readonly unitPrice: bigint
}

interface NormalizedSubmit {
  readonly buyerName: string
  readonly buyerTaxId: string
  readonly duplicateAcknowledged: boolean
  readonly internalRemark: string | null
  readonly invoiceRemark: string | null
  readonly lines: NormalizedLine[]
  readonly recipientAddress: string
  readonly recipientName: string
  readonly recipientPhone: string
  readonly salesAmount: bigint
  readonly salesOrderId: string | null
  readonly taxAmount: bigint
  readonly totalAmount: bigint
  /** 税额由票面总计倒推（与 5% 公式不同）时为 true，进审计 metadata。 */
  readonly taxAdjusted: boolean
}

/** 结算读取的单据字段：单张锁定与批量锁定共用同一组列。 */
interface LockedInvoiceRequest {
  readonly buyerName: string
  readonly createdById: string
  readonly documentMediaAssetId: string | null
  readonly documentUploadedAt: Date | null
  readonly id: string
  readonly invoiceNo: string
  readonly invoiceRemark: string | null
  readonly salesOrderId: string | null
  readonly status: InvoiceRequestStatusValue
  readonly submittedOnBehalfByUserId: string | null
  readonly taxAmount: Prisma.Decimal
  readonly totalAmount: Prisma.Decimal
  readonly version: number
}

/** 结算冻结的汇率快照字段。 */
interface SettlementRate {
  readonly foreignUnitsPerCny: Prisma.Decimal
  readonly id: string
  readonly version: number
}

/** `lockRequest` 与 `lockRequests` 共用，避免两处字段漂移。 */
const LOCKED_REQUEST_SELECT = {
  buyerName: true,
  createdById: true,
  documentMediaAssetId: true,
  documentUploadedAt: true,
  id: true,
  invoiceNo: true,
  invoiceRemark: true,
  salesOrderId: true,
  status: true,
  submittedOnBehalfByUserId: true,
  taxAmount: true,
  totalAmount: true,
  version: true,
} satisfies Prisma.InvoiceRequestSelect

/** 幂等键必须是客户端生成的 UUID：它同时用于咨询锁与幂等唯一键，必须稳定且不可预测。 */
function requireRequestKey(value: unknown): string {  if (typeof value !== 'string' || !REQUEST_KEY_PATTERN.test(value)) {
    invoiceRequestFailure('VALIDATION_FAILED', '缺少或非法的 Idempotency-Key 请求头', 422)
  }
  return value.toLowerCase()
}

/** 空串与纯空白按「没填」处理：备注是可选项，不该因为多打了一个空格就存下来。 */
function optionalText(value: string | null | undefined): string | null {
  if (value === null || value === undefined) return null
  const trimmed = value.trim()
  return trimmed === '' ? null : trimmed
}

/**
 * 归一化提交载荷并复算金额：金额永不接受客户端传值，
 * 全部由「数量 × 单价」与服务端税率现算，客户端只提供数量与单价。
 */
function normalizeSubmit(input: InvoiceRequestSubmitDto): NormalizedSubmit {
  const lines: NormalizedLine[] = input.lines.map((line) => {
    const unitPrice = BigInt(line.unitPrice)
    if (unitPrice <= 0n || unitPrice > 900_000_000_000_000n) {
      invoiceRequestFailure('VALIDATION_FAILED', '单价必须是正整数', 422)
    }
    return { productName: line.productName.trim(), quantity: line.quantity, unitPrice, amount: unitPrice * BigInt(line.quantity) }
  })
  const salesAmount = sumLineAmounts(lines)
  // 票面总计优先：给了就按「总计 − 销售额」定税额，5% 只是容差校验。
  const amounts = resolveInvoiceAmounts(salesAmount, input.totalAmount)
  if (amounts.status === 'TOTAL_OUT_OF_TOLERANCE') {
    const deviation = (amounts.deviationCents / 100).toFixed(2)
    invoiceRequestFailure(
      INVOICE_REQUEST_ERROR_CODES.TOTAL_MISMATCH,
      ['含税总计 ', amounts.requestedTotalAmount.toString(), ' 与明细不匹配：当前税额与 5% 的偏差为 ', deviation, ' 元，超过 ', (INVOICE_TOTAL_TOLERANCE_CENTS / 100).toFixed(2), ' 元容差；按明细应为合计 ', amounts.computedTotalAmount.toString()].join(''),
      422,
    )
  }
  return {
    buyerName: input.buyerName.trim(),
    buyerTaxId: input.buyerTaxId.trim(),
    invoiceRemark: optionalText(input.invoiceRemark),
    internalRemark: optionalText(input.internalRemark),
    recipientName: input.recipientName.trim(),
    recipientPhone: input.recipientPhone.trim(),
    recipientAddress: input.recipientAddress.trim(),
    salesOrderId: input.salesOrderId ?? null,
    lines,
    salesAmount: amounts.salesAmount,
    taxAmount: amounts.taxAmount,
    totalAmount: amounts.totalAmount,
    taxAdjusted: amounts.taxAdjusted,
    duplicateAcknowledged: input.duplicateAcknowledged === true,
  }
}

/** 四项比对的指纹载荷：只放参与比对的字段，改备注不该影响「是否同一张票」的判断。 */
function submitFingerprint(payload: NormalizedSubmit): string {
  return hash({
    format: 'invoice-request.submit.v1',
    buyerName: payload.buyerName,
    buyerTaxId: payload.buyerTaxId,
    salesAmount: payload.salesAmount.toString(),
    taxAmount: payload.taxAmount.toString(),
    totalAmount: payload.totalAmount.toString(),
    lines: payload.lines.map(line => ({
      productName: line.productName,
      quantity: line.quantity,
      unitPrice: line.unitPrice.toString(),
    })),
    invoiceRemark: payload.invoiceRemark,
    internalRemark: payload.internalRemark,
    recipientName: payload.recipientName,
    recipientPhone: payload.recipientPhone,
    recipientAddress: payload.recipientAddress,
    salesOrderId: payload.salesOrderId,
  })
}

@Injectable()
export class InvoiceRequestService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: InvoiceRequestQueryService,
    private readonly documents: InvoiceRequestDocumentService,
    private readonly funds: FundPostingService,
    private readonly numbering: NumberingGeneratorService,
    private readonly audit: AuditService,
    private readonly config: ConfigService,
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
    private readonly autoReview: InvoiceAutoReviewService = noopInvoiceAutoReview,
  ) {}

  private get appOrigin(): string {
    return this.config.getOrThrow<AuthConfiguration>('auth').appOrigin
  }

  /**
   * 提交与重新提交共用的待审核通知变量：金额保持整数台币原样，
   * 明细块沿用既有 `[明细行N]` 口径，并附带独立审核页直达链接。
   */
  private reviewPendingVariables(
    payload: NormalizedSubmit,
    requestId: string,
    invoiceNo: string,
  ): Record<string, string> {
    return buildInvoiceRequestReviewVariables(this.appOrigin, {
      id: requestId,
      invoiceNo,
      buyerName: payload.buyerName,
      buyerTaxId: payload.buyerTaxId,
      lines: payload.lines.map(line => ({
        productName: line.productName,
        quantity: line.quantity,
        unitPrice: line.unitPrice.toString(),
        amount: line.amount.toString(),
      })),
      salesAmount: payload.salesAmount.toString(),
      taxAmount: payload.taxAmount.toString(),
      totalAmount: payload.totalAmount.toString(),
      invoiceRemark: payload.invoiceRemark,
      recipientName: payload.recipientName,
      recipientPhone: payload.recipientPhone,
      recipientAddress: payload.recipientAddress,
    })
  }

  // ---------------------------------------------------------------- 提交与重新提交

  /**
   * 提交：幂等键 → 四项比对（软提示）→ 派发单号 → 写单据、明细与状态历史 → 审计。
   * 金额一律服务端复算；客户端acknowledged 之后才允许落库。
   */
  async submit(context: InvoiceRequestCommandContext, input: InvoiceRequestSubmitDto, key: unknown): Promise<InvoiceRequestDto> {
    const requestKey = requireRequestKey(key)
    const payload = normalizeSubmit(input)
    const fingerprint = submitFingerprint(payload)
    // 开关快照在事务外读取：本次请求内的「是否入队」与审计记录保持同一取值。
    const autoReviewEnabled = await this.autoReview.isEnabled()
    try {
      const id = await this.prisma.$transaction(async (tx) => {
        // 幂等锁在发号之前：网络重试只恢复同一张单，不再次消耗编号。
        await tx.$queryRaw(Prisma.sql`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${['invoice-request.submit:', context.actorUserId, ':', requestKey].join('')}, 0))`)
        // 提交标识唯一：同一个键重放恢复原单，绝不产生第二张（唯一索引是这条不变量的数据库级保证）。
        // 客户端复用键却改了内容属于客户端错误，按重放处理——键才是这次请求的身份。
        const previous = await tx.invoiceRequest.findUnique({
          where: { createdById_requestKeyHash: { createdById: context.actorUserId, requestKeyHash: digest(requestKey) } },
          select: { id: true },
        })
        if (previous !== null) {
          return previous.id
        }
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        await this.assertSalesOrderOwner(tx, payload.salesOrderId, context.actorUserId)
        if (!payload.duplicateAcknowledged) {
          // 运营只能在本人的单据池里查重，避免用重复提示探测他人单据。
          await this.assertNoDuplicate(tx, payload, viewer.canManageOthers
            ? {}
            : { ownerId: context.actorUserId })
        }
        const issuance = await this.numbering.generateScopedInTransaction(tx, {
          ruleCode: 'INVOICE_REQUEST',
          consumerCode: 'INVOICE_REQUEST.CREATE',
          idempotencyKey: [context.actorUserId, ':', requestKey].join(''),
          requestFingerprint: fingerprint,
        })
        const created = await tx.invoiceRequest.create({
          data: {
            invoiceNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            buyerName: payload.buyerName,
            buyerTaxId: payload.buyerTaxId,
            salesAmount: payload.salesAmount.toString(),
            taxAmount: payload.taxAmount.toString(),
            totalAmount: payload.totalAmount.toString(),
            invoiceRemark: payload.invoiceRemark,
            internalRemark: payload.internalRemark,
            recipientName: payload.recipientName,
            recipientPhone: payload.recipientPhone,
            recipientAddress: payload.recipientAddress,
            salesOrderId: payload.salesOrderId,
            lastSubmittedAt: new Date(),
            requestKeyHash: digest(requestKey),
            createdById: context.actorUserId,
            lines: { create: payload.lines.map((line, index) => ({ lineNo: index + 1, productName: line.productName, quantity: line.quantity, unitPrice: line.unitPrice.toString(), amount: line.amount.toString() })) },
          },
          select: { id: true, invoiceNo: true, version: true },
        })
        await this.writeHistory(tx, {
          action: 'SUBMIT', fromStatus: null, toStatus: 'PENDING_REVIEW', reason: null,
          requestId: created.id, actorUserId: context.actorUserId,
        })
        // 自动托管与订单同事务入队；待审核通知照常发送，不因开启自动托管而抑制。
        if (autoReviewEnabled) {
          await this.autoReview.enqueueForRequest(tx, created.id, created.version)
        }
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_CREATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: created.id,
          metadata: { invoiceNo: created.invoiceNo, lineCount: payload.lines.length, totalAmount: payload.totalAmount.toString(), taxAdjusted: payload.taxAdjusted, autoReview: autoReviewEnabled, salesOrderId: payload.salesOrderId },
        })
        await this.notifications.publish({
          eventType: 'INVOICE_REQUEST_REVIEW_PENDING',
          source: { type: 'INVOICE_REQUEST', id: created.id },
          target: { kind: 'PERMISSION', permissionCode: 'invoice-requests:review' },
          variables: {
            ...this.reviewPendingVariables(payload, created.id, created.invoiceNo),
            lineCount: payload.lines.length,
          },
          dedupeKey: `invoice-review:${created.id}:v1`,
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
        return created.id
      }, { timeout: 60_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 重新提交：只有本人、只有「已退回」。明细行先改（触发器只在退回态放行），
   * 业务字段与状态必须在同一条 UPDATE 里一起写，这是数据库层的流转约定。
   */
  async resubmit(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestResubmitDto): Promise<InvoiceRequestDto> {
    const payload = normalizeSubmit(input)
    const autoReviewEnabled = await this.autoReview.isEnabled()
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        this.assertOwner(row.createdById, viewer)
        this.assertStatus(row.status, ['RETURNED'], '只有已退回的申请单可以重新提交')
        this.assertVersion(row.version, input.expectedVersion)
        await this.assertSalesOrderOwner(tx, payload.salesOrderId, row.createdById)
        if (!payload.duplicateAcknowledged) {
          await this.assertNoDuplicate(tx, payload, {
            excludeId: id,
            ...(viewer.canManageOthers ? {} : { ownerId: viewer.actorUserId }),
          })
        }
        await tx.invoiceRequestLine.deleteMany({ where: { requestId: id } })
        await tx.invoiceRequestLine.createMany({
          data: payload.lines.map((line, index) => ({ requestId: id, lineNo: index + 1, productName: line.productName, quantity: line.quantity, unitPrice: line.unitPrice.toString(), amount: line.amount.toString() })),
        })
        await tx.invoiceRequest.update({
          where: { id },
          data: {
            status: 'PENDING_REVIEW',
            lastSubmittedAt: new Date(),
            buyerName: payload.buyerName,
            buyerTaxId: payload.buyerTaxId,
            salesAmount: payload.salesAmount.toString(),
            taxAmount: payload.taxAmount.toString(),
            totalAmount: payload.totalAmount.toString(),
            invoiceRemark: payload.invoiceRemark,
            internalRemark: payload.internalRemark,
            recipientName: payload.recipientName,
            recipientPhone: payload.recipientPhone,
            recipientAddress: payload.recipientAddress,
            salesOrderId: payload.salesOrderId,
            version: { increment: 1 },
          },
        })
        const nextVersion = row.version + 1
        await this.writeHistory(tx, {
          action: 'RESUBMIT', fromStatus: 'RETURNED', toStatus: 'PENDING_REVIEW', reason: null,
          requestId: id, actorUserId: context.actorUserId,
        })
        // 重新提交按新版本入队新任务；旧任务在退回时已取消，扫描预检也会兜底作废。
        if (autoReviewEnabled) {
          await this.autoReview.enqueueForRequest(tx, id, nextVersion)
        }
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_RESUBMITTED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: { invoiceNo: row.invoiceNo, lineCount: payload.lines.length, totalAmount: payload.totalAmount.toString(), taxAdjusted: payload.taxAdjusted, autoReview: autoReviewEnabled, salesOrderId: payload.salesOrderId },
        })
        await this.notifications.publish({
          eventType: 'INVOICE_REQUEST_REVIEW_PENDING',
          source: { type: 'INVOICE_REQUEST', id },
          target: { kind: 'PERMISSION', permissionCode: 'invoice-requests:review' },
          variables: {
            ...this.reviewPendingVariables(payload, id, row.invoiceNo),
            lineCount: payload.lines.length,
          },
          dedupeKey: `invoice-review:${id}:v${nextVersion}`,
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
      }, { timeout: 60_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 后补或修改关联销售单：运营只能改本人单，财务可跨提交人；仅校验销售单出单人等于申请单申请人，
   * 不比较任何金额。取消后的单据不再允许关联，已结算单据允许补关联以便成本归集。
   */
  async linkSalesOrder(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestSalesOrderLinkDto): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        assertInvoiceRequestVisible(row, viewer)
        if (row.status === 'CANCELLED') {
          invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.STATUS_NOT_ALLOWED, '已取消的申请单不能关联销售单', 409)
        }
        this.assertVersion(row.version, input.expectedVersion)
        const nextSalesOrderId = input.salesOrderId ?? null
        if (nextSalesOrderId === row.salesOrderId) {
          return
        }
        await this.assertSalesOrderOwner(tx, nextSalesOrderId, row.createdById)
        await tx.invoiceRequest.update({
          where: { id },
          data: { salesOrderId: nextSalesOrderId, version: { increment: 1 } },
        })
        const action = nextSalesOrderId === null ? 'UNLINK' : row.salesOrderId === null ? 'LINK' : 'CHANGE'
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_SALES_ORDER_UPDATED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: { invoiceNo: row.invoiceNo, action, previousSalesOrderId: row.salesOrderId, salesOrderId: nextSalesOrderId },
        })
      }, { timeout: 30_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  // ---------------------------------------------------------------- 财务动作

  /** 退回重填：审核中 → 已退回，原因必填（运营据此知道改什么）。 */
  async returnForCorrection(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestReturnDto): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        assertInvoiceRequestVisible(row, viewer)
        this.assertStatus(row.status, ['PENDING_REVIEW'], '只有开票审核中的申请单可以退回')
        this.assertVersion(row.version, input.expectedVersion)
        // 代导入的历史单禁止退回：重填会按 5% 复算金额，票面保真被打破。
        if (row.submittedOnBehalfByUserId !== null) {
          invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.STATUS_NOT_ALLOWED, '代导入的历史单据不支持退回重填，票面金额需要保持原样', 409)
        }
        await tx.invoiceRequest.update({
          where: { id },
          data: { status: 'RETURNED', returnedAt: new Date(), returnedByUserId: context.actorUserId, version: { increment: 1 } },
        })
        await this.writeHistory(tx, {
          action: 'RETURN', fromStatus: 'PENDING_REVIEW', toStatus: 'RETURNED', reason: input.reason.trim(),
          requestId: id, actorUserId: context.actorUserId,
        })
        await this.autoReview.cancelPendingForRequest(tx, id)
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_RETURNED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: { invoiceNo: row.invoiceNo, reason: input.reason.trim() },
        })
        await this.notifications.publish({
          eventType: 'INVOICE_REQUEST_RETURNED',
          source: { type: 'INVOICE_REQUEST', id },
          target: { kind: 'USERS', userIds: [row.createdById] },
          variables: {
            buyerName: row.buyerName,
            invoiceNo: row.invoiceNo,
            invoiceRequestId: id,
            reason: input.reason.trim(),
          },
          dedupeKey: `invoice-returned:${id}:v${row.version + 1}`,
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
      }, { timeout: 30_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /** 审核并通知：审核中 → 已通知开票。通知动作本身在线下完成，系统只记录这一次流转。 */
  async notify(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestNotifyDto): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        assertInvoiceRequestVisible(row, viewer)
        this.assertStatus(row.status, ['PENDING_REVIEW'], '只有开票审核中的申请单可以审核并通知')
        this.assertVersion(row.version, input.expectedVersion)
        await tx.invoiceRequest.update({
          where: { id },
          data: { status: 'NOTIFIED', notifiedAt: new Date(), notifiedByUserId: context.actorUserId, version: { increment: 1 } },
        })
        await this.writeHistory(tx, {
          action: 'NOTIFY', fromStatus: 'PENDING_REVIEW', toStatus: 'NOTIFIED', reason: null,
          requestId: id, actorUserId: context.actorUserId,
        })
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_NOTIFIED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: {
            invoiceNo: row.invoiceNo,
            // 系统账号代替审核人执行时显式标记，审计查询无需再按账号名推断。
            ...(context.actorUserId === INVOICE_AUTO_REVIEW_ACTOR_ID ? { automatic: true } : {}),
          },
        })
        await this.notifications.publish({
          eventType: 'INVOICE_REQUEST_NOTIFIED',
          source: { type: 'INVOICE_REQUEST', id },
          target: { kind: 'USERS', userIds: [row.createdById] },
          variables: {
            buyerName: row.buyerName,
            invoiceNo: row.invoiceNo,
            invoiceRequestId: id,
          },
          dedupeKey: `invoice-notified:${id}:v${row.version + 1}`,
          priority: 'NORMAL',
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
      }, { timeout: 30_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 取消是终态：运营只能取消本人且尚未通知的单（此时撤回零成本），
   * 财务（持有跨提交人权限）可以在结算入账之前的任意状态取消，原因必填。
   */
  async cancel(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestCancelDto): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        const isOwner = row.createdById === context.actorUserId
        if (!viewer.canManageOthers && !isOwner) {
          invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.NOT_FOUND, '开票申请不存在', 404)
        }
        if (viewer.canManageOthers) {
          // 财务可以在结算入账之前的任意状态取消（终态再取消没有意义）。
          this.assertNotTerminal(row.status, '已结算入账或已取消的申请单不能再取消')
        }
        else {
          // 运营只能取消本人且尚未通知代开票方的单：此时撤回不涉及实物发票。
          this.assertStatus(row.status, INVOICE_REQUEST_OWNER_CANCEL_STATUS_VALUES, '只有开票审核中或已退回的申请单可以自行取消，请联系财务处理')
        }
        this.assertVersion(row.version, input.expectedVersion)
        const cancelledAt = new Date()
        await tx.invoiceRequest.update({
          where: { id },
          data: { status: 'CANCELLED', cancelledAt, cancelledByUserId: context.actorUserId, cancelReason: input.reason.trim(), version: { increment: 1 } },
        })
        await this.writeHistory(tx, {
          action: 'CANCEL', fromStatus: row.status, toStatus: 'CANCELLED', reason: input.reason.trim(),
          requestId: id, actorUserId: context.actorUserId,
        })
        await this.autoReview.cancelPendingForRequest(tx, id)
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_CANCELLED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: { invoiceNo: row.invoiceNo, fromStatus: row.status, reason: input.reason.trim(), documentUploaded: row.documentMediaAssetId !== null },
        })
        if (!isOwner) {
          await this.notifications.publish({
            eventType: 'INVOICE_REQUEST_CANCELLED',
            source: { type: 'INVOICE_REQUEST', id },
            target: { kind: 'USERS', userIds: [row.createdById] },
            variables: {
              invoiceNo: row.invoiceNo,
              invoiceRequestId: id,
              occurredAt: notificationTime(cancelledAt),
              reason: input.reason.trim(),
            },
            dedupeKey: `invoice-cancelled:${id}:v${row.version + 1}`,
            requestedByUserId: context.actorUserId,
          }, { transaction: tx })
        }
      }, { timeout: 30_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 上传发票照片：已通知开票 → 已开出邮寄，一张即定稿（重复上传直接拒绝，不覆盖）。
   * 上传时间同时是 5 天等待期的起点。
   */
  async uploadDocument(context: InvoiceRequestCommandContext, id: string, mediaAssetId: string): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        assertInvoiceRequestVisible(row, viewer)
        this.assertStatus(row.status, ['NOTIFIED'], '只有已通知开票的申请单可以上传发票照片')
        if (row.documentMediaAssetId !== null) {
          invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.DOCUMENT_EXISTS, '这张申请单已经上传过发票照片，上传后不可替换', 409)
        }
        await this.documents.attach(tx, { actorUserId: context.actorUserId, mediaAssetId })
        const uploadedAt = new Date()
        await tx.invoiceRequest.update({
          where: { id },
          data: {
            status: 'ISSUED',
            documentMediaAssetId: mediaAssetId,
            documentUploadedAt: uploadedAt,
            documentUploadedByUserId: context.actorUserId,
            version: { increment: 1 },
          },
        })
        await this.writeHistory(tx, {
          action: 'UPLOAD_DOCUMENT', fromStatus: 'NOTIFIED', toStatus: 'ISSUED', reason: null,
          requestId: id, actorUserId: context.actorUserId,
        })
        await this.audit.record(tx, {
          eventType: 'INVOICE_REQUEST_DOCUMENT_UPLOADED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: id,
          metadata: { invoiceNo: row.invoiceNo, mediaAssetId },
        })
        await this.notifications.publish({
          eventType: 'INVOICE_REQUEST_ISSUED',
          source: { type: 'INVOICE_REQUEST', id },
          target: { kind: 'USERS', userIds: [row.createdById] },
          variables: {
            buyerName: row.buyerName,
            invoiceNo: row.invoiceNo,
            invoiceRequestId: id,
            occurredAt: notificationTime(uploadedAt),
          },
          media: [{ assetId: mediaAssetId, sourceKey: 'invoice.document' }],
          dedupeKey: `invoice-issued:${id}:v${row.version + 1}`,
          priority: 'NORMAL',
          requestedByUserId: context.actorUserId,
        }, { transaction: tx })
      }, { timeout: 60_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 结算入账：前置是「已上传照片且满 120 小时」。汇率在入账事务内读取当前值并冻结，
   * 与客户端展示的汇率不一致就要求刷新重算；成本按公式入账并回写批次 id。
   */
  async settle(context: InvoiceRequestCommandContext, id: string, input: InvoiceRequestSettleDto): Promise<InvoiceRequestDto> {
    try {
      await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const row = await this.lockRequest(tx, id)
        assertInvoiceRequestVisible(row, viewer)
        this.assertSettleable(row, input.expectedVersion, new Date())
        const rate = await this.systemRateTwd(tx)
        this.assertRateUnchanged(rate, input.exchangeRateId, input.exchangeRateVersion)
        await this.settleRowInTransaction(tx, context, {
          row,
          rate,
          amount: calculateSettleAmountCny(row.totalAmount, rate.foreignUnitsPerCny),
        })
      }, { timeout: 60_000 })
      return await this.queries.get(context.actorUserId, id)
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  /**
   * 批量结算：一次最多 50 张，单事务全有或全无。
   *
   * 写前预检把状态、乐观锁、照片与 120 小时等待期一次性逐张收集齐，任何一张不合格都整批拒绝，
   * 并通过 fieldErrors.invalidItems 返回逐张原因，不会出现「先入账几张再报错」。通过后整批共享
   * 同一份汇率快照，先按 UUID 锁全部单据与资金账户，再逐张复用单张结算的入账与留痕路径。
   */
  async batchSettle(context: InvoiceRequestCommandContext, input: InvoiceRequestBatchSettleDto): Promise<InvoiceRequestBatchSettleResultDto> {
    try {
      return await this.prisma.$transaction(async (tx) => {
        const viewer = await resolveInvoiceRequestViewer(tx, context.actorUserId)
        const ids = input.items.map(item => item.id)
        const versions = new Map(input.items.map(item => [item.id, item.expectedVersion]))
        // DTO 已限制 1–50 项，这里再拦一次重复 id：同一单被更新两次时第二次必然撞状态机。
        if (versions.size !== ids.length) {
          invoiceRequestFailure('VALIDATION_FAILED', '同一张申请单不能在批量结算里重复出现', 422)
        }
        if (ids.length > INVOICE_REQUEST_BATCH_SETTLE_LIMIT) {
          invoiceRequestFailure('VALIDATION_FAILED', ['一次最多结算 ', String(INVOICE_REQUEST_BATCH_SETTLE_LIMIT), ' 张申请单'].join(''), 422)
        }
        const rows = await this.lockRequests(tx, ids)
        const now = new Date()
        const blocked: string[] = []
        const settleable: LockedInvoiceRequest[] = []
        for (const id of ids) {
          const row = rows.get(id)
          if (row === undefined) {
            blocked.push([id, '：开票申请不存在'].join(''))
            continue
          }
          // 与详情一致的归属口径：不可见按不存在处理，不在批量结果里泄露他人单据信息。
          if (!viewer.canManageOthers && row.createdById !== viewer.actorUserId) {
            blocked.push([row.invoiceNo, '：开票申请不存在或无权操作'].join(''))
            continue
          }
          const reason = this.settleBlocker(row, versions.get(id) ?? 0, now)
          if (reason !== null) {
            blocked.push([row.invoiceNo, '：', reason].join(''))
            continue
          }
          settleable.push(row)
        }
        if (blocked.length > 0) {
          const preview = blocked.slice(0, 5).join('；')
          const overflow = blocked.length > 5 ? ['；等 ', String(blocked.length), ' 张'].join('') : ''
          throw new ApiException(
            409,
            INVOICE_REQUEST_ERROR_CODES.BATCH_SETTLE_INVALID,
            ['有 ', String(blocked.length), ' 张申请单当前不可结算：', preview, overflow].join(''),
            { invalidItems: blocked },
          )
        }
        const rate = await this.systemRateTwd(tx)
        this.assertRateUnchanged(rate, input.exchangeRateId, input.exchangeRateVersion)
        const amounts = new Map(settleable.map(row => [row.id, calculateSettleAmountCny(row.totalAmount, rate.foreignUnitsPerCny)]))
        const fundContext = this.settlementFundContext(context)
        // 批量可能跨申请人：先一次性解析并锁定全部资金账户（helper 内部按 UUID 统一排序），
        // 避免逐张按用户/公司组合加锁形成反序等待。
        await this.funds.lockBusinessEventAccountsInTransaction(tx, settleable.map(row => ({
          context: fundContext,
          input: this.settlementFundInput(row, amounts.get(row.id) ?? '0.00', rate),
        })))
        // 同一批次的审计聚合标识；资金批次仍逐单生成并回写到各自的 fund_posting_batch_id。
        const settlementBatchId = randomUUID()
        const items: Array<{ id: string, invoiceNo: string, settleAmountCny: string, fundPostingBatchId: string }> = []
        for (const row of settleable) {
          const amount = amounts.get(row.id) ?? '0.00'
          const fundPostingBatchId = await this.settleRowInTransaction(tx, context, { row, rate, amount, settlementBatchId })
          items.push({ id: row.id, invoiceNo: row.invoiceNo, settleAmountCny: amount, fundPostingBatchId })
        }
        return {
          items,
          totalAmountCny: sumBatchSettleAmountsCny(items.map(item => item.settleAmountCny)),
          foreignUnitsPerCny: rate.foreignUnitsPerCny.toString(),
          settledAt: new Date().toISOString(),
        }
      }, { timeout: 60_000 })
    }
    catch (error) {
      return mapInvoiceRequestError(error)
    }
  }

  // ---------------------------------------------------------------- 内部工具

  /** 结算入账：资金批次与单据状态在同一事务里；任一失败整体回滚，单据保持「已开出邮寄」。 */
  private async postSettlement(
    tx: Prisma.TransactionClient,
    context: InvoiceRequestCommandContext,
    input: { readonly amount: string, readonly rate: SettlementRate, readonly row: LockedInvoiceRequest },
  ): Promise<string> {
    const fundContext = this.settlementFundContext(context)
    const fundInput = this.settlementFundInput(input.row, input.amount, input.rate)
    await this.funds.lockBusinessEventAccountsInTransaction(tx, [{ context: fundContext, input: fundInput }])
    const preview = await this.funds.previewBusinessEventInTransaction(tx, fundContext, fundInput)
    const posting = await this.funds.postBusinessEventInTransaction(tx, fundContext, fundInput, preview)
    return posting.batchId
  }

  /**
   * 单张与批量共用的结算写入：资金入账、状态流转、状态历史、审计与通知。
   * 资金批次 id 必须与状态流转写在同一条 UPDATE 里：触发器只放行 ISSUED → SETTLED 那一次写入。
   */
  private async settleRowInTransaction(
    tx: Prisma.TransactionClient,
    context: InvoiceRequestCommandContext,
    input: { readonly amount: string, readonly rate: SettlementRate, readonly row: LockedInvoiceRequest, readonly settlementBatchId?: string },
  ): Promise<string> {
    const { amount, rate, row } = input
    const fundPostingBatchId = await this.postSettlement(tx, context, { amount, rate, row })
    const settledAt = new Date()
    await tx.invoiceRequest.update({
      where: { id: row.id },
      data: {
        status: 'SETTLED',
        settledAt,
        settledByUserId: context.actorUserId,
        fundPostingBatchId,
        settleAmountCny: new Prisma.Decimal(amount),
        exchangeRateId: rate.id,
        exchangeRateVersionSnapshot: rate.version,
        foreignUnitsPerCnySnapshot: rate.foreignUnitsPerCny,
        rateCapturedAt: settledAt,
        version: { increment: 1 },
      },
    })
    await this.writeHistory(tx, {
      action: 'SETTLE', fromStatus: 'ISSUED', toStatus: 'SETTLED', reason: null,
      requestId: row.id, actorUserId: context.actorUserId,
    })
    await this.audit.record(tx, {
      eventType: 'INVOICE_REQUEST_SETTLED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
      requestId: context.requestId, targetType: 'INVOICE_REQUEST', targetId: row.id,
      metadata: {
        invoiceNo: row.invoiceNo,
        settleAmountCny: amount,
        foreignUnitsPerCny: rate.foreignUnitsPerCny.toFixed(4),
        // 只有批量才写批次聚合标识；单张审计保持既有形状。
        ...(input.settlementBatchId === undefined ? {} : { settlementBatchId: input.settlementBatchId }),
      },
    })
    await this.notifications.publish({
      eventType: 'INVOICE_REQUEST_SETTLED',
      source: { type: 'INVOICE_REQUEST', id: row.id },
      target: { kind: 'USERS', userIds: [row.createdById] },
      variables: {
        invoiceNo: row.invoiceNo,
        invoiceRequestId: row.id,
        occurredAt: notificationTime(settledAt),
        settleAmountCny: amount,
      },
      media: row.documentMediaAssetId === null
        ? []
        : [{ assetId: row.documentMediaAssetId, sourceKey: 'invoice.document' }],
      dedupeKey: `invoice-settled:${row.id}:v${row.version + 1}`,
      priority: 'NORMAL',
      requestedByUserId: context.actorUserId,
    }, { transaction: tx })
    return fundPostingBatchId
  }

  /** 资金入口的受控来源固定为开票结算；财务只是 actor，成本归属由 row.createdById 决定。 */
  private settlementFundContext(context: InvoiceRequestCommandContext) {
    return {
      actorUserId: context.actorUserId,
      consumerCode: INVOICE_REQUEST_SETTLE_CONSUMER,
      requestId: context.requestId,
      sourceCode: INVOICE_REQUEST_FUND_SOURCE,
    }
  }

  /** 资金入账载荷：单张与批量共用，批量预锁账户时也用它解析同一条业务事实。 */
  private settlementFundInput(row: LockedInvoiceRequest, amount: string, rate: SettlementRate) {
    return {
      postingTypeCode: INVOICE_REQUEST_POSTING_TYPE,
      userId: row.createdById,
      amount,
      businessId: row.id,
      businessNo: row.invoiceNo,
      summary: '开票服务费及邮寄费',
      source: {
        headline: `${row.buyerName} · 开票服务费及邮寄费`,
        subject: row.buyerName,
        action: '开票服务费及邮寄费',
        customerName: row.buyerName,
        documentNo: row.invoiceNo,
        link: { kind: 'INVOICE_REQUEST' as const, id: row.id },
        detail: [
          { label: '发票金额', value: row.totalAmount.toString() },
          ...(row.invoiceRemark === null
            ? []
            : [{ label: '备注', value: truncateFundSourceText(row.invoiceRemark) }]),
        ],
      },
      metadata: {
        invoiceRequestId: row.id,
        invoiceNo: row.invoiceNo,
        totalAmountTwd: row.totalAmount.toString(),
        taxAmountTwd: row.taxAmount.toString(),
        exchangeRateId: rate.id,
        exchangeRateVersion: rate.version,
        foreignUnitsPerCny: rate.foreignUnitsPerCny.toFixed(4),
        serviceFeeRate: INVOICE_SERVICE_FEE_RATE,
        mailingFeeCny: INVOICE_MAILING_FEE_CNY,
      },
      idempotencyKey: [row.id, ':SETTLE'].join(''),
    }
  }

  /**
   * 系统当前汇率：按 Currency → ExchangeRate 的确定锁序读取，缺失即明确报错，
   * 不静默兜底成 1，否则单据会带着错误汇率结算。
   */
  private async systemRateTwd(tx: Prisma.TransactionClient): Promise<{ id: string, foreignUnitsPerCny: Prisma.Decimal, version: number }> {
    const currencies = await tx.$queryRaw<Array<{ id: string, enabled: boolean }>>(Prisma.sql`
      SELECT id, enabled FROM currencies WHERE code = ${TWD} FOR SHARE`)
    const currency = currencies[0]
    if (currency === undefined || !currency.enabled) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.RATE_UNAVAILABLE, '新台币当前未启用，请先在货币管理中启用并配置当前汇率', 409)
    }
    const rates = await tx.$queryRaw<Array<{ id: string, rate: Prisma.Decimal, version: number }>>(Prisma.sql`
      SELECT id, version, foreign_units_per_cny AS rate FROM exchange_rates
      WHERE currency_id = ${currency.id}::uuid FOR SHARE`)
    const rate = rates[0]
    if (rate === undefined || rate.rate.lte(0)) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.RATE_UNAVAILABLE, '新台币当前缺少有效汇率，请先在货币管理中配置', 409)
    }
    return { id: rate.id, foreignUnitsPerCny: rate.rate, version: rate.version }
  }

  /**
   * 关联销售单归属校验：只能关联开票申请人本人出单的销售单，不比较任何金额。
   * 同一校验同时服务提交、重提与后补关联；数据库触发器另有同等约束兜底。
   */
  private async assertSalesOrderOwner(
    tx: Prisma.TransactionClient,
    salesOrderId: string | null,
    ownerUserId: string,
  ): Promise<void> {
    if (salesOrderId === null) return
    const order = await tx.salesOrder.findFirst({
      where: { id: salesOrderId, issuerUserId: ownerUserId },
      select: { id: true },
    })
    if (order === null) {
      invoiceRequestFailure(
        INVOICE_REQUEST_ERROR_CODES.SALES_ORDER_INVALID,
        '只能关联开票申请人本人出单的销售单',
        422,
      )
    }
  }

  /**
   * 四项比对（抬头 + 统编 + 营业税 + 总计，字面完全一致，不做归一化）。
   * 命中即软提示：带 duplicateAcknowledged 重试即可继续提交。比对池不含已取消与已退回，
   * 因此「取消后新建」与「退回重填」都不会自己撞自己。
   *
   * `ownerId` 用于把无跨提交人权限的查重限制在本人单据池，提示里也只返回本人单号。
   */
  private async assertNoDuplicate(
    tx: Prisma.TransactionClient,
    payload: NormalizedSubmit,
    options: { readonly excludeId?: string, readonly ownerId?: string } = {},
  ): Promise<void> {
    const suspects = await tx.invoiceRequest.findMany({
      where: {
        buyerName: payload.buyerName,
        buyerTaxId: payload.buyerTaxId,
        taxAmount: payload.taxAmount.toString(),
        totalAmount: payload.totalAmount.toString(),
        status: { in: [...INVOICE_REQUEST_DUPLICATE_POOL_STATUS_VALUES] },
        ...(options.ownerId === undefined ? {} : { createdById: options.ownerId }),
        ...(options.excludeId === undefined ? {} : { id: { not: options.excludeId } }),
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: 5,
      select: { invoiceNo: true, status: true, createdAt: true },
    })
    if (suspects.length === 0) return
    throw new ApiException(409, INVOICE_REQUEST_ERROR_CODES.DUPLICATE_SUSPECTED,
      ['存在抬头、统编、营业税与总计完全一致的申请单：', suspects.map(suspect => suspect.invoiceNo).join('、'), '，确认后可继续提交'].join(''),
      { duplicateSuspects: suspects.map(suspect => [suspect.invoiceNo, suspect.status, suspect.createdAt.toISOString().slice(0, 10)].join(' ｜ ')) })
  }

  /** 锁定单据行（`FOR UPDATE`）并回表读取流转需要的字段；行不存在按 404 处理。 */
  private async lockRequest(tx: Prisma.TransactionClient, id: string): Promise<LockedInvoiceRequest> {
    const rows = await tx.$queryRaw<Array<{ id: string }>>(Prisma.sql`
      SELECT id FROM invoice_requests WHERE id = CAST(${id} AS uuid) FOR UPDATE`)
    if (rows.length !== 1) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.NOT_FOUND, '开票申请不存在', 404)
    }
    const row = await tx.invoiceRequest.findUnique({
      where: { id },
      select: LOCKED_REQUEST_SELECT,
    })
    if (row === null) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.NOT_FOUND, '开票申请不存在', 404)
    }
    return row
  }

  /**
   * 批量锁定：一条 `FOR UPDATE` 按 UUID 排序锁住全部存在的单据，避免两批交叉时形成环。
   * 缺失的 id 不在这里报错，由调用方与「不可见」一起汇总成逐张原因。
   */
  private async lockRequests(tx: Prisma.TransactionClient, ids: readonly string[]): Promise<Map<string, LockedInvoiceRequest>> {
    if (ids.length === 0) {
      return new Map()
    }
    await tx.$queryRaw(Prisma.sql`
      SELECT id FROM invoice_requests
      WHERE id IN (${Prisma.join(ids.map(id => Prisma.sql`${id}::uuid`))})
      ORDER BY id FOR UPDATE`)
    const rows = await tx.invoiceRequest.findMany({
      where: { id: { in: [...ids] } },
      select: LOCKED_REQUEST_SELECT,
    })
    return new Map(rows.map(row => [row.id, row]))
  }

  /** 单张结算的写前校验：状态 → 乐观锁 → 照片 → 120 小时，与批量逐张原因同一顺序。 */
  private assertSettleable(row: LockedInvoiceRequest, expectedVersion: number, now: Date): void {
    this.assertStatus(row.status, ['ISSUED'], '只有已开出邮寄的申请单可以结算入账')
    this.assertVersion(row.version, expectedVersion)
    if (row.documentUploadedAt === null) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.DOCUMENT_REQUIRED, '请先上传发票照片', 422)
    }
    if (!isSettleable(row.documentUploadedAt, now)) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.SETTLE_WAIT_PERIOD, this.settleWaitMessage(row.documentUploadedAt), 422)
    }
  }

  /** 批量预检的逐张原因；返回 `null` 表示这一张可以结算。 */
  private settleBlocker(row: LockedInvoiceRequest, expectedVersion: number, now: Date): string | null {
    if (row.status !== 'ISSUED') {
      return '只有已开出邮寄的申请单可以结算入账'
    }
    if (row.version !== expectedVersion) {
      return '申请单已被其他人处理，请刷新后重试'
    }
    if (row.documentUploadedAt === null) {
      return '请先上传发票照片'
    }
    return isSettleable(row.documentUploadedAt, now) ? null : this.settleWaitMessage(row.documentUploadedAt)
  }

  private settleWaitMessage(documentUploadedAt: Date): string {
    return ['发票上传满 120 小时后才能结算入账，可结算时间为 ', resolveSettleableAt(documentUploadedAt).toISOString()].join('')
  }

  /** 客户端展示汇率与事务内读取值必须一致，否则整批拒绝让财务按最新汇率重算。 */
  private assertRateUnchanged(rate: SettlementRate, exchangeRateId: string, exchangeRateVersion: number): void {
    if (rate.id !== exchangeRateId || rate.version !== exchangeRateVersion) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.RATE_CHANGED, '台币汇率已更新，请刷新后按最新汇率重新确认', 409)
    }
  }

  private assertVersion(current: number, expected: number): void {
    if (current !== expected) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.STATE_CHANGED, '申请单已被其他人处理，请刷新后重试', 409)
    }
  }

  private assertStatus(current: InvoiceRequestStatusValue, allowed: readonly InvoiceRequestStatusValue[], message: string): void {
    if (!allowed.includes(current)) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.STATUS_NOT_ALLOWED, message, 409)
    }
  }

  private assertNotTerminal(current: InvoiceRequestStatusValue, message: string): void {
    if (INVOICE_REQUEST_TERMINAL_STATUS_VALUES.includes(current)) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.STATUS_NOT_ALLOWED, message, 409)
    }
  }

  private assertOwner(createdById: string, viewer: InvoiceRequestViewer): void {
    if (createdById !== viewer.actorUserId) {
      invoiceRequestFailure(INVOICE_REQUEST_ERROR_CODES.OWNER_ONLY, '只有提交人可以重新提交这张申请单', 403)
    }
  }

  private async writeHistory(
    tx: Prisma.TransactionClient,
    input: { readonly action: 'SUBMIT' | 'RESUBMIT' | 'RETURN' | 'NOTIFY' | 'UPLOAD_DOCUMENT' | 'SETTLE' | 'CANCEL', readonly actorUserId: string, readonly fromStatus: InvoiceRequestStatusValue | null, readonly reason: string | null, readonly requestId: string, readonly toStatus: InvoiceRequestStatusValue },
  ): Promise<void> {
    await tx.invoiceRequestStatusHistory.create({
      data: {
        requestId: input.requestId,
        action: input.action,
        fromStatus: input.fromStatus,
        toStatus: input.toStatus,
        reason: input.reason,
        actorUserId: input.actorUserId,
      },
    })
  }
}
