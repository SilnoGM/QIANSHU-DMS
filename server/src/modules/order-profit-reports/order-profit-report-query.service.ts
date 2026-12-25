import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { UserStatus } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import {
  PERSON_REFERENCE_SELECT,
  toPersonReference,
} from '../../infrastructure/database/person-reference'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import { OPERATIONS_STAFF_ROLE_CODE } from '../access-control/data-scope'
import { salesOrderScopeWhere } from '../sales-orders/sales-order-access'
import type { CloseoutSettlementAmountSource } from '../sales-orders/sales-order-closeout.logic'
import {
  buildOrderProfitCostStructure,
  buildOrderProfitIssuerRanking,
  buildOrderProfitMarginDistribution,
  buildOrderProfitReportKpis,
  buildOrderProfitReportRows,
  buildOrderProfitTrend,
  enumerateOrderProfitBuckets,
  filterOrderProfitRows,
  filterOrderProfitRowsByKeyword,
  matchesOrderSupplierFilter,
  ORDER_PROFIT_MARGIN_BUCKETS,
  ORDER_PROFIT_REPORT_CURRENCY_CODE,
  ORDER_PROFIT_REPORT_GRANULARITY_VALUES,
  ORDER_PROFIT_REPORT_ORDER_STATUSES,
  ORDER_PROFIT_REPORT_TIME_ZONE,
  ORDER_PROFIT_SORT_FIELDS,
  ORDER_PROFIT_SORT_ORDERS,
  OrderProfitReportValidationError,
  paginateOrderProfitRows,
  resolveOrderProfitDateRange,
  resolveOrderSupplierValues,
  sortOrderProfitRows,
  type OrderProfitAccountingState,
  type OrderProfitReportCostStructureItem,
  type OrderProfitReportDateRange,
  type OrderProfitReportGranularity,
  type OrderProfitReportIssuerRankingItem,
  type OrderProfitReportKpis,
  type OrderProfitReportMarginDistributionItem,
  type OrderProfitReportRow,
  type OrderProfitReportTrendPoint,
  type OrderProfitListFlag,
  type OrderProfitMarginBucket,
  type OrderProfitSortField,
  type OrderProfitSortOrder,
} from './order-profit-report.logic'

/** 概览接口的筛选入参，日期按下单日期过滤。 */
export interface OrderProfitReportOverviewInput {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity?: OrderProfitReportGranularity
  readonly issuerUserId?: string
  readonly supplierValue?: string
}

/** 列表接口的筛选、排序与分页入参。 */
export interface OrderProfitReportOrderListInput extends OrderProfitReportOverviewInput {
  readonly page?: number
  readonly pageSize?: number
  readonly sortBy?: OrderProfitSortField
  readonly sortOrder?: OrderProfitSortOrder
  readonly accountingState?: OrderProfitAccountingState
  readonly flag?: OrderProfitListFlag
  readonly packagingPending?: boolean
  readonly keyword?: string
}

/** 运营筛选下拉选项。 */
export interface OrderProfitReportIssuerOptions {
  readonly canSelectIssuer: boolean
  readonly items: readonly {
    readonly userId: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

/** 报表元信息：口径、范围与数据范围能力。 */
export interface OrderProfitReportMeta {
  readonly currencyCode: typeof ORDER_PROFIT_REPORT_CURRENCY_CODE
  readonly timeBasis: 'ORDER_DATE'
  readonly orderStatuses: readonly string[]
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: OrderProfitReportGranularity
  readonly viewScope: 'ALL' | 'SELF'
  readonly canSelectIssuer: boolean
  readonly selectedIssuerUserId: string | null
  readonly selectedIssuerName: string | null
  readonly includesReplacementParts: false
  readonly excludedReplacementOrderCount: number
  readonly marginBuckets: readonly OrderProfitMarginBucket[]
  readonly timeZone: typeof ORDER_PROFIT_REPORT_TIME_ZONE
}

/** 概览响应：KPI、趋势、成本结构、毛利率分布与出单人排行。 */
export interface OrderProfitReportOverview {
  readonly meta: OrderProfitReportMeta
  readonly kpis: OrderProfitReportKpis
  readonly trend: readonly OrderProfitReportTrendPoint[]
  readonly costStructure: readonly OrderProfitReportCostStructureItem[]
  readonly marginDistribution: readonly OrderProfitReportMarginDistributionItem[]
  readonly issuerRanking: readonly OrderProfitReportIssuerRankingItem[]
}

/** 列表分页响应。 */
export interface OrderProfitReportOrderPage {
  readonly items: readonly OrderProfitReportRow[]
  readonly total: number
  readonly page: number
  readonly pageSize: number
}

const ORDER_SELECT = {
  id: true,
  orderNo: true,
  orderDate: true,
  currencyCode: true,
  customerName: true,
  agreedTotalAmount: true,
  issuerUserId: true,
  isReplacementParts: true,
  issuer: { select: PERSON_REFERENCE_SELECT },
  lines: {
    where: { removedAt: null },
    select: { product: { select: { supplierValue: true } } },
  },
  statusHistory: {
    where: { dimension: 'ORDER' as const, toStatus: 'COMPLETED' },
    orderBy: [{ changedAt: 'desc' as const }, { id: 'desc' as const }],
    take: 1,
    select: { changedAt: true },
  },
} satisfies Prisma.SalesOrderSelect

type OrderRow = Prisma.SalesOrderGetPayload<{ select: typeof ORDER_SELECT }>

const SETTLEMENT_SELECT = {
  salesOrderId: true,
  status: true,
  codAmountTwd: true,
  ntdSurchargeAmountTwd: true,
  payableAmountCny: true,
  settlementAmountCny: true,
  paymentFeeAmountCny: true,
  foreignUnitsPerCny: true,
  rateSource: true,
  createdAt: true,
} satisfies Prisma.SlhReconciliationSettlementSelect

type SettlementRow = Prisma.SlhReconciliationSettlementGetPayload<{
  select: typeof SETTLEMENT_SELECT
}>

const PART_SELECT = {
  id: true,
  ownershipCurrent: { select: { ownerSalesOrderId: true } },
  items: {
    select: {
      quantity: true,
      line: { select: { actualPurchaseUnitPriceAmount: true } },
    },
  },
} satisfies Prisma.PurchaseOrderPartSelect

type PartRow = Prisma.PurchaseOrderPartGetPayload<{ select: typeof PART_SELECT }>

const PACKAGING_SELECT = {
  shipmentId: true,
  amount: true,
  status: true,
} satisfies Prisma.PackagingCostRequestSelect

const INVOICE_SELECT = {
  salesOrderId: true,
  status: true,
  settleAmountCny: true,
} satisfies Prisma.InvoiceRequestSelect

type PackagingRow = Prisma.PackagingCostRequestGetPayload<{
  select: typeof PACKAGING_SELECT
}>

interface ResolvedReportFilters {
  readonly dateRange: OrderProfitReportDateRange
  readonly granularity: OrderProfitReportGranularity
  readonly scope: 'ALL' | 'SELF'
  readonly effectiveIssuerUserId: string | null
  readonly selectedIssuer: { readonly id: string; readonly displayName: string } | null
}

interface LoadedReportRows {
  readonly rows: readonly OrderProfitReportRow[]
  readonly excludedReplacementOrderCount: number
}

const DEFAULT_PAGE = 1
const DEFAULT_PAGE_SIZE = 20
const MAX_PAGE_SIZE = 100
const READ_FORBIDDEN_ERRORS = ['FORBIDDEN', 'PASSWORD_CHANGE_REQUIRED'] as const

function fixed(value: Prisma.Decimal | null | undefined): string | null {
  return value == null ? null : value.toFixed(2)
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

function validationError(message: string, errors?: Record<string, string[]>): ApiException {
  return new ApiException(
    HttpStatus.UNPROCESSABLE_ENTITY,
    'VALIDATION_FAILED',
    message,
    errors,
  )
}

/**
 * 订单利润报表查询服务。
 *
 * 只读批量聚合当前已完成的销售单：先取范围内订单，再按订单 ID 批量读取
 * 结算、归属货件与包装费，避免逐单查询；单笔利润公式复用结单核算纯函数，
 * 确保报表与结单弹窗口径一致。任何数据范围/日期/排序参数校验失败都在
 * 进入计算前抛出，不把半成品结果返回给前端。
 */
@Injectable()
export class OrderProfitReportQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  /** 本人范围固定返回不可选择运营；全量范围返回运营角色用户列表。 */
  async issuerOptions(actorUserId: string): Promise<OrderProfitReportIssuerOptions> {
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

  /** 计算区间内已完成订单的概览指标与全部图表数据。 */
  async overview(
    input: OrderProfitReportOverviewInput,
    actorUserId: string,
  ): Promise<OrderProfitReportOverview> {
    const filters = await this.resolveFilters(input, actorUserId)
    const loaded = await this.loadRows(filters, actorUserId, input.supplierValue)
    const { dateRange, granularity, scope, effectiveIssuerUserId, selectedIssuer } = filters
    const buckets = enumerateOrderProfitBuckets(input.dateFrom, input.dateTo, granularity)
    const selectedIssuerName = await this.resolveSelectedIssuerName(
      scope,
      actorUserId,
      selectedIssuer,
      loaded.rows,
    )

    return {
      meta: {
        currencyCode: ORDER_PROFIT_REPORT_CURRENCY_CODE,
        timeBasis: 'ORDER_DATE',
        orderStatuses: [...ORDER_PROFIT_REPORT_ORDER_STATUSES],
        dateFrom: dateRange.dateFrom,
        dateTo: dateRange.dateTo,
        granularity,
        viewScope: scope,
        canSelectIssuer: scope === 'ALL',
        selectedIssuerUserId: effectiveIssuerUserId,
        selectedIssuerName,
        includesReplacementParts: false,
        excludedReplacementOrderCount: loaded.excludedReplacementOrderCount,
        marginBuckets: [...ORDER_PROFIT_MARGIN_BUCKETS],
        timeZone: ORDER_PROFIT_REPORT_TIME_ZONE,
      },
      kpis: buildOrderProfitReportKpis(loaded.rows),
      trend: buildOrderProfitTrend(loaded.rows, buckets, granularity),
      costStructure: buildOrderProfitCostStructure(loaded.rows),
      marginDistribution: buildOrderProfitMarginDistribution(loaded.rows),
      issuerRanking: buildOrderProfitIssuerRanking(loaded.rows),
    }
  }

  /** 返回筛选、排序与分页后的订单利润列表。 */
  async orders(
    input: OrderProfitReportOrderListInput,
    actorUserId: string,
  ): Promise<OrderProfitReportOrderPage> {
    const filters = await this.resolveFilters(input, actorUserId)
    const options = resolveListOptions(input)
    const loaded = await this.loadRows(filters, actorUserId, input.supplierValue)
    const filtered = filterOrderProfitRows(loaded.rows, {
      accountingState: input.accountingState,
      flag: input.flag,
      packagingPending: input.packagingPending,
    })
    const searched = filterOrderProfitRowsByKeyword(filtered, input.keyword)
    const sorted = sortOrderProfitRows(searched, options.sortBy, options.sortOrder)
    return {
      items: paginateOrderProfitRows(sorted, options.page, options.pageSize),
      total: searched.length,
      page: options.page,
      pageSize: options.pageSize,
    }
  }

  private async resolveFilters(
    input: OrderProfitReportOverviewInput,
    actorUserId: string,
  ): Promise<ResolvedReportFilters> {
    let dateRange: OrderProfitReportDateRange
    try {
      dateRange = resolveOrderProfitDateRange(input.dateFrom, input.dateTo)
    }
    catch (error) {
      if (error instanceof OrderProfitReportValidationError) {
        throw validationError(error.message)
      }
      throw error
    }
    const granularity = input.granularity ?? 'day'
    if (!(ORDER_PROFIT_REPORT_GRANULARITY_VALUES as readonly string[]).includes(granularity)) {
      throw validationError('时间粒度无效')
    }
    const scope = await this.dataScope.resolve(actorUserId)

    if (scope === 'SELF') {
      if (input.issuerUserId !== undefined && input.issuerUserId !== actorUserId) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          'FORBIDDEN',
          '运营人员只能查看本人订单利润数据',
        )
      }
      return {
        dateRange,
        granularity,
        scope,
        effectiveIssuerUserId: actorUserId,
        selectedIssuer: null,
      }
    }

    let selectedIssuer: { id: string; displayName: string } | null = null
    if (input.issuerUserId !== undefined) {
      selectedIssuer = await this.prisma.user.findFirst({
        where: {
          id: input.issuerUserId,
          roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
        },
        select: { id: true, displayName: true },
      })
      if (selectedIssuer === null) {
        throw validationError('指定的运营人员不存在', { issuerUserId: ['指定的运营人员不存在'] })
      }
    }
    return {
      dateRange,
      granularity,
      scope,
      effectiveIssuerUserId: selectedIssuer?.id ?? null,
      selectedIssuer,
    }
  }

  private async loadRows(
    filters: ResolvedReportFilters,
    actorUserId: string,
    supplierValue?: string,
  ): Promise<LoadedReportRows> {
    const { dateRange, scope, effectiveIssuerUserId } = filters
    const scopeWhere = scope === 'SELF'
      ? salesOrderScopeWhere(scope, actorUserId)
      : effectiveIssuerUserId === null
        ? {}
        : { issuerUserId: effectiveIssuerUserId }
    const orderRows = await this.prisma.salesOrder.findMany({
      where: {
        orderStatus: 'COMPLETED',
        orderDate: { gte: dateRange.startDate, lte: dateRange.endDate },
        ...scopeWhere,
      },
      orderBy: [{ orderDate: 'desc' }, { id: 'desc' }],
      select: ORDER_SELECT,
    })
    const supplierOrders = orderRows.filter(order => matchesOrderSupplierFilter(
      resolveOrderSupplierValues(order.lines.map(line => line.product?.supplierValue)),
      supplierValue,
    ))

    const includedOrders = supplierOrders.filter(order => !order.isReplacementParts)
    const excludedReplacementOrderCount = supplierOrders.length - includedOrders.length
    if (includedOrders.length === 0) {
      return { rows: [], excludedReplacementOrderCount }
    }

    const orderIds = includedOrders.map(order => order.id)
    const [settlementRows, partRows, invoiceRows] = await Promise.all([
      this.prisma.slhReconciliationSettlement.findMany({
        where: { salesOrderId: { in: orderIds } },
        orderBy: [{ createdAt: 'asc' }, { id: 'asc' }],
        select: SETTLEMENT_SELECT,
      }),
      this.prisma.purchaseOrderPart.findMany({
        where: {
          status: 'ACTIVE',
          ownershipCurrent: {
            is: {
              ownerType: 'SALES_ORDER',
              ownerSalesOrderId: { in: orderIds },
              state: 'ACTIVE',
            },
          },
          purchaseOrder: { is: { orderStatus: { not: 'CANCELLED' } } },
        },
        orderBy: [{ id: 'asc' }],
        select: PART_SELECT,
      }),
      this.prisma.invoiceRequest.findMany({
        where: { salesOrderId: { in: orderIds }, status: 'SETTLED' },
        orderBy: [{ id: 'asc' }],
        select: INVOICE_SELECT,
      }),
    ])

    const partRowsByOrder = new Map<string, PartRow[]>()
    const partOrderMap = new Map<string, string>()
    for (const part of partRows) {
      const ownerOrderId = part.ownershipCurrent?.ownerSalesOrderId
      if (ownerOrderId === null || ownerOrderId === undefined) {
        continue
      }
      partOrderMap.set(part.id, ownerOrderId)
      const existing = partRowsByOrder.get(ownerOrderId) ?? []
      existing.push(part)
      partRowsByOrder.set(ownerOrderId, existing)
    }

    const partIds = [...partOrderMap.keys()]
    const packagingRows: PackagingRow[] = partIds.length === 0
      ? []
      : await this.prisma.packagingCostRequest.findMany({
          where: {
            shipmentId: { in: partIds },
            status: { not: 'CANCELLED' },
          },
          orderBy: [{ id: 'asc' }],
          select: PACKAGING_SELECT,
        })

    const invoicesByOrder = new Map<string, { status: string, settleAmountCny: string | null }[]>()
    for (const row of invoiceRows) {
      if (row.salesOrderId === null) {
        continue
      }
      const existing = invoicesByOrder.get(row.salesOrderId) ?? []
      existing.push({
        status: row.status,
        settleAmountCny: fixed(row.settleAmountCny),
      })
      invoicesByOrder.set(row.salesOrderId, existing)
    }

    const settlementsByOrder = new Map<string, CloseoutSettlementAmountSource[]>()
    for (const row of settlementRows) {
      const existing = settlementsByOrder.get(row.salesOrderId) ?? []
      existing.push(mapSettlementSource(row))
      settlementsByOrder.set(row.salesOrderId, existing)
    }

    const packagingByOrder = new Map<string, {
      shipmentId: string
      amount: string
      status: PackagingRow['status']
    }[]>()
    for (const row of packagingRows) {
      const ownerOrderId = partOrderMap.get(row.shipmentId)
      if (ownerOrderId === undefined) {
        continue
      }
      const existing = packagingByOrder.get(ownerOrderId) ?? []
      existing.push({
        shipmentId: row.shipmentId,
        amount: row.amount.toFixed(2),
        status: row.status,
      })
      packagingByOrder.set(ownerOrderId, existing)
    }

    const facts = includedOrders.map((order: OrderRow) => {
      const issuer = toPersonReference(order.issuer)
      const parts = (partRowsByOrder.get(order.id) ?? []).map(part => ({
        id: part.id,
        items: part.items.map(item => ({
          quantity: item.quantity,
          unitPriceAmount: item.line.actualPurchaseUnitPriceAmount.toFixed(2),
        })),
      }))
      return {
        salesOrderId: order.id,
        orderNo: order.orderNo,
        orderDate: order.orderDate.toISOString().slice(0, 10),
        completedAt: order.statusHistory[0]?.changedAt.toISOString() ?? null,
        customerName: order.customerName,
        currencyCode: order.currencyCode,
        agreedTotalAmount: order.agreedTotalAmount.toFixed(2),
        issuerUserId: issuer.id,
        issuerDisplayName: issuer.displayName,
        issuerAvatarUrl: issuer.avatarUrl,
        settlements: settlementsByOrder.get(order.id) ?? [],
        parts,
        packaging: packagingByOrder.get(order.id) ?? [],
        invoices: invoicesByOrder.get(order.id) ?? [],
      }
    })

    return {
      rows: buildOrderProfitReportRows(facts),
      excludedReplacementOrderCount,
    }
  }

  private async resolveSelectedIssuerName(
    scope: 'ALL' | 'SELF',
    actorUserId: string,
    selectedIssuer: { readonly id: string; readonly displayName: string } | null,
    rows: readonly OrderProfitReportRow[],
  ): Promise<string | null> {
    if (scope === 'ALL') {
      return selectedIssuer?.displayName ?? null
    }
    const rowDisplayName = rows.find(row => row.issuer.id === actorUserId)?.issuer.displayName
    if (rowDisplayName !== undefined) {
      return rowDisplayName
    }
    const actor = await this.prisma.user.findFirst({
      where: { id: actorUserId },
      select: { displayName: true },
    })
    return actor?.displayName ?? null
  }
}

function resolveListOptions(input: OrderProfitReportOrderListInput): {
  sortBy: OrderProfitSortField
  sortOrder: OrderProfitSortOrder
  page: number
  pageSize: number
} {
  const sortBy = input.sortBy ?? 'orderDate'
  if (!(ORDER_PROFIT_SORT_FIELDS as readonly string[]).includes(sortBy)) {
    throw validationError('排序字段无效', { sortBy: ['排序字段无效'] })
  }
  const sortOrder = input.sortOrder ?? 'desc'
  if (!(ORDER_PROFIT_SORT_ORDERS as readonly string[]).includes(sortOrder)) {
    throw validationError('排序方向无效', { sortOrder: ['排序方向无效'] })
  }
  const rawPage = input.page ?? DEFAULT_PAGE
  const rawPageSize = input.pageSize ?? DEFAULT_PAGE_SIZE
  if (!Number.isInteger(rawPage) || rawPage < 1) {
    throw validationError('页码必须是不小于 1 的整数', { page: ['页码必须是不小于 1 的整数'] })
  }
  if (!Number.isInteger(rawPageSize) || rawPageSize < 1 || rawPageSize > MAX_PAGE_SIZE) {
    throw validationError('每页条数必须是 1 到 100 的整数', { pageSize: ['每页条数必须是 1 到 100 的整数'] })
  }
  return { sortBy, sortOrder, page: rawPage, pageSize: rawPageSize }
}

export { READ_FORBIDDEN_ERRORS }
