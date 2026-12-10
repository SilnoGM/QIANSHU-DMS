import { assertReceiptCapacity, receiptFailure } from './receipts/sales-receipt-money'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from './receipts/sales-receipt-status'
import { HttpStatus, Inject, Injectable, Optional } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
  type SalesOrderFulfillmentStatus,
  type SalesOrderPaymentStatus,
  type SalesOrderStatus,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  salesOrderFulfillmentStatusLabel,
  salesOrderPaymentStatusLabel,
  salesOrderStatusLabel,
} from '../notifications/notification-display-labels'
import { salesOrderScopeWhere } from './sales-order-access'
import {
  DictionaryLookupService,
} from '../dictionaries/dictionary-lookup.service'
import {
  MediaAssetService,
} from '../media/media-asset.service'
import {
  deriveSalesOrderPaymentStatus,
  validateSalesOrderPaymentTermsAmounts,
} from './domain/sales-order-decimal'
import {
  salesOrderRuleFailure,
  salesOrderValidationFailure,
} from './domain/sales-order-errors'
import {
  assertSalesOrderFulfillmentTransition,
  assertSalesOrderStatusTransition,
} from './domain/sales-order-state-machine'
import { isCanonicalSalesOrderActorId } from './sales-order-command.normalizer'
import { SalesOrderAutomaticStateService } from './sales-order-automatic-state.service'
import { ShipmentStorageService } from '../shipment-storage/shipment-storage.service'
import {
  assertSalesOrderPurchaseFulfillment,
  lockSalesOrderPurchaseDependencies,
} from './sales-order-purchase-fulfillment'
import { deliverAllShipmentsForOrderSign } from './sales-order-shipment-delivery'
import {
  SalesOrderQueryService,
  type SalesOrderDetail,
} from './sales-order-query.service'

const ORDER_STATUSES = new Set<SalesOrderStatus>([
  'DRAFT',
  'CONFIRMED',
  'PENDING_RECONCILIATION',
  'COMPLETED',
  'CANCELLED',
  'TERMINATED',
])
const FULFILLMENT_STATUSES = new Set<SalesOrderFulfillmentStatus>([
  'PENDING',
  'PREPARING',
  'LAND_TRANSIT',
  'WAREHOUSE_ARRIVED',
  'SEA_TRANSIT',
  'SIGNED',
])
const UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const NOTIFICATION_TIME_FORMAT = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  day: '2-digit', hour: '2-digit', hourCycle: 'h23', minute: '2-digit', month: '2-digit', timeZone: 'Asia/Shanghai', year: 'numeric',
})
function notificationTime(value: Date): string {
  const parts = new Map(NOTIFICATION_TIME_FORMAT.formatToParts(value).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}

export interface SalesOrderMutationContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface SalesOrderMutationDependencies {
  readonly now: () => Date
}

const DEFAULT_DEPENDENCIES: SalesOrderMutationDependencies = {
  now: () => new Date(),
}

const SALES_ORDER_MUTATION_DEPENDENCIES = Symbol(
  'qianshu.sales-order.mutation-dependencies',
)

type MutableOrderRow = Prisma.SalesOrderGetPayload<{
  select: {
    id: true
    orderNo: true
    issuerUserId: true
    orderStatus: true
    fulfillmentStatus: true
    paymentStatus: true
    currencyCode: true
    currency: { select: { symbol: true, minorUnit: true } }
    lineSubtotalAmount: true
    agreedTotalAmount: true
    depositDueAmount: true
    balanceDueAmount: true
    customerName: true
    customerPhone: true
    version: true
  }
}>

function validateContext(
  context: SalesOrderMutationContext,
): SalesOrderMutationContext {
  if (
    !isCanonicalSalesOrderActorId(context.actorUserId)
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
    return salesOrderValidationFailure(field, '必须是规范的小写 UUID v4')
  }
  return value
}

function requireRecord(
  value: unknown,
  field = 'body',
): Readonly<Record<string, unknown>> {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return salesOrderValidationFailure(field)
  }
  return value as Readonly<Record<string, unknown>>
}

function requireText(
  value: unknown,
  field: string,
  maximum: number,
): string {
  if (typeof value !== 'string') return salesOrderValidationFailure(field)
  const normalized = value.trim().normalize('NFKC')
  if ([...normalized].length < 1 || [...normalized].length > maximum) {
    return salesOrderValidationFailure(field)
  }
  return normalized
}

function optionalText(
  value: unknown,
  field: string,
  maximum: number,
): string | null {
  return value === null || value === undefined
    ? null
    : requireText(value, field, maximum)
}

function fixed2(value: { toFixed(decimalPlaces: number): string }): string {
  return value.toFixed(2)
}

function effectiveReceivedAmount(
  aggregate: { readonly _sum: { readonly amount: { toFixed(decimalPlaces: number): string } | null } },
): string {
  return aggregate._sum.amount === null ? '0.00' : fixed2(aggregate._sum.amount)
}

/**
 * 变更原因属于需要长期留存的业务快照，因此直接使用订单当时关联的货币符号与
 * 小数位规则生成文本。这里全程处理十进制字符串，不转成 number，避免大金额
 * 在添加千分位时发生精度损失。
 */
@Injectable()
export class SalesOrderMutationService {
  private readonly dependencies: SalesOrderMutationDependencies

  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly mediaAsset: MediaAssetService,
    private readonly dictionaryLookup: DictionaryLookupService,
    private readonly query: SalesOrderQueryService,
    private readonly automaticState: SalesOrderAutomaticStateService,
    private readonly shipmentStorage: ShipmentStorageService,
    @Optional()
    @Inject(SALES_ORDER_MUTATION_DEPENDENCIES)
    dependencyOverrides: Partial<SalesOrderMutationDependencies> = {},
    private readonly dataScope: DataScopeService = dataScopeFallback(),
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {
    this.dependencies = Object.freeze({
      ...DEFAULT_DEPENDENCIES,
      ...dependencyOverrides,
    })
  }

  async updateOrderStatus(
    context: SalesOrderMutationContext,
    rawSalesOrderId: unknown,
    input: unknown,
  ): Promise<SalesOrderDetail> {
    const trusted = validateContext(context)
    const salesOrderId = requireUuid(rawSalesOrderId, 'salesOrderId')
    const body = requireRecord(input)
    if (
      typeof body.toStatus !== 'string'
      || !ORDER_STATUSES.has(body.toStatus as SalesOrderStatus)
    ) {
      return salesOrderValidationFailure('toStatus')
    }
    const toStatus = body.toStatus as SalesOrderStatus
    // 已完成是派生态：只由自动状态服务在「对账已完结」时推进，手工入口一律拒绝。
    if (toStatus === 'COMPLETED') {
      return salesOrderRuleFailure(
        'SALES_ORDER_COMPLETION_IS_AUTOMATIC',
        '已完成由系统在对账完成后自动推进，不支持手动设置',
      )
    }
    const reason = optionalText(body.reason, 'reason', 500)
    if (toStatus === 'TERMINATED' && reason === null) {
      return salesOrderRuleFailure(
        'SALES_ORDER_TERMINATION_REASON_REQUIRED',
        '终止订单必须填写原因',
      )
    }
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      const order = await this.lockOrder(
        transaction,
        salesOrderId,
        trusted.actorUserId,
      )
      // 已完成是终态：唯一合法回退是「作废收款后不再付清」并由收款服务重开，
      // 手工流转一律拒绝（不能借状态机之外的回退能力重开已封单的订单）。
      if (order.orderStatus === 'COMPLETED') {
        return salesOrderRuleFailure(
          'SALES_ORDER_COMPLETED_IS_FINAL',
          '已完成订单不能手工流转状态',
        )
      }
      const receivedAmount = await this.readReceivedAmount(transaction, salesOrderId)
      if ((toStatus === 'CANCELLED' || toStatus === 'TERMINATED')
        && await transaction.salesReceiptRequest.count({ where: { salesOrderId, status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } } }) > 0) {
        receiptFailure('SALES_RECEIPT_STATE_CHANGED', '订单仍有处理中的收款，请先处理申请', HttpStatus.CONFLICT)
      }
      assertSalesOrderStatusTransition(order.orderStatus, toStatus, {
        activeReceivedAmount: receivedAmount,
        fulfillmentStatus: order.fulfillmentStatus,
        paymentStatus: order.paymentStatus,
      })
      if (toStatus === 'CANCELLED') {
        // 已取消的采购单属于历史记录，不再占用销售订单的取消资格。
        const activePurchaseOrderCount = await transaction.purchaseOrder.count({
          where: {
            salesOrderId,
            purchaseType: 'SALES_LINKED',
            orderStatus: { not: 'CANCELLED' },
          },
        })
        if (activePurchaseOrderCount > 0) {
          return salesOrderRuleFailure(
            'SALES_ORDER_CANCEL_HAS_PURCHASE_ORDERS',
            `该销售订单下仍有 ${activePurchaseOrderCount} 张未取消的采购单，请先处理采购单后再取消订单`,
          )
        }
        // 取消前强制回收本单已认领的寄仓货件；与取消同事务，失败则整单取消回滚。
        await this.shipmentStorage.returnClaimedShipmentsForCancellation(
          transaction,
          trusted,
          salesOrderId,
          reason,
        )
        // 直接货物对换没有寄仓记录，回收逻辑看不到；任何仍归属本单、但不是本单采购来源的货件都必须阻断。
        const crossOwnedShipmentCount = await transaction.purchaseOrderPart.count({
          where: {
            status: 'ACTIVE',
            ownershipCurrent: {
              ownerType: 'SALES_ORDER',
              ownerSalesOrderId: salesOrderId,
              state: 'ACTIVE',
            },
            purchaseOrder: { salesOrderId: { not: salesOrderId } },
          },
        })
        if (crossOwnedShipmentCount > 0) {
          return salesOrderRuleFailure(
            'SALES_ORDER_CANCEL_SWAP_PENDING',
            '该销售单存在货物对换转入的货件，请先处理对换货件后再取消',
          )
        }
      }
      if (toStatus === 'TERMINATED') {
        const crossOwnedShipmentCount = await transaction.purchaseOrderPart.count({
          where: {
            status: 'ACTIVE',
            ownershipCurrent: {
              ownerType: 'SALES_ORDER',
              ownerSalesOrderId: salesOrderId,
              state: 'ACTIVE',
            },
            purchaseOrder: { salesOrderId: { not: salesOrderId } },
          },
        })
        if (crossOwnedShipmentCount > 0) {
          return salesOrderRuleFailure(
            'SALES_ORDER_TERMINATION_SWAP_PENDING',
            '该销售单存在货物对换转入的货件，请先处理对换货件后再终止',
          )
        }
      }
      await transaction.salesOrder.update({
        where: { id: salesOrderId },
        data: { orderStatus: toStatus, version: { increment: 1 } },
      })
      await transaction.salesOrderStatusHistory.create({ data: {
        salesOrderId,
        dimension: 'ORDER',
        fromStatus: order.orderStatus,
        toStatus,
        reason,
        changedByUserId: trusted.actorUserId,
      } })
      await this.recordAudit(transaction, trusted, {
        eventType: toStatus === 'TERMINATED'
          ? AuditEventType.SALES_ORDER_TERMINATED
          : AuditEventType.SALES_ORDER_ORDER_STATUS_CHANGED,
        targetId: salesOrderId,
        metadata: {
          fromStatus: order.orderStatus,
          toStatus,
          ...(reason === null ? {} : { reason }),
        },
      })
      if (toStatus === 'TERMINATED') {
        await this.notifications.publish({
          eventType: 'SALES_ORDER_TERMINATED',
          source: { type: 'SALES_ORDER', id: salesOrderId },
          target: { kind: 'ROLE', roleCodes: ['purchasing_staff'] },
          variables: {
            agreedTotalAmount: order.agreedTotalAmount.toFixed(2),
            currencyCode: order.currencyCode,
            customerName: order.customerName,
            customerPhone: order.customerPhone,
            fulfillmentStatus: salesOrderFulfillmentStatusLabel(order.fulfillmentStatus),
            occurredAt: notificationTime(new Date()),
            orderNo: order.orderNo,
            orderStatus: salesOrderStatusLabel(order.orderStatus),
            paymentStatus: salesOrderPaymentStatusLabel(order.paymentStatus),
            reason: reason ?? '订单已终止',
          },
          dedupeKey: `sales-order-terminated:${salesOrderId}`,
          requestedByUserId: trusted.actorUserId,
        }, { transaction })
      }
    })
    return this.query.getById(salesOrderId, trusted.actorUserId)
  }

  async updateFulfillmentStatus(
    context: SalesOrderMutationContext,
    rawSalesOrderId: unknown,
    input: unknown,
  ): Promise<SalesOrderDetail> {
    const trusted = validateContext(context)
    const salesOrderId = requireUuid(rawSalesOrderId, 'salesOrderId')
    const body = requireRecord(input)
    if (
      typeof body.toStatus !== 'string'
      || !FULFILLMENT_STATUSES.has(
        body.toStatus as SalesOrderFulfillmentStatus,
      )
    ) {
      return salesOrderValidationFailure('toStatus')
    }
    const toStatus = body.toStatus as SalesOrderFulfillmentStatus
    const reason = optionalText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      if (toStatus === 'PREPARING' || toStatus === 'LAND_TRANSIT') {
        await lockSalesOrderPurchaseDependencies(transaction, salesOrderId)
      }
      const order = await this.lockOrder(
        transaction,
        salesOrderId,
        trusted.actorUserId,
      )
      if (order.orderStatus === 'CANCELLED') {
        return salesOrderRuleFailure(
          'SALES_ORDER_CANCELLED',
          '已取消订单不能继续履约',
        )
      }
      if (order.orderStatus === 'COMPLETED') {
        return salesOrderRuleFailure(
          'SALES_ORDER_COMPLETED',
          '已完成订单不能继续履约',
        )
      }
      const receiptCount = toStatus === 'SIGNED'
        ? await transaction.salesOrderDocument.count({
            where: {
              salesOrderId,
              documentType: 'DELIVERY_RECEIPT',
              detachedAt: null,
            },
          })
        : 0
      assertSalesOrderFulfillmentTransition(
        order.fulfillmentStatus,
        toStatus,
        { hasActiveDeliveryReceipt: receiptCount > 0 },
      )
      if (toStatus === 'PREPARING' || toStatus === 'LAND_TRANSIT') {
        await assertSalesOrderPurchaseFulfillment(transaction, salesOrderId, toStatus)
      }
      // 订单签收必须同步签收其下全部有效货件；任一货件未装柜或待审核则整单回滚。
      const deliveredPartCount = toStatus === 'SIGNED'
        ? await deliverAllShipmentsForOrderSign(
            transaction,
            this.audit,
            trusted,
            salesOrderId,
          )
        : 0
      await transaction.salesOrder.update({
        where: { id: salesOrderId },
        data: { fulfillmentStatus: toStatus, version: { increment: 1 } },
      })
      await transaction.salesOrderStatusHistory.create({ data: {
        salesOrderId,
        dimension: 'FULFILLMENT',
        fromStatus: order.fulfillmentStatus,
        toStatus,
        reason,
        changedByUserId: trusted.actorUserId,
      } })
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.SALES_ORDER_FULFILLMENT_STATUS_CHANGED,
        targetId: salesOrderId,
        metadata: {
          fromStatus: order.fulfillmentStatus,
          toStatus,
          ...(toStatus === 'SIGNED' ? { deliveredPartCount } : {}),
        },
      })
      // 在同一事务内重新读取更新后的三个状态维度，避免调用方凭旧快照判断。
      await this.automaticState.advanceWhenEligible(
        transaction,
        trusted,
        salesOrderId,
        'FULFILLMENT',
      )
      if (toStatus === 'SIGNED') {
        const deliveryReceipts = await transaction.salesOrderDocument.findMany({
          where: { salesOrderId, documentType: 'DELIVERY_RECEIPT', detachedAt: null },
          orderBy: { createdAt: 'asc' },
          select: { mediaAssetId: true },
        })
        await this.notifications.publish({
          eventType: 'SHIPMENT_SIGNED',
          source: { type: 'SALES_ORDER', id: salesOrderId },
          target: { kind: 'USERS', userIds: [order.issuerUserId] },
          variables: {
            agreedTotalAmount: order.agreedTotalAmount.toFixed(2),
            currencyCode: order.currencyCode,
            customerName: order.customerName,
            customerPhone: order.customerPhone,
            fulfillmentStatus: salesOrderFulfillmentStatusLabel(order.fulfillmentStatus),
            occurredAt: notificationTime(new Date()),
            orderNo: order.orderNo,
            orderStatus: salesOrderStatusLabel(order.orderStatus),
            paymentStatus: salesOrderPaymentStatusLabel(order.paymentStatus),
          },
          media: deliveryReceipts.map(document => ({
            assetId: document.mediaAssetId,
            sourceKey: 'salesOrder.deliveryReceipt',
          })),
          dedupeKey: `shipment-signed:${salesOrderId}:v${order.version + 1}`,
          priority: 'NORMAL',
          requestedByUserId: trusted.actorUserId,
        }, { transaction })
      }
    })
    return this.query.getById(salesOrderId, trusted.actorUserId)
  }

  async updatePaymentTerms(
    context: SalesOrderMutationContext,
    rawSalesOrderId: unknown,
    input: unknown,
  ): Promise<SalesOrderDetail> {
    const trusted = validateContext(context)
    const salesOrderId = requireUuid(rawSalesOrderId, 'salesOrderId')
    const body = requireRecord(input)
    const reason = requireText(body.reason, 'reason', 500)
    await this.prisma.$transaction(async transaction => {
      await applyTransactionTimeouts(transaction)
      // 先锁该订单已有结算所属的对账批次，再锁订单：与对账完成/确认结算的
      // 「批次 → 销售订单」锁序一致，避免改总额与并发的批次入账互相绕过。
      await this.lockPaymentTermsSettlementBatches(transaction, salesOrderId)
      const order = await this.lockOrder(
        transaction,
        salesOrderId,
        trusted.actorUserId,
      )
      if (order.orderStatus !== 'CONFIRMED') {
        return salesOrderRuleFailure(
          'SALES_ORDER_PAYMENT_TERMS_NOT_EDITABLE',
          '只有已确认订单可以修改约定收款',
        )
      }
      const amounts = validateSalesOrderPaymentTermsAmounts({
        lineSubtotalAmount: fixed2(order.lineSubtotalAmount),
        agreedTotalAmount: body.agreedTotalAmount,
        depositDueAmount: body.depositDueAmount,
        balanceDueAmount: body.balanceDueAmount,
      })
      const currentAgreedTotalAmount = fixed2(order.agreedTotalAmount)
      const totalChanged = amounts.agreedTotalAmount !== currentAgreedTotalAmount
      if (
        !totalChanged
        && amounts.depositDueAmount === fixed2(order.depositDueAmount)
        && amounts.balanceDueAmount === fixed2(order.balanceDueAmount)
      ) {
        return salesOrderRuleFailure(
          'SALES_ORDER_PAYMENT_TERMS_UNCHANGED',
          '收款约定没有变化，无需保存',
        )
      }
      const receivedAmount = await this.readReceivedAmount(transaction, salesOrderId)
      const pending = await transaction.salesReceiptRequest.aggregate({ where: { salesOrderId, status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } }, _sum: { amount: true } })
      assertReceiptCapacity(amounts.agreedTotalAmount, receivedAmount, pending._sum.amount?.toFixed(2) ?? '0.00')
      let supersededSettlementCount = 0
      if (totalChanged) {
        supersededSettlementCount = await this.supersedeActiveSettlementsForPaymentTerms(
          transaction,
          salesOrderId,
        )
      }
      const newPaymentStatus = deriveSalesOrderPaymentStatus(
        amounts.agreedTotalAmount,
        receivedAmount,
      )
      const adjustmentAmount = new Prisma.Decimal(amounts.agreedTotalAmount)
        .minus(fixed2(order.lineSubtotalAmount))
        .toFixed(2)
      await transaction.salesOrderAmountRevision.create({ data: {
        salesOrderId,
        oldLineSubtotalAmount: fixed2(order.lineSubtotalAmount),
        oldAgreedTotalAmount: currentAgreedTotalAmount,
        oldDepositDueAmount: fixed2(order.depositDueAmount),
        oldBalanceDueAmount: fixed2(order.balanceDueAmount),
        newLineSubtotalAmount: amounts.lineSubtotalAmount,
        newAgreedTotalAmount: amounts.agreedTotalAmount,
        newDepositDueAmount: amounts.depositDueAmount,
        newBalanceDueAmount: amounts.balanceDueAmount,
        reason,
        changedByUserId: trusted.actorUserId,
      } })
      await transaction.salesOrder.update({
        where: { id: salesOrderId },
        data: {
          agreedTotalAmount: amounts.agreedTotalAmount,
          depositDueAmount: amounts.depositDueAmount,
          balanceDueAmount: amounts.balanceDueAmount,
          paymentStatus: newPaymentStatus,
          version: { increment: 1 },
        },
      })
      if (newPaymentStatus !== order.paymentStatus) {
        await transaction.salesOrderStatusHistory.create({ data: {
          salesOrderId,
          dimension: 'PAYMENT',
          fromStatus: order.paymentStatus,
          toStatus: newPaymentStatus,
          reason: '修改付款约定后系统重新计算付款状态',
          changedByUserId: trusted.actorUserId,
        } })
      }
      await this.recordAudit(transaction, trusted, {
        eventType: AuditEventType.SALES_ORDER_PAYMENT_TERMS_UPDATED,
        targetId: salesOrderId,
        metadata: {
          reasonProvided: true,
          oldAgreedTotalAmount: currentAgreedTotalAmount,
          newAgreedTotalAmount: amounts.agreedTotalAmount,
          lineSubtotalAmount: amounts.lineSubtotalAmount,
          adjustmentAmount,
          oldDepositDueAmount: fixed2(order.depositDueAmount),
          newDepositDueAmount: amounts.depositDueAmount,
          supersededSettlementCount,
        },
      })
      await this.automaticState.advanceWhenEligible(
        transaction,
        trusted,
        salesOrderId,
        'PAYMENT_TERMS',
      )
    })
    return this.query.getById(salesOrderId, trusted.actorUserId)
  }

  recordPayment(
    context: SalesOrderMutationContext,
    rawSalesOrderId: unknown,
    input: unknown,
  ): Promise<SalesOrderDetail> {
    void context
    void rawSalesOrderId
    void input
    return Promise.reject(new ApiException(HttpStatus.CONFLICT, 'SALES_ORDER_RECEIPT_REVIEW_REQUIRED', '收款必须提交财务审核，请刷新后重试'))
  }

  voidPayment(
    context: SalesOrderMutationContext,
    rawSalesOrderId: unknown,
    rawPaymentId: unknown,
    input: unknown,
  ): Promise<SalesOrderDetail> {
    void context
    void rawSalesOrderId
    void rawPaymentId
    void input
    return Promise.reject(new ApiException(HttpStatus.CONFLICT, 'SALES_ORDER_RECEIPT_REVIEW_REQUIRED', '请通过财务纠错入口作废正式收款'))
  }

  private async lockOrder(
    transaction: Prisma.TransactionClient,
    salesOrderId: string,
    actorUserId: string,
  ): Promise<MutableOrderRow> {
    const scope = await this.dataScope.resolveInTransaction(
      transaction,
      actorUserId,
    )
    const scopeSql = scope === 'SELF'
      ? Prisma.sql`AND "issuer_user_id" = CAST(${actorUserId} AS uuid)`
      : Prisma.sql``
    const locks = await transaction.$queryRaw<Array<{ id: string }>>(Prisma.sql`
      SELECT "id"
      FROM "sales_orders"
      WHERE "id" = CAST(${salesOrderId} AS uuid)
      ${scopeSql}
      FOR UPDATE
    `)
    if (locks.length !== 1) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'SALES_ORDER_NOT_FOUND',
        '销售订单不存在',
      )
    }
    const order = await transaction.salesOrder.findFirst({
      where: { id: salesOrderId, ...salesOrderScopeWhere(scope, actorUserId) },
      select: {
        id: true,
        orderNo: true,
        issuerUserId: true,
        orderStatus: true,
        fulfillmentStatus: true,
        paymentStatus: true,
        currencyCode: true,
        currency: { select: { symbol: true, minorUnit: true } },
        lineSubtotalAmount: true,
        agreedTotalAmount: true,
        depositDueAmount: true,
        balanceDueAmount: true,
        customerName: true,
        customerPhone: true,
        version: true,
      },
    })
    if (order === null) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'SALES_ORDER_NOT_FOUND',
        '销售订单不存在',
      )
    }
    return order
  }

  private async readReceivedAmount(
    transaction: Prisma.TransactionClient,
    salesOrderId: string,
  ): Promise<string> {
    const aggregate = await transaction.salesOrderPayment.aggregate({
      where: { salesOrderId, voidedAt: null },
      _sum: { amount: true },
    })
    return effectiveReceivedAmount(aggregate)
  }

  /**
   * 锁定该订单已有结算所属的对账批次。对账完成与确认结算都会先锁批次、再动
   * 销售订单；这里沿用同一锁序，避免改总额与并发的批次入账互相看到半成品状态。
   */
  private async lockPaymentTermsSettlementBatches(
    transaction: Prisma.TransactionClient,
    salesOrderId: string,
  ): Promise<void> {
    await transaction.$queryRaw(Prisma.sql`
      SELECT b."id"
      FROM "slh_reconciliation_batches" b
      WHERE b."id" IN (
        SELECT DISTINCT s."batch_id"
        FROM "slh_reconciliation_settlements" s
        WHERE s."sales_order_id" = CAST(${salesOrderId} AS uuid)
      )
      ORDER BY b."id"
      FOR UPDATE OF b
    `)
  }

  /**
   * 调整应收总额会改变该订单在所有进行中批次的超收判定与结算销售额快照。
   * 已完成批次或已入账结算不可回退，直接拒绝；进行中批次的有效结算统一作废并
   * 清掉核对标记，要求财务按新总额重新核对。只调整定金/尾款时不触发这里。
   */
  private async supersedeActiveSettlementsForPaymentTerms(
    transaction: Prisma.TransactionClient,
    salesOrderId: string,
  ): Promise<number> {
    const locked = await transaction.slhReconciliationSettlement.findFirst({
      where: {
        salesOrderId,
        OR: [
          { batch: { completedAt: { not: null } } },
          { batchLine: { is: { fundPostedAt: { not: null } } } },
        ],
      },
      select: { id: true },
    })
    if (locked !== null) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        'SALES_ORDER_PAYMENT_TERMS_SETTLEMENT_LOCKED',
        '该订单已有完成批次或已入账的对账结算，不能调整约定总价',
      )
    }
    const active = await transaction.slhReconciliationSettlement.findMany({
      where: {
        salesOrderId,
        status: 'ACTIVE',
        batch: { completedAt: null },
      },
      select: { id: true, batchLineId: true, billLineId: true },
    })
    if (active.length === 0) {
      return 0
    }
    await transaction.slhReconciliationSettlement.updateMany({
      where: { id: { in: active.map(settlement => settlement.id) } },
      data: { status: 'SUPERSEDED' },
    })
    await transaction.slhReconciliationBatchLine.updateMany({
      where: { id: { in: [...new Set(active.map(settlement => settlement.batchLineId))] } },
      data: { reconciledAt: null, reconciledById: null },
    })
    await transaction.slhBillLine.updateMany({
      where: { id: { in: [...new Set(active.map(settlement => settlement.billLineId))] } },
      data: { reconciledAt: null },
    })
    return active.length
  }

  private async writePaymentStatus(
    transaction: Prisma.TransactionClient,
    context: SalesOrderMutationContext,
    order: MutableOrderRow,
    newStatus: SalesOrderPaymentStatus,
    reason: string | null = null,
  ): Promise<void> {
    await transaction.salesOrder.update({
      where: { id: order.id },
      data: { paymentStatus: newStatus, version: { increment: 1 } },
    })
    if (newStatus === order.paymentStatus) return
    await transaction.salesOrderStatusHistory.create({ data: {
      salesOrderId: order.id,
      dimension: 'PAYMENT',
      fromStatus: order.paymentStatus,
      toStatus: newStatus,
      reason,
      changedByUserId: context.actorUserId,
    } })
  }

  private recordAudit(
    transaction: Prisma.TransactionClient,
    context: SalesOrderMutationContext,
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
      targetType: 'SALES_ORDER',
      targetId: input.targetId,
      requestId: context.requestId,
      metadata: input.metadata,
    })
  }
}
