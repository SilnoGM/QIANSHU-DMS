import { executeBatchPayment } from './payables/purchase-payable-batch.transaction'
import { normalizeBatchPayment } from './payables/purchase-payable-batch.logic'
import { PurchasePayableService, type PayableConfirmation, type PreparedPayablePayment, type PurchasePayablePaymentInput } from './payables/purchase-payable.service'
import type { PurchasePayableBatchPayDto, PurchasePayableBatchResultDto, PurchasePayablePayDto } from './payables/purchase-payable.dto'
import { payableFailure, payableStateChanged } from './payables/purchase-payable.logic'
import { parsePurchaseOrderIdempotencyKey } from './purchase-order-command.normalizer'
import { HttpStatus, Inject, Injectable, Optional } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type {
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderPaymentStatus,
  PurchaseOrderPaymentType,
  PurchaseOrderStatus,
} from '../../generated/prisma/enums'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { hasPersistenceCode, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import type { DataScope } from '../access-control/data-scope'
import { AuditService, AuditWriteFailedError } from '../audit/audit.service'
import {
  DictionaryLookupService,
  DictionaryValueUnavailableError,
} from '../dictionaries/dictionary-lookup.service'
import { normalizeDictionaryItemValue } from '../dictionaries/dictionary.normalizer'
import { MediaAssetLifecycleError, MediaAssetService } from '../media/media-asset.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  formatNotificationDate,
  purchaseOrderPaymentStatusLabel,
  purchaseOrderStatusLabel,
} from '../notifications/notification-display-labels'
import { ShipmentOwnershipService } from '../shipment-ownership/shipment-ownership.service'
import {
  calculatePurchaseOrderLineTotal,
  derivePurchaseOrderPaymentStatus,
  formatPurchaseOrderAmountUnits,
  normalizePositivePurchaseOrderAmount,
  normalizePurchaseOrderAmount,
  parsePurchaseOrderAmountUnits,
  sumPurchaseOrderAmounts,
} from './domain/purchase-order-decimal'
import {
  purchaseOrderRuleFailure,
  purchaseOrderValidationFailure,
} from './domain/purchase-order-errors'
import { SHIPPING_MARK_TEXT_MAX_LENGTH } from './shipping-mark-label'
import {
  assertPurchaseOrderFulfillmentTransition,
  assertPurchaseOrderStatusTransition,
  derivePurchaseOrderStatus,
} from './domain/purchase-order-state-machine'
import { isCanonicalPurchaseOrderActorId } from './purchase-order-command.normalizer'
import { purchaseOrderPayableScopeWhere, purchaseOrderScopeWhere } from './purchase-order-access'
import { buildPurchaseOrderNotificationBlocks } from './purchase-order-notification-text'
import {
  PurchaseOrderQueryService,
  SUPPLIER_DICTIONARY_CODE,
  type PurchaseOrderDetail,
} from './purchase-order-query.service'
import { PurchaseOrderWarehouseReceiptService } from './warehouse-receipts/purchase-order-warehouse-receipt.service'
import { PurchaseOrderImageDraftService } from './order-images/purchase-order-image-draft.service'
import { purchaseReviewSourceBlockReason } from './purchase-order-review-source'
import { SalesOrderPurchaseCoverageService } from './sales-order-purchase-coverage.service'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { NumberingGenerationError } from '../numbering/numbering.errors'
import { PurchaseShippingMarkResolverService } from '../purchase-shipping-marks/purchase-shipping-mark-resolver.service'
import { PURCHASE_ORDER_CENTS_FINGERPRINT_VERSION, PURCHASE_ORDER_CREATE_FINGERPRINT_VERSION, PURCHASE_ORDER_REVIEW_FINGERPRINT_VERSION, PURCHASE_ORDER_LEGACY_FINGERPRINT_VERSION, PURCHASE_ORDER_PART_ISSUED_FINGERPRINT_VERSION } from './purchase-order-create-fingerprint'
import { mapShippingMarkGenerationError, PURCHASE_SHIPPING_MARK_CONSUMER, requirePurchaseShippingMark } from './purchase-order-shipping-mark'
import { PURCHASE_AUTO_REVIEW_ACTOR_ID } from './auto-review/purchase-auto-review.constants'

const PAYMENT_METHOD_DICTIONARY_CODE = 'payment.method'
const UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const NOTIFICATION_TIME_FORMAT = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  day: '2-digit', hour: '2-digit', hourCycle: 'h23', minute: '2-digit', month: '2-digit', timeZone: 'Asia/Shanghai', year: 'numeric',
})
function notificationTime(value: Date): string {
  const parts = new Map(NOTIFICATION_TIME_FORMAT.formatToParts(value).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}
const PAYMENT_TYPES = new Set<PurchaseOrderPaymentType>([
  'DEPOSIT',
  'BALANCE',
  'OTHER',
])
const PAYMENT_VOUCHER_TITLE_LABELS: Readonly<Record<PurchaseOrderPaymentType, string>> = {
  DEPOSIT: '定金凭证',
  BALANCE: '尾款凭证',
  OTHER: '其他付款凭证',
}
const PURCHASE_PAYMENT_TYPE_LABELS: Readonly<Record<PurchaseOrderPaymentType, string>> = {
  DEPOSIT: '定金',
  BALANCE: '尾款',
  OTHER: '其他',
}
const FULFILLMENT_STATUSES = new Set<PurchaseOrderFulfillmentStatus>([
  'ORDERED',
  'PREPARING',
  'SHIPPED',
  'SIGNED',
])

export interface PurchaseOrderMutationContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface PurchaseOrderMutationDependencies {
  readonly now: () => Date
}

const DEFAULT_DEPENDENCIES: PurchaseOrderMutationDependencies = {
  now: () => new Date(),
}

const PURCHASE_ORDER_MUTATION_DEPENDENCIES = Symbol(
  'qianshu.purchase-order.mutation-dependencies',
)

type AutomaticOrderStatusTrigger = 'AMOUNT_REVISION' | 'FULFILLMENT' | 'PAYMENT'

type MutablePurchaseOrder = Prisma.PurchaseOrderGetPayload<{
  select: {
    id: true
    orderNo: true
    orderStatus: true
    fulfillmentStatus: true
    paymentStatus: true
    lineSubtotalAmount: true
    purchaseTotalAmount: true
    depositDueAmount: true
    balanceDueAmount: true
    purchaseType: true
    salesOrderId: true
    version: true
    productMode: true
    supplierValue: true
    customSupplierName: true
    currencyCode: true
    createdByUserId: true
    createRequestFingerprintHash: true
    createRequestFingerprintVersion: true
    orderDate: true
    shippingMarkText: true
    shippingMarkIssuanceId: true
    _count: { select: { parts: true } }
  }
}>

function validateContext(
  context: PurchaseOrderMutationContext,
): PurchaseOrderMutationContext {
  if (
    !isCanonicalPurchaseOrderActorId(context.actorUserId)
    || typeof context.requestId !== 'string'
    || context.requestId.length < 1
    || [...context.requestId].length > 64
  ) {
    throw new ApiException(
      HttpStatus.INTERNAL_SERVER_ERROR,
      'INTERNAL_ERROR',
      '服务器内部错误',
    )
  }
  return context
}

function requireUuid(value: unknown, field: string): string {
  if (typeof value !== 'string' || !UUID_V4_PATTERN.test(value)) {
    return purchaseOrderValidationFailure(field, '必须是规范的小写 UUID v4')
  }
  return value
}

function requireRecord(
  value: unknown,
  field = 'body',
): Readonly<Record<string, unknown>> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return purchaseOrderValidationFailure(field)
  }
  return value as Readonly<Record<string, unknown>>
}

function rejectUnknownKeys(
  body: Readonly<Record<string, unknown>>,
  allowedKeys: readonly string[],
  field = 'body',
): void {
  const allowed = new Set(allowedKeys)
  if (Object.keys(body).some(key => !allowed.has(key))) {
    return purchaseOrderValidationFailure(field)
  }
}

function requireText(value: unknown, field: string, maximum: number): string {
  if (typeof value !== 'string') return purchaseOrderValidationFailure(field)
  const normalized = value.trim().normalize('NFKC')
  if ([...normalized].length < 1 || [...normalized].length > maximum) {
    return purchaseOrderValidationFailure(field)
  }
  return normalized
}

function optionalText(
  value: unknown,
  field: string,
  maximum: number,
): string | null {
  return value === undefined || value === null
    ? null
    : requireText(value, field, maximum)
}

function fixed2(value: { toFixed(decimalPlaces: number): string }): string {
  return value.toFixed(2)
}

function effectivePaidAmount(
  aggregate: {
    readonly _sum: {
      readonly amount: { toFixed(decimalPlaces: number): string } | null
    }
  },
): string {
  return aggregate._sum.amount === null ? '0.00' : fixed2(aggregate._sum.amount)
}

/**
 * 审核时一次派发全部货件唛头；货件序号也属于【】内文本，必须按最长的最后一件校验，
 * 不能只校验基础唛头。超限时拒绝审核，不截断基础码以免破坏编号唯一性。
 */
function assertReviewPartMarksLength(baseMark: string, partCount: number): void {
  const partNumber = Math.max(1, partCount)
  const suffix = partCount === 1
    ? ''
    : `/货件-${String(partNumber).padStart(Math.max(2, String(partNumber).length), '0')}`
  if (Array.from(`${baseMark}${suffix}`).length > SHIPPING_MARK_TEXT_MAX_LENGTH) {
    return purchaseOrderRuleFailure(
      'PURCHASE_ORDER_SHIPPING_MARK_TOO_LONG',
      `货件唛头超过 ${SHIPPING_MARK_TEXT_MAX_LENGTH} 个字符，请调整唛头规则后重试`,
    )
  }
}

@Injectable()
export class PurchaseOrderMutationService {
  private readonly dependencies: PurchaseOrderMutationDependencies

  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly dictionaryLookup: DictionaryLookupService,
    private readonly mediaAsset: MediaAssetService,
    private readonly query: PurchaseOrderQueryService,
    private readonly salesOrderCoverage: SalesOrderPurchaseCoverageService,
    private readonly numbering: NumberingGeneratorService,
    private readonly shippingMarks: PurchaseShippingMarkResolverService,
    private readonly warehouseReceipts: PurchaseOrderWarehouseReceiptService,
    private readonly imageDrafts: PurchaseOrderImageDraftService,
    private readonly payables: PurchasePayableService,
    @Optional()
    @Inject(PURCHASE_ORDER_MUTATION_DEPENDENCIES)
    dependencyOverrides: Partial<PurchaseOrderMutationDependencies> = {},
    private readonly dataScope: DataScopeService = dataScopeFallback(),
    private readonly shipmentOwnership: ShipmentOwnershipService = new ShipmentOwnershipService(),
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {
    this.dependencies = Object.freeze({
      ...DEFAULT_DEPENDENCIES,
      ...dependencyOverrides,
    })
  }

  /** 生成图片的第二步：派发结果持久留存，但采购单和货件仍停留在待审核。 */
  async prepareReviewShippingMarks(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['expectedVersion'])
    const expectedVersion = body.expectedVersion
    if (typeof expectedVersion !== 'number' || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
      return purchaseOrderValidationFailure('expectedVersion')
    }
    try {
      await this.prisma.$transaction(async transaction => {
        await applyTransactionTimeouts(transaction)
        const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
        await this.requireVisibleOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
        await this.lockSourceSalesLines(transaction, purchaseOrderId)
        const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
        if (order.version !== expectedVersion || order.orderStatus !== 'PENDING_REVIEW' || order.fulfillmentStatus !== 'ORDERED') {
          throw new ApiException(HttpStatus.CONFLICT, 'PURCHASE_ORDER_STATE_CHANGED', '采购订单已变化，请刷新后重新生成图片')
        }
        if (order.purchaseType === 'SALES_LINKED' && order.salesOrderId !== null) {
          const source = await transaction.salesOrder.findUnique({ where: { id: order.salesOrderId }, select: { orderStatus: true } })
          const reason = purchaseReviewSourceBlockReason(source?.orderStatus ?? null)
          if (reason) throw new ApiException(HttpStatus.CONFLICT, 'PURCHASE_ORDER_STATE_CHANGED', reason)
        }
        const mark = await this.issueReviewShippingMark(transaction, order)
        if (mark === null) return
        assertReviewPartMarksLength(mark.number, order._count.parts)
        await transaction.purchaseOrder.update({ where: { id: order.id }, data: {
          shippingMarkText: mark.number, shippingMarkIssuanceId: mark.issuanceId, version: { increment: 1 },
        } })
        // 全部派生唛头和基础号原子写入；不改变封存配置或待审核货件状态。
        await transaction.$executeRaw(Prisma.sql`
          UPDATE purchase_order_parts
          SET shipping_mark_text = CASE WHEN ${order._count.parts} = 1 THEN ${mark.number}
            ELSE ${mark.number} || '/货件-' || lpad(part_number::text, greatest(2, length(part_number::text)), '0') END
          WHERE purchase_order_id = ${order.id}::uuid
        `)
        await this.recordAudit(transaction, trusted, {
          eventType: AuditEventType.PURCHASE_ORDER_REVIEW_MARKS_PREPARED, targetId: order.id,
          metadata: { shippingMarkIssuanceId: mark.issuanceId, shippingMarkRuleCode: mark.ruleCode,
            shippingMarkRevision: mark.ruleRevision, partCount: order._count.parts },
        })
      })
    }
    catch (error) {
      if (error instanceof NumberingGenerationError) throw mapShippingMarkGenerationError(error)
      const facts = readPersistenceErrorFacts(error)
      if ((error instanceof AuditWriteFailedError && error.transactionConflict)
        || ['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) {
        throw new ApiException(HttpStatus.CONFLICT, 'PURCHASE_ORDER_STATE_CHANGED', '采购依赖状态已变化，请刷新后重新生成图片')
      }
      throw error
    }
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  async review(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['expectedVersion', 'reason', 'imageDraftId'])
    const imageDraftId = requireUuid(body.imageDraftId, 'imageDraftId')
    const expectedVersion = body.expectedVersion
    if (typeof expectedVersion !== 'number' || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
      return purchaseOrderValidationFailure('expectedVersion')
    }
    const reason = body.reason === undefined
      ? '采购订单审核通过，进入备货'
      : requireText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
      await this.requireVisibleOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      // 与取消保持“销售来源行 -> 采购单 -> 销售单”锁序。采购行锁内重读版本和
      // 审核态，确保两个审核请求只能有一个写状态、历史并推进销售覆盖。
      await this.lockSourceSalesLines(transaction, purchaseOrderId)
      const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      if (order.version !== expectedVersion || order.orderStatus !== 'PENDING_REVIEW'
        || order.fulfillmentStatus !== 'ORDERED') {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'PURCHASE_ORDER_STATE_CHANGED',
          '采购订单已变化或已完成审核，请刷新后重试',
        )
      }
      // 审核只归档操作者已经预览过的同一张图片，不再申请或替换唛头。
      const reviewDetail = await this.imageDrafts.attachForReview(transaction, trusted, purchaseOrderId, expectedVersion, imageDraftId)
      await transaction.purchaseOrder.update({
        where: { id: purchaseOrderId },
        data: {
          orderStatus: 'CONFIRMED',
          fulfillmentStatus: 'PREPARING',
          version: { increment: 1 },
        },
      })
      await this.payables.createForReview(transaction, trusted, purchaseOrderId)
      // 与图片归档、审核共用事务，避免尚未通过的预定义货件被实际作业使用。
      await transaction.purchaseOrderPart.updateMany({
        where: { purchaseOrderId, status: 'PENDING_REVIEW' },
        data: { status: 'ACTIVE' },
      })
      for (const transition of [
        { dimension: 'ORDER', fromStatus: 'PENDING_REVIEW', toStatus: 'CONFIRMED', eventType: AuditEventType.PURCHASE_ORDER_ORDER_STATUS_CHANGED },
        { dimension: 'FULFILLMENT', fromStatus: 'ORDERED', toStatus: 'PREPARING', eventType: AuditEventType.PURCHASE_ORDER_FULFILLMENT_STATUS_CHANGED },
      ] as const) {
        await transaction.purchaseOrderStatusHistory.create({ data: {
          purchaseOrderId,
          dimension: transition.dimension,
          fromStatus: transition.fromStatus,
          toStatus: transition.toStatus,
          reason,
          changedByUserId: trusted.actorUserId,
        } })
        await this.recordAudit(transaction, trusted, {
          eventType: transition.eventType,
          targetId: purchaseOrderId,
          metadata: { action: 'REVIEW', fromStatus: transition.fromStatus, toStatus: transition.toStatus,
            imageDraftId,
            // 系统账号代替审核人执行时显式标记，审计查询无需再按账号名推断。
            automatic: trusted.actorUserId === PURCHASE_AUTO_REVIEW_ACTOR_ID,
          },
        })
      }
      if (order.purchaseType === 'SALES_LINKED' && order.salesOrderId !== null) {
        await this.salesOrderCoverage.advanceWhenFullyCovered(transaction, {
          actorUserId: trusted.actorUserId,
          purchaseOrderId,
          purchaseOrderNo: order.orderNo,
          requestId: trusted.requestId,
          salesOrderId: order.salesOrderId,
        })
      }
      const reviewVoucher = await transaction.purchaseOrderDocument.findFirst({
        where: { purchaseOrderId, documentType: 'ORDER_ISSUANCE_VOUCHER', detachedAt: null },
        select: { mediaAssetId: true },
      })
      // 明细与货件块由服务端按复制文案同一口径拼装；模板不支持循环，整块只能作为变量下发。
      const notificationBlocks = buildPurchaseOrderNotificationBlocks(reviewDetail)
      await this.notifications.publish({
        eventType: 'PURCHASE_REVIEW_APPROVED',
        source: { type: 'PURCHASE_ORDER', id: purchaseOrderId },
        target: { kind: 'USERS', userIds: [order.createdByUserId] },
        variables: {
          balanceAmount: order.balanceDueAmount.toFixed(2),
          currencyCode: order.currencyCode,
          depositAmount: order.depositDueAmount.toFixed(2),
          orderDate: formatNotificationDate(order.orderDate),
          orderNo: order.orderNo,
          orderRemark: notificationBlocks.orderRemark,
          orderStatus: purchaseOrderStatusLabel(order.orderStatus),
          partMarks: notificationBlocks.partMarks,
          paymentStatus: purchaseOrderPaymentStatusLabel(order.paymentStatus),
          productLines: notificationBlocks.productLines,
          shippingMark: order.shippingMarkText ?? '—',
          totalAmount: order.purchaseTotalAmount.toFixed(2),
          vendorName: await this.notificationVendorName(transaction, order),
        },
        media: reviewVoucher === null ? [] : [{ assetId: reviewVoucher.mediaAssetId, sourceKey: 'purchase.orderImage' }],
        dedupeKey: `purchase-review-approved:${purchaseOrderId}:v${order.version + 1}`,
        priority: 'NORMAL',
        requestedByUserId: trusted.actorUserId,
      }, { transaction })
    }).catch((error: unknown) => {
      // 只有事务退出后才映射失败；不在 aborted transaction 中恢复，也不把其他审核当作本次成功。
      if (error instanceof NumberingGenerationError) throw mapShippingMarkGenerationError(error)
      const facts = readPersistenceErrorFacts(error)
      if (
        (error instanceof AuditWriteFailedError && error.transactionConflict)
        || ['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))
      ) {
        throw new ApiException(HttpStatus.CONFLICT, 'PURCHASE_ORDER_STATE_CHANGED', '采购依赖状态已变化，请刷新核对后重试')
      }
      throw error
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  private async issueReviewShippingMark(transaction: Prisma.TransactionClient, order: MutablePurchaseOrder) {
    // v3/v4 的真实历史派发不可覆盖。v5/v6 在生成审核图片前首次派发。
    if (order.createRequestFingerprintVersion === PURCHASE_ORDER_LEGACY_FINGERPRINT_VERSION
      || order.createRequestFingerprintVersion === PURCHASE_ORDER_PART_ISSUED_FINGERPRINT_VERSION) return null
    if ((order.createRequestFingerprintVersion !== PURCHASE_ORDER_CREATE_FINGERPRINT_VERSION && order.createRequestFingerprintVersion !== PURCHASE_ORDER_CENTS_FINGERPRINT_VERSION && order.createRequestFingerprintVersion !== PURCHASE_ORDER_REVIEW_FINGERPRINT_VERSION)
      || order.productMode === 'MIXED' || (order.shippingMarkText === null) !== (order.shippingMarkIssuanceId === null) || order._count.parts < 1) {
      throw new ApiException(HttpStatus.CONFLICT, 'PURCHASE_ORDER_STATE_CHANGED', '采购货件或唛头状态已变化，请刷新核对')
    }
    // 已正式派发的唛头不可因关闭弹窗、重生成图片或规则停用而更换。
    if (order.shippingMarkText !== null) return null
    const resolution = await this.shippingMarks.resolve(transaction, {
      productMode: order.productMode, supplierValue: order.supplierValue,
    }, true)
    const ruleCode = requirePurchaseShippingMark(resolution)
    // 生成图片前读取当前规则与数据库事务时间；订单稳定键/创建指纹可由 SQL 独立验证。
    return this.numbering.generateScopedInTransaction(transaction, {
      ruleCode, consumerCode: PURCHASE_SHIPPING_MARK_CONSUMER, idempotencyKey: order.id,
      requestFingerprint: Buffer.from(order.createRequestFingerprintHash).toString('hex'),
    })
  }

  async updateOrderStatus(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['toStatus', 'reason'])
    if (body.toStatus !== 'CANCELLED') {
      return purchaseOrderValidationFailure('toStatus')
    }
    const reason = optionalText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
      await this.requireVisibleOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      // 取消与创建使用同一“销售来源行 UUID 升序”锁序，确保释放数量不会穿透并发确认。
      await this.lockSourceSalesLines(transaction, purchaseOrderId)
      const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      if (['PARTIALLY_SHIPPED', 'SHIPPED', 'SIGNED'].includes(order.fulfillmentStatus)) {
        return purchaseOrderRuleFailure('PURCHASE_ORDER_STATUS_TRANSITION_INVALID', '已有货件发出的采购订单不能整单取消')
      }
      const paidAmount = await this.readPaidAmount(transaction, purchaseOrderId)
      assertPurchaseOrderStatusTransition(order.orderStatus, 'CANCELLED', {
        activePaidAmount: paidAmount,
      })
      await this.closePurchaseOrderAsCancelled(
        transaction,
        order,
        trusted,
        reason ?? '用户取消采购订单',
        null,
      )
      await this.notifications.publish({
        eventType: 'PURCHASE_ORDER_CANCELLED',
        source: { type: 'PURCHASE_ORDER', id: purchaseOrderId },
        target: { kind: 'USERS', userIds: [order.createdByUserId] },
        variables: {
          orderDate: formatNotificationDate(order.orderDate),
          orderNo: order.orderNo,
          orderStatus: purchaseOrderStatusLabel(order.orderStatus),
          paymentStatus: purchaseOrderPaymentStatusLabel(order.paymentStatus),
          reason: reason ?? '用户取消采购订单',
          shippingMark: order.shippingMarkText ?? '—',
          vendorName: await this.notificationVendorName(transaction, order),
        },
        dedupeKey: `purchase-order-cancelled:${purchaseOrderId}:v${order.version + 1}`,
        requestedByUserId: trusted.actorUserId,
      }, { transaction })
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  /**
   * 审核驳回：只允许待审核订单。原单进入 CANCELLED 终态并写入驳回元数据，
   * 货件、图片草稿与应付款沿用取消清理；不重算销售覆盖（待审核单本就不计入覆盖）。
   */
  async reject(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['expectedVersion', 'reason'])
    const expectedVersion = body.expectedVersion
    if (typeof expectedVersion !== 'number' || !Number.isSafeInteger(expectedVersion) || expectedVersion < 1) {
      return purchaseOrderValidationFailure('expectedVersion')
    }
    const reason = requireText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
      await this.requireVisibleOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      await this.lockSourceSalesLines(transaction, purchaseOrderId)
      const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      if (order.version !== expectedVersion || order.orderStatus !== 'PENDING_REVIEW' || order.fulfillmentStatus !== 'ORDERED') {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'PURCHASE_ORDER_STATE_CHANGED',
          '采购订单已变化或已完成审核，请刷新后重试',
        )
      }
      const paidAmount = await this.readPaidAmount(transaction, purchaseOrderId)
      assertPurchaseOrderStatusTransition(order.orderStatus, 'CANCELLED', {
        activePaidAmount: paidAmount,
      })
      await this.closePurchaseOrderAsCancelled(
        transaction,
        order,
        trusted,
        reason,
        { reason },
      )
      await this.notifications.publish({
        eventType: 'PURCHASE_REVIEW_REJECTED',
        source: { type: 'PURCHASE_ORDER', id: purchaseOrderId },
        target: { kind: 'USERS', userIds: [order.createdByUserId] },
        variables: {
          orderDate: formatNotificationDate(order.orderDate),
          orderNo: order.orderNo,
          orderStatus: purchaseOrderStatusLabel(order.orderStatus),
          paymentStatus: purchaseOrderPaymentStatusLabel(order.paymentStatus),
          reason,
          shippingMark: order.shippingMarkText ?? '—',
          vendorName: await this.notificationVendorName(transaction, order),
        },
        dedupeKey: `purchase-review-rejected:${purchaseOrderId}:v${order.version + 1}`,
        requestedByUserId: trusted.actorUserId,
      }, { transaction })
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  private async closePurchaseOrderAsCancelled(
    transaction: Prisma.TransactionClient,
    order: MutablePurchaseOrder,
    trusted: PurchaseOrderMutationContext,
    reason: string,
    rejection: { readonly reason: string } | null,
    options: { readonly recalculateCoverage?: boolean } = {},
  ): Promise<void> {
    await transaction.purchaseOrder.update({
      where: { id: order.id },
      data: {
        orderStatus: 'CANCELLED',
        ...(rejection === null
          ? {}
          : {
              rejectedAt: new Date(),
              rejectedByUserId: trusted.actorUserId,
              rejectionReason: rejection.reason,
            }),
        version: { increment: 1 },
      },
    })
    // 取消/驳回只改变可用性，原唛头与产品分配继续留存供历史追溯。
    const partsToCancel = await transaction.purchaseOrderPart.findMany({
      where: { purchaseOrderId: order.id, status: { not: 'CANCELLED' } },
      select: {
        id: true,
        ownershipCurrent: { select: { ownerType: true, ownerSalesOrderId: true } },
      },
    })
    await transaction.purchaseOrderPart.updateMany({
      where: { purchaseOrderId: order.id, status: { not: 'CANCELLED' } },
      data: { status: 'CANCELLED' },
    })
    const fallbackOwnerSalesOrderId = order.purchaseType === 'SALES_LINKED' ? order.salesOrderId : null
    await this.shipmentOwnership.recordMany(transaction, partsToCancel.map(part => ({
      shipmentId: part.id,
      ownerType: part.ownershipCurrent?.ownerType
        ?? (fallbackOwnerSalesOrderId === null ? 'COMPANY' : 'SALES_ORDER'),
      ownerSalesOrderId: part.ownershipCurrent?.ownerSalesOrderId ?? fallbackOwnerSalesOrderId,
      state: 'VOIDED',
      reason: 'ORDER_CANCELLED',
      actorUserId: trusted.actorUserId,
      payload: {
        format: 'shipment-ownership.cancel.v1',
        shipmentId: part.id,
        purchaseOrderId: order.id,
      },
    })))
    await this.payables.closeForCancellation(transaction, order.id)
    await this.imageDrafts.invalidateForOrder(transaction, order.id)
    await transaction.purchaseOrderStatusHistory.create({ data: {
      purchaseOrderId: order.id,
      dimension: 'ORDER',
      fromStatus: order.orderStatus,
      toStatus: 'CANCELLED',
      reason,
      changedByUserId: trusted.actorUserId,
    } })
    await this.recordAudit(transaction, trusted, {
      eventType: rejection === null
        ? AuditEventType.PURCHASE_ORDER_ORDER_STATUS_CHANGED
        : AuditEventType.PURCHASE_ORDER_REJECTED,
      targetId: order.id,
      metadata: rejection === null
        ? { fromStatus: order.orderStatus, toStatus: 'CANCELLED' }
        : { action: 'REJECT', fromStatus: order.orderStatus, toStatus: 'CANCELLED', reason: rejection.reason },
    })
    // 审核驳回不改变销售覆盖：待审核采购从未计入覆盖。取消仍需按来源重算。
    if (
      rejection === null
      && options.recalculateCoverage !== false
      && order.purchaseType === 'SALES_LINKED'
      && order.salesOrderId !== null
    ) {
      await this.salesOrderCoverage.recalculateAfterPurchaseCancellation(
        transaction,
        {
          actorUserId: trusted.actorUserId,
          purchaseOrderId: order.id,
          purchaseOrderNo: order.orderNo,
          requestId: trusted.requestId,
          salesOrderId: order.salesOrderId,
        },
      )
    }
  }

  async updateFulfillmentStatus(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['toStatus', 'reason'])
    if (
      typeof body.toStatus !== 'string'
      || !FULFILLMENT_STATUSES.has(
        body.toStatus as PurchaseOrderFulfillmentStatus,
      )
    ) {
      return purchaseOrderValidationFailure('toStatus')
    }
    const toStatus = body.toStatus as PurchaseOrderFulfillmentStatus
    // 发货事实只能由货件发货命令写入，通用履约接口不能绕过货件分配。
    if (toStatus === 'SHIPPED' || toStatus === 'PARTIALLY_SHIPPED') {
      return purchaseOrderRuleFailure('PURCHASE_ORDER_FULFILLMENT_TRANSITION_INVALID', '请通过货件发货操作更新发货状态')
    }
    const reason = optionalText(body.reason, 'reason', 500)
    if (toStatus === 'SIGNED') {
      return this.warehouseReceipts.receiveAll(trusted, purchaseOrderId, reason)
    }
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
      const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
      assertPurchaseOrderFulfillmentTransition(
        order.fulfillmentStatus,
        toStatus,
        { orderStatus: order.orderStatus },
      )
      const newOrderStatus = derivePurchaseOrderStatus({
        orderStatus: order.orderStatus,
        fulfillmentStatus: toStatus,
        paymentStatus: order.paymentStatus,
      })
      await transaction.purchaseOrder.update({
        where: { id: purchaseOrderId },
        data: {
          fulfillmentStatus: toStatus,
          orderStatus: newOrderStatus,
          version: { increment: 1 },
        },
      })
      await transaction.purchaseOrderStatusHistory.create({ data: {
        purchaseOrderId,
        dimension: 'FULFILLMENT',
        fromStatus: order.fulfillmentStatus,
        toStatus,
        reason: reason ?? `用户确认采购订单进入${{
          ORDERED: '已下单', PREPARING: '备货中', PARTIALLY_SHIPPED: '部分发货', SHIPPED: '已发货', SIGNED: '已签收',
        }[toStatus]}`,
        changedByUserId: trusted.actorUserId,
      } })
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.PURCHASE_ORDER_FULFILLMENT_STATUS_CHANGED,
        targetId: purchaseOrderId,
        metadata: { fromStatus: order.fulfillmentStatus, toStatus },
      })
      await this.recordAutomaticOrderStatusChange(
        transaction,
        trusted,
        order,
        newOrderStatus,
        'FULFILLMENT',
      )
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  async payBatch(context: PurchaseOrderMutationContext, rawInput: PurchasePayableBatchPayDto, rawKey: unknown): Promise<PurchasePayableBatchResultDto> {
    const trusted = validateContext(context)
    const input = normalizeBatchPayment(rawInput)
    const key = parsePurchaseOrderIdempotencyKey(rawKey)
    try {
      return await this.prisma.$transaction(async transaction => {
        await applyTransactionTimeouts(transaction)
        const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
        // 批量付款在写资金前校验整批应付款归属，任一阶段不可见都按不存在拒绝。
        if (scope === 'SELF') {
          const ownedCount = await transaction.purchaseOrderPayable.count({
            where: {
              id: { in: input.items.map(item => item.payableId) },
              ...purchaseOrderPayableScopeWhere(scope, trusted.actorUserId),
            },
          })
          if (ownedCount !== input.items.length) return payableFailure('PURCHASE_PAYABLE_NOT_FOUND', '采购应付款不存在', 404)
        }
        return executeBatchPayment(transaction, trusted, input, key, this.payables, {
          now: this.dependencies.now(),
          validatePaymentMethod: () => this.dictionaryLookup.requireEffectiveValue(transaction, { dictionaryCode: PAYMENT_METHOD_DICTIONARY_CODE, value: input.paymentMethod }),
          lockOrder: id => this.lockOrder(transaction, id, scope, trusted.actorUserId),
          writePayment: (order, paymentInput, confirmation, prepared) => this.writePaymentInTransaction(transaction, trusted, order, paymentInput, confirmation, prepared,
            // 整批共用一张截图时，凭证绑定本批任一应付款都视为合法；单笔付款仍按阶段独占消费。
            new Set(input.items.map(item => item.payableId))),
        })
      }, { timeout: 60_000 })
    } catch (error) {
      if (error instanceof ApiException) throw error
      if (error instanceof DictionaryValueUnavailableError) return purchaseOrderRuleFailure('PURCHASE_ORDER_PAYMENT_METHOD_UNAVAILABLE', '付款方式当前不可用', 'paymentMethod')
      if (error instanceof MediaAssetLifecycleError) return purchaseOrderRuleFailure('PURCHASE_ORDER_DOCUMENT_UNAVAILABLE', '所选付款凭证当前不可用')
      const facts = readPersistenceErrorFacts(error)
      if (['40P01', '55P03', '57014', '40001', 'P2034', 'P2028'].some(code => hasPersistenceCode(facts, code))) return payableStateChanged()
      throw error
    }
  }

  async payPayable(context: PurchaseOrderMutationContext, rawId: string, input: PurchasePayablePayDto, rawKey: unknown): Promise<string> {
    const id = requireUuid(rawId, 'id')
    const idempotencyKey = parsePurchaseOrderIdempotencyKey(rawKey)
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['expectedVersion', 'paymentMethod', 'remark', 'recipientAccountId', 'recipientProfileVersion', 'voucher'])
    if (!Number.isSafeInteger(input.expectedVersion) || input.expectedVersion < 1) return purchaseOrderValidationFailure('expectedVersion')
    const scope = await this.dataScope.resolve(context.actorUserId)
    const payable = await this.prisma.purchaseOrderPayable.findFirst({
      where: { id, ...purchaseOrderPayableScopeWhere(scope, context.actorUserId) },
    })
    if (!payable) return payableFailure('PURCHASE_PAYABLE_NOT_FOUND', '采购应付款不存在', 404)
    await this.recordPayment(context, payable.purchaseOrderId, {
      paymentType: payable.paymentType, amount: payable.dueAmount.toFixed(2),
      paidAt: this.dependencies.now().toISOString(), paymentMethod: input.paymentMethod, remark: input.remark,
      recipientAccountId: input.recipientAccountId, recipientProfileVersion: input.recipientProfileVersion, voucher: input.voucher,
    }, { payableId: id, expectedVersion: input.expectedVersion, idempotencyKey })
    return payable.purchaseOrderId
  }

  async recordPayment(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
    confirmation?: PayableConfirmation,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, [
      'paymentType',
      'amount',
      'paidAt',
      'paymentMethod',
      'remark',
      'voucher',
      'recipientAccountId',
      'recipientProfileVersion',
    ])
    if (
      typeof body.paymentType !== 'string'
      || !PAYMENT_TYPES.has(body.paymentType as PurchaseOrderPaymentType)
    ) {
      return purchaseOrderValidationFailure('paymentType')
    }
    const paymentType = body.paymentType as PurchaseOrderPaymentType
    const amount = normalizePositivePurchaseOrderAmount(body.amount)
    const now = this.dependencies.now()
    const paidAt = this.normalizePaidAt(body.paidAt, now)
    let paymentMethod: string
    try {
      paymentMethod = normalizeDictionaryItemValue(body.paymentMethod)
    }
    catch {
      return purchaseOrderValidationFailure('paymentMethod')
    }
    const remark = optionalText(body.remark, 'remark', 500)
    const recipientAccountId = requireUuid(body.recipientAccountId, 'recipientAccountId')
    const recipientProfileVersion = body.recipientProfileVersion
    if (typeof recipientProfileVersion !== 'number' || !Number.isSafeInteger(recipientProfileVersion) || recipientProfileVersion < 1) return purchaseOrderValidationFailure('recipientProfileVersion')
    const mediaAssetId = body.voucher === undefined || body.voucher === null
      ? null
      : this.normalizeVoucher(body.voucher)
    try {
      await this.prisma.$transaction(async transaction => {
        await applyTransactionTimeouts(transaction)
        const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
        const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
        await this.writePaymentInTransaction(transaction, trusted, order,
          { paymentType, amount, paidAt, paymentMethod, remark, mediaAssetId, recipientAccountId, recipientProfileVersion }, confirmation)
      })
    }
    catch (error) {
      if (error instanceof ApiException) throw error
      if (error instanceof DictionaryValueUnavailableError) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_PAYMENT_METHOD_UNAVAILABLE',
          '付款方式当前不可用',
          'paymentMethod',
        )
      }
      if (error instanceof MediaAssetLifecycleError) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_DOCUMENT_UNAVAILABLE',
          '所选付款凭证当前不可用',
        )
      }
      throw error
    }
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  private async writePaymentInTransaction(
    transaction: Prisma.TransactionClient,
    trusted: PurchaseOrderMutationContext,
    order: MutablePurchaseOrder,
    input: PurchasePayablePaymentInput,
    confirmation?: PayableConfirmation,
    suppliedPreparation?: PreparedPayablePayment,
    voucherPayableIds?: ReadonlySet<string>,
  ): Promise<void> {
    const purchaseOrderId = order.id
    const { paymentType, paidAt, paymentMethod, remark, mediaAssetId, recipientAccountId, recipientProfileVersion } = input
    let { amount } = input
    const now = this.dependencies.now()
    if (order.orderStatus === 'PENDING_REVIEW') {
      return purchaseOrderRuleFailure(
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        '采购订单审核通过后才能记录付款',
      )
    }
    if (order.orderStatus === 'CANCELLED') {
      return purchaseOrderRuleFailure(
        'PURCHASE_ORDER_CANCELLED',
        '已取消的采购订单不能记录付款',
      )
    }
    const prepared = suppliedPreparation ?? await this.payables.preparePayment(transaction, trusted, purchaseOrderId,
      { paymentType, amount, paidAt, paymentMethod, remark, mediaAssetId, recipientAccountId, recipientProfileVersion }, confirmation)
    if (prepared.replay) return
    amount = prepared.amount
    const method = await this.dictionaryLookup.requireEffectiveValue(
      transaction,
      { dictionaryCode: PAYMENT_METHOD_DICTIONARY_CODE, value: paymentMethod },
    )
    if (mediaAssetId !== null) {
      // 批量付款允许同一张截图归档到本批多个阶段，凭证必须仍属于本批且处于可用状态；
      // 单笔付款继续按阶段独占消费，防止其他阶段的临时截图被并发挪用。
      await transaction.$queryRaw(Prisma.sql`SELECT id FROM media_assets WHERE id = ${mediaAssetId}::uuid FOR UPDATE`)
      const asset = await transaction.mediaAsset.findFirst({
        where: {
          id: mediaAssetId,
          createdByUserId: trusted.actorUserId,
          mediaType: 'IMAGE',
          uploadPurpose: 'PURCHASE_PAYMENT_VOUCHER',
          deletedAt: null,
          objectKey: { not: null },
          ...(voucherPayableIds === undefined
            ? { status: 'UPLOADING', purchasePayableUploadId: prepared.payable!.id, uploadExpiresAt: { gt: now } }
            : {
                purchasePayableUploadId: { in: [...voucherPayableIds] },
                // 首次消费后资产转为 READY 且不再有上传过期时间，批内后续阶段直接复用。
                OR: [{ status: 'READY' }, { status: 'UPLOADING', uploadExpiresAt: { gt: now } }],
              }),
        },
        select: { id: true },
      })
      if (asset === null) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_DOCUMENT_UNAVAILABLE',
          '所选付款凭证当前不可用',
        )
      }
    }
    const oldPaidAmount = await this.readPaidAmount(
      transaction,
      purchaseOrderId,
    )
    const newPaidAmount = formatPurchaseOrderAmountUnits(
      parsePurchaseOrderAmountUnits(oldPaidAmount)
      + parsePurchaseOrderAmountUnits(amount),
    )
    const newStatus = derivePurchaseOrderPaymentStatus(
      fixed2(order.purchaseTotalAmount),
      newPaidAmount,
    )
    const fundLink = await this.payables.postPayment(transaction, trusted, prepared, order.orderNo)
    const payment = await transaction.purchaseOrderPayment.create({
      data: {
        ...fundLink,
        purchaseOrderId,
        paymentType,
        amount,
        paidAt,
        paymentMethod: method.value,
        remark,
        createdByUserId: trusted.actorUserId,
      },
      select: { id: true },
    })
    if (mediaAssetId !== null) {
      await this.mediaAsset.activate(transaction, mediaAssetId)
      const document = await transaction.purchaseOrderDocument.create({
        data: {
          purchaseOrderId,
          mediaAssetId,
          paymentId: payment.id,
          documentType: 'PAYMENT_VOUCHER',
          // 凭证展示名只在创建时由已锁定订单的真实编号和付款类型生成；
          // 不改媒体原始文件名，也不在查询时重写历史凭证标题。
          title: `${order.orderNo}-${PAYMENT_VOUCHER_TITLE_LABELS[paymentType]}`,
          remark: null,
          createdByUserId: trusted.actorUserId,
        },
        select: { id: true },
      })
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.PURCHASE_ORDER_DOCUMENT_ATTACHED,
        targetId: document.id,
        metadata: { purchaseOrderId, documentType: 'PAYMENT_VOUCHER' },
      })
    }
    await this.writePaymentAndOrderStatus(
      transaction,
      trusted,
      order,
      newStatus,
      `新增付款 ${amount} CNY，累计有效付款 ${newPaidAmount} CNY；采购总价 ${fixed2(order.purchaseTotalAmount)} CNY`,
    )
    await this.recordAudit(transaction, trusted, {
      eventType: AuditEventType.PURCHASE_ORDER_PAYMENT_RECORDED,
      targetId: payment.id,
      metadata: { purchaseOrderId, paymentType, fundPostingBatchId: fundLink.fundPostingBatchId },
    })
    // 付款成功即通知采购单创建人；批量付款共用此方法，按每笔付款记录各发一条并携带本次凭证。
    await this.notifications.publish({
      eventType: 'PURCHASE_PAYABLE_PAID',
      source: { type: 'PURCHASE_ORDER_PAYMENT', id: payment.id },
      target: { kind: 'USERS', userIds: [order.createdByUserId] },
      variables: {
        orderNo: order.orderNo,
        orderId: purchaseOrderId,
        vendorName: await this.notificationVendorName(transaction, order),
        paymentType: PURCHASE_PAYMENT_TYPE_LABELS[paymentType],
        amount,
        currencyCode: order.currencyCode,
        paidAt: notificationTime(paidAt),
        paymentStatus: purchaseOrderPaymentStatusLabel(newStatus),
      },
      ...(mediaAssetId === null
        ? {}
        : { media: [{ assetId: mediaAssetId, sourceKey: 'purchase.paymentVoucher' }] }),
      dedupeKey: `purchase-payable-paid:${payment.id}`,
      priority: 'NORMAL',
      requestedByUserId: trusted.actorUserId,
    }, { transaction })
  }

  async voidPayment(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    rawPaymentId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const paymentId = requireUuid(rawPaymentId, 'paymentId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, ['reason'])
    const reason = requireText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      await this.voidPaymentInTransaction(transaction, trusted, purchaseOrderId, paymentId, reason)
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  /**
   * 事务内作废付款，供普通入口与误建采购纠正共用。
   * 调用方必须已经按销售来源行 -> 采购单 -> 销售单的顺序持有锁；本方法会再次
   * 锁定采购单并以事务内事实重算付款状态，重复作废由 `voidedAt` 拒绝。
   */
  async voidPaymentInTransaction(
    transaction: Prisma.TransactionClient,
    context: PurchaseOrderMutationContext,
    purchaseOrderId: string,
    paymentId: string,
    reason: string,
    auditMetadata: Record<string, string | number | boolean | null> = {},
  ): Promise<{ readonly amount: string, readonly fundReversalBatchId: string | null }> {
    const trusted = validateContext(context)
    const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
    const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
    const payment = await transaction.purchaseOrderPayment.findFirst({
      where: { id: paymentId, purchaseOrderId },
      select: { id: true, amount: true, voidedAt: true, payableId: true, fundPostingBatchId: true },
    })
    if (payment === null) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'PURCHASE_ORDER_PAYMENT_NOT_FOUND',
        '实际付款记录不存在',
      )
    }
    if (payment.voidedAt !== null) {
      return purchaseOrderRuleFailure(
        'PURCHASE_ORDER_PAYMENT_ALREADY_VOIDED',
        '实际付款记录已作废',
      )
    }
    const oldPaidAmount = await this.readPaidAmount(
      transaction,
      purchaseOrderId,
    )
    const newPaidAmount = formatPurchaseOrderAmountUnits(
      parsePurchaseOrderAmountUnits(oldPaidAmount)
      - parsePurchaseOrderAmountUnits(fixed2(payment.amount)),
    )
    const newStatus = derivePurchaseOrderPaymentStatus(
      fixed2(order.purchaseTotalAmount),
      newPaidAmount,
    )
    const fundReversalBatchId = await this.payables.reversePayment(transaction, trusted, payment, reason)
    const now = this.dependencies.now()
    await transaction.purchaseOrderPayment.update({
      where: { id: paymentId },
      data: {
        fundReversalBatchId,
        voidedAt: now,
        voidedByUserId: trusted.actorUserId,
        voidReason: reason,
      },
    })
    await this.writePaymentAndOrderStatus(
      transaction,
      trusted,
      order,
      newStatus,
      `作废付款 ${fixed2(payment.amount)} CNY，重算累计有效付款 ${newPaidAmount} CNY；采购总价 ${fixed2(order.purchaseTotalAmount)} CNY`,
    )
    await this.recordAudit(transaction, trusted, {
      eventType: AuditEventType.PURCHASE_ORDER_PAYMENT_VOIDED,
      targetId: paymentId,
      metadata: { purchaseOrderId, reasonProvided: true, ...auditMetadata },
    })
    return { amount: fixed2(payment.amount), fundReversalBatchId }
  }

  /**
   * 误建采购链纠正专用取消：跳过“已发货不可整单取消”的前置判断，
   * 但仍要求没有有效付款，并复用普通取消的应付、归属、图片草稿、历史与通知清理。
   * 销售覆盖重算由纠正服务在全部采购单取消后统一执行。
   */
  async cancelForCorrection(
    transaction: Prisma.TransactionClient,
    context: PurchaseOrderMutationContext,
    purchaseOrderId: string,
    reason: string,
  ): Promise<void> {
    const trusted = validateContext(context)
    const scope = await this.dataScope.resolveInTransaction(transaction, trusted.actorUserId)
    const order = await this.lockOrder(transaction, purchaseOrderId, scope, trusted.actorUserId)
    if (order.orderStatus === 'CANCELLED') return
    if (
      order.orderStatus !== 'CONFIRMED'
      && order.orderStatus !== 'PENDING_REVIEW'
      && order.orderStatus !== 'COMPLETED'
    ) {
      return purchaseOrderRuleFailure(
        'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
        '只有待审核、已确认或已完成的采购订单可以纠正',
      )
    }
    const paidAmount = await this.readPaidAmount(transaction, purchaseOrderId)
    if (parsePurchaseOrderAmountUnits(paidAmount) > 0n) {
      return purchaseOrderRuleFailure(
        'PURCHASE_ORDER_CANCEL_HAS_PAYMENTS',
        '已有有效付款的采购订单不能取消',
      )
    }
    // 已完成采购单的 DB CHECK 要求 COMPLETED ⇒ SIGNED + PAID；若先回退履约状态，
    // 会写出 COMPLETED + PREPARING 的非法中间行。必须先取消采购单，再回退履约状态。
    const resetFulfillment = (
      order.orderStatus === 'CONFIRMED' || order.orderStatus === 'COMPLETED'
    ) && (
      order.fulfillmentStatus === 'PARTIALLY_SHIPPED'
      || order.fulfillmentStatus === 'SHIPPED'
      || order.fulfillmentStatus === 'SIGNED'
    )
    const originalFulfillmentStatus = order.fulfillmentStatus
    await this.closePurchaseOrderAsCancelled(
      transaction,
      order,
      trusted,
      reason,
      null,
      { recalculateCoverage: false },
    )
    // 取消后 COMPLETED 约束已不适用；把仍停在已发货的履约状态收回到备货，
    // 避免取消后的采购单继续显示 SHIPPED。
    if (resetFulfillment) {
      await transaction.purchaseOrder.update({
        where: { id: order.id },
        data: { fulfillmentStatus: 'PREPARING', version: { increment: 1 } },
      })
      await transaction.purchaseOrderStatusHistory.create({ data: {
        purchaseOrderId: order.id,
        dimension: 'FULFILLMENT',
        fromStatus: originalFulfillmentStatus,
        toStatus: 'PREPARING',
        reason: '误建采购链纠正，清除发货与到仓事实',
        changedByUserId: trusted.actorUserId,
      } })
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.PURCHASE_ORDER_FULFILLMENT_STATUS_CHANGED,
        targetId: order.id,
        metadata: {
          automatic: true,
          fromStatus: originalFulfillmentStatus,
          toStatus: 'PREPARING',
          trigger: 'PURCHASE_CHAIN_CORRECTION',
        },
      })
    }
  }

  /**
   * 审核后金额修订：只改实际单价和定金，数量与采购行身份保持冻结。
   * 定金已付时锁定定金、差额只进尾款；尾款或其他付款存在时仍必须先作废。
   * 行间调价即使订单金额不变也会写入行级快照；应付金额的受控更新由数据库触发器再次校验。
   */
  async reviseAmount(
    context: PurchaseOrderMutationContext,
    rawPurchaseOrderId: unknown,
    input: unknown,
  ): Promise<PurchaseOrderDetail> {
    const trusted = validateContext(context)
    const purchaseOrderId = requireUuid(rawPurchaseOrderId, 'purchaseOrderId')
    const body = requireRecord(input)
    rejectUnknownKeys(body, [
      'expectedVersion',
      'reason',
      'depositDueAmount',
      'lines',
    ])
    const expectedVersion = body.expectedVersion
    if (
      typeof expectedVersion !== 'number'
      || !Number.isSafeInteger(expectedVersion)
      || expectedVersion < 1
    ) {
      return purchaseOrderValidationFailure('expectedVersion')
    }
    const reason = requireText(body.reason, 'reason', 500)
    const depositDueAmount = normalizePurchaseOrderAmount(
      body.depositDueAmount,
    )
    if (!Array.isArray(body.lines) || body.lines.length < 1) {
      return purchaseOrderValidationFailure('lines')
    }
    const requestedLines = body.lines.map((value) => {
      const line = requireRecord(value, 'lines')
      rejectUnknownKeys(
        line,
        ['lineId', 'actualUnitPriceAmount'],
        'lines',
      )
      return {
        lineId: requireUuid(line.lineId, 'lines.lineId'),
        actualUnitPriceAmount: normalizePurchaseOrderAmount(
          line.actualUnitPriceAmount,
        ),
      }
    })
    if (
      new Set(requestedLines.map(item => item.lineId)).size
      !== requestedLines.length
    ) {
      return purchaseOrderValidationFailure('lines', '采购行不能重复')
    }

    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(
        transaction,
        trusted.actorUserId,
      )
      const order = await this.lockOrder(
        transaction,
        purchaseOrderId,
        scope,
        trusted.actorUserId,
      )
      if (order.version !== expectedVersion) {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'PURCHASE_ORDER_STATE_CHANGED',
          '采购订单已变化，请刷新后重新核对',
        )
      }
      if (
        order.orderStatus !== 'CONFIRMED'
        && order.orderStatus !== 'COMPLETED'
      ) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_STATUS_TRANSITION_INVALID',
          '只有已确认或已完成的采购订单可以修改金额',
        )
      }
      const activePayments = await transaction.purchaseOrderPayment.findMany({
        where: { purchaseOrderId, voidedAt: null },
        select: { paymentType: true, amount: true },
      })
      let paidDepositUnits = 0n
      let paidNonDepositUnits = 0n
      for (const payment of activePayments) {
        const units = parsePurchaseOrderAmountUnits(fixed2(payment.amount))
        if (payment.paymentType === 'DEPOSIT') {
          paidDepositUnits += units
        }
        else {
          paidNonDepositUnits += units
        }
      }
      // 尾款或其他付款一旦存在，修订金额就会破坏已付事实与约定金额的对应关系；
      // 唯一可行路径是先作废付款，再重新定价。
      if (paidNonDepositUnits > 0n) {
        return payableFailure(
          'PURCHASE_ORDER_AMOUNT_REVISION_HAS_PAYMENTS',
          '该采购单已有尾款或其他有效付款，请先在采购付款中作废后再修改金额',
          409,
        )
      }
      const depositPaid = paidDepositUnits > 0n
      const lockedDepositAmount = fixed2(order.depositDueAmount)
      if (depositPaid && depositDueAmount !== lockedDepositAmount) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_AMOUNT_INVALID',
          '定金已支付，不能修改定金；本次只能调整尾款',
          'depositDueAmount',
        )
      }
      const effectiveDepositAmount = depositPaid
        ? lockedDepositAmount
        : depositDueAmount
      const lines = await transaction.purchaseOrderLine.findMany({
        where: { purchaseOrderId },
        select: {
          id: true,
          lineNumber: true,
          lineType: true,
          productNameSnapshot: true,
          productNoSnapshot: true,
          quantity: true,
          actualPurchaseUnitPriceAmount: true,
          lineTotalAmount: true,
        },
        orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
      })
      const requestedById = new Map(
        requestedLines.map(item => [item.lineId, item] as const),
      )
      if (
        lines.length !== requestedLines.length
        || lines.some(line => !requestedById.has(line.id))
      ) {
        return purchaseOrderValidationFailure(
          'lines',
          '必须提交该采购单全部采购行',
        )
      }
      const newLineAmounts = lines.map((line) => {
        const requested = requestedById.get(line.id)!
        return {
          line,
          actualUnitPriceAmount: requested.actualUnitPriceAmount,
          lineTotalAmount: calculatePurchaseOrderLineTotal(
            requested.actualUnitPriceAmount,
            line.quantity,
          ),
        }
      })
      const lineSubtotalAmount = sumPurchaseOrderAmounts(
        newLineAmounts.map(item => item.lineTotalAmount),
      )
      const purchaseTotalAmount = lineSubtotalAmount
      if (
        parsePurchaseOrderAmountUnits(effectiveDepositAmount)
        > parsePurchaseOrderAmountUnits(purchaseTotalAmount)
      ) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_AMOUNT_INVALID',
          depositPaid
            ? `新采购总价不能低于当前定金 ${effectiveDepositAmount} CNY；如需降低到更低金额，请先在采购付款中作废定金付款`
            : '定金不能超过采购总价',
          depositPaid ? 'lines' : 'depositDueAmount',
        )
      }
      const balanceDueAmount = formatPurchaseOrderAmountUnits(
        parsePurchaseOrderAmountUnits(purchaseTotalAmount)
        - parsePurchaseOrderAmountUnits(effectiveDepositAmount),
      )
      const lineChanges = newLineAmounts.flatMap((item) => {
        const currentActual = fixed2(item.line.actualPurchaseUnitPriceAmount)
        const currentTotal = fixed2(item.line.lineTotalAmount)
        if (
          currentActual === item.actualUnitPriceAmount
          && currentTotal === item.lineTotalAmount
        ) {
          return []
        }
        return [{
          lineId: item.line.id,
          lineNumber: item.line.lineNumber,
          productName: item.line.productNameSnapshot,
          productNo: item.line.productNoSnapshot,
          quantity: item.line.quantity,
          oldUnitPriceAmount: currentActual,
          newUnitPriceAmount: item.actualUnitPriceAmount,
          oldLineTotalAmount: currentTotal,
          newLineTotalAmount: item.lineTotalAmount,
        }]
      })
      const depositChanged = effectiveDepositAmount
        !== fixed2(order.depositDueAmount)
      if (lineChanges.length === 0 && !depositChanged) {
        return purchaseOrderRuleFailure(
          'PURCHASE_ORDER_AMOUNT_REVISION_UNCHANGED',
          '采购金额没有变化，无需修订',
        )
      }
      const payables = await transaction.purchaseOrderPayable.findMany({
        where: { purchaseOrderId },
        select: {
          id: true,
          paymentType: true,
          dueAmount: true,
          version: true,
          closedAt: true,
        },
      })
      const depositPayable = payables.find(
        item => item.paymentType === 'DEPOSIT',
      )
      const balancePayable = payables.find(
        item => item.paymentType === 'BALANCE',
      )
      if (
        payables.length !== 2
        || depositPayable === undefined
        || balancePayable === undefined
        || depositPayable.closedAt !== null
        || balancePayable.closedAt !== null
      ) {
        return payableFailure(
          'PURCHASE_PAYABLE_NOT_AVAILABLE',
          '采购应付款记录不完整，请核对后重试',
        )
      }

      await transaction.purchaseOrderAmountRevision.create({
        data: {
          purchaseOrderId,
          oldLineSubtotalAmount: fixed2(order.lineSubtotalAmount),
          oldPurchaseTotalAmount: fixed2(order.purchaseTotalAmount),
          oldDepositDueAmount: fixed2(order.depositDueAmount),
          oldBalanceDueAmount: fixed2(order.balanceDueAmount),
          newLineSubtotalAmount: lineSubtotalAmount,
          newPurchaseTotalAmount: purchaseTotalAmount,
          newDepositDueAmount: effectiveDepositAmount,
          newBalanceDueAmount: balanceDueAmount,
          lineChanges,
          reason,
          changedByUserId: trusted.actorUserId,
        },
      })
      for (const item of newLineAmounts) {
        const currentActual = fixed2(
          item.line.actualPurchaseUnitPriceAmount,
        )
        const currentTotal = fixed2(item.line.lineTotalAmount)
        if (
          currentActual === item.actualUnitPriceAmount
          && currentTotal === item.lineTotalAmount
        ) {
          continue
        }
        await transaction.purchaseOrderLine.update({
          where: { id: item.line.id },
          data: {
            actualPurchaseUnitPriceAmount: item.actualUnitPriceAmount,
            // CUSTOM 行必须保持参考价与实际价相等。
            ...(item.line.lineType === 'CUSTOM'
              ? { referencePurchaseUnitPriceAmount: item.actualUnitPriceAmount }
              : {}),
            lineTotalAmount: item.lineTotalAmount,
          },
        })
      }
      const totalPaidAmount = formatPurchaseOrderAmountUnits(
        paidDepositUnits + paidNonDepositUnits,
      )
      const newPaymentStatus = derivePurchaseOrderPaymentStatus(
        purchaseTotalAmount,
        totalPaidAmount,
      )
      const newOrderStatus = derivePurchaseOrderStatus({
        orderStatus: order.orderStatus,
        fulfillmentStatus: order.fulfillmentStatus,
        paymentStatus: newPaymentStatus,
      })
      await transaction.purchaseOrder.update({
        where: { id: purchaseOrderId },
        data: {
          lineSubtotalAmount,
          purchaseTotalAmount,
          depositDueAmount: effectiveDepositAmount,
          balanceDueAmount,
          paymentStatus: newPaymentStatus,
          orderStatus: newOrderStatus,
          version: { increment: 1 },
        },
      })
      // 金额未变化的阶段不递增版本：行间调价保持总额时不应让财务页面无谓失效。
      if (
        !depositPaid
        && fixed2(depositPayable.dueAmount) !== effectiveDepositAmount
      ) {
        await transaction.purchaseOrderPayable.update({
          where: { id: depositPayable.id },
          data: {
            dueAmount: effectiveDepositAmount,
            version: { increment: 1 },
          },
        })
      }
      if (fixed2(balancePayable.dueAmount) !== balanceDueAmount) {
        await transaction.purchaseOrderPayable.update({
          where: { id: balancePayable.id },
          data: { dueAmount: balanceDueAmount, version: { increment: 1 } },
        })
      }
      if (newPaymentStatus !== order.paymentStatus) {
        await transaction.purchaseOrderStatusHistory.create({
          data: {
            purchaseOrderId,
            dimension: 'PAYMENT',
            fromStatus: order.paymentStatus,
            toStatus: newPaymentStatus,
            reason: `金额修订后重新计算付款状态：采购总价 ${purchaseTotalAmount} CNY`,
            changedByUserId: trusted.actorUserId,
          },
        })
      }
      await this.recordAutomaticOrderStatusChange(
        transaction,
        trusted,
        order,
        newOrderStatus,
        'AMOUNT_REVISION',
      )
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.PURCHASE_ORDER_AMOUNT_REVISED,
        targetId: purchaseOrderId,
        metadata: {
          oldTotal: fixed2(order.purchaseTotalAmount),
          newTotal: purchaseTotalAmount,
          oldDeposit: fixed2(order.depositDueAmount),
          newDeposit: effectiveDepositAmount,
          oldBalance: fixed2(order.balanceDueAmount),
          newBalance: balanceDueAmount,
          lineCount: newLineAmounts.length,
          lineChangeCount: lineChanges.length,
          reasonProvided: true,
        },
      })
    }).catch((error: unknown) => {
      if (error instanceof ApiException) throw error
      const facts = readPersistenceErrorFacts(error)
      if (
        (error instanceof AuditWriteFailedError && error.transactionConflict)
        || ['P2034', '40001', '40P01', '55P03', '57014']
          .some(code => hasPersistenceCode(facts, code))
        || hasPersistenceCode(facts, '23514')
      ) {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'PURCHASE_ORDER_STATE_CHANGED',
          '采购或应付款状态已变化，请刷新后重新核对',
        )
      }
      throw error
    })
    return this.query.getById(purchaseOrderId, trusted.actorUserId)
  }

  private normalizeVoucher(value: unknown): string {
    const voucher = requireRecord(value, 'voucher')
    rejectUnknownKeys(voucher, ['mediaAssetId'], 'voucher')
    return requireUuid(voucher.mediaAssetId, 'voucher.mediaAssetId')
  }

  private normalizePaidAt(value: unknown, now: Date): Date {
    if (typeof value !== 'string') return purchaseOrderValidationFailure('paidAt')
    const paidAt = new Date(value)
    if (
      !Number.isFinite(paidAt.getTime())
      || paidAt.toISOString() !== value
      || paidAt.getTime() > now.getTime()
    ) {
      return purchaseOrderValidationFailure(
        'paidAt',
        '付款时间必须是有效且不晚于当前时间的 UTC 时间',
      )
    }
    return paidAt
  }

  /** 在锁定销售来源行之前先按数据范围确认采购单可见，避免为不可见订单加行锁。 */
  private async requireVisibleOrder(
    transaction: Prisma.TransactionClient,
    purchaseOrderId: string,
    scope: DataScope,
    actorUserId: string,
  ): Promise<void> {
    const visible = await transaction.purchaseOrder.findFirst({
      where: { id: purchaseOrderId, ...purchaseOrderScopeWhere(scope, actorUserId) },
      select: { id: true },
    })
    if (visible === null) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'PURCHASE_ORDER_NOT_FOUND',
        '采购订单不存在',
      )
    }
  }

  private async lockSourceSalesLines(
    transaction: Prisma.TransactionClient,
    purchaseOrderId: string,
  ): Promise<void> {
    const rows = await transaction.purchaseOrderLine.findMany({
      where: { purchaseOrderId, sourceSalesOrderLineId: { not: null } },
      select: { sourceSalesOrderLineId: true },
    })
    const sourceIds = [...new Set(rows.flatMap(row => (
      row.sourceSalesOrderLineId === null ? [] : [row.sourceSalesOrderLineId]
    )))].sort()
    if (sourceIds.length === 0) return
    const ids = sourceIds.map(id => Prisma.sql`CAST(${id} AS uuid)`)
    await transaction.$queryRaw(Prisma.sql`
      SELECT "id"
      FROM "sales_order_lines"
      WHERE "id" IN (${Prisma.join(ids)})
      ORDER BY "id"
      FOR UPDATE
    `)
  }

  private async lockOrder(
    transaction: Prisma.TransactionClient,
    purchaseOrderId: string,
    scope: DataScope,
    actorUserId: string,
  ): Promise<MutablePurchaseOrder> {
    // 行锁查询本身带上归属条件，不可见采购单不会进入后续状态和版本校验。
    const scopeFilter = scope === 'SELF'
      ? Prisma.sql`
          AND EXISTS (
            SELECT 1
            FROM "sales_orders" AS scope_order
            WHERE scope_order."id" = purchase_order."sales_order_id"
              AND scope_order."issuer_user_id" = CAST(${actorUserId} AS uuid)
          )
        `
      : Prisma.empty
    const locks = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
      SELECT purchase_order."id"
      FROM "purchase_orders" AS purchase_order
      WHERE purchase_order."id" = CAST(${purchaseOrderId} AS uuid)
      ${scopeFilter}
      FOR UPDATE
    `)
    if (locks.length !== 1) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'PURCHASE_ORDER_NOT_FOUND',
        '采购订单不存在',
      )
    }
    const order = await transaction.purchaseOrder.findFirst({
      where: { id: purchaseOrderId, ...purchaseOrderScopeWhere(scope, actorUserId) },
      select: {
        id: true,
        orderNo: true,
        orderStatus: true,
        fulfillmentStatus: true,
        paymentStatus: true,
        lineSubtotalAmount: true,
        purchaseTotalAmount: true,
        depositDueAmount: true,
        balanceDueAmount: true,
        purchaseType: true,
        salesOrderId: true,
        version: true,
        productMode: true,
        supplierValue: true,
        customSupplierName: true,
        currencyCode: true,
        createdByUserId: true,
        createRequestFingerprintHash: true,
        createRequestFingerprintVersion: true,
        orderDate: true,
        shippingMarkText: true,
        shippingMarkIssuanceId: true,
        _count: { select: { parts: true } },
      },
    })
    if (order === null) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'PURCHASE_ORDER_NOT_FOUND',
        '采购订单不存在',
      )
    }
    return order
  }

  private async readPaidAmount(
    transaction: Prisma.TransactionClient,
    purchaseOrderId: string,
  ): Promise<string> {
    const aggregate = await transaction.purchaseOrderPayment.aggregate({
      where: { purchaseOrderId, voidedAt: null },
      _sum: { amount: true },
    })
    return effectivePaidAmount(aggregate)
  }

  private async writePaymentAndOrderStatus(
    transaction: Prisma.TransactionClient,
    context: PurchaseOrderMutationContext,
    order: MutablePurchaseOrder,
    newStatus: PurchaseOrderPaymentStatus,
    reason: string,
  ): Promise<void> {
    const newOrderStatus = derivePurchaseOrderStatus({
      orderStatus: order.orderStatus,
      fulfillmentStatus: order.fulfillmentStatus,
      paymentStatus: newStatus,
    })
    // 付款作废可能让完成订单重新打开。付款与订单状态必须在同一次 UPDATE 中
    // 写入，否则数据库的完成态 CHECK 会拒绝中间不一致状态。
    await transaction.purchaseOrder.update({
      where: { id: order.id },
      data: {
        orderStatus: newOrderStatus,
        paymentStatus: newStatus,
        version: { increment: 1 },
      },
    })
    if (newStatus !== order.paymentStatus) {
      await transaction.purchaseOrderStatusHistory.create({ data: {
        purchaseOrderId: order.id,
        dimension: 'PAYMENT',
        fromStatus: order.paymentStatus,
        toStatus: newStatus,
        reason,
        changedByUserId: context.actorUserId,
      } })
    }
    await this.recordAutomaticOrderStatusChange(
      transaction,
      context,
      order,
      newOrderStatus,
      'PAYMENT',
    )
  }

  private async recordAutomaticOrderStatusChange(
    transaction: Prisma.TransactionClient,
    context: PurchaseOrderMutationContext,
    order: MutablePurchaseOrder,
    newStatus: PurchaseOrderStatus,
    trigger: AutomaticOrderStatusTrigger,
  ): Promise<void> {
    if (newStatus === order.orderStatus) return
    await transaction.purchaseOrderStatusHistory.create({ data: {
      purchaseOrderId: order.id,
      dimension: 'ORDER',
      fromStatus: order.orderStatus,
      toStatus: newStatus,
      // 只为本次真实发生的自动转换生成原因；历史空值由展示层明确标记，不回填。
      reason: newStatus === 'COMPLETED'
        ? `${trigger === 'FULFILLMENT' ? '签收' : trigger === 'PAYMENT' ? '付款' : '金额修订'}后满足已签收且已付清，系统自动完成采购订单`
        : trigger === 'AMOUNT_REVISION'
          ? '金额修订后不再满足已付清，系统将采购订单恢复为已确认'
          : '付款作废后不再满足已付清，系统将采购订单恢复为已确认',
      changedByUserId: context.actorUserId,
    } })
    await this.recordAudit(transaction, context, {
      eventType: AuditEventType.PURCHASE_ORDER_ORDER_STATUS_CHANGED,
      targetId: order.id,
      metadata: {
        automatic: true,
        fromStatus: order.orderStatus,
        toStatus: newStatus,
        trigger,
      },
    })
    if (newStatus === 'COMPLETED') {
      const completedDocuments = await transaction.purchaseOrderDocument.findMany({
        where: {
          purchaseOrderId: order.id,
          detachedAt: null,
          documentType: { in: ['PAYMENT_VOUCHER', 'DELIVERY_RECEIPT'] },
        },
        orderBy: { createdAt: 'asc' },
        select: { mediaAssetId: true, documentType: true },
      })
      await this.notifications.publish({
        eventType: 'PURCHASE_ORDER_COMPLETED',
        source: { type: 'PURCHASE_ORDER', id: order.id },
        target: { kind: 'USERS', userIds: [order.createdByUserId] },
        variables: {
          occurredAt: notificationTime(new Date()),
          orderDate: formatNotificationDate(order.orderDate),
          orderNo: order.orderNo,
          orderStatus: purchaseOrderStatusLabel(newStatus),
          paymentStatus: purchaseOrderPaymentStatusLabel(order.paymentStatus),
          shippingMark: order.shippingMarkText ?? '—',
          vendorName: await this.notificationVendorName(transaction, order),
        },
        media: completedDocuments.map(document => ({
          assetId: document.mediaAssetId,
          sourceKey: document.documentType === 'PAYMENT_VOUCHER'
            ? 'purchase.paymentVoucher'
            : 'purchase.deliveryReceipt',
        })),
        dedupeKey: `purchase-order-completed:${order.id}`,
        priority: 'NORMAL',
        requestedByUserId: context.actorUserId,
      }, { transaction })
    }
  }

  /**
   * 通知里的供货方名称必须与复制文案抬头一致：字典值取显示名，自定义名称原样返回，
   * 字典项停用或无法解析时回退存储值。五个采购事件发布点共用同一口径。
   */
  private async notificationVendorName(
    transaction: Prisma.TransactionClient,
    order: { readonly supplierValue?: string | null, readonly customSupplierName?: string | null },
  ): Promise<string> {
    if (!order.supplierValue) {
      return order.customSupplierName ?? '—'
    }
    const resolution = await this.dictionaryLookup.resolveStoredValueInTransaction(transaction, {
      dictionaryCode: SUPPLIER_DICTIONARY_CODE,
      value: order.supplierValue,
    })
    return resolution.known ? resolution.label : order.supplierValue
  }

  private recordAudit(
    transaction: Prisma.TransactionClient,
    context: PurchaseOrderMutationContext,
    input: {
      readonly eventType: AuditEventType
      readonly targetId: string
      readonly metadata: Record<string, string | number | boolean | null>
    },
  ): Promise<unknown> {
    return this.audit.record(transaction, {
      eventType: input.eventType,
      outcome: AuditOutcome.SUCCESS,
      actorType: AuditActorType.USER,
      actorUserId: context.actorUserId,
      targetType: 'PURCHASE_ORDER',
      targetId: input.targetId,
      requestId: context.requestId,
      metadata: input.metadata,
    })
  }
}
