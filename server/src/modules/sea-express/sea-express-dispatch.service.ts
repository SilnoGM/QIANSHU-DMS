import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditService } from '../audit/audit.service'
import {
  advanceSalesOrdersWhenAllShipmentsLoaded,
  lockSalesOrderChains,
  retreatSalesOrdersWhenShipmentsUnloaded,
  salesOrderIdsOfShipments,
} from '../purchase-orders/shipments/sales-order-container-load-progress'
import type { DispatchSeaExpressDto, SeaExpressRowDto, VoidSeaExpressDto } from './sea-express.dto'
import { seaExpressFailure, SEA_EXPRESS_ERROR_CODES } from './sea-express.errors'
import { joinProductNames, parseDispatchMoney, parseDispatchWeight } from './sea-express.logic'
import { resolveSeaExpressVendor, type SeaExpressVendorValue } from './sea-express.contract'
import { toSeaExpressRowDto } from './sea-express-query.service'

export interface SeaExpressCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

const DISPATCH_SHIPMENT_SELECT = {
  id: true,
  shipmentNo: true,
  status: true,
  destinationWarehouseValue: true,
  warehouseReceivedAt: true,
  shippedAt: true,
  loadedAt: true,
  seaExpressDispatchedAt: true,
  deliveredAt: true,
  purchaseOrder: { select: { id: true, orderStatus: true } },
  ownershipCurrent: {
    select: { ownerType: true, state: true, ownerSalesOrderId: true },
  },
  items: {
    orderBy: { line: { lineNumber: 'asc' } },
    select: { quantity: true, line: { select: { productNameSnapshot: true } } },
  },
} as const satisfies Prisma.PurchaseOrderPartSelect

const SALES_ORDER_SNAPSHOT_SELECT = {
  id: true,
  orderNo: true,
  customerName: true,
  customerPhone: true,
  customerFullAddressSnapshot: true,
  balanceDueAmount: true,
  issuerUserId: true,
  issuer: { select: { displayName: true } },
} as const satisfies Prisma.SalesOrderSelect

type DispatchShipment = Prisma.PurchaseOrderPartGetPayload<{ select: typeof DISPATCH_SHIPMENT_SELECT }>
type SalesOrderSnapshot = Prisma.SalesOrderGetPayload<{ select: typeof SALES_ORDER_SNAPSHOT_SELECT }>

/**
 * 发海快：写行、写货件事实、推进销售订单，一个事务完成。
 * 顺联航只写 6 个 DMS 字段；优集额外要求重量/运费/入仓单号/品名。
 */
@Injectable()
export class SeaExpressDispatchService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async dispatch(context: SeaExpressCommandContext, dto: DispatchSeaExpressDto): Promise<SeaExpressRowDto> {
    const shipmentId = dto.shipmentId

    // 先读归属拿销售链条，再按「销售链条 → 货件」的既有加锁顺序执行，避免与装柜/签收反序。
    const preview = await this.prisma.purchaseOrderPart.findUnique({
      where: { id: shipmentId },
      select: { ownershipCurrent: { select: { ownerSalesOrderId: true } }, destinationWarehouseValue: true },
    })
    if (preview === null) {
      seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_FOUND, '货件不存在', HttpStatus.NOT_FOUND)
    }
    const salesOrderIds = await salesOrderIdsOfShipments(this.prisma, [shipmentId])

    return this.prisma.$transaction(async (tx) => {
      await lockSalesOrderChains(tx, salesOrderIds)
      await tx.$queryRaw(Prisma.sql`SELECT id FROM "purchase_order_parts" WHERE id = ${shipmentId}::uuid FOR UPDATE`)

      const shipment = await tx.purchaseOrderPart.findUnique({ where: { id: shipmentId }, select: DISPATCH_SHIPMENT_SELECT })
      if (shipment === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_FOUND, '货件不存在', HttpStatus.NOT_FOUND)
      }

      const vendor = this.assertDispatchable(shipment)
      await this.assertNotDispatched(tx, shipmentId)

      const salesOrderId = shipment.ownershipCurrent?.ownerSalesOrderId ?? null
      if (salesOrderId === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '货件没有销售来源，不能发海快')
      }
      const salesOrder = await tx.salesOrder.findUnique({ where: { id: salesOrderId }, select: SALES_ORDER_SNAPSHOT_SELECT })
      if (salesOrder === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '货件的销售订单已不可用，不能发海快', HttpStatus.CONFLICT)
      }

      const youjiInput = vendor === 'YOUJI' ? this.readYoujiInput(dto) : null
      const warehouseLabel = await this.readWarehouseLabel(tx, shipment.destinationWarehouseValue!)
      const now = new Date()
      const productNames = joinProductNames(shipment.items.map(item => item.line.productNameSnapshot))
      const rowData = this.buildRowData({
        shipment,
        salesOrder,
        vendor,
        warehouseLabel,
        productNames,
        now,
        actorUserId: context.actorUserId,
        youjiInput,
      })

      const row = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.create({ data: rowData })
        : await tx.youjiSeaExpressRow.create({ data: rowData as unknown as Prisma.YoujiSeaExpressRowUncheckedCreateInput })

      const marked = await tx.purchaseOrderPart.updateMany({
        where: {
          id: shipmentId,
          status: 'ACTIVE',
          loadedAt: null,
          deliveredAt: null,
          seaExpressDispatchedAt: null,
        },
        data: {
          seaExpressDispatchedAt: now,
          seaExpressDispatchedById: context.actorUserId,
          seaExpressDispatchedRecordedAt: now,
          seaExpressVendor: vendor,
        },
      })
      if (marked.count !== 1) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '货件状态已变化，请刷新后重试', HttpStatus.CONFLICT)
      }

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_DISPATCHED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: row.id,
        metadata: {
          vendor,
          shipmentId,
          shipmentNo: shipment.shipmentNo ?? null,
          warehouseValue: shipment.destinationWarehouseValue,
          salesOrderId,
        },
      })

      await advanceSalesOrdersWhenAllShipmentsLoaded(tx, this.audit, {
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        salesOrderIds,
        seaExpress: { vendor, rowIds: [row.id] },
      })

      return toSeaExpressRowDto(row, vendor, warehouseLabel)
    }, { timeout: 30_000 })
  }

  /** 作废只开放给未补账单的出货行；已补账单/已结算必须先走财务侧流程。 */
  async void(context: SeaExpressCommandContext, vendor: SeaExpressVendorValue, rawId: string, dto: VoidSeaExpressDto): Promise<SeaExpressRowDto> {
    return this.prisma.$transaction(async (tx) => {
      const row = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.findUnique({ where: { id: rawId } })
        : await tx.youjiSeaExpressRow.findUnique({ where: { id: rawId } })
      if (row === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.NOT_FOUND, '海快记录不存在', HttpStatus.NOT_FOUND)
      }
      if (row.status !== 'DISPATCHED') {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '只有待补账单的海快记录可以作废', HttpStatus.CONFLICT)
      }
      if (row.version !== dto.version) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '海快记录已更新，请刷新后重试', HttpStatus.CONFLICT)
      }
      if (row.shipmentId === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '海快记录没有关联货件')
      }

      await tx.$queryRaw(Prisma.sql`SELECT id FROM "purchase_order_parts" WHERE id = ${row.shipmentId}::uuid FOR UPDATE`)
      const shipment = await tx.purchaseOrderPart.findUnique({
        where: { id: row.shipmentId },
        select: { id: true, deliveredAt: true, seaExpressDispatchedAt: true },
      })
      if (shipment === null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_FOUND, '关联货件不存在', HttpStatus.NOT_FOUND)
      }
      if (shipment.deliveredAt !== null) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '货件已签收，不能作废海快出货', HttpStatus.CONFLICT)
      }

      const salesOrderIds = await salesOrderIdsOfShipments(tx, [row.shipmentId])
      await lockSalesOrderChains(tx, salesOrderIds)

      const now = new Date()
      const cleared = await tx.purchaseOrderPart.updateMany({
        where: { id: row.shipmentId, deliveredAt: null, seaExpressDispatchedAt: { not: null } },
        data: {
          seaExpressDispatchedAt: null,
          seaExpressDispatchedById: null,
          seaExpressDispatchedRecordedAt: null,
          seaExpressVendor: null,
        },
      })
      if (cleared.count !== 1) {
        return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATE_CHANGED, '货件海快状态已变化，请刷新后重试', HttpStatus.CONFLICT)
      }

      const voided = vendor === 'SLH'
        ? await tx.slhSeaExpressRow.update({
            where: { id: row.id },
            data: { status: 'VOID', voidedAt: now, voidedById: context.actorUserId, voidReason: dto.reason, version: { increment: 1 } },
          })
        : await tx.youjiSeaExpressRow.update({
            where: { id: row.id },
            data: { status: 'VOID', voidedAt: now, voidedById: context.actorUserId, voidReason: dto.reason, version: { increment: 1 } },
          })

      await this.audit.record(tx, {
        eventType: 'SEA_EXPRESS_VOIDED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SEA_EXPRESS_ROW',
        targetId: row.id,
        metadata: { vendor, shipmentId: row.shipmentId, reason: dto.reason },
      })

      await retreatSalesOrdersWhenShipmentsUnloaded(tx, this.audit, {
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        containerBatchId: null,
        seaExpress: { vendor, rowIds: [row.id] },
        shipmentIds: [row.shipmentId],
        salesOrderIds,
      })

      return toSeaExpressRowDto(voided, vendor, row.warehouseLabelSnapshot)
    }, { timeout: 30_000 })
  }

  private assertDispatchable(shipment: DispatchShipment): SeaExpressVendorValue {
    if (shipment.status !== 'ACTIVE') {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '只有有效货件可以发海快')
    }
    if (shipment.purchaseOrder.orderStatus === 'CANCELLED') {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '已取消采购单的货件不能发海快')
    }
    if (shipment.warehouseReceivedAt === null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.SHIPMENT_NOT_RECEIVED, '货件尚未到仓，不能发海快')
    }
    if (shipment.deliveredAt !== null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '货件已签收，不能发海快', HttpStatus.CONFLICT)
    }
    if (shipment.loadedAt !== null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STATUS_NOT_ALLOWED, '货件已装柜，不能再发海快', HttpStatus.CONFLICT)
    }
    if (shipment.seaExpressDispatchedAt !== null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.ALREADY_DISPATCHED, '货件已发过海快', HttpStatus.CONFLICT)
    }
    if (shipment.ownershipCurrent?.ownerType === 'STORAGE_POOL') {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.STORAGE_POOL, '寄仓中的货件不能发海快', HttpStatus.CONFLICT)
    }
    const vendor = resolveSeaExpressVendor(shipment.destinationWarehouseValue)
    if (vendor === null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.WAREHOUSE_NOT_ALLOWED, '该目的地仓库不支持发海快')
    }
    return vendor
  }

  private async assertNotDispatched(tx: Prisma.TransactionClient, shipmentId: string): Promise<void> {
    const [slh, youji] = await Promise.all([
      tx.slhSeaExpressRow.findFirst({ where: { shipmentId, status: { not: 'VOID' } }, select: { id: true } }),
      tx.youjiSeaExpressRow.findFirst({ where: { shipmentId, status: { not: 'VOID' } }, select: { id: true } }),
    ])
    if (slh !== null || youji !== null) {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.ALREADY_DISPATCHED, '货件已存在有效海快记录', HttpStatus.CONFLICT)
    }
  }

  private readYoujiInput(dto: DispatchSeaExpressDto): { grossWeightKg: string, freightAmountCny: string, warehouseReceiptReference: string, goodsName: string } {
    const grossWeightKg = dto.grossWeightKg?.trim() ?? ''
    const freightAmountCny = dto.freightAmountCny?.trim() ?? ''
    const warehouseReceiptReference = dto.warehouseReceiptReference?.trim() ?? ''
    const goodsName = dto.goodsName?.trim() ?? ''
    if (grossWeightKg === '' || freightAmountCny === '' || warehouseReceiptReference === '' || goodsName === '') {
      return seaExpressFailure(SEA_EXPRESS_ERROR_CODES.VALIDATION_FAILED, '优集海快必须填写出货重量、运费、入仓单号与货物品名')
    }
    return {
      grossWeightKg: parseDispatchWeight(grossWeightKg),
      freightAmountCny: parseDispatchMoney(freightAmountCny),
      warehouseReceiptReference,
      goodsName,
    }
  }

  private async readWarehouseLabel(tx: Prisma.TransactionClient, warehouseValue: string): Promise<string | null> {
    const item = await tx.dictionaryItem.findFirst({
      where: { value: warehouseValue, dictionaryType: { code: 'mainland.warehouse' } },
      select: { label: true },
    })
    return item?.label ?? null
  }

  private buildRowData(input: {
    shipment: DispatchShipment
    salesOrder: SalesOrderSnapshot
    vendor: SeaExpressVendorValue
    warehouseLabel: string | null
    productNames: string | null
    now: Date
    actorUserId: string
    youjiInput: { grossWeightKg: string, freightAmountCny: string, warehouseReceiptReference: string, goodsName: string } | null
  }): Prisma.SlhSeaExpressRowUncheckedCreateInput {
    const { shipment, salesOrder, warehouseLabel, productNames, now, actorUserId, youjiInput } = input
    return {
      status: 'DISPATCHED',
      shipmentId: shipment.id,
      shipmentNo: shipment.shipmentNo ?? null,
      warehouseValue: shipment.destinationWarehouseValue ?? null,
      warehouseLabelSnapshot: warehouseLabel,
      customerName: salesOrder.customerName,
      recipientName: salesOrder.customerName,
      recipientPhone: salesOrder.customerPhone,
      recipientAddress: salesOrder.customerFullAddressSnapshot,
      productNames,
      salesOrderId: salesOrder.id,
      salesOrderNo: salesOrder.orderNo,
      issuerUserId: salesOrder.issuerUserId,
      issuerDisplayName: salesOrder.issuer.displayName,
      dispatchedById: actorUserId,
      dispatchedAt: now,
      codAmountTwdSnapshot: salesOrder.balanceDueAmount,
      transportMode: '海快',
      warehouseReceiptReference: youjiInput?.warehouseReceiptReference ?? null,
      goodsName: youjiInput?.goodsName ?? null,
      grossWeightKg: youjiInput?.grossWeightKg ?? null,
      freightAmountCny: youjiInput?.freightAmountCny ?? null,
    }
  }
}
