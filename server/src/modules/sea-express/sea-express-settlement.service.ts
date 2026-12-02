import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditService } from '../audit/audit.service'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import type { SeaExpressRowDto, SeaExpressSettleResultDto } from './sea-express.dto'
import { seaExpressFailure, SEA_EXPRESS_ERROR_CODES } from './sea-express.errors'
import type { SeaExpressVendorValue } from './sea-express.contract'
import { toSeaExpressRowDto } from './sea-express-query.service'

const Decimal = Prisma.Decimal

const SOURCE_SETTLEMENT = 'SEA_EXPRESS_SETTLEMENT'
const CONSUMER_SETTLEMENT = 'SEA_EXPRESS_SETTLEMENT.RECONCILE'
const SOURCE_COMPANY = 'SEA_EXPRESS_SETTLEMENT_COMPANY'
const CONSUMER_COMPANY = 'SEA_EXPRESS_SETTLEMENT_COMPANY.ALLOCATION'

export interface SeaExpressSettlementCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

export interface SeaExpressSettleInput {
  readonly rateSource: 'EMBEDDED' | 'SYSTEM' | 'MANUAL'
  readonly rate?: string
  readonly requestKey: string
  readonly version: number
}

export interface SeaExpressReverseInput {
  readonly reason: string
  readonly requestKey: string
}

@Injectable()
export class SeaExpressSettlementService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
    private readonly funds: FundPostingService,
  ) {}

  async settle(
    context: SeaExpressSettlementCommandContext,
    vendor: SeaExpressVendorValue,
    id: string,
    input: SeaExpressSettleInput,
  ): Promise<SeaExpressSettleResultDto> {
    return this.prisma.$transaction(async (tx) => {
      const table = vendor === 'SLH' ? 'slh_sea_express_rows' : 'youji_sea_express_rows'
      await tx.$queryRaw(Prisma.sql`SELECT id FROM ${Prisma.raw(`"${table}"`)} WHERE id = ${id}::uuid FOR UPDATE`)
      const row = await this.readRow(tx, vendor, id)
      if (row === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
      }
      if (row.status === 'VOID' || row.status === 'SETTLED' || row.status === 'DISPATCHED') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '只有待核对或待关联记录可以结算', HttpStatus.CONFLICT)
      }
      if (row.version !== input.version) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '海快记录已更新，请刷新后重试', HttpStatus.CONFLICT)
      }

      const replay = await this.readReplay(tx, vendor, id, input.requestKey)
      if (replay !== null) {
        return this.serializeSettlement(vendor, row, replay.settlementAmountCny?.toFixed(2) ?? null, replay.settlementRate.toFixed(4))
      }

      const rate = await this.resolveRate(tx, row.billEmbeddedRate, input)
      const cod = row.codAmountTwd ?? new Decimal(0)
      const ntd = (row.taxAmountTwd ?? new Decimal(0))
        .plus(row.oversizeAmountTwd ?? new Decimal(0))
        .plus(row.codHandlingAmountTwd ?? new Decimal(0))
      const payable = (row.freightAmountCny ?? new Decimal(0)).plus(row.deliveryFeeCny ?? new Decimal(0))
      const settlementAmount = cod.minus(ntd).div(rate).minus(payable).toDecimalPlaces(2, Decimal.ROUND_HALF_UP)
      const basis = row.shipmentId !== null && row.issuerUserId !== null ? 'SHIPMENT' : 'COMPANY'
      const settlementId = globalThis.crypto.randomUUID()

      const created = vendor === 'SLH'
        ? await tx.slhSeaExpressSettlement.create({
            data: {
              id: settlementId,
              rowId: id,
              status: 'ACTIVE',
              basis,
              salesOrderId: basis === 'SHIPMENT' ? row.salesOrderId : null,
              rateSource: input.rateSource,
              billEmbeddedRate: row.billEmbeddedRate,
              settlementRate: rate.toFixed(4),
              codAmountTwd: row.codAmountTwd,
              ntdSurchargeAmountTwd: ntd,
              payableAmountCny: payable,
              settlementAmountCny: settlementAmount,
              allocationSnapshot: { target: basis === 'SHIPMENT' ? 'CURRENT_ORDER' : 'COMPANY', salesOrderId: basis === 'SHIPMENT' ? row.salesOrderId : null },
              requestKey: input.requestKey,
              createdById: context.actorUserId,
            },
          })
        : await tx.youjiSeaExpressSettlement.create({
            data: {
              id: settlementId,
              rowId: id,
              status: 'ACTIVE',
              basis,
              salesOrderId: basis === 'SHIPMENT' ? row.salesOrderId : null,
              rateSource: input.rateSource,
              billEmbeddedRate: row.billEmbeddedRate,
              settlementRate: rate.toFixed(4),
              codAmountTwd: row.codAmountTwd,
              ntdSurchargeAmountTwd: ntd,
              payableAmountCny: payable,
              settlementAmountCny: settlementAmount,
              allocationSnapshot: { target: basis === 'SHIPMENT' ? 'CURRENT_ORDER' : 'COMPANY', salesOrderId: basis === 'SHIPMENT' ? row.salesOrderId : null },
              requestKey: input.requestKey,
              createdById: context.actorUserId,
            },
          })

      const amount = settlementAmount.toFixed(2)
      let postingBatchId: string | null = null
      if (!settlementAmount.isZero()) {
        const fundContext = basis === 'SHIPMENT'
          ? { sourceCode: SOURCE_SETTLEMENT, consumerCode: CONSUMER_SETTLEMENT, actorUserId: context.actorUserId, requestId: context.requestId }
          : { sourceCode: SOURCE_COMPANY, consumerCode: CONSUMER_COMPANY, actorUserId: context.actorUserId, requestId: context.requestId }
        const fundInput = {
          postingTypeCode: basis === 'SHIPMENT' ? 'ORDER_SETTLEMENT' : 'SEA_EXPRESS_COMPANY_ALLOCATION',
          ...(basis === 'SHIPMENT' ? { userId: row.issuerUserId! } : {}),
          amount,
          businessId: settlementId,
          businessNo: row.shipmentNo ?? id,
          summary: '海快结算',
          idempotencyKey: `${settlementId}:RECONCILE`,
        }
        await this.funds.lockBusinessEventAccountsInTransaction(tx, [{ context: fundContext, input: fundInput }])
        const preview = await this.funds.previewBusinessEventInTransaction(tx, fundContext, fundInput)
        const posted = await this.funds.postBusinessEventInTransaction(tx, fundContext, fundInput, preview)
        postingBatchId = posted.batchId
      }

      if (vendor === 'SLH') {
        await tx.slhSeaExpressSettlement.update({
          where: { id: settlementId },
          data: { postingBatchIds: postingBatchId === null ? [] : [postingBatchId] },
        })
      }
      else {
        await tx.youjiSeaExpressSettlement.update({
          where: { id: settlementId },
          data: { postingBatchIds: postingBatchId === null ? [] : [postingBatchId] },
        })
      }

      if (basis === 'SHIPMENT' && row.salesOrderId !== null && (row.codAmountTwd?.greaterThan(0) ?? false)) {
        await tx.salesOrderPayment.create({
          data: {
            salesOrderId: row.salesOrderId,
            paymentType: 'COD_BALANCE',
            amount: row.codAmountTwd!,
            receivedAt: new Date(),
            remark: `海快结算 ${row.shipmentNo ?? ''}`.trim(),
            createdByUserId: context.actorUserId,
            origin: 'SEA_EXPRESS_COD_SETTLEMENT',
            ...(vendor === 'SLH'
              ? { slhSeaExpressSettlementId: settlementId }
              : { youjiSeaExpressSettlementId: settlementId }),
            fundPostingBatchId: postingBatchId,
          },
        })
      }

      const now = new Date()
      const updated = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.update({
            where: { id },
            data: { status: 'SETTLED', settledAt: now, settledById: context.actorUserId, reconciledAt: now, reconciledById: context.actorUserId, version: { increment: 1 } },
          })
        : await tx.youjiSeaExpressRow.update({
            where: { id },
            data: { status: 'SETTLED', settledAt: now, settledById: context.actorUserId, reconciledAt: now, reconciledById: context.actorUserId, version: { increment: 1 } },
          })

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_SETTLED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: id,
        metadata: { vendor, settlementId: created.id, basis, rateSource: input.rateSource, rate: rate.toFixed(4), settlementAmount: amount },
      })

      return this.serializeSettlement(vendor, updated, amount, rate.toFixed(4))
    }, { timeout: 60_000 })
  }

  async reverse(
    context: SeaExpressSettlementCommandContext,
    vendor: SeaExpressVendorValue,
    id: string,
    input: SeaExpressReverseInput,
  ): Promise<SeaExpressRowDto> {
    return this.prisma.$transaction(async (tx) => {
      const table = vendor === 'SLH' ? 'slh_sea_express_rows' : 'youji_sea_express_rows'
      await tx.$queryRaw(Prisma.sql`SELECT id FROM ${Prisma.raw(`"${table}"`)} WHERE id = ${id}::uuid FOR UPDATE`)
      const row = await this.readRow(tx, vendor, id)
      if (row === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
      }
      if (row.status !== 'SETTLED') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '只有已结算记录可以撤销结算', HttpStatus.CONFLICT)
      }
      const settlement = vendor === 'SLH'
        ? await tx.slhSeaExpressSettlement.findFirst({ where: { rowId: id, status: 'ACTIVE' }, orderBy: { createdAt: 'desc' } })
        : await tx.youjiSeaExpressSettlement.findFirst({ where: { rowId: id, status: 'ACTIVE' }, orderBy: { createdAt: 'desc' } })
      if (settlement === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '没有可撤销的有效结算记录', HttpStatus.CONFLICT)
      }

      const batchIds = Array.isArray(settlement.postingBatchIds)
        ? settlement.postingBatchIds.filter((value): value is string => typeof value === 'string')
        : []
      const batches = batchIds.length === 0
        ? []
        : await tx.fundPostingBatch.findMany({
            where: { id: { in: batchIds } },
            select: { id: true, businessAmount: true },
          })
      for (const batch of batches) {
        const fundContext = settlement.basis === 'SHIPMENT'
          ? { sourceCode: SOURCE_SETTLEMENT, consumerCode: CONSUMER_SETTLEMENT, actorUserId: context.actorUserId, requestId: context.requestId }
          : { sourceCode: SOURCE_COMPANY, consumerCode: CONSUMER_COMPANY, actorUserId: context.actorUserId, requestId: context.requestId }
        await this.funds.reverseBusinessEventInTransaction(tx, fundContext, {
          originalBatchId: batch.id,
          amount: batch.businessAmount.toFixed(2),
          reason: input.reason,
          idempotencyKey: `${settlement.id}:REVERSE:${batch.id}:${input.requestKey}`,
        })
      }

      const now = new Date()
      await tx.salesOrderPayment.updateMany({
        where: vendor === 'SLH'
          ? { slhSeaExpressSettlementId: settlement.id, voidedAt: null }
          : { youjiSeaExpressSettlementId: settlement.id, voidedAt: null },
        data: { voidedAt: now, voidedByUserId: context.actorUserId, voidReason: input.reason },
      })

      if (vendor === 'SLH') {
        await tx.slhSeaExpressSettlement.update({
          where: { id: settlement.id },
          data: { status: 'REVERSED', reversedAt: now, reversedById: context.actorUserId, reversalReason: input.reason },
        })
      }
      else {
        await tx.youjiSeaExpressSettlement.update({
          where: { id: settlement.id },
          data: { status: 'REVERSED', reversedAt: now, reversedById: context.actorUserId, reversalReason: input.reason },
        })
      }

      const updated = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.update({
            where: { id },
            data: {
              status: row.shipmentId === null ? 'BILL_ONLY' : 'BILLED',
              settledAt: null,
              settledById: null,
              version: { increment: 1 },
            },
          })
        : await tx.youjiSeaExpressRow.update({
            where: { id },
            data: {
              status: row.shipmentId === null ? 'BILL_ONLY' : 'BILLED',
              settledAt: null,
              settledById: null,
              version: { increment: 1 },
            },
          })

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_SETTLEMENT_REVERSED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: id,
        metadata: { vendor, settlementId: settlement.id, reason: input.reason },
      })
      return toSeaExpressRowDto(updated, vendor, updated.warehouseLabelSnapshot)
    }, { timeout: 60_000 })
  }

  private async resolveRate(
    tx: Prisma.TransactionClient,
    embedded: Prisma.Decimal | null,
    input: SeaExpressSettleInput,
  ): Promise<Prisma.Decimal> {
    if (input.rateSource === 'EMBEDDED') {
      if (embedded === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '账单未记录汇率，请选择系统汇率或手动输入')
      }
      return embedded
    }
    if (input.rateSource === 'SYSTEM') {
      const rate = await tx.exchangeRate.findFirst({
        where: { currency: { code: 'TWD' } },
        select: { foreignUnitsPerCny: true },
      })
      if (rate === null || !rate.foreignUnitsPerCny.greaterThan(0)) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '系统未配置台币汇率，请手动输入')
      }
      return rate.foreignUnitsPerCny
    }
    const value = input.rate?.trim() ?? ''
    if (!/^(?:0|[1-9]\d{0,27})(?:\.\d{1,4})?$/u.test(value) || Number(value) <= 0) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '手动汇率必须是大于零、最多四位小数的数字')
    }
    return new Decimal(value)
  }

  private async readRow(tx: Prisma.TransactionClient, vendor: SeaExpressVendorValue, id: string) {
    return vendor === 'SLH'
      ? tx.slhSeaExpressRow.findUnique({ where: { id } })
      : tx.youjiSeaExpressRow.findUnique({ where: { id } })
  }

  private async readReplay(tx: Prisma.TransactionClient, vendor: SeaExpressVendorValue, rowId: string, requestKey: string) {
    return vendor === 'SLH'
      ? tx.slhSeaExpressSettlement.findFirst({ where: { rowId, requestKey }, select: { settlementAmountCny: true, settlementRate: true } })
      : tx.youjiSeaExpressSettlement.findFirst({ where: { rowId, requestKey }, select: { settlementAmountCny: true, settlementRate: true } })
  }

  private serializeSettlement(vendor: SeaExpressVendorValue, row: NonNullable<Awaited<ReturnType<SeaExpressSettlementService['readRow']>>>, amount: string | null, rate: string): SeaExpressSettleResultDto {
    return {
      row: toSeaExpressRowDto(row, vendor, row.warehouseLabelSnapshot),
      settlementAmountCny: amount,
      settlementRate: rate,
    }
  }
}
