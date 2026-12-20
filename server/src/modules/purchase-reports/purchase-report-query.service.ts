import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { PurchaseOrderType, UserStatus } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { DictionaryLookupService } from '../dictionaries/dictionary-lookup.service'
import {
  loadExcludedReportProductIds,
  reportProductLineFilter,
} from '../operations-reports/report-product-exclusion'
import { purchaseOrderScopeWhere } from '../purchase-orders/purchase-order-access'
import { SUPPLIER_DICTIONARY_CODE } from '../purchase-orders/purchase-order-query.service'
import {
  averageOrderAmount,
  buildBuyerRanking,
  buildFulfillmentDistribution,
  buildPaymentTrendPoints,
  buildProductRanking,
  buildPurchaseTrendPoints,
  buildSupplierDurationMetrics,
  buildSupplierRanking,
  enumeratePurchaseReportBuckets,
  resolvePurchaseReportDateRange,
  resolveShanghaiReportRangeUtc,
  PurchaseReportValidationError,
  PURCHASE_REPORT_CURRENCY_CODE,
  PURCHASE_REPORT_EFFECTIVE_STATUSES,
  PURCHASE_REPORT_FULFILLMENT_STATUSES,
  PURCHASE_REPORT_TIME_ZONE,
  type PurchaseBuyerRankingItem,
  type PurchaseFulfillmentDistributionItem,
  type PurchasePaymentTrendPoint,
  type PurchaseProductRankingItem,
  type PurchaseReportGranularity,
  type PurchaseSupplierDurationMetricItem,
  type PurchaseSupplierDurationSample,
  type PurchaseSupplierRankingItem,
  type PurchaseTrendPoint,
} from './purchase-report.logic'

export interface PurchaseReportOverviewInput {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity?: PurchaseReportGranularity
  readonly purchaseType?: PurchaseOrderType
  readonly buyerUserId?: string
}

export interface PurchaseReportBuyerOptions {
  readonly canSelectBuyer: boolean
  readonly items: readonly {
    readonly userId: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

export interface PurchaseReportOverview {
  readonly meta: {
    readonly currencyCode: typeof PURCHASE_REPORT_CURRENCY_CODE
    readonly purchaseStatuses: readonly string[]
    readonly fulfillmentStatuses: readonly string[]
    readonly dateFrom: string
    readonly dateTo: string
    readonly granularity: PurchaseReportGranularity
    readonly viewScope: 'ALL' | 'SELF'
    readonly canSelectBuyer: boolean
    readonly selectedBuyerUserId: string | null
    readonly selectedBuyerName: string | null
    readonly includesStockPurchase: boolean
    readonly timeZone: typeof PURCHASE_REPORT_TIME_ZONE
  }
  readonly kpis: {
    readonly purchaseAmount: string
    readonly orderCount: number
    readonly averageOrderAmount: string | null
    readonly paidAmount: string
    readonly outstandingAmount: string
  }
  readonly trend: readonly PurchaseTrendPoint[]
  readonly supplierRanking: readonly PurchaseSupplierRankingItem[]
  readonly supplierDeliveryMetrics: readonly PurchaseSupplierDurationMetricItem[]
  readonly supplierCompletionMetrics: readonly PurchaseSupplierDurationMetricItem[]
  readonly supplierTransitMetrics: readonly PurchaseSupplierDurationMetricItem[]
  readonly productRanking: readonly PurchaseProductRankingItem[]
  readonly buyerRanking: readonly PurchaseBuyerRankingItem[]
  readonly fulfillmentStatusDistribution: readonly PurchaseFulfillmentDistributionItem[]
  readonly paymentTrend: readonly PurchasePaymentTrendPoint[]
}

function decimalToAmount(
  value: { toFixed(decimalPlaces: number): string } | null | undefined,
): string {
  return value?.toFixed(2) ?? '0.00'
}

@Injectable()
export class PurchaseReportQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dictionaryLookup: DictionaryLookupService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  async buyerOptions(actorUserId: string): Promise<PurchaseReportBuyerOptions> {
    const scope = await this.dataScope.resolve(actorUserId)
    if (scope === 'SELF') {
      return { canSelectBuyer: false, items: [] }
    }
    const groups = await this.prisma.purchaseOrder.groupBy({
      by: ['createdByUserId'],
      where: { orderStatus: { in: [...PURCHASE_REPORT_EFFECTIVE_STATUSES] } },
    })
    const buyerIds = groups.map(group => group.createdByUserId)
    if (buyerIds.length === 0) {
      return { canSelectBuyer: true, items: [] }
    }
    const users = await this.prisma.user.findMany({
      where: { id: { in: buyerIds } },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
    return {
      canSelectBuyer: true,
      items: users.map(user => ({
        userId: user.id,
        displayName: user.displayName,
        status: user.status,
      })),
    }
  }

  async overview(
    input: PurchaseReportOverviewInput,
    actorUserId: string,
  ): Promise<PurchaseReportOverview> {
    let range: ReturnType<typeof resolvePurchaseReportDateRange>
    try {
      range = resolvePurchaseReportDateRange(input.dateFrom, input.dateTo)
    }
    catch (error) {
      if (error instanceof PurchaseReportValidationError) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          error.message,
        )
      }
      throw error
    }
    const granularity = input.granularity ?? 'day'
    const scope = await this.dataScope.resolve(actorUserId)

    let selectedBuyer: { id: string; displayName: string } | null = null
    if (scope === 'SELF') {
      if (input.buyerUserId !== undefined) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          'FORBIDDEN',
          '本人数据范围不支持采购经办人筛选',
        )
      }
    }
    else if (input.buyerUserId !== undefined) {
      selectedBuyer = await this.prisma.user.findFirst({
        where: { id: input.buyerUserId },
        select: { id: true, displayName: true },
      })
      if (selectedBuyer === null) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          '指定的采购经办人不存在',
          { buyerUserId: ['指定的采购经办人不存在'] },
        )
      }
    }
    const effectiveBuyerUserId = selectedBuyer?.id ?? null
    const orderScopeWhere: Prisma.PurchaseOrderWhereInput = {
      ...purchaseOrderScopeWhere(scope, actorUserId),
      ...(input.purchaseType === undefined ? {} : { purchaseType: input.purchaseType }),
      ...(effectiveBuyerUserId === null ? {} : { createdByUserId: effectiveBuyerUserId }),
      orderStatus: { in: [...PURCHASE_REPORT_EFFECTIVE_STATUSES] },
    }
    const orderPeriodWhere: Prisma.PurchaseOrderWhereInput = {
      ...orderScopeWhere,
      orderDate: { gte: range.startDate, lte: range.endDate },
    }
    // 时长图只统计供应商字典中的供应商；临时产品供应商使用 customSupplierName，supplierValue 为空。
    const dictionaryOrderPeriodWhere: Prisma.PurchaseOrderWhereInput = {
      ...orderPeriodWhere,
      supplierValue: { not: null },
    }
    const buckets = enumeratePurchaseReportBuckets(
      input.dateFrom,
      input.dateTo,
      granularity,
    )
    const paymentRange = resolveShanghaiReportRangeUtc(input.dateFrom, input.dateTo)
    // 不参与报表统计的产品只从产品排行剔除；自定义行 productId 为空，必须显式保留。
    const excludedProductIds = await loadExcludedReportProductIds(this.prisma)

    const [
      orderAggregate,
      dayGroups,
      paidAggregate,
      supplierGroups,
      productGroups,
      buyerGroups,
      fulfillmentGroups,
      paymentRows,
      durationEvents,
      activePartFacts,
    ] = await this.prisma.$transaction(async (transaction) => {
      return Promise.all([
        transaction.purchaseOrder.aggregate({
          where: orderPeriodWhere,
          _sum: { purchaseTotalAmount: true },
          _count: { _all: true },
        }),
        transaction.purchaseOrder.groupBy({
          by: ['orderDate'],
          where: orderPeriodWhere,
          _sum: { purchaseTotalAmount: true },
          _count: { _all: true },
        }),
        transaction.purchaseOrderPayment.aggregate({
          where: {
            voidedAt: null,
            purchaseOrder: { is: orderPeriodWhere },
          },
          _sum: { amount: true },
        }),
        transaction.purchaseOrder.groupBy({
          by: ['supplierValue', 'customSupplierName'],
          where: orderPeriodWhere,
          _sum: { purchaseTotalAmount: true },
          _count: { _all: true },
        }),
        transaction.purchaseOrderLine.groupBy({
          by: ['purchaseOrderId', 'productId', 'productNameSnapshot'],
          where: {
            purchaseOrder: { is: orderPeriodWhere },
            ...reportProductLineFilter(excludedProductIds),
          },
          _sum: { lineTotalAmount: true, quantity: true },
        }),
        transaction.purchaseOrder.groupBy({
          by: ['createdByUserId'],
          where: orderPeriodWhere,
          _sum: { purchaseTotalAmount: true },
          _count: { _all: true },
        }),
        transaction.purchaseOrder.groupBy({
          by: ['fulfillmentStatus'],
          where: orderPeriodWhere,
          _sum: { purchaseTotalAmount: true },
          _count: { _all: true },
        }),
        transaction.purchaseOrderPayment.findMany({
          where: {
            voidedAt: null,
            paidAt: { gte: paymentRange.start, lt: paymentRange.endExclusive },
            purchaseOrder: { is: orderScopeWhere },
          },
          select: { amount: true, paidAt: true, paymentType: true },
        }),
        transaction.purchaseOrderStatusHistory.findMany({
          where: {
            purchaseOrder: { is: dictionaryOrderPeriodWhere },
            OR: [
              { dimension: 'FULFILLMENT', toStatus: 'SHIPPED' },
              { dimension: 'ORDER', toStatus: 'COMPLETED' },
            ],
          },
          select: {
            purchaseOrderId: true,
            dimension: true,
            toStatus: true,
            changedAt: true,
            purchaseOrder: {
              select: { supplierValue: true, orderDate: true, orderStatus: true },
            },
          },
        }),
        transaction.purchaseOrderPart.findMany({
          where: {
            status: 'ACTIVE',
            purchaseOrder: { is: dictionaryOrderPeriodWhere },
          },
          select: {
            purchaseOrderId: true,
            shippedAt: true,
            warehouseReceivedAt: true,
            purchaseOrder: { select: { supplierValue: true } },
          },
        }),
      ])
    }, { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead })

    const supplierValues = [...new Set(supplierGroups.flatMap(group => (
      group.supplierValue === null ? [] : [group.supplierValue]
    )))]
    const supplierResolutions = supplierValues.length === 0
      ? []
      : await this.dictionaryLookup.resolveStoredValues({
          dictionaryCode: SUPPLIER_DICTIONARY_CODE,
          values: supplierValues,
        })
    const supplierResolutionByValue = new Map<string, (typeof supplierResolutions)[number]>()
    supplierValues.forEach((value, index) => {
      const resolution = supplierResolutions[index]
      if (resolution !== undefined) supplierResolutionByValue.set(value, resolution)
    })
    const supplierNameFor = (supplierValue: string): string => {
      const resolution = supplierResolutionByValue.get(supplierValue)
      return resolution?.known === true ? resolution.label : supplierValue
    }

    const shippedEventByOrder = new Map<string, {
      supplierValue: string
      orderDate: Date
      changedAt: Date
    }>()
    const completedEventByOrder = new Map<string, {
      supplierValue: string
      orderDate: Date
      changedAt: Date
    }>()
    for (const event of durationEvents) {
      const supplierValue = event.purchaseOrder.supplierValue
      if (supplierValue === null) continue
      // 仅当前仍为 COMPLETED 的订单计入完成时长；付款作废后重新完成的订单取最近一次。
      const isShippedEvent = event.dimension === 'FULFILLMENT' && event.toStatus === 'SHIPPED'
      const isCompletedEvent = event.dimension === 'ORDER'
        && event.toStatus === 'COMPLETED'
        && event.purchaseOrder.orderStatus === 'COMPLETED'
      if (!isShippedEvent && !isCompletedEvent) continue
      const target = isShippedEvent ? shippedEventByOrder : completedEventByOrder
      const existing = target.get(event.purchaseOrderId)
      if (existing !== undefined && existing.changedAt.getTime() >= event.changedAt.getTime()) continue
      target.set(event.purchaseOrderId, {
        supplierValue,
        orderDate: event.purchaseOrder.orderDate,
        changedAt: event.changedAt,
      })
    }

    const deliverySamples: PurchaseSupplierDurationSample[] = [...shippedEventByOrder.values()]
      .map(event => ({
        supplierValue: event.supplierValue,
        supplierName: supplierNameFor(event.supplierValue),
        startAt: event.orderDate,
        endAt: event.changedAt,
      }))
    const completionSamples: PurchaseSupplierDurationSample[] = [...completedEventByOrder.values()]
      .map(event => ({
        supplierValue: event.supplierValue,
        supplierName: supplierNameFor(event.supplierValue),
        startAt: event.orderDate,
        endAt: event.changedAt,
      }))

    // 物流时长使用货件业务事实时间：入仓时间允许人工回填，不能改用状态历史记录时间。
    const activePartsByOrder = new Map<string, {
      supplierValue: string | null
      shippedAt: Date | null
      warehouseReceivedAt: Date | null
    }[]>()
    for (const part of activePartFacts) {
      const parts = activePartsByOrder.get(part.purchaseOrderId) ?? []
      parts.push({
        supplierValue: part.purchaseOrder.supplierValue,
        shippedAt: part.shippedAt,
        warehouseReceivedAt: part.warehouseReceivedAt,
      })
      activePartsByOrder.set(part.purchaseOrderId, parts)
    }
    const transitSamples: PurchaseSupplierDurationSample[] = []
    for (const parts of activePartsByOrder.values()) {
      const supplierValue = parts[0]?.supplierValue ?? null
      if (supplierValue === null) continue
      let latestShippedAt: Date | null = null
      let latestReceivedAt: Date | null = null
      let complete = true
      for (const part of parts) {
        if (part.shippedAt === null || part.warehouseReceivedAt === null) {
          complete = false
          break
        }
        if (latestShippedAt === null || part.shippedAt.getTime() > latestShippedAt.getTime()) {
          latestShippedAt = part.shippedAt
        }
        if (latestReceivedAt === null || part.warehouseReceivedAt.getTime() > latestReceivedAt.getTime()) {
          latestReceivedAt = part.warehouseReceivedAt
        }
      }
      if (!complete || latestShippedAt === null || latestReceivedAt === null) continue
      transitSamples.push({
        supplierValue,
        supplierName: supplierNameFor(supplierValue),
        startAt: latestShippedAt,
        endAt: latestReceivedAt,
      })
    }

    const buyerIds = new Set<string>()
    for (const group of buyerGroups) buyerIds.add(group.createdByUserId)
    if (selectedBuyer !== null) buyerIds.add(selectedBuyer.id)
    const users = buyerIds.size === 0
      ? []
      : await this.prisma.user.findMany({
          where: { id: { in: [...buyerIds] } },
          select: { id: true, displayName: true },
        })
    const displayNameById = new Map(users.map(user => [user.id, user.displayName]))

    const purchaseAmount = decimalToAmount(orderAggregate._sum.purchaseTotalAmount)
    const paidAmount = decimalToAmount(paidAggregate._sum.amount)
    const outstandingAmount = new Prisma.Decimal(purchaseAmount)
      .minus(paidAmount)
      .toFixed(2)
    const orderCount = orderAggregate._count._all
    const selectedBuyerName = selectedBuyer?.displayName ?? null

    return {
      meta: {
        currencyCode: PURCHASE_REPORT_CURRENCY_CODE,
        purchaseStatuses: [...PURCHASE_REPORT_EFFECTIVE_STATUSES],
        fulfillmentStatuses: [...PURCHASE_REPORT_FULFILLMENT_STATUSES],
        dateFrom: input.dateFrom,
        dateTo: input.dateTo,
        granularity,
        viewScope: scope,
        canSelectBuyer: scope === 'ALL',
        selectedBuyerUserId: effectiveBuyerUserId,
        selectedBuyerName,
        includesStockPurchase: scope === 'ALL',
        timeZone: PURCHASE_REPORT_TIME_ZONE,
      },
      kpis: {
        purchaseAmount,
        orderCount,
        averageOrderAmount: averageOrderAmount(purchaseAmount, orderCount),
        paidAmount,
        outstandingAmount,
      },
      trend: buildPurchaseTrendPoints(
        buckets,
        dayGroups.map(group => ({
          dateKey: group.orderDate.toISOString().slice(0, 10),
          purchaseAmount: decimalToAmount(group._sum.purchaseTotalAmount),
          orderCount: group._count._all,
        })),
        granularity,
      ),
      supplierRanking: buildSupplierRanking(
        supplierGroups.map((group) => {
          if (group.supplierValue !== null) {
            const resolution = supplierResolutionByValue.get(group.supplierValue)
            return {
              supplierValue: group.supplierValue,
              customSupplierName: null,
              supplierName: resolution?.known === true ? resolution.label : group.supplierValue,
              purchaseAmount: decimalToAmount(group._sum.purchaseTotalAmount),
              orderCount: group._count._all,
            }
          }
          return {
            supplierValue: null,
            customSupplierName: group.customSupplierName,
            supplierName: group.customSupplierName?.trim() || '未填写',
            purchaseAmount: decimalToAmount(group._sum.purchaseTotalAmount),
            orderCount: group._count._all,
          }
        }),
      ),
      supplierDeliveryMetrics: buildSupplierDurationMetrics(deliverySamples),
      supplierCompletionMetrics: buildSupplierDurationMetrics(completionSamples),
      supplierTransitMetrics: buildSupplierDurationMetrics(transitSamples),
      productRanking: buildProductRanking(
        productGroups.map(group => ({
          purchaseOrderId: group.purchaseOrderId,
          productId: group.productId,
          productNameSnapshot: group.productNameSnapshot,
          purchaseAmount: decimalToAmount(group._sum.lineTotalAmount),
          quantity: group._sum.quantity ?? 0,
        })),
      ),
      buyerRanking: buildBuyerRanking(
        buyerGroups.map(group => ({
          buyerUserId: group.createdByUserId,
          purchaseAmount: decimalToAmount(group._sum.purchaseTotalAmount),
          orderCount: group._count._all,
        })),
        displayNameById,
      ),
      fulfillmentStatusDistribution: buildFulfillmentDistribution(
        fulfillmentGroups.map(group => ({
          status: group.fulfillmentStatus,
          purchaseAmount: decimalToAmount(group._sum.purchaseTotalAmount),
          orderCount: group._count._all,
        })),
      ),
      paymentTrend: buildPaymentTrendPoints(
        buckets,
        paymentRows.map(payment => ({
          paidAt: payment.paidAt,
          amount: payment.amount.toFixed(2),
          paymentType: payment.paymentType,
        })),
        granularity,
      ),
    }
  }
}
