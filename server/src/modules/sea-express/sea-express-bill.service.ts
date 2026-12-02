import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditService } from '../audit/audit.service'
import {
  advanceSalesOrdersWhenAllShipmentsLoaded,
  lockSalesOrderChains,
  salesOrderIdsOfShipments,
} from '../purchase-orders/shipments/sales-order-container-load-progress'
import {
  parseSeaExpressBill,
  type SeaExpressBillLine,
} from './sea-express-bill-parser'
import type { SeaExpressRowDto } from './sea-express.dto'
import { seaExpressFailure, SEA_EXPRESS_ERROR_CODES } from './sea-express.errors'
import { joinProductNames } from './sea-express.logic'
import type { SeaExpressMatchCandidate } from './sea-express-matching'
import { pickSeaExpressCandidate } from './sea-express-matching'
import type { SeaExpressVendorValue } from './sea-express.contract'
import { toSeaExpressRowDto } from './sea-express-query.service'

const Decimal = Prisma.Decimal

export interface SeaExpressBillCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

export interface SeaExpressBillImportResult {
  readonly fileName: string
  readonly lineCount: number
  readonly matched: number
  readonly created: number
  readonly overwritten: number
  readonly rejected: readonly { sourceRowNumber: number, reason: string }[]
}

export interface SeaExpressBillUpdateInput {
  readonly version: number
  readonly loadingDate?: string | null
  readonly transportMode?: string
  readonly warehouseReceiptReference?: string | null
  readonly carrierMarkText?: string | null
  readonly goodsName?: string | null
  readonly packageCount?: number | null
  readonly grossWeightKg?: string | null
  readonly dimensionsRaw?: string | null
  readonly unitPriceAmount?: string | null
  readonly volumeCai?: string | null
  readonly freightAmountCny?: string | null
  readonly taxAmountTwd?: string | null
  readonly oversizeAmountTwd?: string | null
  readonly codAmountTwd?: string | null
  readonly codHandlingAmountTwd?: string | null
  readonly deliveryFeeCny?: string | null
  readonly payableNetAmountCny?: string | null
  readonly recipientInfoRaw?: string | null
  readonly billEmbeddedRate?: string | null
}

const BILL_FIELD_KEYS = [
  'loadingDate', 'transportMode', 'warehouseReceiptReference', 'carrierMarkText', 'goodsName',
  'packageCount', 'grossWeightKg', 'dimensionsRaw', 'unitPriceAmount', 'volumeCai',
  'freightAmountCny', 'taxAmountTwd', 'oversizeAmountTwd', 'codAmountTwd', 'codHandlingAmountTwd',
  'deliveryFeeCny', 'payableNetAmountCny', 'recipientInfoRaw', 'billEmbeddedRate',
] as const

function billData(line: SeaExpressBillLine): Record<string, unknown> {
  return {
    loadingDate: new Date(`${line.loadingDate}T00:00:00.000Z`),
    transportMode: line.transportMode,
    warehouseReceiptReference: line.warehouseReceiptReference,
    carrierMarkText: line.carrierMarkText,
    goodsName: line.goodsName,
    packageCount: line.packageCount,
    grossWeightKg: line.grossWeightKg,
    dimensionsRaw: line.dimensionsRaw,
    unitPriceAmount: line.unitPriceAmount,
    volumeCai: line.volumeCai,
    freightAmountCny: line.freightAmountCny,
    taxAmountTwd: line.taxAmountTwd,
    oversizeAmountTwd: line.oversizeAmountTwd,
    codAmountTwd: line.codAmountTwd,
    codHandlingAmountTwd: line.codHandlingAmountTwd,
    deliveryFeeCny: line.deliveryFeeCny,
    payableNetAmountCny: line.payableNetAmountCny,
    recipientInfoRaw: line.recipientInfoRaw,
    recipientName: line.recipientName,
    recipientPhone: line.recipientPhone,
    billEmbeddedRate: line.billEmbeddedRate,
  }
}

function pickBillFields(row: Record<string, unknown>): Record<string, unknown> {
  const snapshot: Record<string, unknown> = {}
  for (const key of BILL_FIELD_KEYS) {
    const value = row[key]
    if (value instanceof Date) {
      snapshot[key] = value.toISOString().slice(0, 10)
    }
    else if (value !== null && typeof value === 'object' && 'toFixed' in value) {
      snapshot[key] = (value as { toFixed: (digits: number) => string }).toFixed(2)
    }
    else {
      snapshot[key] = value
    }
  }
  snapshot.recipientName = row.recipientName ?? null
  snapshot.recipientPhone = row.recipientPhone ?? null
  return snapshot
}

function appendHistory(existing: Prisma.JsonValue | null, entry: Record<string, unknown>): Prisma.InputJsonValue {
  const list = Array.isArray(existing) ? existing : []
  return [...list.slice(-9), entry] as Prisma.InputJsonValue
}

@Injectable()
export class SeaExpressBillService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async importBill(
    context: SeaExpressBillCommandContext,
    vendor: SeaExpressVendorValue,
    fileName: string,
    buffer: Buffer,
  ): Promise<SeaExpressBillImportResult> {
    const parsed = await parseSeaExpressBill(buffer)
    if (parsed.lines.length === 0) {
      return { fileName, lineCount: 0, matched: 0, created: 0, overwritten: 0, rejected: parsed.rejected }
    }

    const loadingDates = parsed.lines.map(line => line.loadingDate).sort()
    const candidateFrom = new Date(`${loadingDates[0]}T00:00:00.000Z`)
    candidateFrom.setUTCDate(candidateFrom.getUTCDate() - 16)
    const candidateTo = new Date(`${loadingDates.at(-1)!}T00:00:00.000Z`)
    candidateTo.setUTCDate(candidateTo.getUTCDate() + 16)

    return this.prisma.$transaction(async (tx) => {
      const existingByBillKey = new Map<string, { id: string, status: string, version: number }>()
      const receipts = [...new Set(parsed.lines.map(line => line.warehouseReceiptReference))]
      const existingRows = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.findMany({
            where: { warehouseReceiptReference: { in: receipts }, status: { not: 'VOID' } },
            select: { id: true, status: true, version: true, warehouseReceiptReference: true, carrierMarkText: true },
          })
        : await tx.youjiSeaExpressRow.findMany({
            where: { warehouseReceiptReference: { in: receipts }, status: { not: 'VOID' } },
            select: { id: true, status: true, version: true, warehouseReceiptReference: true, carrierMarkText: true },
          })
      for (const row of existingRows) {
        existingByBillKey.set(`${row.warehouseReceiptReference}\u0000${row.carrierMarkText}`, row)
      }

      const candidateRows = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.findMany({
            where: {
              shipmentId: { not: null },
              status: { in: ['DISPATCHED', 'BILLED'] },
              dispatchedAt: { gte: candidateFrom, lte: candidateTo },
            },
            select: { id: true, warehouseReceiptReference: true, goodsName: true, grossWeightKg: true, recipientName: true, recipientPhone: true, productNames: true, dispatchedAt: true },
          })
        : await tx.youjiSeaExpressRow.findMany({
            where: {
              shipmentId: { not: null },
              status: { in: ['DISPATCHED', 'BILLED'] },
              dispatchedAt: { gte: candidateFrom, lte: candidateTo },
            },
            select: { id: true, warehouseReceiptReference: true, goodsName: true, grossWeightKg: true, recipientName: true, recipientPhone: true, productNames: true, dispatchedAt: true },
          })
      const candidates: SeaExpressMatchCandidate[] = candidateRows.map(row => ({
        rowId: row.id,
        warehouseReceiptReference: row.warehouseReceiptReference,
        goodsName: row.goodsName,
        grossWeightKg: row.grossWeightKg === null ? null : row.grossWeightKg.toFixed(2),
        recipientName: row.recipientName,
        recipientPhone: row.recipientPhone,
        productNames: row.productNames,
        dispatchedAt: row.dispatchedAt?.toISOString() ?? null,
      }))
      const claimed = new Set<string>()
      const codCache = new Map<string, string | null>()

      let matched = 0
      let created = 0
      let overwritten = 0
      const rejected: Array<{ sourceRowNumber: number, reason: string }> = [...parsed.rejected]

      for (const line of parsed.lines) {
        const data = billData(line)
        const billKey = `${line.warehouseReceiptReference}\u0000${line.carrierMarkText}`
        const existing = existingByBillKey.get(billKey)
        const target = existing ?? (() => {
          const outcome = pickSeaExpressCandidate(vendor, line, candidates.filter(candidate => !claimed.has(candidate.rowId)))
          return outcome.rowId === null ? null : { id: outcome.rowId }
        })()

        if (existing !== undefined && existing.status === 'SETTLED') {
          rejected.push({ sourceRowNumber: line.sourceRowNumber, reason: '该账单行已结算，需先撤销结算再覆盖' })
          continue
        }

        const salesOrderId = target === null
          ? null
          : await this.readSalesOrderId(tx, vendor, target.id)
        const cod = await this.resolveCod(tx, salesOrderId, line.codAmountTwd, codCache)
        const payload = {
          ...data,
          codCurrentAmountTwd: cod.current,
          codDifferenceAmountTwd: cod.difference,
          sourceFileName: fileName,
          sourceRowNumber: line.sourceRowNumber,
          billImportedAt: new Date(),
          billImportedById: context.actorUserId,
        }

        if (target !== null) {
          const current = await this.readRowForBill(tx, vendor, target.id)
          if (current === null) {
            rejected.push({ sourceRowNumber: line.sourceRowNumber, reason: '匹配到的出货行已不可用' })
            continue
          }
          if (current.status === 'SETTLED') {
            rejected.push({ sourceRowNumber: line.sourceRowNumber, reason: '匹配到的出货行已结算，不能覆盖' })
            continue
          }
          claimed.add(target.id)
          const nextStatus = current.shipmentId === null ? 'BILL_ONLY' : 'BILLED'
          const history = appendHistory(current.billOverwriteHistory, {
            at: new Date().toISOString(),
            by: context.actorUserId,
            source: `${fileName}#${line.sourceRowNumber}`,
            before: pickBillFields(current),
            after: pickBillFields(payload),
          })
          const updateData = { ...payload, status: nextStatus, billOverwriteHistory: history, version: { increment: 1 } }
          if (vendor === 'SLH') {
            await tx.slhSeaExpressRow.update({ where: { id: target.id }, data: updateData as unknown as Prisma.SlhSeaExpressRowUncheckedUpdateInput })
          }
          else {
            await tx.youjiSeaExpressRow.update({ where: { id: target.id }, data: updateData as unknown as Prisma.YoujiSeaExpressRowUncheckedUpdateInput })
          }
          if (existing !== undefined) {
            overwritten += 1
          }
          else {
            matched += 1
          }
          continue
        }

        const createData = {
          ...payload,
          status: 'BILL_ONLY',
          transportMode: line.transportMode,
          recipientName: line.recipientName,
          recipientPhone: line.recipientPhone,
        }
        if (vendor === 'SLH') {
          await tx.slhSeaExpressRow.create({ data: createData as unknown as Prisma.SlhSeaExpressRowUncheckedCreateInput })
        }
        else {
          await tx.youjiSeaExpressRow.create({ data: createData as unknown as Prisma.YoujiSeaExpressRowUncheckedCreateInput })
        }
        created += 1
      }

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_BILL_IMPORTED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_BILL',
        targetId: fileName,
        metadata: {
          vendor, lineCount: parsed.lines.length, matched, created, overwritten, rejected: rejected.length,
        },
      })

      return { fileName, lineCount: parsed.lines.length, matched, created, overwritten, rejected }
    }, { timeout: 60_000 })
  }

  async updateRow(
    context: SeaExpressBillCommandContext,
    vendor: SeaExpressVendorValue,
    id: string,
    input: SeaExpressBillUpdateInput,
  ): Promise<SeaExpressRowDto> {
    return this.prisma.$transaction(async (tx) => {
      const row = await this.readRowForBill(tx, vendor, id)
      if (row === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
      }
      if (row.status === 'SETTLED' || row.status === 'VOID') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '已结算或已作废的记录不能修改账单信息', HttpStatus.CONFLICT)
      }
      if (row.version !== input.version) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '海快记录已更新，请刷新后重试', HttpStatus.CONFLICT)
      }
      const data: Record<string, unknown> = {}
      for (const key of BILL_FIELD_KEYS) {
        if (!(key in input)) {
          continue
        }
        const value = input[key as keyof SeaExpressBillUpdateInput]
        if (key === 'loadingDate') {
          data.loadingDate = typeof value === 'string' && value !== '' ? new Date(`${value}T00:00:00.000Z`) : null
        }
        else {
          data[key] = value ?? null
        }
      }
      const codInput = (input.codAmountTwd ?? (row.codAmountTwd === null ? null : row.codAmountTwd.toFixed(2)))
      const cod = await this.resolveCod(tx, row.salesOrderId, codInput, new Map())
      data.codCurrentAmountTwd = cod.current
      data.codDifferenceAmountTwd = cod.difference
      data.status = row.shipmentId === null ? 'BILL_ONLY' : 'BILLED'
      data.billOverwriteHistory = appendHistory(row.billOverwriteHistory, {
        at: new Date().toISOString(),
        by: context.actorUserId,
        source: 'manual',
        before: pickBillFields(row),
        after: pickBillFields({ ...row, ...data }),
      })
      data.version = { increment: 1 }
      const updated = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.update({ where: { id }, data })
        : await tx.youjiSeaExpressRow.update({ where: { id }, data })
      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_ROW_UPDATED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: id,
        metadata: { vendor, changedFields: Object.keys(data).filter(key => key !== 'version').join(',') },
      })
      return toSeaExpressRowDto(updated, vendor, updated.warehouseLabelSnapshot)
    }, { timeout: 30_000 })
  }

  async linkRow(
    context: SeaExpressBillCommandContext,
    vendor: SeaExpressVendorValue,
    id: string,
    target: { shipmentId?: string, shipmentNo?: string },
    version: number,
  ): Promise<SeaExpressRowDto> {
    return this.prisma.$transaction(async (tx) => {
      const row = await this.readRowForBill(tx, vendor, id)
      if (row === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
      }
      if (row.status !== 'BILL_ONLY') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '只有待关联记录可以关联货件', HttpStatus.CONFLICT)
      }
      if (row.version !== version) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '海快记录已更新，请刷新后重试', HttpStatus.CONFLICT)
      }

      let shipmentId = target.shipmentId ?? null
      if (shipmentId === null && target.shipmentNo !== undefined && target.shipmentNo.trim() !== '') {
        const found = await tx.purchaseOrderPart.findUnique({
          where: { shipmentNo: target.shipmentNo.trim() },
          select: { id: true },
        })
        shipmentId = found?.id ?? null
      }
      if (shipmentId === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_FOUND, '货件不存在，请核对货件编号', HttpStatus.NOT_FOUND)
      }

      const salesOrderIds = await salesOrderIdsOfShipments(tx, [shipmentId])
      await lockSalesOrderChains(tx, salesOrderIds)
      await tx.$queryRaw(Prisma.sql`SELECT id FROM "purchase_order_parts" WHERE id = ${shipmentId}::uuid FOR UPDATE`)
      const shipment = await tx.purchaseOrderPart.findUnique({
        where: { id: shipmentId },
        select: {
          id: true, shipmentNo: true, status: true, destinationWarehouseValue: true,
          deliveredAt: true, seaExpressDispatchedAt: true, seaExpressVendor: true,
          ownershipCurrent: { select: { ownerType: true, state: true, ownerSalesOrderId: true } },
          items: { select: { line: { select: { productNameSnapshot: true } } } },
        },
      })
      if (shipment === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_FOUND, '货件不存在', HttpStatus.NOT_FOUND)
      }
      if (shipment.status !== 'ACTIVE') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '只有有效货件可以关联')
      }
      if (shipment.ownershipCurrent?.ownerType === 'STORAGE_POOL') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STORAGE_POOL, '寄仓中的货件不能关联海快账单', HttpStatus.CONFLICT)
      }

      const [slhActive, youjiActive] = await Promise.all([
        tx.slhSeaExpressRow.findFirst({ where: { shipmentId, status: { not: 'VOID' } }, select: { id: true } }),
        tx.youjiSeaExpressRow.findFirst({ where: { shipmentId, status: { not: 'VOID' } }, select: { id: true } }),
      ])
      if (vendor === 'SLH' ? youjiActive !== null : slhActive !== null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.ALREADY_DISPATCHED, '该货件已在另一渠道登记海快', HttpStatus.CONFLICT)
      }

      const existingDispatchId = vendor === 'SLH' ? slhActive?.id ?? null : youjiActive?.id ?? null
      const salesOrderId = shipment.ownershipCurrent?.ownerSalesOrderId ?? null
      const salesOrder = salesOrderId === null
        ? null
        : await tx.salesOrder.findUnique({
            where: { id: salesOrderId },
            select: {
              id: true, orderNo: true, customerName: true, customerPhone: true,
              customerFullAddressSnapshot: true, balanceDueAmount: true, issuerUserId: true,
              issuer: { select: { displayName: true } },
            },
          })
      const cod = await this.resolveCod(tx, salesOrderId, row.codAmountTwd === null ? null : row.codAmountTwd.toFixed(2), new Map())
      const snapshot = {
        shipmentId,
        shipmentNo: shipment.shipmentNo ?? null,
        warehouseValue: shipment.destinationWarehouseValue ?? null,
        customerName: salesOrder?.customerName ?? null,
        recipientName: salesOrder?.customerName ?? row.recipientName,
        recipientPhone: salesOrder?.customerPhone ?? row.recipientPhone,
        recipientAddress: salesOrder?.customerFullAddressSnapshot ?? null,
        productNames: joinProductNames(shipment.items.map(item => item.line.productNameSnapshot)),
        salesOrderId,
        salesOrderNo: salesOrder?.orderNo ?? null,
        issuerUserId: salesOrder?.issuerUserId ?? null,
        issuerDisplayName: salesOrder?.issuer.displayName ?? null,
        codAmountTwdSnapshot: salesOrder?.balanceDueAmount ?? null,
        codCurrentAmountTwd: cod.current,
        codDifferenceAmountTwd: cod.difference,
        status: 'BILLED' as const,
      }

      if (existingDispatchId !== null && existingDispatchId !== id) {
        // 已有出货登记行：把账单段并入该行，待关联行作废，避免同一货件出现两条有效记录。
        const merged = vendor === 'SLH'
          ? await tx.slhSeaExpressRow.update({
              where: { id: existingDispatchId },
              data: {
                ...snapshot,
                loadingDate: row.loadingDate,
                transportMode: row.transportMode,
                warehouseReceiptReference: row.warehouseReceiptReference,
                carrierMarkText: row.carrierMarkText,
                goodsName: row.goodsName,
                packageCount: row.packageCount,
                grossWeightKg: row.grossWeightKg,
                dimensionsRaw: row.dimensionsRaw,
                unitPriceAmount: row.unitPriceAmount,
                volumeCai: row.volumeCai,
                freightAmountCny: row.freightAmountCny,
                taxAmountTwd: row.taxAmountTwd,
                oversizeAmountTwd: row.oversizeAmountTwd,
                codAmountTwd: row.codAmountTwd,
                codHandlingAmountTwd: row.codHandlingAmountTwd,
                deliveryFeeCny: row.deliveryFeeCny,
                payableNetAmountCny: row.payableNetAmountCny,
                recipientInfoRaw: row.recipientInfoRaw,
                billEmbeddedRate: row.billEmbeddedRate,
                sourceFileName: row.sourceFileName,
                sourceRowNumber: row.sourceRowNumber,
                billImportedAt: row.billImportedAt,
                billImportedById: row.billImportedById,
                version: { increment: 1 },
              },
            })
          : await tx.youjiSeaExpressRow.update({
              where: { id: existingDispatchId },
              data: {
                ...snapshot,
                loadingDate: row.loadingDate,
                transportMode: row.transportMode,
                warehouseReceiptReference: row.warehouseReceiptReference,
                carrierMarkText: row.carrierMarkText,
                goodsName: row.goodsName,
                packageCount: row.packageCount,
                grossWeightKg: row.grossWeightKg,
                dimensionsRaw: row.dimensionsRaw,
                unitPriceAmount: row.unitPriceAmount,
                volumeCai: row.volumeCai,
                freightAmountCny: row.freightAmountCny,
                taxAmountTwd: row.taxAmountTwd,
                oversizeAmountTwd: row.oversizeAmountTwd,
                codAmountTwd: row.codAmountTwd,
                codHandlingAmountTwd: row.codHandlingAmountTwd,
                deliveryFeeCny: row.deliveryFeeCny,
                payableNetAmountCny: row.payableNetAmountCny,
                recipientInfoRaw: row.recipientInfoRaw,
                billEmbeddedRate: row.billEmbeddedRate,
                sourceFileName: row.sourceFileName,
                sourceRowNumber: row.sourceRowNumber,
                billImportedAt: row.billImportedAt,
                billImportedById: row.billImportedById,
                version: { increment: 1 },
              },
            })
        await (vendor === 'SLH'
          ? tx.slhSeaExpressRow.update({ where: { id }, data: { status: 'VOID', voidedAt: new Date(), voidedById: context.actorUserId, voidReason: '账单行并入已登记出货行', version: { increment: 1 } } })
          : tx.youjiSeaExpressRow.update({ where: { id }, data: { status: 'VOID', voidedAt: new Date(), voidedById: context.actorUserId, voidReason: '账单行并入已登记出货行', version: { increment: 1 } } }))
        await this.audit.record(tx, {
          eventType: 'SEA_EXPRESS_ROW_LINKED',
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'SEA_EXPRESS_ROW',
          targetId: existingDispatchId,
          metadata: { vendor, shipmentId, mergedRowId: id },
        })
        return toSeaExpressRowDto(merged, vendor, merged.warehouseLabelSnapshot)
      }

      const updated = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.update({ where: { id }, data: { ...snapshot, version: { increment: 1 } } })
        : await tx.youjiSeaExpressRow.update({ where: { id }, data: { ...snapshot, version: { increment: 1 } } })

      if (shipment.seaExpressDispatchedAt === null) {
        const now = new Date()
        await tx.purchaseOrderPart.updateMany({
          where: { id: shipmentId, seaExpressDispatchedAt: null },
          data: {
            seaExpressDispatchedAt: now,
            seaExpressDispatchedById: context.actorUserId,
            seaExpressDispatchedRecordedAt: now,
            seaExpressVendor: vendor,
          },
        })
        if (shipment.deliveredAt === null) {
          await advanceSalesOrdersWhenAllShipmentsLoaded(tx, this.audit, {
            actorUserId: context.actorUserId,
            requestId: context.requestId,
            salesOrderIds,
            seaExpress: { vendor, rowIds: [updated.id] },
          })
        }
      }

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_ROW_LINKED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: id,
        metadata: { vendor, shipmentId },
      })
      return toSeaExpressRowDto(updated, vendor, updated.warehouseLabelSnapshot)
    }, { timeout: 30_000 })
  }

  private async readRowForBill(
    tx: Prisma.TransactionClient,
    vendor: SeaExpressVendorValue,
    id: string,
  ) {
    return vendor === 'SLH'
      ? tx.slhSeaExpressRow.findUnique({ where: { id } })
      : tx.youjiSeaExpressRow.findUnique({ where: { id } })
  }

  private async readSalesOrderId(tx: Prisma.TransactionClient, vendor: SeaExpressVendorValue, id: string): Promise<string | null> {
    if (vendor === 'SLH') {
      const row = await tx.slhSeaExpressRow.findUnique({ where: { id }, select: { salesOrderId: true } })
      return row?.salesOrderId ?? null
    }
    const row = await tx.youjiSeaExpressRow.findUnique({ where: { id }, select: { salesOrderId: true } })
    return row?.salesOrderId ?? null
  }

  private async resolveCod(
    tx: Prisma.TransactionClient,
    salesOrderId: string | null,
    billCod: string | null,
    cache: Map<string, string | null>,
  ): Promise<{ current: string | null, difference: string | null }> {
    if (salesOrderId === null) {
      return { current: null, difference: null }
    }
    let current = cache.get(salesOrderId)
    if (current === undefined) {
      const order = await tx.salesOrder.findUnique({ where: { id: salesOrderId }, select: { balanceDueAmount: true } })
      current = order?.balanceDueAmount.toFixed(2) ?? null
      cache.set(salesOrderId, current)
    }
    if (current === null || billCod === null) {
      return { current, difference: null }
    }
    return {
      current,
      difference: new Decimal(billCod).minus(new Decimal(current)).toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2),
    }
  }
}
