import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { deriveSalesOrderPaymentStatus } from '../sales-orders/domain/sales-order-decimal'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from '../sales-orders/receipts/sales-receipt-status'
import { SalesOrderAutomaticStateService } from '../sales-orders/sales-order-automatic-state.service'
import {
  SlhReconciliationLoadingItemFixDto, SlhReconciliationLoadingItemFixResultDto,
  SlhReconciliationSalesAmountAdjustDto, SlhReconciliationSalesAmountResultDto,
} from './slh-reconciliation-batch.dto'
import {
  mapSlhReconciliationBatchError,
  slhReconciliationBatchFailure,
} from './slh-reconciliation-batch.errors'
import { slhReconciliationBatchUuid } from './slh-reconciliation-batch.normalizer'
import {
  assertSlhReconciliationMemberNotFundPosted,
  authorizeSlhReconciliation,
  lockSlhReconciliationBatch,
  loadSlhReconciliationMember,
  revertSlhReconciliationMember,
  type SlhReconciliationCommandContext,
} from './slh-reconciliation-command'
import {
  resolveSlhSalesAmountTarget,
  validateSlhSalesAmountAdjustment,
} from './slh-reconciliation-sales-amount.logic'

const FIX_LOADING_ITEM_PERMISSION = 'slh-reconciliation:fix-loading-item'
const ADJUST_SALES_AMOUNT_PERMISSION = 'slh-reconciliation:adjust-sales-amount'
const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u
const SALES_AMOUNT_EDITABLE_STATUSES = ['CONFIRMED', 'PENDING_RECONCILIATION'] as const

/** 空串按「清空」处理，与采运侧的可空文本口径一致。 */
function optionalText(value: string | null | undefined): string | null | undefined {
  if (value === undefined) {
    return undefined
  }
  return value === null || value.trim() === '' ? null : value
}

/**
 * 对账页内的两处修正：装柜（代收 + 收货人）与销售金额（直接改已有产品行单价）。
 *
 * 两者都不改账单：账单是唯一可信源，修正的目标是让装柜/销售向账单与真实业务事实对齐。
 * 已核对的行在修正前先作废本行结算；修正销售金额还会作废该订单在所有进行中批次的结算，
 * 因为超收判定按订单汇总，单行重核不够。
 */
@Injectable()
export class SlhReconciliationExceptionService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly salesOrderStates: SalesOrderAutomaticStateService,
  ) {}

  /**
   * 修正装柜行：白名单只含代收货款与收货人三件。
   * 装柜行版本号用于防止覆盖采运侧的并发修改；修正后版本递增，柜次版本同步递增。
   */
  async fixLoadingItem(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    rawBatchLineId: string,
    input: SlhReconciliationLoadingItemFixDto,
  ): Promise<SlhReconciliationLoadingItemFixResultDto> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const batchLineId = slhReconciliationBatchUuid(rawBatchLineId)
    const codAmountTwd = input.codAmountTwd === undefined || input.codAmountTwd === null
      ? input.codAmountTwd
      : input.codAmountTwd.trim()
    if (codAmountTwd !== undefined && codAmountTwd !== null && !AMOUNT_PATTERN.test(codAmountTwd)) {
      return slhReconciliationBatchFailure('SLH_RECON_LOADING_ITEM_INVALID', '代收货款必须是非负、最多两位小数的金额', 422)
    }
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        const batch = await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        await authorizeSlhReconciliation(tx, this.access, context.actorUserId, ['slh-bills:reconcile', FIX_LOADING_ITEM_PERMISSION])
        const member = await loadSlhReconciliationMember(tx, batchId, batchLineId)
        assertSlhReconciliationMemberNotFundPosted(member)
        if (member.matchedLoadingItem.version !== input.expectedVersion) {
          return slhReconciliationBatchFailure('SLH_RECON_LOADING_ITEM_STATE_CHANGED', '装柜行已更新，请刷新后重新核对修改内容', 409)
        }
        const data: Prisma.ContainerLoadingItemUncheckedUpdateInput = { version: { increment: 1 }, updatedById: context.actorUserId }
        if (codAmountTwd !== undefined) {
          data.codAmountTwd = codAmountTwd === null ? null : new Prisma.Decimal(codAmountTwd)
        }
        const recipientName = optionalText(input.recipientName)
        const recipientPhone = optionalText(input.recipientPhone)
        const recipientAddress = optionalText(input.recipientAddress)
        if (recipientName !== undefined) data.recipientName = recipientName
        if (recipientPhone !== undefined) data.recipientPhone = recipientPhone
        if (recipientAddress !== undefined) data.recipientAddress = recipientAddress
        const reverted = await revertSlhReconciliationMember(tx, member)
        const updated = await tx.containerLoadingItem.update({
          where: { id: member.matchedLoadingItemId },
          data,
          select: { id: true, version: true, containerBatchId: true, codAmountTwd: true },
        })
        await tx.containerBatch.update({
          where: { id: updated.containerBatchId },
          data: { version: { increment: 1 }, updatedById: context.actorUserId },
        })
        await this.audit.record(tx, {
          eventType: 'SLH_RECONCILIATION_LOADING_ITEM_FIXED',
          outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'CONTAINER_LOADING_ITEM', targetId: updated.id,
          metadata: {
            batchId,
            batchNo: batch.batchNo,
            batchLineId: member.id,
            lineNumber: member.line.lineNumber,
            previousVersion: member.matchedLoadingItem.version,
            version: updated.version,
            codAmountTwd: updated.codAmountTwd?.toFixed(2) ?? null,
            recipientChanged: recipientName !== undefined || recipientPhone !== undefined || recipientAddress !== undefined,
            settledRowReverted: reverted,
          },
        })
        return { batchLineId: member.id, loadingItemVersion: updated.version }
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }

  /**
   * 修正销售金额：新总额由服务端按「全部未作废收款 + 在途表外 + 本批次该订单账单代收」重算，
   * 客户端提交的是逐行目标单价与定金/尾款拆分；任一项对不上就拒绝，不静默取整。
   */
  async adjustSalesAmount(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    rawBatchLineId: string,
    input: SlhReconciliationSalesAmountAdjustDto,
  ): Promise<SlhReconciliationSalesAmountResultDto> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const batchLineId = slhReconciliationBatchUuid(rawBatchLineId)
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        const batch = await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        await authorizeSlhReconciliation(tx, this.access, context.actorUserId, ['slh-bills:reconcile', ADJUST_SALES_AMOUNT_PERMISSION])
        const member = await loadSlhReconciliationMember(tx, batchId, batchLineId)
        assertSlhReconciliationMemberNotFundPosted(member)
        const ownership = member.matchedLoadingItem.shipment?.ownershipCurrent ?? null
        if (ownership?.ownerType !== 'SALES_ORDER' || ownership.ownerSalesOrder === null) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行没有当前销售归属，不能修正销售金额', 409)
        }
        const salesOrderId = ownership.ownerSalesOrder.id
        const posted = await tx.slhReconciliationSettlement.findFirst({
          where: { salesOrderId, batchLine: { is: { fundPostedAt: { not: null } } } },
          select: { id: true },
        })
        if (posted !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_ALREADY_POSTED', '该销售订单已有入账行，不能修正销售金额', 409)
        }
        await tx.$queryRaw(Prisma.sql`SELECT "id" FROM "sales_orders" WHERE "id" = ${salesOrderId}::uuid FOR UPDATE`)
        const order = await tx.salesOrder.findUnique({
          where: { id: salesOrderId },
          select: {
            id: true, orderNo: true, version: true, orderStatus: true, currencyCode: true,
            lineSubtotalAmount: true, agreedTotalAmount: true, depositDueAmount: true, balanceDueAmount: true,
            paymentStatus: true,
            lines: {
              where: { removedAt: null },
              orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
              select: { id: true, lineNumber: true, quantity: true, actualUnitPriceAmount: true, lineTotalAmount: true },
            },
          },
        })
        if (order === null) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '销售订单已不可用，暂时无法修正金额', 409)
        }
        if (order.version !== input.salesOrderExpectedVersion) {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_ORDER_STATE_CHANGED', '销售订单已更新，请刷新后重新核对修正内容', 409)
        }
        if (order.currencyCode !== 'TWD') {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_CURRENCY_UNSUPPORTED', '销售订单不是台币，暂不支持对账', 409)
        }
        if (!SALES_AMOUNT_EDITABLE_STATUSES.includes(order.orderStatus as typeof SALES_AMOUNT_EDITABLE_STATUSES[number])) {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_ORDER_NOT_EDITABLE', '只有已确认或待对账的销售订单可以修正金额', 409)
        }
        const paymentAggregate = await tx.salesOrderPayment.aggregate({
          where: { salesOrderId, voidedAt: null },
          _sum: { amount: true },
        })
        const receiptAggregate = await tx.salesReceiptRequest.aggregate({
          where: { salesOrderId, status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } },
          _sum: { amount: true },
        })
        // 本批次该订单的账单代收合计：挂起与未核对行同样计入，保证下一批次回填不超收。
        const batchMembers = await tx.slhReconciliationBatchLine.findMany({
          where: { batchId },
          select: {
            line: { select: { codAmountTwd: true } },
            matchedLoadingItem: {
              select: { shipment: { select: { ownershipCurrent: { select: { ownerType: true, ownerSalesOrderId: true } } } } },
            },
          },
        })
        const billCodAmountTwd = batchMembers
          .reduce((sum, row) => {
            const current = row.matchedLoadingItem.shipment?.ownershipCurrent
            if (current?.ownerType !== 'SALES_ORDER' || current.ownerSalesOrderId !== salesOrderId) {
              return sum
            }
            return sum.plus(row.line.codAmountTwd ?? 0)
          }, new Prisma.Decimal(0))
          .toFixed(2)
        const receivedAmount = paymentAggregate._sum.amount?.toFixed(2) ?? '0.00'
        const inFlightReceiptAmount = receiptAggregate._sum.amount?.toFixed(2) ?? '0.00'
        const expected = resolveSlhSalesAmountTarget({ receivedAmount, inFlightReceiptAmount, billCodAmountTwd })
        const validated = validateSlhSalesAmountAdjustment({
          expectedTargetAmount: expected,
          targetAmount: expected,
          depositDueAmount: input.depositDueAmount,
          balanceDueAmount: input.balanceDueAmount,
          lines: order.lines.map(line => ({
            lineId: line.id,
            quantity: line.quantity,
            unitPriceAmount: line.actualUnitPriceAmount.toFixed(2),
          })),
          adjustments: input.targetLineAdjustments,
        })
        if (!validated.ok) {
          return slhReconciliationBatchFailure(validated.error.code, validated.error.message, 409)
        }
        const changes: Array<{
          readonly lineId: string
          readonly lineNumber: number
          readonly oldUnitPriceAmount: string
          readonly newUnitPriceAmount: string
          readonly oldLineTotalAmount: string
          readonly newLineTotalAmount: string
        }> = []
        for (const line of validated.lines) {
          const current = order.lines.find(row => row.id === line.lineId)
          if (current === undefined) {
            return slhReconciliationBatchFailure('SLH_RECON_SALES_LINE_NOT_FOUND', '产品行已变化，请刷新后重试', 409)
          }
          if (current.actualUnitPriceAmount.toFixed(2) === line.unitPriceAmount
            && current.lineTotalAmount.toFixed(2) === line.lineTotalAmount) {
            continue
          }
          await tx.salesOrderLine.update({
            where: { id: line.lineId },
            data: {
              actualUnitPriceAmount: new Prisma.Decimal(line.unitPriceAmount),
              lineTotalAmount: new Prisma.Decimal(line.lineTotalAmount),
            },
          })
          changes.push({
            lineId: line.lineId,
            lineNumber: current.lineNumber,
            oldUnitPriceAmount: current.actualUnitPriceAmount.toFixed(2),
            newUnitPriceAmount: line.unitPriceAmount,
            oldLineTotalAmount: current.lineTotalAmount.toFixed(2),
            newLineTotalAmount: line.lineTotalAmount,
          })
        }
        if (changes.length === 0) {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_AMOUNT_UNCHANGED', '销售金额没有变化，无需修正', 409)
        }
        const paymentStatus = deriveSalesOrderPaymentStatus(expected, receivedAmount)
        await tx.salesOrder.update({
          where: { id: salesOrderId },
          data: {
            lineSubtotalAmount: new Prisma.Decimal(expected),
            agreedTotalAmount: new Prisma.Decimal(expected),
            depositDueAmount: new Prisma.Decimal(input.depositDueAmount),
            balanceDueAmount: new Prisma.Decimal(input.balanceDueAmount),
            paymentStatus,
            version: { increment: 1 },
          },
        })
        if (paymentStatus !== order.paymentStatus) {
          await tx.salesOrderStatusHistory.create({
            data: {
              salesOrderId,
              dimension: 'PAYMENT',
              fromStatus: order.paymentStatus,
              toStatus: paymentStatus,
              reason: `顺联航对账修正销售金额后重算付款状态：已收 ${receivedAmount}，总额 ${expected}`,
              changedByUserId: context.actorUserId,
            },
          })
        }
        await tx.salesOrderAmountRevision.create({
          data: {
            salesOrderId,
            oldLineSubtotalAmount: order.lineSubtotalAmount,
            oldAgreedTotalAmount: order.agreedTotalAmount,
            oldDepositDueAmount: order.depositDueAmount,
            oldBalanceDueAmount: order.balanceDueAmount,
            newLineSubtotalAmount: new Prisma.Decimal(expected),
            newAgreedTotalAmount: new Prisma.Decimal(expected),
            newDepositDueAmount: new Prisma.Decimal(input.depositDueAmount),
            newBalanceDueAmount: new Prisma.Decimal(input.balanceDueAmount),
            lineChanges: changes,
            reason: input.reason,
            changedByUserId: context.actorUserId,
          },
        })
        // 超收按订单汇总判定：改总额后，该订单在所有进行中批次的核对结果都可能失效。
        const activeSettlements = await tx.slhReconciliationSettlement.findMany({
          where: { salesOrderId, status: 'ACTIVE', batch: { completedAt: null } },
          select: { id: true, batchLineId: true, billLineId: true },
        })
        if (activeSettlements.length > 0) {
          await tx.slhReconciliationSettlement.updateMany({
            where: { id: { in: activeSettlements.map(settlement => settlement.id) } },
            data: { status: 'SUPERSEDED' },
          })
          await tx.slhReconciliationBatchLine.updateMany({
            where: { id: { in: [...new Set(activeSettlements.map(settlement => settlement.batchLineId))] } },
            data: { reconciledAt: null, reconciledById: null },
          })
          await tx.slhBillLine.updateMany({
            where: { id: { in: [...new Set(activeSettlements.map(settlement => settlement.billLineId))] } },
            data: { reconciledAt: null },
          })
        }
        await this.audit.record(tx, {
          eventType: 'SLH_RECONCILIATION_SALES_AMOUNT_ADJUSTED',
          outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'SALES_ORDER', targetId: salesOrderId,
          metadata: {
            batchId,
            batchNo: batch.batchNo,
            batchLineId: member.id,
            salesOrderNo: order.orderNo,
            oldAgreedTotalAmount: order.agreedTotalAmount.toFixed(2),
            newAgreedTotalAmount: expected,
            receivedAmount,
            inFlightReceiptAmount,
            billCodAmountTwd,
            changedLineCount: changes.length,
            supersededSettlementCount: activeSettlements.length,
          },
        })
        // 金额修正可能刚好抹平付款差额（无 COD、无在途的单）：与入账同一条重算链路，
        // 满足「已签收 + 已付清 + 全部归属行核对入账」就推进到已完成；仅被覆盖时留在待对账。
        await this.salesOrderStates.advanceWhenEligible(tx, context, salesOrderId, 'RECONCILIATION')
        return {
          salesOrderId,
          orderNo: order.orderNo,
          agreedTotalAmount: expected,
          depositDueAmount: input.depositDueAmount,
          balanceDueAmount: input.balanceDueAmount,
          receivedAmount,
          inFlightReceiptAmount,
          billCodAmountTwd,
          lineChanges: changes,
        }
      }, { timeout: 60_000 })
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }
}
