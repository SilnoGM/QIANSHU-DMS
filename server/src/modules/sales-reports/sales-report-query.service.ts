import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { UserStatus } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { OPERATIONS_STAFF_ROLE_CODE } from '../access-control/data-scope'
import { SALES_ORDER_EFFECTIVE_STATUSES } from '../sales-orders/domain/sales-order-effective-statuses'
import {
  averageOrderValue,
  buildCollectionTrendPoints,
  buildFulfillmentDistribution,
  buildIssuerRanking,
  buildProductRanking,
  buildRegionRanking,
  buildSalesTrendPoints,
  enumerateSalesReportBuckets,
  resolveSalesReportDateRange,
  resolveShanghaiReportRangeUtc,
  SalesReportValidationError,
  SALES_REPORT_CURRENCY_CODE,
  SALES_REPORT_TIME_ZONE,
  type SalesCollectionTrendPoint,
  type SalesFulfillmentDistributionItem,
  type SalesIssuerRankingItem,
  type SalesProductRankingItem,
  type SalesRegionRankingItem,
  type SalesReportGranularity,
  type SalesTrendPoint,
} from './sales-report.logic'

export interface SalesReportOverviewInput {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity?: SalesReportGranularity
  readonly issuerUserId?: string
}

export interface SalesReportIssuerOptions {
  readonly canSelectIssuer: boolean
  readonly items: readonly {
    readonly userId: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

export interface SalesReportOverview {
  readonly meta: {
    readonly currencyCode: typeof SALES_REPORT_CURRENCY_CODE
    readonly orderStatuses: readonly string[]
    readonly dateFrom: string
    readonly dateTo: string
    readonly granularity: SalesReportGranularity
    readonly viewScope: 'ALL' | 'SELF'
    readonly canSelectIssuer: boolean
    readonly selectedIssuerUserId: string | null
    readonly selectedIssuerName: string | null
    readonly includesReplacementParts: boolean
    readonly timeZone: typeof SALES_REPORT_TIME_ZONE
  }
  readonly kpis: {
    readonly salesAmount: string
    readonly orderCount: number
    readonly averageOrderValue: string | null
    readonly receivedAmount: string
    readonly outstandingAmount: string
  }
  readonly trend: readonly SalesTrendPoint[]
  readonly issuerRanking: readonly SalesIssuerRankingItem[]
  readonly productRanking: readonly SalesProductRankingItem[]
  readonly regionRankings: {
    readonly country: readonly SalesRegionRankingItem[]
    readonly province: readonly SalesRegionRankingItem[]
    readonly city: readonly SalesRegionRankingItem[]
  }
  readonly fulfillmentStatusDistribution: readonly SalesFulfillmentDistributionItem[]
  readonly collectionTrend: readonly SalesCollectionTrendPoint[]
}

function decimalToAmount(
  value: { toFixed(decimalPlaces: number): string } | null | undefined,
): string {
  return value?.toFixed(2) ?? '0.00'
}

@Injectable()
export class SalesReportQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  async issuerOptions(actorUserId: string): Promise<SalesReportIssuerOptions> {
    const scope = await this.dataScope.resolve(actorUserId)
    if (scope === 'SELF') {
      return { canSelectIssuer: false, items: [] }
    }
    const users = await this.prisma.user.findMany({
      where: {
        roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
      },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
    return {
      canSelectIssuer: true,
      items: users.map(user => ({
        userId: user.id,
        displayName: user.displayName,
        status: user.status,
      })),
    }
  }

  async overview(
    input: SalesReportOverviewInput,
    actorUserId: string,
  ): Promise<SalesReportOverview> {
    let range: ReturnType<typeof resolveSalesReportDateRange>
    try {
      range = resolveSalesReportDateRange(input.dateFrom, input.dateTo)
    }
    catch (error) {
      if (error instanceof SalesReportValidationError) {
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

    let selectedIssuer: { id: string; displayName: string } | null = null
    if (scope === 'SELF') {
      if (input.issuerUserId !== undefined && input.issuerUserId !== actorUserId) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          'FORBIDDEN',
          '运营人员只能查看本人销售数据',
        )
      }
    }
    else if (input.issuerUserId !== undefined) {
      selectedIssuer = await this.prisma.user.findFirst({
        where: {
          id: input.issuerUserId,
          roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
        },
        select: { id: true, displayName: true },
      })
      if (selectedIssuer === null) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          '指定的运营人员不存在',
          { issuerUserId: ['指定的运营人员不存在'] },
        )
      }
    }

    const effectiveIssuerUserId = scope === 'SELF'
      ? actorUserId
      : input.issuerUserId ?? null
    const orderScopeWhere: Prisma.SalesOrderWhereInput = {
      currencyCode: SALES_REPORT_CURRENCY_CODE,
      orderStatus: { in: [...SALES_ORDER_EFFECTIVE_STATUSES] },
      ...(effectiveIssuerUserId === null ? {} : { issuerUserId: effectiveIssuerUserId }),
    }
    const orderPeriodWhere: Prisma.SalesOrderWhereInput = {
      ...orderScopeWhere,
      orderDate: { gte: range.startDate, lte: range.endDate },
    }
    const buckets = enumerateSalesReportBuckets(
      input.dateFrom,
      input.dateTo,
      granularity,
    )
    const collectionRange = resolveShanghaiReportRangeUtc(input.dateFrom, input.dateTo)

    const [
      orderAggregate,
      dayGroups,
      receivedAggregate,
      issuerGroups,
      productGroups,
      countryGroups,
      provinceGroups,
      cityGroups,
      fulfillmentGroups,
      paymentRows,
    ] = await Promise.all([
      this.prisma.salesOrder.aggregate({
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['orderDate'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrderPayment.aggregate({
        where: {
          voidedAt: null,
          salesOrder: { is: orderPeriodWhere },
        },
        _sum: { amount: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['issuerUserId'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrderLine.groupBy({
        by: ['productId', 'productNameSnapshot'],
        where: {
          removedAt: null,
          salesOrder: { is: orderPeriodWhere },
        },
        _sum: { lineTotalAmount: true, quantity: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['customerCountryRegionNameSnapshot'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['customerProvinceStateNameSnapshot'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['customerCityNameSnapshot'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['fulfillmentStatus'],
        where: orderPeriodWhere,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      this.prisma.salesOrderPayment.findMany({
        where: {
          voidedAt: null,
          receivedAt: { gte: collectionRange.start, lt: collectionRange.endExclusive },
          salesOrder: { is: orderScopeWhere },
        },
        select: { amount: true, receivedAt: true, origin: true },
      }),
    ])

    const issuerIds = new Set<string>()
    for (const group of issuerGroups) issuerIds.add(group.issuerUserId)
    if (effectiveIssuerUserId !== null) issuerIds.add(effectiveIssuerUserId)
    if (selectedIssuer !== null) issuerIds.add(selectedIssuer.id)
    const users = issuerIds.size === 0
      ? []
      : await this.prisma.user.findMany({
        where: { id: { in: [...issuerIds] } },
        select: { id: true, displayName: true },
      })
    const displayNameById = new Map(users.map(user => [user.id, user.displayName]))

    const salesAmount = decimalToAmount(orderAggregate._sum.agreedTotalAmount)
    const receivedAmount = decimalToAmount(receivedAggregate._sum.amount)
    const outstandingAmount = new Prisma.Decimal(salesAmount)
      .minus(receivedAmount)
      .toFixed(2)
    const orderCount = orderAggregate._count._all
    const selectedIssuerName = selectedIssuer?.displayName
      ?? (scope === 'SELF' ? displayNameById.get(actorUserId) ?? null : null)

    return {
      meta: {
        currencyCode: SALES_REPORT_CURRENCY_CODE,
        orderStatuses: [...SALES_ORDER_EFFECTIVE_STATUSES],
        dateFrom: input.dateFrom,
        dateTo: input.dateTo,
        granularity,
        viewScope: scope,
        canSelectIssuer: scope === 'ALL',
        selectedIssuerUserId: effectiveIssuerUserId,
        selectedIssuerName,
        includesReplacementParts: true,
        timeZone: SALES_REPORT_TIME_ZONE,
      },
      kpis: {
        salesAmount,
        orderCount,
        averageOrderValue: averageOrderValue(salesAmount, orderCount),
        receivedAmount,
        outstandingAmount,
      },
      trend: buildSalesTrendPoints(
        buckets,
        dayGroups.map(group => ({
          dateKey: group.orderDate.toISOString().slice(0, 10),
          salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
          orderCount: group._count._all,
        })),
        granularity,
      ),
      issuerRanking: buildIssuerRanking(
        issuerGroups.map(group => ({
          issuerUserId: group.issuerUserId,
          salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
          orderCount: group._count._all,
        })),
        displayNameById,
      ),
      productRanking: buildProductRanking(
        productGroups.map(group => ({
          productId: group.productId,
          productNameSnapshot: group.productNameSnapshot,
          salesAmount: decimalToAmount(group._sum.lineTotalAmount),
          quantity: group._sum.quantity ?? 0,
        })),
      ),
      regionRankings: {
        country: buildRegionRanking(
          countryGroups.map(group => ({
            regionName: group.customerCountryRegionNameSnapshot,
            salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
            orderCount: group._count._all,
          })),
        ),
        province: buildRegionRanking(
          provinceGroups.map(group => ({
            regionName: group.customerProvinceStateNameSnapshot,
            salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
            orderCount: group._count._all,
          })),
        ),
        city: buildRegionRanking(
          cityGroups.map(group => ({
            regionName: group.customerCityNameSnapshot,
            salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
            orderCount: group._count._all,
          })),
        ),
      },
      fulfillmentStatusDistribution: buildFulfillmentDistribution(
        fulfillmentGroups.map(group => ({
          status: group.fulfillmentStatus,
          salesAmount: decimalToAmount(group._sum.agreedTotalAmount),
          orderCount: group._count._all,
        })),
      ),
      collectionTrend: buildCollectionTrendPoints(
        buckets,
        paymentRows.map(payment => ({
          receivedAt: payment.receivedAt,
          amount: payment.amount.toFixed(2),
          origin: payment.origin,
        })),
        granularity,
      ),
    }
  }
}
