import { createHash, randomUUID } from 'node:crypto'

import { HttpStatus, Injectable } from '@nestjs/common'

import { ApiException } from '../../infrastructure/http/api.exception'

import { Prisma, type Prisma as PrismaTypes } from '../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
} from '../../generated/prisma/enums'
import { AuditService } from '../audit/audit.service'
import { FundPostingService, type FundPostingResult } from '../fund-accounts/application/fund-posting.contract'
import { truncateFundSourceText } from '../fund-accounts/application/fund-source-snapshot'

export const SHIPMENT_STORAGE_FUND_SOURCE = 'SHIPMENT_STORAGE'
export const SHIPMENT_STORAGE_RELEASE_CONSUMER = 'SHIPMENT_STORAGE.RELEASE'
export const SHIPMENT_STORAGE_CLAIM_CONSUMER = 'SHIPMENT_STORAGE.CLAIM'
/// 撤销终止专用：只允许冲正释放成本，不允许冲正认领成本。
export const SHIPMENT_STORAGE_RELEASE_VOID_CONSUMER = 'SHIPMENT_STORAGE.RELEASE_VOID'
export const SHIPMENT_STORAGE_RELEASE_POSTING_TYPE = 'SHIPMENT_STORAGE_RELEASE'
export const SHIPMENT_STORAGE_CLAIM_POSTING_TYPE = 'SHIPMENT_STORAGE_CLAIM'

export type ShipmentCostTransferDirection = 'RELEASE' | 'CLAIM'
export type ShipmentCostDirection = ShipmentCostTransferDirection | 'RELEASE_REVERSAL'

/** 成本快照只信任释放时冻结的采购 + 包装合计，不读实时采购金额。 */
export function totalCostFromSnapshot(snapshot: Prisma.JsonValue): string {
  if (typeof snapshot !== 'object' || snapshot === null || Array.isArray(snapshot)) return '0.00'
  const value = (snapshot as Record<string, unknown>).totalCostCny
  return typeof value === 'string' ? value : '0.00'
}

export interface ShipmentCostTransferContext {
  readonly actorUserId: string
  readonly requestId: string
}

export interface ShipmentCostTransferInput {
  readonly storageRecordId: string
  readonly shipmentId: string
  readonly shipmentNo: string | null
  readonly userId: string
  readonly amountCny: string
  /** 认领方向承接成本的客户；缺省回退寄仓记录冻结的原客户快照。 */
  readonly customerName?: string
  /** 认领方向的目标销售单号，写进来源说明供财务核对货件去向。 */
  readonly targetSalesOrderNo?: string
}

export interface ShipmentCostTransferResult {
  readonly amountCny: string
  readonly batchId: string
}

export interface ShipmentCostReleaseReversalInput {
  readonly storageRecordId: string
  readonly shipmentId: string
  readonly shipmentNo: string | null
  readonly amountCny: string
  readonly originalBatchIds: readonly string[]
  readonly reason: string
}

export interface ShipmentCostReleaseReversalResult {
  readonly amountCny: string
  readonly batchIds: readonly string[]
}

function payloadHash(payload: unknown): Uint8Array<ArrayBuffer> {
  const digest = createHash('sha256').update(JSON.stringify(payload), 'utf8').digest()
  const result = new Uint8Array(new ArrayBuffer(digest.byteLength))
  result.set(digest)
  return result
}

/**
 * 寄仓成本两跳：
 * - 释放：按原出单人比例把成本退回原出单人与公司（只入账）；
 * - 认领：按新出单人比例向新出单人与公司收回（只出账）。
 * 两跳都不建池账户，净额与设计表一致；每跳一个资金批次 + 一条成本事件。
 * 必须在释放/认领事务内调用，资金、成本事件与业务事实同时提交或回滚。
 */
@Injectable()
export class ShipmentStorageCostService {
  constructor(
    private readonly funds: FundPostingService,
    private readonly audit: AuditService,
  ) {}

  async transfer(
    transaction: PrismaTypes.TransactionClient,
    context: ShipmentCostTransferContext,
    direction: ShipmentCostTransferDirection,
    input: ShipmentCostTransferInput,
  ): Promise<ShipmentCostTransferResult | null> {
    const amount = new Prisma.Decimal(input.amountCny).toDecimalPlaces(2)
    // 成本为零时没有资金要转移；成本事件也只在真正发生转移时记录。
    if (amount.lessThanOrEqualTo(0)) return null

    const release = direction === 'RELEASE'
    const consumerCode = release ? SHIPMENT_STORAGE_RELEASE_CONSUMER : SHIPMENT_STORAGE_CLAIM_CONSUMER
    const postingTypeCode = release ? SHIPMENT_STORAGE_RELEASE_POSTING_TYPE : SHIPMENT_STORAGE_CLAIM_POSTING_TYPE
    const fundContext = {
      actorUserId: context.actorUserId,
      consumerCode,
      requestId: context.requestId,
      sourceCode: SHIPMENT_STORAGE_FUND_SOURCE,
    }
    // 寄仓记录本身冻结了来源客户与单号，直接复用快照，不再回头查销售/采购单。
    const record = await transaction.shipmentStorageRecord.findUnique({
      where: { id: input.storageRecordId },
      select: {
        originCustomerNameSnapshot: true,
        originSalesOrderNoSnapshot: true,
        originPurchaseOrderNoSnapshot: true,
        shippingMarkSnapshot: true,
        shipmentNoSnapshot: true,
      },
    })
    // 退还方向由取消/拒收把货件回收进寄仓触发，成本退回原客户与公司；
    // 转入方向随货件调拨由承接方承担，主体要跟着换到调入销售单的客户。
    const directionLabel = release ? '寄仓货物成本退还' : '调寄仓货物成本转入'
    const subjectName = release
      ? record?.originCustomerNameSnapshot
      : input.customerName ?? record?.originCustomerNameSnapshot
    const targetSalesOrderNo = release ? undefined : input.targetSalesOrderNo
    const shipmentNo = input.shipmentNo ?? record?.shipmentNoSnapshot ?? null
    const postingInput = {
      amount: amount.toFixed(2),
      businessId: input.storageRecordId,
      idempotencyKey: `${input.storageRecordId}:${direction}`,
      postingTypeCode,
      summary: directionLabel,
      source: {
        headline: `${shipmentNo ?? '寄仓记录'} · ${directionLabel}`,
        ...(subjectName === undefined ? {} : { subject: subjectName }),
        action: directionLabel,
        ...(subjectName === undefined ? {} : { customerName: subjectName }),
        ...(shipmentNo === null ? {} : { documentNo: shipmentNo }),
        link: { kind: 'SHIPMENT_STORAGE' as const, id: input.storageRecordId },
        detail: [
          { label: '成本方向', value: release ? '退还（入账）' : '转入（出账）' },
          ...(record === null
            ? []
            : [
                { label: '原销售单', value: record.originSalesOrderNoSnapshot },
                ...(targetSalesOrderNo === undefined
                  ? []
                  : [{ label: '调入销售单', value: targetSalesOrderNo }]),
                { label: '原采购单', value: record.originPurchaseOrderNoSnapshot },
          ...(record.shippingMarkSnapshot
            ? [{ label: '唛头', value: truncateFundSourceText(record.shippingMarkSnapshot) }]
            : []),
              ]),
        ],
      },
      userId: input.userId,
      ...(input.shipmentNo === null ? {} : { businessNo: input.shipmentNo }),
    }
    const preview = await this.funds.previewBusinessEventInTransaction(
      transaction,
      fundContext,
      postingInput,
    )
    const posting = await this.funds.postBusinessEventInTransaction(
      transaction,
      fundContext,
      postingInput,
      preview,
    )
    const transferGroupId = randomUUID()
    await transaction.shipmentCostEvent.create({ data: {
      storageRecordId: input.storageRecordId,
      direction,
      transferGroupId,
      fundPostingBatchIds: [posting.batchId],
      amountCny: amount,
      legsSnapshot: {
        userId: input.userId,
        userShareRate: posting.userShareRateSnapshot,
        companyShareRate: posting.companyShareRateSnapshot,
        amountCny: posting.businessAmount,
        entries: posting.entries.map(entry => ({
          accountTarget: entry.accountTarget,
          direction: entry.direction,
          amount: entry.amount,
        })),
      },
      actorUserId: context.actorUserId,
      requestKey: randomUUID(),
      payloadHash: payloadHash({
        amountCny: amount.toFixed(2),
        batchId: posting.batchId,
        direction,
        storageRecordId: input.storageRecordId,
        userId: input.userId,
      }),
    } })
    await this.audit.record(transaction, {
      eventType: AuditEventType.SHIPMENT_COST_TRANSFERRED,
      outcome: AuditOutcome.SUCCESS,
      actorType: AuditActorType.USER,
      actorUserId: context.actorUserId,
      requestId: context.requestId,
      targetType: 'SHIPMENT_STORAGE_RECORD',
      targetId: input.storageRecordId,
      metadata: {
        amountCny: amount.toFixed(2),
        direction,
        fundPostingBatchId: posting.batchId,
        shipmentId: input.shipmentId,
        transferGroupId,
        userId: input.userId,
      },
    })
    return { amountCny: amount.toFixed(2), batchId: posting.batchId }
  }

  /**
   * 撤销终止时全额冲正释放成本。
   *
   * 必须与寄仓记录 VOIDED、归属恢复和销售单重开同事务：先锁原资金批次并生成
   * REVERSAL 批次，再写 RELEASE_REVERSAL 成本事件；任何一个原批次不是
   * SHIPMENT_STORAGE_RELEASE 或金额合计不匹配，整笔回滚。
   */
  async reverseRelease(
    transaction: PrismaTypes.TransactionClient,
    context: ShipmentCostTransferContext,
    input: ShipmentCostReleaseReversalInput,
  ): Promise<ShipmentCostReleaseReversalResult | null> {
    const amount = new Prisma.Decimal(input.amountCny).toDecimalPlaces(2)
    if (amount.lessThanOrEqualTo(0)) return null

    const originalBatchIds = [...new Set(input.originalBatchIds)].sort()
    if (originalBatchIds.length === 0) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        'SHIPMENT_STORAGE_COST_STATE_CHANGED',
        '寄仓成本缺少原始资金批次，无法冲正',
      )
    }

    const originals = await transaction.fundPostingBatch.findMany({
      where: { id: { in: originalBatchIds } },
      select: {
        id: true,
        kind: true,
        businessSourceCodeSnapshot: true,
        postingTypeCodeSnapshot: true,
        businessAmount: true,
      },
      orderBy: { id: 'asc' },
    })
    if (originals.length !== originalBatchIds.length) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        'SHIPMENT_STORAGE_COST_STATE_CHANGED',
        '寄仓成本原始资金批次不存在或已被清理',
      )
    }
    const originalTotal = originals.reduce(
      (sum, batch) => sum.plus(batch.businessAmount),
      new Prisma.Decimal(0),
    )
    if (!originalTotal.equals(amount)) {
      throw new ApiException(
        HttpStatus.CONFLICT,
        'SHIPMENT_STORAGE_COST_STATE_CHANGED',
        '寄仓成本金额与原始资金批次不一致',
      )
    }

    const fundContext = {
      actorUserId: context.actorUserId,
      consumerCode: SHIPMENT_STORAGE_RELEASE_VOID_CONSUMER,
      requestId: context.requestId,
      sourceCode: SHIPMENT_STORAGE_FUND_SOURCE,
    }
    const postings: FundPostingResult[] = []
    for (const original of originals) {
      if (
        original.kind !== 'BUSINESS'
        || original.businessSourceCodeSnapshot !== SHIPMENT_STORAGE_FUND_SOURCE
        || original.postingTypeCodeSnapshot !== SHIPMENT_STORAGE_RELEASE_POSTING_TYPE
        || original.businessAmount.lessThanOrEqualTo(0)
      ) {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'SHIPMENT_STORAGE_COST_STATE_CHANGED',
          '寄仓成本原始资金批次不是可冲正的释放批次',
        )
      }
      postings.push(await this.funds.reverseBusinessEventInTransaction(
        transaction,
        fundContext,
        {
          originalBatchId: original.id,
          amount: original.businessAmount.toFixed(2),
          reason: input.reason,
          idempotencyKey: `${input.storageRecordId}:RELEASE_REVERSAL:${original.id}`,
        },
      ))
    }

    const reversalBatchIds = postings.map(posting => posting.batchId)
    const transferGroupId = randomUUID()
    await transaction.shipmentCostEvent.create({ data: {
      storageRecordId: input.storageRecordId,
      direction: 'RELEASE_REVERSAL',
      transferGroupId,
      fundPostingBatchIds: reversalBatchIds,
      amountCny: amount,
      legsSnapshot: {
        format: 'shipment-cost.release-reversal.v1',
        amountCny: amount.toFixed(2),
        originalBatchIds,
        reversalBatchIds,
        entries: postings.flatMap(posting => posting.entries.map(entry => ({
          accountTarget: entry.accountTarget,
          direction: entry.direction,
          amount: entry.amount,
        }))),
      },
      actorUserId: context.actorUserId,
      requestKey: randomUUID(),
      payloadHash: payloadHash({
        amountCny: amount.toFixed(2),
        originalBatchIds,
        reversalBatchIds,
        storageRecordId: input.storageRecordId,
      }),
    } })
    await this.audit.record(transaction, {
      eventType: AuditEventType.SHIPMENT_COST_TRANSFERRED,
      outcome: AuditOutcome.SUCCESS,
      actorType: AuditActorType.USER,
      actorUserId: context.actorUserId,
      requestId: context.requestId,
      targetType: 'SHIPMENT_STORAGE_RECORD',
      targetId: input.storageRecordId,
      metadata: {
        amountCny: amount.toFixed(2),
        direction: 'RELEASE_REVERSAL',
        fundPostingBatchId: reversalBatchIds.join(','),
        originalFundPostingBatchId: originalBatchIds.join(','),
        shipmentId: input.shipmentId,
        transferGroupId,
        ...(input.shipmentNo === null ? {} : { shipmentNo: input.shipmentNo }),
      },
    })
    return { amountCny: amount.toFixed(2), batchIds: reversalBatchIds }
  }
}
