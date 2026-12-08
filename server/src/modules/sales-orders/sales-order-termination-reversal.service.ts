import { createHash } from 'node:crypto'

import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
  type SalesOrderFulfillmentStatus,
  type SalesOrderStatus,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import {
  hasPersistenceCode,
  hasPersistenceConstraint,
  readPersistenceErrorFacts,
} from '../../infrastructure/database/persistence-error-facts'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService } from '../access-control/data-scope.service'
import type { DataScope } from '../access-control/data-scope'
import { AuditService } from '../audit/audit.service'
import { ShipmentOwnershipService } from '../shipment-ownership/shipment-ownership.service'
import {
  ShipmentStorageCostService,
  totalCostFromSnapshot,
} from '../shipment-storage/shipment-storage-cost.service'
import { parseSalesOrderIdempotencyKey } from './sales-order-command.normalizer'
import { salesOrderScopeWhere } from './sales-order-access'
import type {
  SalesOrderTerminationReversalBlockerDto,
  SalesOrderTerminationReversalContextDto,
  SalesOrderTerminationReversalRequestDto,
  SalesOrderTerminationReversalResultDto,
  SalesOrderTerminationReversalStorageDto,
} from './dto/sales-order-termination-reversal.dto'

export interface SalesOrderTerminationReversalContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface ReversalBlocker {
  readonly code: string
  readonly message: string
}

interface ReversalStoragePlan {
  readonly id: string
  readonly shipmentId: string
  readonly shipmentNo: string | null
  readonly shippingMarkText: string | null
  readonly locationScope: string
  readonly warehouseValue: string
  readonly warehouseLabel: string | null
  readonly status: string
  readonly costCny: string
  readonly originalFundBatchIds: readonly string[]
  readonly partStatus: string
  readonly purchaseOrderStatus: string
  readonly ownershipType: string | null
  readonly ownershipSalesOrderId: string | null
  readonly ownershipState: string | null
  readonly deliveredAt: Date | null
  readonly alreadyReversed: boolean
}

interface ReversalPlan {
  readonly order: {
    readonly id: string
    readonly orderNo: string
    readonly orderStatus: SalesOrderStatus
    readonly fulfillmentStatus: SalesOrderFulfillmentStatus
    readonly version: number
  } | null
  readonly termination: {
    readonly occurredAt: Date
    readonly actorUserId: string
  } | null
  readonly records: readonly ReversalStoragePlan[]
  readonly blockers: readonly ReversalBlocker[]
  readonly totalCostCny: string
}

interface ReversalResultSnapshot {
  readonly reversalId: string
  readonly salesOrderId: string
  readonly salesOrderNo: string
  readonly orderStatus: string
  readonly fulfillmentStatus: string
  readonly storageRecordIds: readonly string[]
  readonly reversalFundBatchIds: readonly string[]
  readonly totalCostCny: string
  readonly appliedAt: string
}

type ReversalReader = Pick<
  Prisma.TransactionClient,
  | 'salesOrder'
  | 'salesOrderStatusHistory'
  | 'shipmentStorageRecord'
  | 'purchaseOrderPart'
  | 'purchaseOrder'
  | 'containerLoadingItem'
  | 'slhReconciliationSettlement'
  | 'slhSeaExpressRow'
  | 'youjiSeaExpressRow'
  | 'slhSeaExpressSettlement'
  | 'youjiSeaExpressSettlement'
  | 'packagingCostRequest'
  | 'shipmentWarehouseMove'
  | 'shipmentStorageLocationEvent'
  | 'shipmentClaimLine'
  | 'shipmentStorageClaimRequest'
  | 'salesOrderPayment'
  | 'salesReceiptRequest'
>

const RELEASE_HISTORY_WINDOW_MS = 5 * 60 * 1000
const RECEIPT_IN_FLIGHT_STATUSES = [
  'PENDING_REVIEW',
  'PENDING_CONFIRM',
  'PENDING_POSTING',
] as const

function reversalFailure(
  code: string,
  message: string,
  status: number = HttpStatus.UNPROCESSABLE_ENTITY,
): never {
  throw new ApiException(status, code, message)
}

function payloadHash(payload: unknown): Uint8Array<ArrayBuffer> {
  const digest = createHash('sha256').update(JSON.stringify(payload), 'utf8').digest()
  const result = new Uint8Array(new ArrayBuffer(digest.byteLength))
  result.set(digest)
  return result
}

function readFundBatchIds(value: Prisma.JsonValue): readonly string[] {
  return Array.isArray(value)
    ? value.filter((item): item is string => typeof item === 'string')
    : []
}

function canonicalStorageRecordIds(ids: readonly string[]): string[] {
  return [...new Set(ids)].sort()
}

function sameStringArray(left: readonly string[], right: readonly string[]): boolean {
  return left.length === right.length && left.every((value, index) => value === right[index])
}

/**
 * 撤销销售单终止。
 *
 * 约束：
 * - 只处理终止时释放进寄仓的货件；终止之前手工释放的寄仓记录不在窗口内；
 * - 寄仓记录必须仍是 IN_STORAGE、归属仍是 STORAGE_POOL ACTIVE；
 * - 下游（柜次、对账结算、海快、包装费、认领、移仓）任一存在即阻断；
 * - 资金冲正、寄仓 VOIDED、归属恢复与销售单重开必须同事务提交。
 *
 * 本命令只完成撤销终止；后续的采购付款作废、发货事实清空与采购单取消仍由
 * 现有「误建采购链纠正」完成，最后再走普通取消。
 */
@Injectable()
export class SalesOrderTerminationReversalService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService,
    private readonly cost: ShipmentStorageCostService,
    private readonly ownership: ShipmentOwnershipService,
    private readonly audit: AuditService,
  ) {}

  async getContext(
    context: Pick<SalesOrderTerminationReversalContext, 'actorUserId'>,
    salesOrderId: string,
  ): Promise<SalesOrderTerminationReversalContextDto> {
    const scope = await this.dataScope.resolve(context.actorUserId)
    const plan = await this.loadPlan(this.prisma, salesOrderId, scope, context.actorUserId)
    if (plan.order === null) {
      reversalFailure('SALES_ORDER_NOT_FOUND', '销售订单不存在', HttpStatus.NOT_FOUND)
    }
    return {
      orderId: plan.order.id,
      orderNo: plan.order.orderNo,
      orderStatus: plan.order.orderStatus,
      fulfillmentStatus: plan.order.fulfillmentStatus,
      version: plan.order.version,
      canApply: plan.blockers.length === 0,
      blockers: plan.blockers.map(blocker => ({
        code: blocker.code,
        message: blocker.message,
      })) satisfies SalesOrderTerminationReversalBlockerDto[],
      storageRecords: plan.records.map(record => this.toStorageDto(record)),
      totalCostCny: plan.totalCostCny,
    }
  }

  async apply(
    context: SalesOrderTerminationReversalContext,
    salesOrderId: string,
    input: SalesOrderTerminationReversalRequestDto,
    rawIdempotencyKey: unknown,
  ): Promise<SalesOrderTerminationReversalResultDto> {
    const requestKey = parseSalesOrderIdempotencyKey(rawIdempotencyKey)
    const confirmOrderNo = input.confirmOrderNo.trim()
    const reason = input.reason.trim()
    if (confirmOrderNo === '' || reason === '') {
      reversalFailure('VALIDATION_FAILED', '请填写销售单号与撤销原因')
    }
    const storageRecordIds = canonicalStorageRecordIds(input.storageRecordIds)
    const requestHash = payloadHash({
      format: 'sales-order.termination-reversal.v1',
      salesOrderId,
      expectedVersion: input.expectedVersion,
      confirmOrderNo,
      reason,
      storageRecordIds,
    })
    const scope = await this.dataScope.resolve(context.actorUserId)

    try {
      return await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)

      const existing = await transaction.salesOrderTerminationReversal.findFirst({
        where: { actorUserId: context.actorUserId, requestKey },
        select: {
          id: true,
          payloadHash: true,
          appliedAt: true,
          resultSnapshot: true,
        },
      })
      if (existing !== null) {
        if (!Buffer.from(existing.payloadHash).equals(Buffer.from(requestHash))) {
          reversalFailure(
            'SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT',
            '该提交标识已用于不同的撤销内容',
            HttpStatus.CONFLICT,
          )
        }
        if (existing.appliedAt === null) {
          reversalFailure(
            'SALES_ORDER_REVERSAL_STATE_CHANGED',
            '撤销请求正在处理，请刷新后重试',
            HttpStatus.CONFLICT,
          )
        }
        const stored = this.readResultSnapshot(existing.resultSnapshot)
        if (stored === null) {
          reversalFailure(
            'SALES_ORDER_REVERSAL_STATE_CHANGED',
            '撤销结果快照不完整，请刷新后重试',
            HttpStatus.CONFLICT,
          )
        }
        return stored
      }

      await transaction.$queryRaw(
        Prisma.sql`SELECT id FROM sales_orders WHERE id = ${salesOrderId}::uuid FOR UPDATE`,
      )
      const plan = await this.loadPlan(transaction, salesOrderId, scope, context.actorUserId)
      if (plan.order === null) {
        reversalFailure('SALES_ORDER_NOT_FOUND', '销售订单不存在', HttpStatus.NOT_FOUND)
      }
      if (plan.order.orderStatus !== 'TERMINATED') {
        reversalFailure('SALES_ORDER_REVERSAL_NOT_ALLOWED', '只有已终止订单可以撤销终止')
      }
      if (plan.order.version !== input.expectedVersion) {
        reversalFailure(
          'SALES_ORDER_REVERSAL_STATE_CHANGED',
          '订单已变化，请刷新后重试',
          HttpStatus.CONFLICT,
        )
      }
      if (plan.order.orderNo !== confirmOrderNo) {
        reversalFailure('SALES_ORDER_REVERSAL_CONFIRMATION_MISMATCH', '销售单号不一致')
      }
      const plannedIds = canonicalStorageRecordIds(plan.records.map(record => record.id))
      if (!sameStringArray(plannedIds, storageRecordIds)) {
        reversalFailure(
          'SALES_ORDER_REVERSAL_STORAGE_MISMATCH',
          '寄仓记录集合已变化，请刷新后重试',
          HttpStatus.CONFLICT,
        )
      }
      const blocker = plan.blockers[0]
      if (blocker !== undefined) {
        reversalFailure(
          blocker.code,
          blocker.message,
          blocker.code === 'SALES_ORDER_REVERSAL_HAS_RECEIPTS'
            ? HttpStatus.CONFLICT
            : HttpStatus.UNPROCESSABLE_ENTITY,
        )
      }

      const shipmentIds = [...new Set(plan.records.map(record => record.shipmentId))].sort()
      await transaction.$queryRaw(
        Prisma.sql`SELECT id FROM purchase_order_parts WHERE id IN (${Prisma.join(shipmentIds.map(id => Prisma.sql`${id}::uuid`))}) ORDER BY id FOR UPDATE`,
      )
      await transaction.$queryRaw(
        Prisma.sql`SELECT id FROM shipment_storage_records WHERE id IN (${Prisma.join(plannedIds.map(id => Prisma.sql`${id}::uuid`))}) ORDER BY id FOR UPDATE`,
      )

      const now = new Date()
      const reversal = await transaction.salesOrderTerminationReversal.create({
        data: {
          salesOrderId,
          actorUserId: context.actorUserId,
          reason,
          requestKey,
          payloadHash: requestHash,
          expectedVersion: input.expectedVersion,
        },
        select: { id: true },
      })

      const reversalFundBatchIds: string[] = []
      for (const record of plan.records) {
        const updated = await transaction.shipmentStorageRecord.updateMany({
          where: { id: record.id, status: 'IN_STORAGE' },
          data: { status: 'VOIDED' },
        })
        if (updated.count !== 1) {
          reversalFailure(
            'SALES_ORDER_REVERSAL_STORAGE_MISMATCH',
            `寄仓记录 ${record.shipmentNo ?? record.id} 状态已变化`,
            HttpStatus.CONFLICT,
          )
        }

        const reversalResult = await this.cost.reverseRelease(
          transaction,
          { actorUserId: context.actorUserId, requestId: context.requestId },
          {
            storageRecordId: record.id,
            shipmentId: record.shipmentId,
            shipmentNo: record.shipmentNo,
            amountCny: record.costCny,
            originalBatchIds: record.originalFundBatchIds,
            reason: `撤销终止：${reason}`,
          },
        )
        if (reversalResult !== null) {
          reversalFundBatchIds.push(...reversalResult.batchIds)
        }

        await transaction.salesOrderTerminationReversalRecord.create({
          data: {
            reversalId: reversal.id,
            storageRecordId: record.id,
            shipmentId: record.shipmentId,
            costFundBatchId: record.originalFundBatchIds[0] ?? null,
            reversalFundBatchId: reversalResult?.batchIds[0] ?? null,
            amountCny: new Prisma.Decimal(record.costCny),
          },
        })

        await this.audit.record(transaction, {
          eventType: AuditEventType.SHIPMENT_STORAGE_VOIDED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'SHIPMENT_STORAGE_RECORD',
          targetId: record.id,
          metadata: {
            reversalId: reversal.id,
            shipmentId: record.shipmentId,
            ...(record.shipmentNo === null ? {} : { shipmentNo: record.shipmentNo }),
            amountCny: record.costCny,
            reversalFundBatchId: reversalResult?.batchIds[0] ?? null,
          },
        })
      }

      await this.ownership.recordMany(transaction, plan.records.map(record => ({
        shipmentId: record.shipmentId,
        ownerType: 'SALES_ORDER',
        ownerSalesOrderId: salesOrderId,
        state: 'ACTIVE',
        reason: 'CORRECTION',
        actorUserId: context.actorUserId,
        payload: {
          format: 'shipment-ownership.termination-reversal.v1',
          shipmentId: record.shipmentId,
          storageRecordId: record.id,
          reversalId: reversal.id,
          salesOrderId,
        },
      })))

      const orderUpdated = await transaction.salesOrder.updateMany({
        where: {
          id: salesOrderId,
          version: input.expectedVersion,
          orderStatus: 'TERMINATED',
        },
        data: {
          orderStatus: 'CONFIRMED',
          fulfillmentStatus: 'PENDING',
          version: { increment: 1 },
        },
      })
      if (orderUpdated.count !== 1) {
        reversalFailure(
          'SALES_ORDER_REVERSAL_STATE_CHANGED',
          '订单状态已变化，请刷新后重试',
          HttpStatus.CONFLICT,
        )
      }
      await transaction.salesOrderStatusHistory.createMany({
        data: [
          {
            salesOrderId,
            dimension: 'ORDER',
            fromStatus: 'TERMINATED',
            toStatus: 'CONFIRMED',
            reason: `撤销终止：${reason}`,
            changedByUserId: context.actorUserId,
          },
          {
            salesOrderId,
            dimension: 'FULFILLMENT',
            fromStatus: plan.order.fulfillmentStatus,
            toStatus: 'PENDING',
            reason: `撤销终止：${reason}`,
            changedByUserId: context.actorUserId,
          },
        ],
      })

      const result: ReversalResultSnapshot = {
        reversalId: reversal.id,
        salesOrderId,
        salesOrderNo: plan.order.orderNo,
        orderStatus: 'CONFIRMED',
        fulfillmentStatus: 'PENDING',
        storageRecordIds: plannedIds,
        reversalFundBatchIds: [...new Set(reversalFundBatchIds)],
        totalCostCny: plan.totalCostCny,
        appliedAt: now.toISOString(),
      }
      await transaction.salesOrderTerminationReversal.update({
        where: { id: reversal.id },
        data: {
          appliedAt: now,
          resultSnapshot: result as unknown as Prisma.InputJsonObject,
        },
      })
      await this.audit.record(transaction, {
        eventType: AuditEventType.SALES_ORDER_TERMINATION_REVERSED,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SALES_ORDER',
        targetId: salesOrderId,
        metadata: {
          reversalId: reversal.id,
          reason,
          storageRecordIds: plannedIds.join(','),
          reversalFundBatchIds: result.reversalFundBatchIds.join(','),
          totalCostCny: plan.totalCostCny,
        },
      })
      return result
    }, { timeout: 30_000 })
    }
    catch (error) {
      const facts = readPersistenceErrorFacts(error)
      if (hasPersistenceCode(facts, 'P2002')) {
        if (hasPersistenceConstraint(facts, 'sales_order_termination_reversals_order_key')) {
          reversalFailure(
            'SALES_ORDER_REVERSAL_ALREADY_APPLIED',
            '该销售单已撤销终止，不能重复执行',
            HttpStatus.CONFLICT,
          )
        }
        reversalFailure(
          'SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT',
          '撤销请求发生并发冲突，请刷新后重试',
          HttpStatus.CONFLICT,
        )
      }
      throw error
    }
  }

  private toStorageDto(record: ReversalStoragePlan): SalesOrderTerminationReversalStorageDto {
    return {
      id: record.id,
      shipmentId: record.shipmentId,
      shipmentNo: record.shipmentNo,
      shippingMarkText: record.shippingMarkText,
      locationScope: record.locationScope,
      warehouseValue: record.warehouseValue,
      warehouseLabel: record.warehouseLabel,
      status: record.status,
      costCny: record.costCny,
      originalFundBatchIds: record.originalFundBatchIds,
    }
  }

  private readResultSnapshot(value: Prisma.JsonValue | null): SalesOrderTerminationReversalResultDto | null {
    if (typeof value !== 'object' || value === null || Array.isArray(value)) return null
    const snapshot = value as Record<string, unknown>
    const reversalId = snapshot.reversalId
    const salesOrderId = snapshot.salesOrderId
    const salesOrderNo = snapshot.salesOrderNo
    const orderStatus = snapshot.orderStatus
    const fulfillmentStatus = snapshot.fulfillmentStatus
    const storageRecordIds = snapshot.storageRecordIds
    const reversalFundBatchIds = snapshot.reversalFundBatchIds
    const totalCostCny = snapshot.totalCostCny
    const appliedAt = snapshot.appliedAt
    if (
      typeof reversalId !== 'string'
      || typeof salesOrderId !== 'string'
      || typeof salesOrderNo !== 'string'
      || typeof orderStatus !== 'string'
      || typeof fulfillmentStatus !== 'string'
      || typeof totalCostCny !== 'string'
      || typeof appliedAt !== 'string'
      || !Array.isArray(storageRecordIds)
      || !storageRecordIds.every(item => typeof item === 'string')
      || !Array.isArray(reversalFundBatchIds)
      || !reversalFundBatchIds.every(item => typeof item === 'string')
    ) {
      return null
    }
    return {
      reversalId,
      salesOrderId,
      salesOrderNo,
      orderStatus,
      fulfillmentStatus,
      storageRecordIds,
      reversalFundBatchIds,
      totalCostCny,
      appliedAt,
    }
  }

  private async loadPlan(
    reader: ReversalReader,
    salesOrderId: string,
    scope: DataScope,
    actorUserId: string,
  ): Promise<ReversalPlan> {
    const order = await reader.salesOrder.findFirst({
      where: { id: salesOrderId, ...salesOrderScopeWhere(scope, actorUserId) },
      select: {
        id: true,
        orderNo: true,
        orderStatus: true,
        fulfillmentStatus: true,
        version: true,
      },
    })
    if (order === null) {
      return { order: null, termination: null, records: [], blockers: [], totalCostCny: '0.00' }
    }

    const termination = await reader.salesOrderStatusHistory.findFirst({
      where: {
        salesOrderId,
        dimension: 'ORDER',
        toStatus: 'TERMINATED',
      },
      orderBy: { changedAt: 'desc' },
      select: { changedAt: true, changedByUserId: true },
    })

    const blockers: ReversalBlocker[] = []
    if (order.orderStatus !== 'TERMINATED') {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_NOT_ALLOWED',
        message: '只有已终止订单可以撤销终止',
      })
    }
    if (termination === null) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_HISTORY_MISSING',
        message: '找不到终止状态历史，无法确认终止释放的寄仓记录',
      })
    }

    const records = termination === null
      ? []
      : await reader.shipmentStorageRecord.findMany({
          where: {
            shipment: { purchaseOrder: { salesOrderId } },
            releaseBatch: {
              originSalesOrderId: salesOrderId,
              reason: 'OTHER',
              actorUserId: termination.changedByUserId,
              occurredAt: {
                gte: new Date(termination.changedAt.getTime() - RELEASE_HISTORY_WINDOW_MS),
                lte: termination.changedAt,
              },
            },
          },
          orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
          select: {
            id: true,
            status: true,
            locationScope: true,
            warehouseValue: true,
            warehouseLabelSnapshot: true,
            shipmentNoSnapshot: true,
            shippingMarkSnapshot: true,
            costSnapshot: true,
            shipment: {
              select: {
                id: true,
                status: true,
                deliveredAt: true,
                purchaseOrder: { select: { orderStatus: true } },
                ownershipCurrent: {
                  select: { ownerType: true, ownerSalesOrderId: true, state: true },
                },
              },
            },
            costEvents: {
              select: { direction: true, amountCny: true, fundPostingBatchIds: true },
              orderBy: { occurredAt: 'asc' },
            },
            claimLines: { select: { id: true } },
            claimRequests: {
              where: { status: 'PENDING' },
              select: { id: true },
            },
            locationEvents: { select: { id: true } },
            terminationReversalRecords: { select: { reversalId: true } },
          },
        })

    if (records.length === 0 && blockers.length === 0) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_STORAGE_MISSING',
        message: '找不到终止时释放的寄仓记录，可能已被处理',
      })
    }

    let totalCost = new Prisma.Decimal(0)
    const plans: ReversalStoragePlan[] = []
    for (const record of records) {
      const costCny = totalCostFromSnapshot(record.costSnapshot)
      const cost = new Prisma.Decimal(costCny)
      totalCost = totalCost.add(cost)

      const releaseEvents = record.costEvents.filter(event => event.direction === 'RELEASE')
      const releaseReversalEvents = record.costEvents.filter(event => event.direction === 'RELEASE_REVERSAL')
      const originalFundBatchIds = releaseEvents.flatMap(event => readFundBatchIds(event.fundPostingBatchIds))
      const ownership = record.shipment.ownershipCurrent
      const label = record.shipmentNoSnapshot ?? record.id

      if (record.terminationReversalRecords.length > 0 || releaseReversalEvents.length > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_ALREADY_APPLIED',
          message: `寄仓记录 ${label} 已撤销终止，不能重复执行`,
        })
      }
      if (record.status !== 'IN_STORAGE') {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_NOT_RELEASABLE',
          message: `寄仓记录 ${label} 当前状态为 ${record.status}，只有寄仓中的记录可以撤销`,
        })
      }
      if (record.shipment.status !== 'ACTIVE') {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_NOT_RELEASABLE',
          message: `货件 ${label} 已取消，不能撤销终止`,
        })
      }
      if (record.shipment.deliveredAt !== null) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_DELIVERED',
          message: `货件 ${label} 已签收，不能撤销终止`,
        })
      }
      if (
        ownership === null
        || ownership.ownerType !== 'STORAGE_POOL'
        || ownership.state !== 'ACTIVE'
        || ownership.ownerSalesOrderId !== null
      ) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_OWNERSHIP_CHANGED',
          message: `货件 ${label} 的归属已变化，请先处理归属`,
        })
      }
      if (record.shipment.purchaseOrder.orderStatus === 'CANCELLED') {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_PURCHASE_CANCELLED',
          message: `货件 ${label} 的采购单已取消，不能撤销终止`,
        })
      }
      if (record.claimLines.length > 0 || record.claimRequests.length > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_CLAIMED',
          message: `寄仓记录 ${label} 已有认领或调货申请`,
        })
      }
      if (record.locationEvents.length > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_RELOCATED',
          message: `寄仓记录 ${label} 已移仓，不能撤销终止`,
        })
      }
      if (cost.greaterThan(0)) {
        if (releaseEvents.length !== 1 || originalFundBatchIds.length === 0) {
          blockers.push({
            code: 'SALES_ORDER_REVERSAL_FUND_STATE_CHANGED',
            message: `寄仓记录 ${label} 的成本资金批次不完整，无法冲正`,
          })
        }
      }
      plans.push({
        id: record.id,
        shipmentId: record.shipment.id,
        shipmentNo: record.shipmentNoSnapshot,
        shippingMarkText: record.shippingMarkSnapshot,
        locationScope: record.locationScope,
        warehouseValue: record.warehouseValue,
        warehouseLabel: record.warehouseLabelSnapshot,
        status: record.status,
        costCny: cost.toFixed(2),
        originalFundBatchIds,
        partStatus: record.shipment.status,
        purchaseOrderStatus: record.shipment.purchaseOrder.orderStatus,
        ownershipType: ownership?.ownerType ?? null,
        ownershipSalesOrderId: ownership?.ownerSalesOrderId ?? null,
        ownershipState: ownership?.state ?? null,
        deliveredAt: record.shipment.deliveredAt,
        alreadyReversed: record.terminationReversalRecords.length > 0 || releaseReversalEvents.length > 0,
      })
    }

    const shipmentIds = [...new Set(plans.map(record => record.shipmentId))]
    if (shipmentIds.length > 0) {
      const [
        containerItemCount,
        settlementCount,
        slhSeaExpressCount,
        youjiSeaExpressCount,
        slhSeaExpressSettlementCount,
        youjiSeaExpressSettlementCount,
        packagingCount,
        warehouseMoveCount,
      ] = await Promise.all([
        reader.containerLoadingItem.count({ where: { shipmentId: { in: shipmentIds } } }),
        reader.slhReconciliationSettlement.count({
          where: {
            OR: [
              { shipmentNo: { in: plans.map(record => record.shipmentNo).filter((no): no is string => no !== null) } },
              { loadingItem: { shipmentId: { in: shipmentIds } } },
            ],
          },
        }),
        reader.slhSeaExpressRow.count({ where: { shipmentId: { in: shipmentIds } } }),
        reader.youjiSeaExpressRow.count({ where: { shipmentId: { in: shipmentIds } } }),
        reader.slhSeaExpressSettlement.count({ where: { row: { shipmentId: { in: shipmentIds } } } }),
        reader.youjiSeaExpressSettlement.count({ where: { row: { shipmentId: { in: shipmentIds } } } }),
        reader.packagingCostRequest.count({
          where: {
            shipmentId: { in: shipmentIds },
            status: { in: ['PENDING_PAYMENT', 'PAID'] },
          },
        }),
        reader.shipmentWarehouseMove.count({ where: { shipmentId: { in: shipmentIds } } }),
      ])
      if (containerItemCount > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_HAS_DOWNSTREAM',
          message: '货件已进入柜次明细，不能撤销终止',
        })
      }
      if (
        settlementCount > 0
        || slhSeaExpressSettlementCount > 0
        || youjiSeaExpressSettlementCount > 0
      ) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_HAS_DOWNSTREAM',
          message: '货件已有对账结算或海快结算，不能撤销终止',
        })
      }
      if (slhSeaExpressCount > 0 || youjiSeaExpressCount > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_HAS_DOWNSTREAM',
          message: '货件已发海快，不能撤销终止',
        })
      }
      if (packagingCount > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_PACKAGING_PAID',
          message: '货件已有待付款或已付款包装费，不能撤销终止',
        })
      }
      if (warehouseMoveCount > 0) {
        blockers.push({
          code: 'SALES_ORDER_REVERSAL_STORAGE_RELOCATED',
          message: '货件已有移仓记录，不能撤销终止',
        })
      }
    }

    const [activePurchaseCount, crossOwnedCount, salesPaymentCount, inFlightReceiptCount] = await Promise.all([
      reader.purchaseOrder.count({
        where: {
          salesOrderId,
          purchaseType: 'SALES_LINKED',
          orderStatus: { not: 'CANCELLED' },
        },
      }),
      reader.purchaseOrderPart.count({
        where: {
          status: 'ACTIVE',
          ownershipCurrent: {
            ownerType: 'SALES_ORDER',
            ownerSalesOrderId: salesOrderId,
            state: 'ACTIVE',
          },
          purchaseOrder: { salesOrderId: { not: salesOrderId } },
        },
      }),
      reader.salesOrderPayment.count({ where: { salesOrderId, voidedAt: null } }),
      reader.salesReceiptRequest.count({
        where: { salesOrderId, status: { in: [...RECEIPT_IN_FLIGHT_STATUSES] } },
      }),
    ])
    if (activePurchaseCount === 0) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_NO_ACTIVE_PURCHASE',
        message: '销售单没有可纠正的有效采购单',
      })
    }
    if (crossOwnedCount > 0) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_SWAP_PENDING',
        message: '销售单存在货物对换转入的货件，请先处理',
      })
    }
    if (salesPaymentCount > 0) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_HAS_PAYMENTS',
        message: '订单已有有效收款，请先处理收款',
      })
    }
    if (inFlightReceiptCount > 0) {
      blockers.push({
        code: 'SALES_ORDER_REVERSAL_HAS_RECEIPTS',
        message: '订单仍有处理中的收款申请，请先处理',
      })
    }

    return {
      order,
      termination: termination === null
        ? null
        : { occurredAt: termination.changedAt, actorUserId: termination.changedByUserId },
      records: plans,
      blockers,
      totalCostCny: totalCost.toFixed(2),
    }
  }
}
