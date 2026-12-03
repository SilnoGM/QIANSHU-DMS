import { createHash } from 'node:crypto'

import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../../generated/prisma/client'
import { PrismaService } from '../../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../../access-control/data-scope.service'
import { AuditService } from '../../audit/audit.service'
import {
  DictionaryLookupService,
  DictionaryValueUnavailableError,
} from '../../dictionaries/dictionary-lookup.service'
import { normalizeDictionaryItemValue } from '../../dictionaries/dictionary.normalizer'
import { purchaseOrderRuleFailure, purchaseOrderValidationFailure } from '../domain/purchase-order-errors'
import { purchaseOrderPartScopeWhere } from '../purchase-order-access'
import type { PurchaseShipmentDetailDto, PurchaseShipmentWarehouseMoveRequestDto } from './purchase-shipment.dto'
import { PurchaseShipmentQueryService } from './purchase-shipment-query.service'

export interface PurchaseShipmentWarehouseMoveContext {
  readonly actorUserId: string
  readonly requestId: string
}

const MOVE_PART_SELECT = {
  id: true,
  purchaseOrderId: true,
  status: true,
  shippedAt: true,
  destinationWarehouseValue: true,
  warehouseReceivedAt: true,
  loadedAt: true,
  seaExpressDispatchedAt: true,
  deliveredAt: true,
  purchaseOrder: { select: { id: true, orderStatus: true } },
  containerLoadingItems: { take: 1, select: { id: true } },
  loadGroupMemberships: {
    where: { active: true, group: { status: 'ACTIVE' } },
    take: 1,
    select: { groupId: true },
  },
  storageRecords: {
    where: { status: { in: ['IN_STORAGE', 'RESERVED', 'CLAIMED'] } },
    take: 1,
    select: { id: true },
  },
  slhSeaExpressRows: { where: { status: { not: 'VOID' } }, take: 1, select: { id: true } },
  youjiSeaExpressRows: { where: { status: { not: 'VOID' } }, take: 1, select: { id: true } },
} as const satisfies Prisma.PurchaseOrderPartSelect

type MovePartRow = Prisma.PurchaseOrderPartGetPayload<{ select: typeof MOVE_PART_SELECT }>

function payloadHash(payload: unknown): Uint8Array<ArrayBuffer> {
  const digest = createHash('sha256').update(JSON.stringify(payload), 'utf8').digest()
  const result = new Uint8Array(new ArrayBuffer(digest.byteLength))
  result.set(digest)
  return result
}

function notAllowed(message: string): never {
  return purchaseOrderRuleFailure('PURCHASE_SHIPMENT_WAREHOUSE_MOVE_NOT_ALLOWED', message)
}

function stateChanged(): never {
  throw new ApiException(
    HttpStatus.CONFLICT,
    'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_STATE_CHANGED',
    '货件当前仓库或生命周期已变化，请刷新后重试',
  )
}

function idempotencyConflict(): never {
  throw new ApiException(
    HttpStatus.CONFLICT,
    'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_IDEMPOTENCY_CONFLICT',
    '该提交标识已用于不同的移仓内容，请刷新后重试',
  )
}

/**
 * 货件移仓只改变当前目的地仓库投影，同时追加一条不可变事实。
 * 寄仓、装柜、海快、签收与合并装柜组都依赖原仓库，任一存在即拒绝。
 */
@Injectable()
export class PurchaseShipmentWarehouseMoveService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly dictionaries: DictionaryLookupService,
    private readonly queries: PurchaseShipmentQueryService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  async move(
    context: PurchaseShipmentWarehouseMoveContext,
    partId: string,
    input: PurchaseShipmentWarehouseMoveRequestDto,
  ): Promise<PurchaseShipmentDetailDto> {
    const expectedWarehouseValue = normalizeDictionaryItemValue(input.expectedWarehouseValue)
    const targetWarehouseValue = normalizeDictionaryItemValue(input.warehouseValue)
    if (expectedWarehouseValue === targetWarehouseValue) {
      purchaseOrderValidationFailure('warehouseValue', '目标仓库不能与当前仓库相同')
    }
    const reason = input.reason.trim()
    if (reason === '') {
      purchaseOrderValidationFailure('reason', '请填写移仓原因')
    }
    const hash = payloadHash({
      format: 'shipment-warehouse-move.v1',
      partId,
      expectedWarehouseValue,
      targetWarehouseValue,
      reason,
    })

    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      const scope = await this.dataScope.resolveInTransaction(transaction, context.actorUserId)
      const candidate = await transaction.purchaseOrderPart.findFirst({
        where: { id: partId, ...purchaseOrderPartScopeWhere(scope, context.actorUserId) },
        select: { id: true },
      })
      if (candidate === null) {
        throw new ApiException(
          HttpStatus.NOT_FOUND,
          'PURCHASE_ORDER_PART_NOT_FOUND',
          '采购货件不存在',
        )
      }

      await transaction.$queryRaw(Prisma.sql`SELECT id FROM purchase_order_parts WHERE id = ${partId}::uuid FOR UPDATE`)
      const part = await transaction.purchaseOrderPart.findUnique({
        where: { id: partId },
        select: MOVE_PART_SELECT,
      })
      if (part === null) {
        throw new ApiException(
          HttpStatus.NOT_FOUND,
          'PURCHASE_ORDER_PART_NOT_FOUND',
          '采购货件不存在',
        )
      }

      // 幂等重放先于状态校验：原移仓已成功后，即使货件随后又被装柜/签收，也应返回当前详情。
      const existing = await transaction.shipmentWarehouseMove.findFirst({
        where: { actorUserId: context.actorUserId, requestKey: input.requestKey },
        select: { payloadHash: true },
      })
      if (existing !== null) {
        if (Buffer.from(existing.payloadHash).equals(hash)) return
        idempotencyConflict()
      }

      this.assertMovable(part, expectedWarehouseValue)
      const target = await this.resolveTargetWarehouse(transaction, targetWarehouseValue)
      const [current] = await this.dictionaries.resolveStoredValuesInTransaction(transaction, {
        dictionaryCode: 'mainland.warehouse',
        values: [part.destinationWarehouseValue!],
      })
      const sequence = (await transaction.shipmentWarehouseMove.aggregate({
        where: { shipmentId: partId },
        _max: { sequence: true },
      }))._max.sequence ?? 0
      const occurredAt = new Date()

      await transaction.shipmentWarehouseMove.create({
        data: {
          shipmentId: partId,
          sequence: sequence + 1,
          fromWarehouseValue: part.destinationWarehouseValue!,
          fromWarehouseLabelSnapshot: current?.known === true ? current.label : null,
          toWarehouseValue: target.value,
          toWarehouseLabelSnapshot: target.label,
          reason,
          actorUserId: context.actorUserId,
          requestKey: input.requestKey,
          payloadHash: hash,
          occurredAt,
        },
      })

      const updated = await transaction.purchaseOrderPart.updateMany({
        where: {
          id: partId,
          status: 'ACTIVE',
          shippedAt: { not: null },
          destinationWarehouseValue: part.destinationWarehouseValue!,
          deliveredAt: null,
          loadedAt: null,
          seaExpressDispatchedAt: null,
        },
        data: { destinationWarehouseValue: target.value },
      })
      if (updated.count !== 1) stateChanged()

      await this.audit.record(transaction, {
        eventType: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'PURCHASE_ORDER_PART',
        targetId: partId,
        metadata: {
          purchaseOrderId: part.purchaseOrderId,
          fromWarehouseValue: part.destinationWarehouseValue,
          toWarehouseValue: target.value,
          reason,
          occurredAt: occurredAt.toISOString(),
        },
      })
    }, { timeout: 30_000 })

    return this.queries.getById(partId, context.actorUserId)
  }

  private assertMovable(part: MovePartRow, expectedWarehouseValue: string): void {
    if (part.status !== 'ACTIVE') notAllowed('只有有效货件可以移仓')
    if (part.shippedAt === null) notAllowed('货件尚未发货，不能移仓')
    if (part.destinationWarehouseValue === null) notAllowed('货件未记录目的地仓库，不能移仓')
    if (part.destinationWarehouseValue !== expectedWarehouseValue) stateChanged()
    if (part.deliveredAt !== null) notAllowed('已签收货件不能移仓')
    if (part.loadedAt !== null || part.containerLoadingItems.length > 0) notAllowed('货件已装柜，不能移仓')
    if (
      part.seaExpressDispatchedAt !== null
      || part.slhSeaExpressRows.length > 0
      || part.youjiSeaExpressRows.length > 0
    ) {
      notAllowed('货件已发海快，不能移仓')
    }
    if (part.storageRecords.length > 0) notAllowed('货件已在寄仓中，不能移仓')
    if (part.loadGroupMemberships.length > 0) notAllowed('货件在合并装柜组中，请先撤销合并')
    if (part.purchaseOrder.orderStatus !== 'CONFIRMED' && part.purchaseOrder.orderStatus !== 'COMPLETED') {
      notAllowed('采购单当前状态不允许移仓')
    }
  }

  private async resolveTargetWarehouse(
    transaction: Prisma.TransactionClient,
    value: string,
  ): Promise<{ readonly value: string, readonly label: string | null }> {
    try {
      const resolved = await this.dictionaries.requireEffectiveValue(transaction, {
        dictionaryCode: 'mainland.warehouse',
        value,
      })
      return { value: resolved.value, label: resolved.label }
    }
    catch (error) {
      if (error instanceof DictionaryValueUnavailableError) {
        purchaseOrderValidationFailure('warehouseValue', '目的地仓库当前不可用，请重新选择')
      }
      throw error
    }
  }
}
