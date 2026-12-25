import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import {
  PERSON_REFERENCE_SELECT,
  toPersonReference,
} from '../../infrastructure/database/person-reference'
import { AccessControlService } from '../access-control/access-control.service'
import { DataScopeService, dataScopeFallback, resolveDataScopeActor } from '../access-control/data-scope.service'
import { salesOrderScopeWhere } from './sales-order-access'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from './receipts/sales-receipt-status'
import type {
  SalesOrderCloseoutDto,
  SalesOrderCloseoutInvoiceDto,
  SalesOrderCloseoutInvoicesDto,
  SalesOrderCloseoutPackagingCostDto,
  SalesOrderCloseoutPackagingTotalsDto,
  SalesOrderCloseoutPaymentDto,
  SalesOrderCloseoutProfitDto,
  SalesOrderCloseoutPurchaseOrderDto,
  SalesOrderCloseoutPurchasesDto,
  SalesOrderCloseoutReceiptsDto,
  SalesOrderCloseoutSalesDto,
  SalesOrderCloseoutSettlementDto,
  SalesOrderCloseoutSettlementsDto,
  SalesOrderCloseoutShipmentDto,
} from './dto/sales-order-closeout.dto'
import {
  buildCloseoutSettlementAttribution,
  computeCloseoutProfit,
  computePartCost,
  resolveCloseoutRate,
  resolvePaymentFeeOnceCny,
  sumActiveSettlementTotals,
  sumSettledInvoiceCosts,
  type CloseoutRateResolution,
  type CloseoutSettlementAmountSource,
  type CloseoutSettlementAttributionPartySource,
} from './sales-order-closeout.logic'
import { readAllocationSnapshot } from '../slh-reconciliation-batches/slh-reconciliation-allocation.logic'
import { loadSettlementAllocationPartyIssuers } from '../slh-reconciliation-batches/slh-reconciliation-settlement-party-issuer'

const Decimal = Prisma.Decimal

const SALES_ORDER_CLOSEOUT_SELECT = {
  id: true,
  orderNo: true,
  orderDate: true,
  currencyCode: true,
  orderStatus: true,
  customerName: true,
  lineSubtotalAmount: true,
  agreedTotalAmount: true,
  depositDueAmount: true,
  balanceDueAmount: true,
  issuer: { select: PERSON_REFERENCE_SELECT },
  lines: {
    where: { removedAt: null },
    select: { standardUnitPriceAmount: true, quantity: true },
  },
  payments: {
    orderBy: [{ receivedAt: 'desc' as const }, { id: 'desc' as const }],
    select: {
      id: true,
      paymentType: true,
      origin: true,
      amount: true,
      receivedAt: true,
      paymentMethod: true,
      remark: true,
      voidedAt: true,
      voidReason: true,
    },
  },
  statusHistory: {
    where: { dimension: 'ORDER' as const, toStatus: 'COMPLETED' },
    orderBy: [{ changedAt: 'desc' as const }, { id: 'desc' as const }],
    take: 1,
    select: { changedAt: true },
  },
} satisfies Prisma.SalesOrderSelect

type SalesOrderCloseoutRow = Prisma.SalesOrderGetPayload<{
  select: typeof SALES_ORDER_CLOSEOUT_SELECT
}>

const PURCHASE_ORDER_PART_SELECT = {
  id: true,
  shipmentNo: true,
  purchaseOrderId: true,
  purchaseOrder: {
    select: {
      id: true,
      orderNo: true,
      purchaseType: true,
      orderStatus: true,
      paymentStatus: true,
      purchaseTotalAmount: true,
    },
  },
  items: {
    select: {
      quantity: true,
      line: { select: { actualPurchaseUnitPriceAmount: true } },
    },
  },
} satisfies Prisma.PurchaseOrderPartSelect

type PurchaseOrderPartRow = Prisma.PurchaseOrderPartGetPayload<{
  select: typeof PURCHASE_ORDER_PART_SELECT
}>

const SETTLEMENT_SELECT = {
  id: true,
  status: true,
  slhBillNo: true,
  containerBatchNo: true,
  shipmentNo: true,
  purchaseOrderNo: true,
  codAmountTwd: true,
  ntdSurchargeAmountTwd: true,
  payableAmountCny: true,
  settlementAmountCny: true,
  salesAmount: true,
  salesCurrency: true,
  paymentFeeAmountCny: true,
  foreignUnitsPerCny: true,
  rateSource: true,
  allocationSnapshot: true,
  createdAt: true,
} satisfies Prisma.SlhReconciliationSettlementSelect

type SettlementRow = Prisma.SlhReconciliationSettlementGetPayload<{
  select: typeof SETTLEMENT_SELECT
}>

function fixed(value: Prisma.Decimal | null | undefined): string | null {
  return value == null ? null : value.toFixed(2)
}

function sumDecimals(values: readonly (Prisma.Decimal | null)[]): Prisma.Decimal {
  return values.reduce<Prisma.Decimal>(
    (sum, value) => value == null ? sum : sum.plus(value),
    new Decimal(0),
  )
}

/**
 * 结单核算只读聚合：销售、采购、收款、结算四段一次返回，避免前端跨模块拼装。
 *
 * 口径（与设计定稿一致）：
 * - 采购按「货件当前归属」归集本单货件成本，不读 `purchase_orders.sales_order_id`；
 * - 结算按 `slh_reconciliation_settlements.sales_order_id` 取本单记录，仅 ACTIVE 累计；
 * - 收入按约定总额 ÷ 结算汇率（权责口径），金流费整单只计一次；
 * - 结算金额是顺联航结回的净现金，不作为成本扣减。
 */
@Injectable()
export class SalesOrderCloseoutQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
    private readonly access: AccessControlService,
  ) {}

  async get(
    salesOrderId: string,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<SalesOrderCloseoutDto> {
    const [scope, permissions] = await Promise.all([
      this.dataScope.resolve(actorUserId),
      this.access.getPermissionCodes(actorUserId),
    ])
    const order = await this.prisma.salesOrder.findFirst({
      where: { id: salesOrderId, ...salesOrderScopeWhere(scope, actorUserId) },
      select: SALES_ORDER_CLOSEOUT_SELECT,
    })
    if (order === null) {
      throw new ApiException(HttpStatus.NOT_FOUND, 'SALES_ORDER_NOT_FOUND', '销售订单不存在')
    }

    const canPurchase = permissions.includes('purchase-orders:read')
    const canInvoice = permissions.includes('invoice-requests:read')
    const canManageInvoices = permissions.includes('invoice-requests:read-all')
      || permissions.includes('data-scope:all')
    const [parts, settlements, receiptGroups, invoiceRows] = await Promise.all([
      canPurchase ? this.loadOwnedParts(salesOrderId) : Promise.resolve([]),
      this.prisma.slhReconciliationSettlement.findMany({
        where: { salesOrderId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        select: SETTLEMENT_SELECT,
      }),
      this.prisma.salesReceiptRequest.groupBy({
        by: ['status'],
        where: {
          salesOrderId,
          status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] },
        },
        _count: { _all: true },
        _sum: { amount: true },
      }),
      this.prisma.invoiceRequest.findMany({
        where: { salesOrderId },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        select: {
          id: true,
          invoiceNo: true,
          status: true,
          totalAmount: true,
          settleAmountCny: true,
          settledAt: true,
          createdAt: true,
          createdById: true,
          createdBy: { select: { displayName: true } },
        },
      }),
    ])
    const invoiceCostCny = sumSettledInvoiceCosts(invoiceRows.map(row => ({
      status: row.status,
      settleAmountCny: fixed(row.settleAmountCny),
    })))

    const purchases = canPurchase ? await this.buildPurchases(parts) : undefined
    const settlementSources = settlements.map(mapSettlementSource)
    const settlementItems = settlements.map(mapSettlement)
    const activeSettlements = settlementItems.filter(row => row.status === 'ACTIVE')
    const settlementTotals = sumActiveSettlementTotals(settlementSources)
    const paymentFeeOnceCny = resolvePaymentFeeOnceCny(settlementSources)
    // 归属提示与毛利共用同一次汇率解析，保证页面上的 NTD 折算小字与父级毛利同口径。
    const rateResolution = resolveCloseoutRate(settlementSources)
    const attributionIssuers = await loadSettlementAllocationPartyIssuers(
      this.prisma,
      settlements.map(row => row.allocationSnapshot),
    )
    const attribution = buildCloseoutSettlementAttribution(
      settlements.map(row => ({
        status: row.status,
        ntdSurchargeAmountTwd: fixed(row.ntdSurchargeAmountTwd),
        settlementAmountCny: fixed(row.settlementAmountCny),
        parties: mapSettlementAttributionParties(row.allocationSnapshot, attributionIssuers),
      })),
      order.currencyCode === 'TWD' && rateResolution.convertible
        ? rateResolution.rate
        : null,
    )

    return {
      order: mapOrder(order),
      sales: mapSales(order),
      ...(purchases === undefined ? {} : { purchases }),
      receipts: this.mapReceipts(order, receiptGroups),
      settlements: {
        items: settlementItems,
        totals: settlementTotals,
        attribution,
        supersededCount: settlementItems.length - activeSettlements.length,
        paymentFeeOnceCny,
      },
      ...(canInvoice
        ? {
            invoices: this.buildInvoices(invoiceRows, invoiceCostCny, canManageInvoices, actorUserId),
          }
        : {}),
      ...(purchases === undefined
        ? {}
        : {
            closeout: this.buildProfit(
              order,
              purchases,
              settlementTotals,
              paymentFeeOnceCny,
              invoiceCostCny,
              rateResolution,
            ),
          }),
    } satisfies SalesOrderCloseoutDto
  }

  /**
   * 本单名下有效货件：当前归属为本单、归属状态有效、货件有效且采购单未取消。
   * 该链路天然覆盖备货采购（STOCK）被本单认领的货件。
   */
  private loadOwnedParts(salesOrderId: string): Promise<PurchaseOrderPartRow[]> {
    return this.prisma.purchaseOrderPart.findMany({
      where: {
        status: 'ACTIVE',
        ownershipCurrent: {
          is: {
            ownerType: 'SALES_ORDER',
            ownerSalesOrderId: salesOrderId,
            state: 'ACTIVE',
          },
        },
        purchaseOrder: { is: { orderStatus: { not: 'CANCELLED' } } },
      },
      orderBy: [{ shipmentNo: 'asc' }, { id: 'asc' }],
      select: PURCHASE_ORDER_PART_SELECT,
    })
  }

  private async buildPurchases(
    parts: readonly PurchaseOrderPartRow[],
  ): Promise<SalesOrderCloseoutPurchasesDto> {
    const purchaseOrderIds = [...new Set(parts.map(part => part.purchaseOrderId))]
    const [paymentSums, packagingRows] = await Promise.all([
      purchaseOrderIds.length === 0
        ? Promise.resolve([])
        : this.prisma.purchaseOrderPayment.groupBy({
            by: ['purchaseOrderId'],
            where: { purchaseOrderId: { in: purchaseOrderIds }, voidedAt: null },
            _sum: { amount: true },
          }),
      parts.length === 0
        ? Promise.resolve([])
        : this.prisma.packagingCostRequest.findMany({
            where: {
              shipmentId: { in: parts.map(part => part.id) },
              status: { not: 'CANCELLED' },
            },
            orderBy: [{ submittedAt: 'desc' }, { id: 'desc' }],
            select: {
              id: true,
              shipmentNo: true,
              packagingTypeName: true,
              amount: true,
              status: true,
            },
          }),
    ])
    const paidByOrder = new Map(
      paymentSums.map(row => [row.purchaseOrderId, row._sum.amount ?? new Decimal(0)]),
    )

    const shipments: SalesOrderCloseoutShipmentDto[] = []
    const byPurchase = new Map<string, {
      order: PurchaseOrderPartRow['purchaseOrder']
      shipmentCount: number
      ownedCost: Prisma.Decimal
    }>()
    let incompleteShipmentCount = 0
    let ownedCostTotal = new Decimal(0)

    for (const part of parts) {
      const cost = computePartCost(part.items.map(item => ({
        quantity: item.quantity,
        unitPriceAmount: item.line.actualPurchaseUnitPriceAmount.toFixed(2),
      })))
      if (cost.costAmount === null) {
        incompleteShipmentCount += 1
      }
      else {
        ownedCostTotal = ownedCostTotal.plus(cost.costAmount)
      }
      shipments.push({
        id: part.id,
        shipmentNo: part.shipmentNo,
        purchaseOrderId: part.purchaseOrderId,
        purchaseOrderNo: part.purchaseOrder.orderNo,
        costAmount: cost.costAmount,
      })
      const entry = byPurchase.get(part.purchaseOrderId) ?? {
        order: part.purchaseOrder,
        shipmentCount: 0,
        ownedCost: new Decimal(0),
      }
      entry.shipmentCount += 1
      if (cost.costAmount !== null) {
        entry.ownedCost = entry.ownedCost.plus(cost.costAmount)
      }
      byPurchase.set(part.purchaseOrderId, entry)
    }

    const orders: SalesOrderCloseoutPurchaseOrderDto[] = [...byPurchase.values()]
      .sort((left, right) => left.order.orderNo.localeCompare(right.order.orderNo))
      .map((entry) => {
        const paid = paidByOrder.get(entry.order.id) ?? new Decimal(0)
        const total = entry.order.purchaseTotalAmount
        return {
          id: entry.order.id,
          orderNo: entry.order.orderNo,
          purchaseType: entry.order.purchaseType,
          orderStatus: entry.order.orderStatus,
          paymentStatus: entry.order.paymentStatus,
          purchaseTotalAmount: total.toFixed(2),
          paidAmount: paid.toFixed(2),
          outstandingAmount: total.minus(paid).toFixed(2),
          ownedShipmentCount: entry.shipmentCount,
          ownedCostAmount: entry.ownedCost.toFixed(2),
        }
      })

    const packagingCosts: SalesOrderCloseoutPackagingCostDto[] = packagingRows.map(row => ({
      id: row.id,
      shipmentNo: row.shipmentNo,
      packagingTypeName: row.packagingTypeName,
      amount: row.amount.toFixed(2),
      status: row.status,
    }))
    const packagingTotals: SalesOrderCloseoutPackagingTotalsDto = {
      amount: sumDecimals(packagingRows.map(row => row.amount)).toFixed(2),
      pendingAmount: sumDecimals(packagingRows
        .filter(row => row.status === 'PENDING_PAYMENT')
        .map(row => row.amount)).toFixed(2),
    }

    return {
      orders,
      shipments,
      totals: {
        ownedCostAmount: ownedCostTotal.toFixed(2),
        purchaseTotalAmount: sumDecimals(orders.map(row => new Decimal(row.purchaseTotalAmount))).toFixed(2),
        paidAmount: sumDecimals(orders.map(row => new Decimal(row.paidAmount))).toFixed(2),
        outstandingAmount: sumDecimals(orders.map(row => new Decimal(row.outstandingAmount))).toFixed(2),
      },
      costIncompleteShipmentCount: incompleteShipmentCount,
      packagingCosts,
      packagingTotals,
    }
  }

  /** 关联发票段：成本合计始终按全部已结算发票计算，明细按发票域归属规则过滤。 */
  private buildInvoices(
    rows: readonly {
      readonly id: string
      readonly invoiceNo: string
      readonly status: string
      readonly totalAmount: Prisma.Decimal
      readonly settleAmountCny: Prisma.Decimal | null
      readonly settledAt: Date | null
      readonly createdAt: Date
      readonly createdById: string
      readonly createdBy: { readonly displayName: string }
    }[],
    invoiceCostCny: string,
    canManageInvoices: boolean,
    actorUserId: string,
  ): SalesOrderCloseoutInvoicesDto {
    const visibleRows = canManageInvoices
      ? rows
      : rows.filter(row => row.createdById === actorUserId)
    const items: SalesOrderCloseoutInvoiceDto[] = visibleRows.map(row => ({
      id: row.id,
      invoiceNo: row.invoiceNo,
      status: row.status,
      totalAmount: row.totalAmount.toFixed(0),
      settleAmountCny: fixed(row.settleAmountCny),
      settledAt: row.settledAt?.toISOString() ?? null,
      submittedAt: row.createdAt.toISOString(),
      creatorName: row.createdBy.displayName,
    }))
    const settledCount = rows.filter(row => row.status === 'SETTLED').length
    const cancelledCount = rows.filter(row => row.status === 'CANCELLED').length
    return {
      items,
      totals: {
        invoiceCostCny,
        linkedCount: rows.length,
        settledCount,
        unsettledCount: rows.length - settledCount - cancelledCount,
        cancelledCount,
      },
    }
  }

  private mapReceipts(
    order: SalesOrderCloseoutRow,
    receiptGroups: readonly {
      readonly status: string
      readonly _count: { readonly _all: number }
      readonly _sum: { readonly amount: Prisma.Decimal | null }
    }[],
  ): SalesOrderCloseoutReceiptsDto {
    const payments: SalesOrderCloseoutPaymentDto[] = order.payments.map(payment => ({
      id: payment.id,
      paymentType: payment.paymentType,
      origin: payment.origin,
      amount: payment.amount.toFixed(2),
      receivedAt: payment.receivedAt.toISOString(),
      paymentMethod: payment.paymentMethod,
      remark: payment.remark,
      voidedAt: payment.voidedAt?.toISOString() ?? null,
      voidReason: payment.voidReason,
    }))
    const validPayments = order.payments.filter(payment => payment.voidedAt === null)
    const received = sumDecimals(validPayments.map(payment => payment.amount))
    const counts = {
      PENDING_REVIEW: 0,
      PENDING_CONFIRM: 0,
      PENDING_POSTING: 0,
    } satisfies Record<(typeof SALES_RECEIPT_IN_FLIGHT_STATUSES)[number], number>
    let inFlightAmount = new Decimal(0)
    let inFlightCount = 0
    for (const group of receiptGroups) {
      if (group.status in counts) {
        counts[group.status as keyof typeof counts] += group._count._all
      }
      inFlightCount += group._count._all
      inFlightAmount = inFlightAmount.plus(group._sum.amount ?? new Decimal(0))
    }
    return {
      payments,
      receivedAmount: received.toFixed(2),
      outstandingAmount: order.agreedTotalAmount.minus(received).toFixed(2),
      inFlightCount,
      inFlightAmount: inFlightAmount.toFixed(2),
      inFlightStatusCounts: counts,
    }
  }

  private buildProfit(
    order: SalesOrderCloseoutRow,
    purchases: SalesOrderCloseoutPurchasesDto,
    settlementTotals: SalesOrderCloseoutSettlementsDto['totals'],
    paymentFeeOnceCny: string,
    invoiceCostCny: string,
    rateResolution: CloseoutRateResolution,
  ): SalesOrderCloseoutProfitDto {
    const empty: SalesOrderCloseoutProfitDto = {
      convertible: false,
      rateNote: null,
      rate: null,
      rateSource: null,
      revenueCny: '0.00',
      purchaseCostCny: purchases.totals.ownedCostAmount,
      packagingCostCny: purchases.packagingTotals.amount,
      freightPayableCny: settlementTotals.payableAmountCny,
      ntdSurchargeCny: '0.00',
      paymentFeeCny: paymentFeeOnceCny,
      invoiceCostCny,
      grossProfitCny: '0.00',
      grossMarginPercent: null,
      purchaseCostIncomplete: purchases.costIncompleteShipmentCount > 0,
    }
    if (order.currencyCode !== 'TWD') {
      return { ...empty, rateNote: 'NON_TWD_ORDER' }
    }
    if (!rateResolution.convertible || rateResolution.rate === null) {
      return { ...empty, rateNote: rateResolution.note ?? 'NO_SETTLEMENT_RATE' }
    }
    const profit = computeCloseoutProfit({
      agreedTotalAmount: order.agreedTotalAmount.toFixed(2),
      purchaseCostCny: purchases.totals.ownedCostAmount,
      packagingCostCny: purchases.packagingTotals.amount,
      freightPayableCny: settlementTotals.payableAmountCny,
      ntdSurchargeAmountTwd: settlementTotals.ntdSurchargeAmountTwd,
      paymentFeeCny: paymentFeeOnceCny,
      invoiceCostCny,
      rate: rateResolution.rate,
    })
    return {
      ...empty,
      convertible: true,
      rateNote: rateResolution.note,
      rate: rateResolution.rate,
      rateSource: rateResolution.rateSource,
      revenueCny: profit.revenueCny,
      ntdSurchargeCny: profit.ntdSurchargeCny,
      grossProfitCny: profit.grossProfitCny,
      grossMarginPercent: profit.grossMarginPercent,
    }
  }
}

function mapOrder(order: SalesOrderCloseoutRow): SalesOrderCloseoutDto['order'] {
  const issuer = toPersonReference(order.issuer)
  return {
    id: order.id,
    orderNo: order.orderNo,
    orderDate: order.orderDate.toISOString().slice(0, 10),
    currencyCode: order.currencyCode,
    customerName: order.customerName,
    issuer,
    orderStatus: order.orderStatus,
    // 完成时间只在订单当前仍是已完成时下发：作废收款会把订单回退到待对账，
    // 历史里的 COMPLETED 行不能被当成「现在仍已完成」的证据。
    completedAt: order.orderStatus === 'COMPLETED'
      ? order.statusHistory[0]?.changedAt.toISOString() ?? null
      : null,
  }
}

function mapSales(order: SalesOrderCloseoutRow): SalesOrderCloseoutSalesDto {
  const standardSubtotal = order.lines.reduce<Prisma.Decimal>(
    (sum, line) => line.standardUnitPriceAmount === null
      ? sum
      : sum.plus(line.standardUnitPriceAmount.times(line.quantity)),
    new Decimal(0),
  )
  const validPayments = order.payments.filter(payment => payment.voidedAt === null)
  const received = sumDecimals(validPayments.map(payment => payment.amount))
  return {
    standardSubtotalAmount: standardSubtotal.toFixed(2),
    lineSubtotalAmount: order.lineSubtotalAmount.toFixed(2),
    agreedTotalAmount: order.agreedTotalAmount.toFixed(2),
    depositDueAmount: order.depositDueAmount.toFixed(2),
    balanceDueAmount: order.balanceDueAmount.toFixed(2),
    receivedAmount: received.toFixed(2),
    outstandingAmount: order.agreedTotalAmount.minus(received).toFixed(2),
  }
}

function mapSettlementSource(row: SettlementRow): CloseoutSettlementAmountSource {
  return {
    status: row.status,
    codAmountTwd: fixed(row.codAmountTwd),
    ntdSurchargeAmountTwd: fixed(row.ntdSurchargeAmountTwd),
    payableAmountCny: fixed(row.payableAmountCny),
    settlementAmountCny: fixed(row.settlementAmountCny),
    paymentFeeAmountCny: fixed(row.paymentFeeAmountCny),
    foreignUnitsPerCny: row.foreignUnitsPerCny.toFixed(4),
    rateSource: row.rateSource,
    createdAt: row.createdAt.toISOString(),
  }
}

function mapSettlement(row: SettlementRow): SalesOrderCloseoutSettlementDto {
  return {
    id: row.id,
    status: row.status,
    slhBillNo: row.slhBillNo,
    containerBatchNo: row.containerBatchNo,
    shipmentNo: row.shipmentNo,
    purchaseOrderNo: row.purchaseOrderNo,
    codAmountTwd: fixed(row.codAmountTwd),
    ntdSurchargeAmountTwd: fixed(row.ntdSurchargeAmountTwd),
    payableAmountCny: fixed(row.payableAmountCny),
    settlementAmountCny: fixed(row.settlementAmountCny),
    salesAmount: fixed(row.salesAmount),
    salesCurrency: row.salesCurrency,
    paymentFeeAmountCny: fixed(row.paymentFeeAmountCny),
    foreignUnitsPerCny: row.foreignUnitsPerCny.toFixed(4),
    rateSource: row.rateSource,
    createdAt: row.createdAt.toISOString(),
  }
}

function mapSettlementAttributionParties(
  snapshot: Prisma.JsonValue,
  issuers: ReadonlyMap<string, { readonly displayName: string, readonly avatarUrl: string | null }>,
): CloseoutSettlementAttributionPartySource[] | null {
  const allocation = readAllocationSnapshot(snapshot)
  if (allocation === null) {
    return null
  }
  return allocation.parties.map(party => ({
    target: party.target,
    salesOrderId: party.salesOrderId,
    salesOrderNo: party.salesOrderNo,
    issuerDisplayName: party.salesOrderId === null
      ? null
      : issuers.get(party.salesOrderId)?.displayName ?? null,
    ntdSurchargeAmountTwd: party.ntdSurchargeAmountTwd,
    settlementAmountCny: party.settlementAmountCny,
  }))
}
