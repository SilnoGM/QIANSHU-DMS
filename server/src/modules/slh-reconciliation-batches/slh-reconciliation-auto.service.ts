import { randomUUID } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from '../sales-orders/receipts/sales-receipt-status'
import {
  buildSlhSettlementAllocation,
  SlhAllocationError,
  type SlhAllocationResult,
} from './slh-reconciliation-allocation.logic'
import {
  evaluateSlhAutoReconcileGroups,
  type SlhAutoReconcileGroupEvaluation,
  type SlhAutoReconcileMemberSnapshot,
  type SlhAutoReconcileOrderSnapshot,
} from './slh-reconciliation-auto.logic'
import {
  SlhReconciliationAutoGroupStatusDto,
  SlhReconciliationAutoSkipReasonDto,
  SlhReconciliationSettlementRateSourceDto,
} from './slh-reconciliation-batch.dto'
import type {
  SlhReconciliationAutoGroupDto,
  SlhReconciliationAutoReconcileRequestDto,
  SlhReconciliationAutoReconcileResultDto,
} from './slh-reconciliation-batch.dto'
import { mapSlhReconciliationBatchError, slhReconciliationBatchFailure } from './slh-reconciliation-batch.errors'
import { slhReconciliationBatchUuid } from './slh-reconciliation-batch.normalizer'
import {
  lockSlhReconciliationBatch,
  slhReconciliationDigest,
  slhReconciliationHash,
  type SlhReconciliationCommandContext,
} from './slh-reconciliation-command'
import { SlhReconciliationIssueService } from './slh-reconciliation-issue.service'
import {
  PAYMENT_FEE_RATE,
  SETTLEMENT_BILL_AMOUNT_CURRENCY,
  SETTLEMENT_CURRENCY,
  SETTLEMENT_SYSTEM_RATE_CURRENCY,
  resolveSettlementAmounts,
} from './slh-reconciliation-settlement.logic'

/**
 * 订单组加载范围：自动对账与 settle() 使用同一批单据字段。
 * 只多带当前销售归属的收款/在途收款，用于在服务端重算「实际待收」。
 */
const autoBatchInclude = {
  bill: { select: { slhBillNo: true, embeddedForeignUnitsPerCny: true } },
  members: {
    orderBy: [{ line: { lineNumber: 'asc' } }, { id: 'asc' }],
    select: {
      id: true,
      lineId: true,
      reconciledAt: true,
      line: {
        select: {
          lineNumber: true,
          codAmountTwd: true,
          ntdSurchargeAmountTwd: true,
          payableAmountCny: true,
          surchargeAmountCny: true,
          freightAmountCny: true,
          codHandlingAmountCny: true,
          correctionOfLineId: true,
          correctionReason: true,
          correctedBy: { select: { id: true } },
          warehouseReceiptReference: true,
          shippingMarkText: true,
          charges: {
            select: { id: true, chargeType: true, currencyCode: true, amount: true },
            orderBy: { id: 'asc' },
          },
        },
      },
      matchedLoadingItem: {
        select: {
          id: true,
          containerBatchId: true,
          codAmountTwd: true,
          containerBatch: { select: { containerBatchName: true } },
          shipment: {
            select: {
              shipmentNo: true,
              purchaseOrder: {
                select: {
                  id: true,
                  orderNo: true,
                  salesOrder: {
                    select: { id: true, orderNo: true, currencyCode: true, agreedTotalAmount: true },
                  },
                },
              },
              ownershipCurrent: {
                select: {
                  ownerType: true,
                  ownerSalesOrder: {
                    select: { id: true, orderNo: true, currencyCode: true, orderStatus: true, agreedTotalAmount: true },
                  },
                },
              },
            },
          },
        },
      },
      settlements: { where: { status: 'ACTIVE' }, select: { id: true }, take: 1 },
      issues: { where: { status: 'OPEN' }, select: { id: true }, take: 1 },
    },
  },
} satisfies Prisma.SlhReconciliationBatchInclude

type AutoBatchRow = Prisma.SlhReconciliationBatchGetPayload<{ include: typeof autoBatchInclude }>
type AutoMemberRow = AutoBatchRow['members'][number]

interface AutoState {
  readonly batch: AutoBatchRow
  readonly members: readonly AutoMemberRow[]
  readonly orderSnapshots: ReadonlyMap<string, SlhAutoReconcileOrderSnapshot>
  readonly openBillLineIds: ReadonlySet<string>
  readonly memberSnapshots: readonly SlhAutoReconcileMemberSnapshot[]
  readonly evaluations: readonly SlhAutoReconcileGroupEvaluation[]
}

interface AutoRate {
  readonly source: SlhReconciliationSettlementRateSourceDto
  readonly rate: string
}

interface AutoSettlementDraft {
  readonly member: AutoMemberRow
  readonly purchaseOrder: NonNullable<NonNullable<AutoMemberRow['matchedLoadingItem']['shipment']>['purchaseOrder']>
  readonly salesOrder: NonNullable<NonNullable<NonNullable<AutoMemberRow['matchedLoadingItem']['shipment']>['purchaseOrder']>['salesOrder']>
  readonly currentSalesOrder: NonNullable<NonNullable<NonNullable<AutoMemberRow['matchedLoadingItem']['shipment']>['ownershipCurrent']>['ownerSalesOrder']>
  readonly amounts: ReturnType<typeof resolveSettlementAmounts>
  readonly allocation: SlhAllocationResult
}

/** 自动对账：按当前销售归属订单分组，整组通过才一起写结算并标绿；只核对、不完成批次。 */
@Injectable()
export class SlhReconciliationAutoService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly issues: SlhReconciliationIssueService,
  ) {}

  /**
   * 预检或执行。dryRun 默认 true（省略时只读）；执行按订单组各自一个事务，
   * 组内任一行失败整组回滚，其他订单组不受影响。
   */
  async run(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    input: SlhReconciliationAutoReconcileRequestDto,
  ): Promise<SlhReconciliationAutoReconcileResultDto> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const dryRun = input.dryRun !== false
    try {
      const state = await this.loadState(this.prisma, batchId)
      if (state.batch.completedAt !== null) {
        return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_IN_PROGRESS', '该批次已经结束，不能再自动对账', 409)
      }
      const rate = await this.resolveRate(this.prisma, state.batch, input.manualRate)
      if (dryRun) {
        return this.buildResult(batchId, true, rate, state.evaluations, new Map())
      }
      if (rate === null && state.evaluations.some(group => group.status === 'READY')) {
        return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_RATE_UNAVAILABLE', '系统汇率与账单内嵌汇率都不存在，请手动填写汇率', 409)
      }

      const settled = new Map<string, readonly string[]>()
      const executed: SlhAutoReconcileGroupEvaluation[] = []
      for (const group of state.evaluations) {
        if (group.status !== 'READY') {
          executed.push(group)
          continue
        }
        const outcome = await this.executeGroup(context, batchId, group.salesOrderId, input.manualRate)
        if (outcome.kind === 'SETTLED') {
          settled.set(group.salesOrderId ?? '', outcome.settlementIds)
          executed.push({ ...group, status: 'READY' })
        }
        else {
          executed.push({
            ...group,
            status: 'SKIPPED',
            reason: outcome.reason,
          })
        }
      }
      return this.buildResult(batchId, false, rate, executed, settled)
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }

  /** 单组事务：锁批次、重新加载并复核，再把该组全部成员写入结算。 */
  private async executeGroup(
    context: SlhReconciliationCommandContext,
    batchId: string,
    salesOrderId: string | null,
    manualRate: string | null | undefined,
  ): Promise<{ kind: 'SETTLED', settlementIds: readonly string[] } | { kind: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto }> {
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        let state = await this.loadState(tx, batchId)
        await this.lockOrderRows(tx, state.orderSnapshots.keys())
        // 订单行锁之后再取一次快照：收款/在途在两次读取之间变化时以锁内快照为准。
        state = await this.loadState(tx, batchId)
        const current = state.evaluations.find(group => group.salesOrderId === salesOrderId)
        if (current === undefined || current.status !== 'READY' || current.salesOrderId === null) {
          return {
            kind: 'SKIPPED' as const,
            reason: current?.reason ?? SlhReconciliationAutoSkipReasonDto.SETTLEMENT_FAILED,
          }
        }
        const rate = await this.resolveRate(tx, state.batch, manualRate)
        if (rate === null) {
          return { kind: 'SKIPPED' as const, reason: SlhReconciliationAutoSkipReasonDto.SETTLEMENT_FAILED }
        }
        const drafts = this.buildDrafts(state, current, rate)
        const settlementIds: string[] = []
        for (const draft of drafts) {
          settlementIds.push(await this.writeSettlement(tx, context, state.batch, draft, rate))
        }
        return { kind: 'SETTLED' as const, settlementIds }
      }, { timeout: 60_000 })
    }
    catch (error) {
      // 组内已回滚；把可预期的金额/分摊失败降级为「跳过」，其余错误继续上抛。
      if (error instanceof SlhAllocationError) {
        return { kind: 'SKIPPED', reason: SlhReconciliationAutoSkipReasonDto.SETTLEMENT_FAILED }
      }
      throw error
    }
  }

  private buildDrafts(
    state: AutoState,
    group: SlhAutoReconcileGroupEvaluation,
    rate: AutoRate,
  ): readonly AutoSettlementDraft[] {
    const memberIds = new Set(group.memberIds)
    const members = state.members.filter(member => memberIds.has(member.id))
    return members.map((member) => {
      const purchaseOrder = member.matchedLoadingItem.shipment?.purchaseOrder
      const salesOrder = purchaseOrder?.salesOrder
      const currentSalesOrder = member.matchedLoadingItem.shipment?.ownershipCurrent?.ownerSalesOrder
      if (purchaseOrder === null || purchaseOrder === undefined
        || salesOrder === null || salesOrder === undefined
        || currentSalesOrder === null || currentSalesOrder === undefined) {
        throw new SlhAllocationError('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行的采购或销售来源缺失，暂时无法结算')
      }
      const amounts = resolveSettlementAmounts({
        codAmountTwd: member.line.codAmountTwd?.toFixed(2) ?? null,
        ntdSurchargeAmountTwd: member.line.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
        payableAmountCny: member.line.payableAmountCny?.toFixed(2) ?? null,
        salesAmount: currentSalesOrder.agreedTotalAmount.toFixed(2),
        rate: rate.rate,
        paymentFeeRate: PAYMENT_FEE_RATE,
      })
      const allocation = buildSlhSettlementAllocation({
        charges: member.line.charges.map(charge => ({
          id: charge.id,
          chargeType: charge.chargeType,
          currencyCode: charge.currencyCode as 'CNY' | 'TWD',
          amount: charge.amount.toFixed(2),
        })),
        freightAmountCny: member.line.freightAmountCny?.toFixed(2) ?? null,
        codHandlingAmountCny: member.line.codHandlingAmountCny?.toFixed(2) ?? null,
        surchargeAmountCny: member.line.surchargeAmountCny?.toFixed(2) ?? null,
        codAmountTwd: member.line.codAmountTwd?.toFixed(2) ?? null,
        ntdSurchargeAmountTwd: member.line.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
        payableAmountCny: member.line.payableAmountCny?.toFixed(2) ?? null,
        originSalesOrder: {
          id: salesOrder.id,
          orderNo: salesOrder.orderNo,
          currencyCode: salesOrder.currencyCode,
          agreedTotalAmount: salesOrder.agreedTotalAmount.toFixed(2),
        },
        currentSalesOrder: {
          id: currentSalesOrder.id,
          orderNo: currentSalesOrder.orderNo,
          currencyCode: currentSalesOrder.currencyCode,
          agreedTotalAmount: currentSalesOrder.agreedTotalAmount.toFixed(2),
        },
        rate: rate.rate,
        paymentFeeRate: PAYMENT_FEE_RATE,
        overrides: [],
      })
      return { member, purchaseOrder, salesOrder, currentSalesOrder, amounts, allocation }
    })
  }

  /** 写一条自动结算，字段与 settle() 的写入口径保持一致；自动核对不写可解释差异备注。 */
  private async writeSettlement(
    tx: Prisma.TransactionClient,
    context: SlhReconciliationCommandContext,
    batch: AutoBatchRow,
    draft: AutoSettlementDraft,
    rate: AutoRate,
  ): Promise<string> {
    const { member, purchaseOrder, currentSalesOrder, amounts, allocation } = draft
    const payload = {
      batchLineId: member.id,
      rateSource: rate.source,
      rate: rate.rate,
      amounts,
      allocation,
      trigger: 'AUTO',
    }
    const requestKeyHash = slhReconciliationDigest(`slh-reconciliation-auto:${member.id}:${randomUUID()}`)
    const payloadHash = slhReconciliationDigest(slhReconciliationHash(payload))
    const created = await tx.slhReconciliationSettlement.create({
      data: {
        batchId: batch.id,
        batchLineId: member.id,
        billId: batch.billId,
        billLineId: member.lineId,
        loadingItemId: member.matchedLoadingItem.id,
        containerBatchId: member.matchedLoadingItem.containerBatchId,
        purchaseOrderId: purchaseOrder.id,
        salesOrderId: currentSalesOrder.id,
        origin: 'AUTO',
        rateSource: rate.source,
        foreignUnitsPerCny: rate.rate,
        paymentFeeRate: PAYMENT_FEE_RATE,
        salesOrderNo: currentSalesOrder.orderNo,
        purchaseOrderNo: purchaseOrder.orderNo,
        containerBatchNo: member.matchedLoadingItem.containerBatch.containerBatchName,
        shipmentNo: member.matchedLoadingItem.shipment?.shipmentNo ?? null,
        slhBillNo: batch.bill.slhBillNo,
        warehouseReceiptReference: member.line.warehouseReceiptReference,
        shippingMarkText: member.line.shippingMarkText,
        codAmountTwd: amounts.codAmountTwd,
        codAmountCurrency: SETTLEMENT_BILL_AMOUNT_CURRENCY,
        ntdSurchargeAmountTwd: amounts.ntdSurchargeAmountTwd,
        ntdSurchargeCurrency: SETTLEMENT_BILL_AMOUNT_CURRENCY,
        payableAmountCny: amounts.payableAmountCny,
        payableCurrency: SETTLEMENT_CURRENCY,
        settlementAmountCny: amounts.settlementAmountCny,
        settlementCurrency: SETTLEMENT_CURRENCY,
        salesAmount: amounts.salesAmount,
        salesCurrency: currentSalesOrder.currencyCode,
        paymentFeeAmountCny: amounts.paymentFeeAmountCny,
        paymentFeeCurrency: SETTLEMENT_CURRENCY,
        allocationSnapshot: JSON.parse(JSON.stringify(allocation)) as Prisma.InputJsonValue,
        requestKeyHash,
        payloadHash,
        createdById: context.actorUserId,
      },
      select: { id: true },
    })
    const reconciledAt = new Date()
    if (member.reconciledAt === null) {
      await tx.slhReconciliationBatchLine.update({
        where: { id: member.id },
        data: { reconciledAt, reconciledById: context.actorUserId },
      })
    }
    await tx.slhBillLine.update({
      where: { id: member.lineId },
      data: { reconciledAt },
    })
    await this.issues.resolveAfterSettlement(tx, {
      billLineId: member.lineId,
      settlementId: created.id,
      actorUserId: context.actorUserId,
      requestId: context.requestId,
    })
    await this.audit.record(tx, {
      eventType: 'SLH_BILL_LINES_RECONCILED',
      outcome: 'SUCCESS',
      actorType: 'USER',
      actorUserId: context.actorUserId,
      requestId: context.requestId,
      targetType: 'SLH_RECONCILIATION_SETTLEMENT',
      targetId: created.id,
      metadata: {
        trigger: 'AUTO',
        batchNo: batch.batchNo,
        slhBillNo: batch.bill.slhBillNo,
        batchLineId: member.id,
        salesOrderId: currentSalesOrder.id,
        rateSource: rate.source,
        foreignUnitsPerCny: rate.rate,
        settlementAmountCny: amounts.settlementAmountCny,
        paymentFeeAmountCny: amounts.paymentFeeAmountCny,
      },
    })
    return created.id
  }

  private async loadState(db: Prisma.TransactionClient, batchId: string): Promise<AutoState> {
    const batch = await db.slhReconciliationBatch.findUnique({
      where: { id: batchId },
      include: autoBatchInclude,
    })
    if (batch === null) {
      return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
    }
    const billLineIds = batch.members.map(member => member.lineId)
    const [openIssues, orders] = await Promise.all([
      db.slhReconciliationIssue.findMany({
        where: { billLineId: { in: billLineIds }, status: 'OPEN' },
        select: { billLineId: true },
      }),
      db.salesOrder.findMany({
        where: {
          id: {
            in: batch.members
              .map(member => member.matchedLoadingItem.shipment?.ownershipCurrent?.ownerSalesOrder?.id)
              .filter((id): id is string => id !== null && id !== undefined),
          },
        },
        select: {
          id: true,
          orderNo: true,
          currencyCode: true,
          orderStatus: true,
          agreedTotalAmount: true,
          payments: { where: { voidedAt: null }, select: { amount: true } },
          receiptRequests: {
            where: { status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } },
            select: { amount: true },
          },
        },
      }),
    ])
    const orderSnapshots = new Map<string, SlhAutoReconcileOrderSnapshot>(orders.map((order) => {
      const received = order.payments.reduce((sum, payment) => sum.plus(payment.amount), new Prisma.Decimal(0))
      const inFlight = order.receiptRequests.reduce((sum, request) => sum.plus(request.amount), new Prisma.Decimal(0))
      return [order.id, {
        id: order.id,
        orderNo: order.orderNo,
        currencyCode: order.currencyCode,
        orderStatus: order.orderStatus,
        outstandingAmount: order.agreedTotalAmount.minus(received).toFixed(2),
        inFlightReceiptAmount: inFlight.toFixed(2),
      }]
    }))
    const openBillLineIds = new Set(openIssues.map(issue => issue.billLineId))
    const memberSnapshots: SlhAutoReconcileMemberSnapshot[] = batch.members.map((member) => {
      const order = member.matchedLoadingItem.shipment?.ownershipCurrent?.ownerSalesOrder
      return {
        id: member.id,
        billCodAmountTwd: member.line.codAmountTwd?.toFixed(2) ?? null,
        loadingCodAmountTwd: member.matchedLoadingItem.codAmountTwd?.toFixed(2) ?? null,
        isCorrectionLinked: member.line.correctionOfLineId !== null || member.line.correctedBy !== null,
        shippingMarkText: member.line.shippingMarkText,
        reconciledAt: member.reconciledAt,
        hasOpenIssue: openBillLineIds.has(member.lineId) || member.issues.length > 0,
        hasActiveSettlement: member.settlements.length > 0,
        hasPurchaseSource: member.matchedLoadingItem.shipment?.purchaseOrder != null,
        hasSalesSource: member.matchedLoadingItem.shipment?.purchaseOrder?.salesOrder != null,
        order: order === null || order === undefined ? null : orderSnapshots.get(order.id) ?? null,
      }
    })
    return {
      batch,
      members: batch.members,
      orderSnapshots,
      openBillLineIds,
      memberSnapshots,
      evaluations: evaluateSlhAutoReconcileGroups(memberSnapshots),
    }
  }

  /** 锁订单行：与完成批次/收款确认同序，保证组内金额判定读到稳定的收款快照。 */
  private async lockOrderRows(tx: Prisma.TransactionClient, orderIds: Iterable<string>): Promise<void> {
    const ids = [...orderIds].sort()
    if (ids.length === 0) {
      return
    }
    await tx.$queryRaw(Prisma.sql`
      SELECT "id" FROM "sales_orders"
      WHERE "id" IN (${Prisma.join(ids.map(id => Prisma.sql`${id}::uuid`))})
      ORDER BY "id" FOR UPDATE
    `)
  }

  /** 汇率顺序：系统 → 账单内嵌 → 手动；手动汇率只在前两者都缺失时生效。 */
  private async resolveRate(
    db: Prisma.TransactionClient,
    batch: AutoBatchRow,
    manualRate: string | null | undefined,
  ): Promise<AutoRate | null> {
    const system = await db.exchangeRate.findFirst({
      where: { currency: { code: SETTLEMENT_SYSTEM_RATE_CURRENCY, enabled: true } },
      select: { foreignUnitsPerCny: true },
    })
    if (system !== null) {
      return { source: SlhReconciliationSettlementRateSourceDto.SYSTEM, rate: system.foreignUnitsPerCny.toFixed(4) }
    }
    if (batch.bill.embeddedForeignUnitsPerCny !== null) {
      return { source: SlhReconciliationSettlementRateSourceDto.EMBEDDED, rate: batch.bill.embeddedForeignUnitsPerCny.toFixed(4) }
    }
    if (manualRate === undefined || manualRate === null) {
      return null
    }
    const value = new Prisma.Decimal(manualRate)
    if (!value.greaterThan(0)) {
      return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_RATE_UNAVAILABLE', '手动汇率必须大于 0', 409)
    }
    return { source: SlhReconciliationSettlementRateSourceDto.MANUAL, rate: value.toFixed(4) }
  }

  private buildResult(
    batchId: string,
    dryRun: boolean,
    rate: AutoRate | null,
    groups: readonly SlhAutoReconcileGroupEvaluation[],
    settled: ReadonlyMap<string, readonly string[]>,
  ): SlhReconciliationAutoReconcileResultDto {
    const serialized: SlhReconciliationAutoGroupDto[] = groups.map((group) => ({
      salesOrderId: group.salesOrderId,
      salesOrderNo: group.salesOrderNo,
      memberIds: [...group.memberIds],
      memberCount: group.memberCount,
      shippingMarkTexts: [...group.shippingMarkTexts],
      billCodAmountTwd: group.billCodAmountTwd,
      expectedOutstandingAmount: group.expectedOutstandingAmount,
      status: group.status === 'READY'
        ? (settled.has(group.salesOrderId ?? '') ? SlhReconciliationAutoGroupStatusDto.SETTLED : SlhReconciliationAutoGroupStatusDto.READY)
        : SlhReconciliationAutoGroupStatusDto.SKIPPED,
      reason: group.reason,
      settlementIds: [...(settled.get(group.salesOrderId ?? '') ?? [])],
    }))
    const settledGroups = serialized.filter(group => group.status === SlhReconciliationAutoGroupStatusDto.SETTLED)
    const skippedGroups = serialized.filter(group => group.status === SlhReconciliationAutoGroupStatusDto.SKIPPED)
    return {
      batchId,
      dryRun,
      rateSource: rate?.source ?? null,
      rate: rate?.rate ?? null,
      rateRequired: rate === null,
      groups: serialized,
      settledGroupCount: settledGroups.length,
      settledMemberCount: settledGroups.reduce((sum, group) => sum + group.memberCount, 0),
      skippedGroupCount: skippedGroups.length,
      skippedMemberCount: skippedGroups.reduce((sum, group) => sum + group.memberCount, 0),
    }
  }
}
