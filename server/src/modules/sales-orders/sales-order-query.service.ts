import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type {
  MediaType,
  SalesOrderDocumentType,
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentStatus,
  SalesOrderStatus,
  UserStatus,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { buildKeywordSearch, keywordContains } from '../../infrastructure/search/keyword-search'
import {
  PERSON_REFERENCE_SELECT,
  toNullablePersonReference,
  type PersonReference,
  type PersonReferenceRow,
} from '../../infrastructure/database/person-reference'
import { ApiException } from '../../infrastructure/http/api.exception'
import { DataScopeService, dataScopeFallback, resolveDataScopeActor } from '../access-control/data-scope.service'
import { resolveBusinessDateParts } from '../sales-performance/sales-performance.logic'
import { salesOrderScopeWhere } from './sales-order-access'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from './receipts/sales-receipt-status'
import {
  formatSalesOrderAmountUnits,
  parseSalesOrderAmountUnits,
  sumSalesOrderReceivedUnits,
} from './domain/sales-order-decimal'
import {
  readSalesOrderReconciliationCoverage,
  resolveSalesOrderCompletionHold,
  type SalesOrderCompletionHold,
} from './domain/sales-order-reconciliation-state'
import {
  resolveSalesOrderPurchaseHold,
  type SalesOrderPurchaseHold,
} from './domain/sales-order-purchase-hold'
import {
  resolveSalesOrderQueryTargets,
  type SalesOrderListStatusSelection,
} from './sales-order-list-selection.logic'
import { readAwaitingPurchaseReviewSalesOrders } from './sales-order-purchase-hold-query'
import { mapSalesOrderProductOption } from './products/sales-order-product-option.mapper'
import {
  readProductOptionCategoryFacets,
  type ProductOptionCategoryFacet,
} from '../products/product-option-category-facets'

const SALES_ORDER_DETAIL_INCLUDE = {
  issuer: { select: PERSON_REFERENCE_SELECT },
  lines: { where: { removedAt: null }, orderBy: { lineNumber: 'asc' } },
  payments: {
    orderBy: [{ receivedAt: 'desc' }, { id: 'desc' }],
    include: {
      createdBy: { select: PERSON_REFERENCE_SELECT },
      voidedBy: { select: PERSON_REFERENCE_SELECT },
    },
  },
  documents: {
    orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
    include: {
      mediaAsset: {
        select: {
          id: true,
          mediaType: true,
          originalFilename: true,
          mimeType: true,
          sizeBytes: true,
        },
      },
      createdBy: { select: PERSON_REFERENCE_SELECT },
      detachedBy: { select: PERSON_REFERENCE_SELECT },
    },
  },
  statusHistory: {
    orderBy: [{ changedAt: 'desc' }, { id: 'desc' }],
    include: {
      changedBy: { select: PERSON_REFERENCE_SELECT },
    },
  },
  amountRevisions: {
    orderBy: [{ changedAt: 'desc' }, { id: 'desc' }],
    include: {
      changedBy: { select: PERSON_REFERENCE_SELECT },
    },
  },
} satisfies Prisma.SalesOrderInclude

type SalesOrderDetailRow = Prisma.SalesOrderGetPayload<{
  include: typeof SALES_ORDER_DETAIL_INCLUDE
}>

const SALES_ORDER_DOCUMENT_PREVIEW_LIMIT = 3
const CALENDAR_ORDER_STATUSES = [
  'CONFIRMED',
  'PENDING_RECONCILIATION',
  'COMPLETED',
] as const satisfies readonly SalesOrderStatus[]
const SALES_ORDER_LIST_SELECT = {
  id: true,
  orderNo: true,
  orderDate: true,
  issuer: { select: PERSON_REFERENCE_SELECT },
  currencyCode: true,
  customerName: true,
  customerPhone: true,
  customerProvinceStateNameSnapshot: true,
  customerCityNameSnapshot: true,
  customerFullAddressSnapshot: true,
  lineSubtotalAmount: true,
  agreedTotalAmount: true,
  depositDueAmount: true,
  balanceDueAmount: true,
  remark: true,
  isReplacementParts: true,
  orderStatus: true,
  fulfillmentStatus: true,
  paymentStatus: true,
  // 金额汇总仍只读取有效收款；关系计数保留全部收款，确保已作废记录也进入记录总数。
  _count: {
    select: {
      payments: true,
      statusHistory: true,
      amountRevisions: true,
      // 列表「待审」与弹窗「处理中」同口径：待发群、待确认、待入账都算在途。
      receiptRequests: {
        where: { status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } },
      },
      // 取消资格只统计未取消的销售关联采购单；已取消采购单属于历史记录。
      purchaseOrders: {
        where: {
          purchaseType: 'SALES_LINKED',
          orderStatus: { not: 'CANCELLED' },
        },
      },
    },
  },
  version: true,
  createdAt: true,
  updatedAt: true,
  payments: {
    where: { voidedAt: null },
    select: { amount: true },
  },
  lines: {
    where: { removedAt: null },
    orderBy: { lineNumber: 'asc' },
    select: {
      id: true,
      lineType: true,
      productId: true,
      productNameSnapshot: true,
      standardUnitPriceAmount: true,
      quantity: true,
      product: {
        select: {
          media: {
            where: {
              kind: 'IMAGE',
              isPrimary: true,
              detachedAt: null,
              mediaAsset: { is: { status: 'READY' } },
            },
            orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
            take: 1,
            select: { id: true },
          },
        },
      },
    },
  },
  documents: {
    where: { detachedAt: null },
    orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
    select: {
      id: true,
      mediaAssetId: true,
      documentType: true,
      title: true,
      mediaAsset: { select: { mediaType: true } },
    },
  },
} satisfies Prisma.SalesOrderSelect

type SalesOrderListRow = Prisma.SalesOrderGetPayload<{
  select: typeof SALES_ORDER_LIST_SELECT
}>

type SalesOrderActor = PersonReference

export interface SalesOrderDetail {
  readonly id: string
  readonly orderNo: string
  readonly orderDate: string
  readonly issuer: SalesOrderActor
  readonly currencyCode: string
  readonly customer: {
    readonly name: string
    readonly phone: string
    readonly fbName: string | null
    readonly lineName: string | null
    readonly countryRegion: { readonly id: string; readonly code: string; readonly name: string }
    readonly provinceState: { readonly id: string; readonly code: string; readonly name: string }
    readonly city: { readonly id: string; readonly code: string; readonly name: string }
    readonly addressDetail: string
    readonly fullAddress: string
  }
  readonly amounts: {
    readonly lineSubtotalAmount: string
    readonly agreedTotalAmount: string
    readonly depositDueAmount: string
    readonly balanceDueAmount: string
    readonly receivedAmount: string
    readonly outstandingAmount: string
  }
  readonly orderStatus: SalesOrderDetailRow['orderStatus']
  readonly fulfillmentStatus: SalesOrderDetailRow['fulfillmentStatus']
  readonly paymentStatus: SalesOrderDetailRow['paymentStatus']
  readonly completionHold: SalesOrderCompletionHold | null
  readonly remark: string | null
  readonly isReplacementParts: boolean
  readonly version: number
  readonly lines: readonly Record<string, unknown>[]
  readonly payments: readonly Record<string, unknown>[]
  readonly documents: readonly Record<string, unknown>[]
  readonly statusHistory: readonly Record<string, unknown>[]
  readonly amountRevisions: readonly Record<string, unknown>[]
  readonly createdAt: string
  readonly updatedAt: string
}

export interface SalesOrderListQueryInput {
  readonly page?: number
  readonly pageSize?: number
  readonly keyword?: string
  readonly currencyCode?: 'TWD' | 'MYR'
  readonly issuerUserId?: string
  readonly orderStatus?: SalesOrderStatus
  readonly fulfillmentStatus?: SalesOrderFulfillmentStatus
  readonly paymentStatus?: SalesOrderPaymentStatus
  readonly orderDateFrom?: string
  readonly orderDateTo?: string
  readonly purchaseHold?: 'AWAITING_PURCHASE_REVIEW' | 'EXCLUDE_AWAITING_PURCHASE_REVIEW'
  readonly view?: 'all' | 'pending'
  readonly statusSelection?: SalesOrderListStatusSelection
}

export type SalesOrderStatusCountValue
  = | 'ALL'
    | 'AWAITING_PURCHASE_REVIEW'
    | 'CANCELLED'
    | 'COMPLETED'
    | 'CONFIRMED'
    | 'LAND_TRANSIT'
    | 'PENDING'
    | 'PENDING_RECONCILIATION'
    | 'PREPARING'
    | 'SEA_TRANSIT'
    | 'TERMINATED'
    | 'WAITING_PAYMENT'
    | 'WAREHOUSE_ARRIVED'

export interface SalesOrderStatusCountsQueryInput extends Omit<
  SalesOrderListQueryInput,
  'fulfillmentStatus' | 'orderStatus' | 'page' | 'pageSize' | 'purchaseHold' | 'statusSelection'
> {
  readonly view: 'all' | 'pending'
}

export interface SalesOrderStatusCounts {
  readonly view: 'all' | 'pending'
  readonly items: readonly {
    readonly value: SalesOrderStatusCountValue
    readonly count: number
  }[]
}

export interface SalesOrderIssuerOptions {
  readonly items: readonly {
    readonly id: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

export interface SalesOrderCalendarQueryInput {
  readonly month: string
  readonly date?: string
}

export interface SalesOrderCalendarSummary {
  readonly orderCount: number
  readonly salesAmount: string
  readonly averageOrderValue: string
  readonly salesAmountYearOverYearPercent: string | null
  readonly salesAmountMonthOverMonthPercent: string | null
  readonly salesAmountPreviousMonthSamePeriodPercent: string | null
}

export interface SalesOrderCalendarDay {
  readonly date: string
  readonly orderCount: number
  readonly salesAmount: string
}

export interface SalesOrderCalendarTodayComparison {
  readonly date: string
  readonly previousMonthDate: string | null
  readonly salesAmountMonthOverMonthPercent: string | null
}

/**
 * 单日对比：选中日分别对比前一日与上月同日。
 * 未来日期不生成条目；基期为 0 时百分比为 null。
 */
export interface SalesOrderCalendarDayComparison {
  readonly date: string
  readonly previousDayDate: string
  readonly salesAmountDayOverDayPercent: string | null
  readonly previousMonthSameDayDate: string | null
  readonly salesAmountPreviousMonthSameDayPercent: string | null
}

export interface SalesOrderCalendarOrder {
  readonly id: string
  readonly orderNo: string
  readonly issuerName: string
  readonly issuerAvatarUrl: string | null
  readonly customerName: string
  readonly occurredAt: string
  readonly amount: string
}

export interface SalesOrderCalendar {
  readonly month: string
  readonly currencyCode: 'TWD'
  readonly summary: SalesOrderCalendarSummary
  readonly days: readonly SalesOrderCalendarDay[]
  readonly dayComparisons: readonly SalesOrderCalendarDayComparison[]
  readonly selectedDate: string | null
  readonly todayComparison: SalesOrderCalendarTodayComparison | null
  readonly orders: readonly SalesOrderCalendarOrder[]
}

export interface SalesOrderListItem {
  readonly id: string
  readonly orderNo: string
  readonly orderDate: string
  readonly issuer: SalesOrderActor
  readonly currencyCode: string
  readonly customerName: string
  readonly customerPhone: string
  readonly customerProvinceStateName: string
  readonly customerCityName: string
  readonly customerFullAddress: string
  readonly standardSubtotalAmount: string
  readonly lineSubtotalAmount: string
  readonly agreedTotalAmount: string
  readonly depositDueAmount: string
  readonly balanceDueAmount: string
  readonly receivedAmount: string
  readonly outstandingAmount: string
  readonly remark: string | null
  readonly isReplacementParts: boolean
  readonly orderStatus: SalesOrderStatus
  readonly fulfillmentStatus: SalesOrderFulfillmentStatus
  readonly paymentStatus: SalesOrderPaymentStatus
  readonly completionHold: SalesOrderCompletionHold | null
  readonly purchaseHold: SalesOrderPurchaseHold | null
  /** 未取消的销售关联采购单数量；用于前端判断是否提供取消入口。 */
  readonly activePurchaseOrderCount: number
  /** 全部实际收款记录数，包含已作废记录。 */
  readonly paymentRecordCount: number
  /** 未作废的实际收款记录数。 */
  readonly validPaymentRecordCount: number
  /** 待审核的收款申请数。 */
  readonly pendingReceiptRequestCount: number
  readonly statusChangeRecordCount: number
  readonly amountChangeRecordCount: number
  readonly version: number
  readonly lineSummary: {
    readonly lineCount: number
    readonly totalQuantity: number
    readonly catalogCount: number
    readonly customCount: number
    readonly previews: readonly {
      readonly lineId: string
      readonly productName: string
      readonly mainImage: {
        readonly id: string
        readonly contentUrl: string
      } | null
    }[]
  }
  readonly documentSummary: {
    readonly count: number
    readonly imageCount: number
    readonly previews: readonly {
      readonly id: string
      readonly documentType: SalesOrderDocumentType
      readonly title: string | null
      readonly mediaType: MediaType
      readonly contentUrl: string
    }[]
  }
  readonly createdAt: string
  readonly updatedAt: string
}

export interface SalesOrderCurrencySummary {
  readonly currencyCode: 'TWD' | 'MYR'
  readonly orderCount: number
  readonly standardSubtotalAmount: string
  readonly agreedTotalAmount: string
  readonly depositDueAmount: string
  readonly balanceDueAmount: string
  readonly receivedAmount: string
  readonly outstandingAmount: string
}

export interface SalesOrderPage {
  readonly items: readonly SalesOrderListItem[]
  readonly summariesByCurrency: readonly SalesOrderCurrencySummary[]
  readonly page: number
  readonly pageSize: number
  readonly total: number
}

export interface SalesOrderProductOption {
  readonly id: string
  readonly productNo: string
  readonly name: string
  readonly categoryName: string | null
  readonly productHeadName: string | null
  readonly supplierValue: string
  readonly attributes: readonly Record<string, unknown>[]
  readonly standardUnitPriceAmount: string | null
  readonly currencyCode: 'TWD' | 'MYR'
  readonly mainImage: {
    readonly id: string
    readonly contentUrl: string
  } | null
}

export interface SalesOrderProductOptionsQueryInput {
  readonly currencyCode: 'TWD' | 'MYR'
  readonly keyword?: string
  readonly supplierValue: string
  readonly categoryName?: string
  readonly productHeadName?: string
  readonly unclassified?: boolean
  readonly page?: number
  readonly pageSize?: number
}

export interface SalesOrderProductOptionsPage {
  readonly items: readonly SalesOrderProductOption[]
  readonly categories: readonly ProductOptionCategoryFacet[]
  readonly unclassifiedCount: number
  readonly page: number
  readonly pageSize: number
  readonly total: number
}

function decimalToFixed2(value: { toFixed(decimalPlaces: number): string }): string {
  return value.toFixed(2)
}

function nullableAmountUnits(
  value: { toFixed(decimalPlaces: number): string } | null | undefined,
): bigint {
  return value === null || value === undefined
    ? 0n
    : parseSalesOrderAmountUnits(decimalToFixed2(value))
}

function standardSubtotalUnits(
  lines: readonly {
    readonly standardUnitPriceAmount: {
      toFixed(decimalPlaces: number): string
    } | null
    readonly quantity: number
  }[],
): bigint {
  // 标准价缺失是允许状态；与产品明细编辑器一致，仅累计具备标准价快照的明细。
  return lines.reduce((sum, line) => (
    line.standardUnitPriceAmount === null
      ? sum
      : sum
        + parseSalesOrderAmountUnits(decimalToFixed2(line.standardUnitPriceAmount))
        * BigInt(line.quantity)
  ), 0n)
}

function listCurrencyWhere(
  where: Prisma.SalesOrderWhereInput,
  currencyCode: 'TWD' | 'MYR',
): Prisma.SalesOrderWhereInput {
  // 使用 AND 保留用户的币种筛选；当筛选币种不一致时，另一币种自然得到零条结果。
  return { AND: [where, { currencyCode }] }
}

/**
 * 列表与状态计数必须共享搜索、日期和非工具栏筛选语义。状态字段由各调用方
 * 单独叠加，避免当前工具栏选择污染其他分类的计数。
 */
function buildSalesOrderBaseWhere(
  input: Omit<SalesOrderListQueryInput, 'fulfillmentStatus' | 'orderStatus'>,
): Prisma.SalesOrderWhereInput {
  const keywordSearch = buildKeywordSearch(input.keyword)
  return {
    currencyCode: input.currencyCode,
    issuerUserId: input.issuerUserId,
    paymentStatus: input.paymentStatus,
    orderDate: input.orderDateFrom === undefined && input.orderDateTo === undefined
      ? undefined
      : {
          gte: input.orderDateFrom === undefined
            ? undefined
            : new Date(`${input.orderDateFrom}T00:00:00.000Z`),
          lte: input.orderDateTo === undefined
            ? undefined
            : new Date(`${input.orderDateTo}T00:00:00.000Z`),
        },
    ...(keywordSearch.isEmpty
      ? {}
      : {
          OR: keywordSearch.variants.flatMap(variant => [
            { orderNo: keywordContains(variant) },
            { customerName: keywordContains(variant) },
            { customerPhone: { contains: variant } },
          ]),
        }),
  }
}

/** 工具栏选择只生成一个 OR 谓词；单表 OR 不会重复订单，总数与汇总才能一次算准。 */
function buildSalesOrderSelectionWhere(
  view: 'all' | 'pending',
  selection: SalesOrderListStatusSelection,
  awaitingReviewByOrder: ReadonlyMap<string, number>,
): Prisma.SalesOrderWhereInput {
  return {
    OR: resolveSalesOrderQueryTargets(view, selection).map(target => ({
      ...(target.orderStatus === undefined ? {} : { orderStatus: target.orderStatus }),
      ...(target.fulfillmentStatus === undefined ? {} : { fulfillmentStatus: target.fulfillmentStatus }),
      ...(target.paymentStatus === undefined ? {} : { paymentStatus: target.paymentStatus }),
      ...(target.purchaseHold === undefined
        ? {}
        : target.purchaseHold === 'AWAITING_PURCHASE_REVIEW'
          ? { id: { in: [...awaitingReviewByOrder.keys()] } }
          : { id: { notIn: [...awaitingReviewByOrder.keys()] } }),
    })),
  }
}

function groupedCount<T extends string>(
  rows: readonly { readonly value: string, readonly count: number }[],
  values: readonly T[],
): ReadonlyMap<T, number> {
  const countByValue = new Map(rows.map(row => [row.value, row.count] as const))
  return new Map(values.map(value => [value, countByValue.get(value) ?? 0] as const))
}

function mapLineSummary(row: SalesOrderListRow): SalesOrderListItem['lineSummary'] {
  return {
    lineCount: row.lines.length,
    totalQuantity: row.lines.reduce((sum, line) => sum + line.quantity, 0),
    catalogCount: row.lines.filter(line => line.lineType === 'CATALOG').length,
    customCount: row.lines.filter(line => line.lineType === 'CUSTOM').length,
    // 列表查询已经一次性取得当前订单的全部明细；完整返回预览，前端才能按实际有图产品计算 ImageGroup 的折叠数量。
    previews: row.lines.map((line) => {
      const mainImage = line.product?.media[0]
      return {
        lineId: line.id,
        productName: line.productNameSnapshot,
        mainImage: line.productId === null || mainImage === undefined
          ? null
          : {
              id: mainImage.id,
              contentUrl: `/api/sales-orders/${row.id}/lines/${line.id}/main-image/${mainImage.id}/content`,
            },
      }
    }),
  }
}

function mapDocumentSummary(
  row: SalesOrderListRow,
): SalesOrderListItem['documentSummary'] {
  return {
    count: row.documents.length,
    imageCount: row.documents.filter(
      document => document.mediaAsset.mediaType === 'IMAGE',
    ).length,
    previews: row.documents
      .slice(0, SALES_ORDER_DOCUMENT_PREVIEW_LIMIT)
      .map(document => ({
        id: document.id,
        documentType: document.documentType,
        title: document.title,
        mediaType: document.mediaAsset.mediaType,
        contentUrl: `/api/sales-orders/${row.id}/documents/${document.id}/content`,
      })),
  }
}

function mapCurrencySummary(
  currencyCode: 'TWD' | 'MYR',
  orderAggregate: {
    readonly _count: { readonly _all: number }
    readonly _sum: {
      readonly agreedTotalAmount: {
        toFixed(decimalPlaces: number): string
      } | null
      readonly depositDueAmount: {
        toFixed(decimalPlaces: number): string
      } | null
      readonly balanceDueAmount: {
        toFixed(decimalPlaces: number): string
      } | null
    }
  },
  standardSubtotalUnitsValue: bigint,
  paymentAggregate: {
    readonly _sum: {
      readonly amount: { toFixed(decimalPlaces: number): string } | null
    }
  },
): SalesOrderCurrencySummary | null {
  if (orderAggregate._count._all === 0) return null
  const agreedUnits = nullableAmountUnits(orderAggregate._sum.agreedTotalAmount)
  const receivedUnits = nullableAmountUnits(paymentAggregate._sum.amount)
  return {
    currencyCode,
    orderCount: orderAggregate._count._all,
    standardSubtotalAmount: formatSalesOrderAmountUnits(
      standardSubtotalUnitsValue,
    ),
    agreedTotalAmount: formatSalesOrderAmountUnits(agreedUnits),
    depositDueAmount: formatSalesOrderAmountUnits(
      nullableAmountUnits(orderAggregate._sum.depositDueAmount),
    ),
    balanceDueAmount: formatSalesOrderAmountUnits(
      nullableAmountUnits(orderAggregate._sum.balanceDueAmount),
    ),
    receivedAmount: formatSalesOrderAmountUnits(receivedUnits),
    outstandingAmount: formatSalesOrderAmountUnits(agreedUnits - receivedUnits),
  }
}

function mapActor(actor: PersonReferenceRow | null): SalesOrderActor | null {
  return toNullablePersonReference(actor)
}

function mapDetailDocument(
  salesOrderId: string,
  document: SalesOrderDetailRow['documents'][number],
): Record<string, unknown> {
  return {
    id: document.id,
    mediaAssetId: document.mediaAssetId,
    paymentId: document.paymentId,
    documentType: document.documentType,
    title: document.title,
    remark: document.remark,
    originalFilename: document.mediaAsset.originalFilename,
    mimeType: document.mediaAsset.mimeType,
    mediaType: document.mediaAsset.mediaType,
    sizeBytes: document.mediaAsset.sizeBytes?.toString() ?? null,
    contentUrl: `/api/sales-orders/${salesOrderId}/documents/${document.id}/content`,
    createdBy: mapActor(document.createdBy),
    createdAt: document.createdAt.toISOString(),
    detachedAt: document.detachedAt?.toISOString() ?? null,
    detachedBy: mapActor(document.detachedBy),
  }
}

function mapSalesOrderDetail(
  row: SalesOrderDetailRow,
  completionHold: SalesOrderCompletionHold | null,
): SalesOrderDetail {
  // 实际已收款口径下沉到领域模块：详情、列表与对账读取共用同一处累加规则。
  const receivedUnits = sumSalesOrderReceivedUnits(row.payments)
  const agreedUnits = parseSalesOrderAmountUnits(
    decimalToFixed2(row.agreedTotalAmount),
  )
  return {
    id: row.id,
    orderNo: row.orderNo,
    orderDate: row.orderDate.toISOString().slice(0, 10),
    issuer: mapActor(row.issuer) as SalesOrderActor,
    currencyCode: row.currencyCode,
    customer: {
      name: row.customerName,
      phone: row.customerPhone,
      fbName: row.customerFbName,
      lineName: row.customerLineName,
      countryRegion: {
        id: row.customerCountryRegionId,
        code: row.customerCountryRegionCodeSnapshot,
        name: row.customerCountryRegionNameSnapshot,
      },
      provinceState: {
        id: row.customerProvinceStateId,
        code: row.customerProvinceStateCodeSnapshot,
        name: row.customerProvinceStateNameSnapshot,
      },
      city: {
        id: row.customerCityId,
        code: row.customerCityCodeSnapshot,
        name: row.customerCityNameSnapshot,
      },
      addressDetail: row.customerAddressDetail,
      fullAddress: row.customerFullAddressSnapshot,
    },
    amounts: {
      lineSubtotalAmount: decimalToFixed2(row.lineSubtotalAmount),
      agreedTotalAmount: formatSalesOrderAmountUnits(agreedUnits),
      depositDueAmount: decimalToFixed2(row.depositDueAmount),
      balanceDueAmount: decimalToFixed2(row.balanceDueAmount),
      receivedAmount: formatSalesOrderAmountUnits(receivedUnits),
      outstandingAmount: formatSalesOrderAmountUnits(agreedUnits - receivedUnits),
    },
    orderStatus: row.orderStatus,
    fulfillmentStatus: row.fulfillmentStatus,
    paymentStatus: row.paymentStatus,
    completionHold,
    remark: row.remark,
    isReplacementParts: row.isReplacementParts,
    version: row.version,
    lines: row.lines.map(line => ({
      id: line.id,
      lineNumber: line.lineNumber,
      lineType: line.lineType,
      productId: line.productId,
      productNo: line.productNoSnapshot,
      productName: line.productNameSnapshot,
      productAttributes: line.productAttributesSnapshot,
      description: line.descriptionSnapshot,
      standardUnitPriceAmount: line.standardUnitPriceAmount === null
        ? null
        : decimalToFixed2(line.standardUnitPriceAmount),
      actualUnitPriceAmount: decimalToFixed2(line.actualUnitPriceAmount),
      quantity: line.quantity,
      lineTotalAmount: decimalToFixed2(line.lineTotalAmount),
    })),
    payments: row.payments.map((payment) => {
      const voucher = row.documents.find(document => (
        document.paymentId === payment.id
        && document.documentType === 'PAYMENT_VOUCHER'
      ))
      // 代收回填收款没有凭证文件（凭证即对应的结算记录）；其余来源缺凭证属于脏数据，维持拒绝。
      if (voucher === undefined && payment.origin !== 'COD_SETTLEMENT') {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'SALES_ORDER_STATE_CHANGED',
          '收款凭证状态已变化，请刷新后重试',
        )
      }
      return {
        id: payment.id,
        paymentType: payment.paymentType,
        origin: payment.origin,
        fundPostingBatchId: payment.fundPostingBatchId,
        fundReversalBatchId: payment.fundReversalBatchId,
        foreignUnitsPerCnySnapshot: payment.foreignUnitsPerCnySnapshot?.toFixed(4) ?? null,
        exchangeRateCapturedAt: payment.exchangeRateCapturedAt?.toISOString() ?? null,
        amount: decimalToFixed2(payment.amount),
        receivedAt: payment.receivedAt.toISOString(),
        paymentMethod: payment.paymentMethod,
        remark: payment.remark,
        createdBy: mapActor(payment.createdBy),
        createdAt: payment.createdAt.toISOString(),
        voidedAt: payment.voidedAt?.toISOString() ?? null,
        voidedBy: mapActor(payment.voidedBy),
        voidReason: payment.voidReason,
        voucher: voucher === undefined ? null : mapDetailDocument(row.id, voucher),
      }
    }),
    documents: row.documents.map(document => mapDetailDocument(row.id, document)),
    statusHistory: row.statusHistory.map(history => ({
      id: history.id,
      dimension: history.dimension,
      fromStatus: history.fromStatus,
      toStatus: history.toStatus,
      reason: history.reason,
      changedBy: mapActor(history.changedBy),
      changedAt: history.changedAt.toISOString(),
    })),
    amountRevisions: row.amountRevisions.map(revision => ({
      id: revision.id,
      oldLineSubtotalAmount: decimalToFixed2(revision.oldLineSubtotalAmount),
      oldAgreedTotalAmount: decimalToFixed2(revision.oldAgreedTotalAmount),
      oldDepositDueAmount: decimalToFixed2(revision.oldDepositDueAmount),
      oldBalanceDueAmount: decimalToFixed2(revision.oldBalanceDueAmount),
      newLineSubtotalAmount: decimalToFixed2(revision.newLineSubtotalAmount),
      newAgreedTotalAmount: decimalToFixed2(revision.newAgreedTotalAmount),
      newDepositDueAmount: decimalToFixed2(revision.newDepositDueAmount),
      newBalanceDueAmount: decimalToFixed2(revision.newBalanceDueAmount),
      reason: revision.reason,
      changedBy: mapActor(revision.changedBy),
      changedAt: revision.changedAt.toISOString(),
    })),
    createdAt: row.createdAt.toISOString(),
    updatedAt: row.updatedAt.toISOString(),
  }
}

@Injectable()
export class SalesOrderQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  /**
   * 出单人选项直接读取用户主表，并保留停用账号以支持历史订单筛选。该接口只暴露
   * 展示所需的最小身份信息，不要求销售人员额外拥有用户管理权限。
   */
  async issuerOptions(): Promise<SalesOrderIssuerOptions> {
    const users = await this.prisma.user.findMany({
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
    return { items: users }
  }

  /**
   * 首页出单日历：固定 TWD 与三个有效订单状态，叠加与销售订单列表相同的
   * data scope。日期按 orderDate 自然日聚合；传入 date 时额外返回当日明细。
   *
   * 同比/环比统一按“同期”口径：当前月取 1 日到业务今天，上月与去年同月取
   * 对应日期截断；已结束月份整月对整月。去年同月与上月均沿用同一 data scope，
   * 避免个人视角与团队视角的对比基数串口径。
   */
  async calendar(
    input: SalesOrderCalendarQueryInput,
    actorUserId: string = resolveDataScopeActor(),
    now: Date = new Date(),
  ): Promise<SalesOrderCalendar> {
    const range = resolveCalendarRange(input.month)
    const selectedDate = input.date === undefined
      ? null
      : resolveCalendarDate(input.date, range)
    const scope = await this.dataScope.resolve(actorUserId)
    const baseWhere: Prisma.SalesOrderWhereInput = {
      currencyCode: 'TWD',
      orderStatus: { in: [...CALENDAR_ORDER_STATUSES] },
      ...salesOrderScopeWhere(scope, actorUserId),
    }
    const where: Prisma.SalesOrderWhereInput = {
      ...baseWhere,
      orderDate: { gte: range.start, lt: range.next },
    }
    const comparison = resolveCalendarComparison(input.month, now)
    const [groups, previousGroups, lastYearSummary, orders] = await Promise.all([
      this.prisma.salesOrder.groupBy({
        by: ['orderDate'],
        where,
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
      comparison === null
        ? Promise.resolve([])
        : this.prisma.salesOrder.groupBy({
            by: ['orderDate'],
            where: {
              ...baseWhere,
              orderDate: {
                gte: comparison.previousRange.start,
                lt: comparison.previousRange.next,
              },
            },
            _sum: { agreedTotalAmount: true },
          }),
      comparison === null
        ? Promise.resolve(null)
        : this.prisma.salesOrder.aggregate({
            where: {
              ...baseWhere,
              orderDate: {
                gte: comparison.lastYearRange.start,
                lt: comparison.lastYearRange.next,
              },
            },
            _sum: { agreedTotalAmount: true },
          }),
      selectedDate === null
        ? Promise.resolve([])
        : this.prisma.salesOrder.findMany({
            where: { ...where, orderDate: selectedDate },
            orderBy: [{ createdAt: 'desc' }, { orderNo: 'desc' }],
            select: {
              id: true,
              orderNo: true,
              issuer: {
                select: {
                  displayName: true,
                  profile: { select: { avatarUrl: true } },
                },
              },
              customerName: true,
              createdAt: true,
              agreedTotalAmount: true,
            },
          }),
    ])
    const totalAmount = groups.reduce(
      (total, group) => total.plus(group._sum.agreedTotalAmount ?? 0),
      new Prisma.Decimal(0),
    )
    const orderCount = groups.reduce((total, group) => total + group._count._all, 0)
    const days = groups
      .map(group => ({
        date: group.orderDate.toISOString().slice(0, 10),
        orderCount: group._count._all,
        salesAmount: (group._sum.agreedTotalAmount ?? new Prisma.Decimal(0)).toFixed(2),
      }))
      .sort((left, right) => left.date.localeCompare(right.date))
    // 上月数据按整月读取：环比用整月合计，「较上月同期」只累加到业务今天。
    const previousThroughDay = comparison?.previousThroughDay ?? null
    const previousSamePeriodTotal = previousGroups.reduce(
      (total, group) => (
        previousThroughDay === null || group.orderDate.getUTCDate() <= previousThroughDay
          ? total.plus(group._sum.agreedTotalAmount ?? 0)
          : total
      ),
      new Prisma.Decimal(0),
    )
    const previousTotal = previousGroups.reduce(
      (total, group) => total.plus(group._sum.agreedTotalAmount ?? 0),
      new Prisma.Decimal(0),
    )
    const lastYearTotalAmount = lastYearSummary?._sum.agreedTotalAmount ?? new Prisma.Decimal(0)

    return {
      month: input.month,
      currencyCode: 'TWD',
      summary: {
        orderCount,
        salesAmount: totalAmount.toFixed(2),
        averageOrderValue: orderCount === 0 ? '0.00' : totalAmount.div(orderCount).toFixed(2),
        salesAmountYearOverYearPercent: comparison === null
          ? null
          : percentageChange(totalAmount, lastYearTotalAmount),
        salesAmountMonthOverMonthPercent: comparison === null
          ? null
          : percentageChange(totalAmount, previousTotal),
        salesAmountPreviousMonthSamePeriodPercent: comparison === null
          ? null
          : percentageChange(totalAmount, previousSamePeriodTotal),
      },
      days,
      dayComparisons: buildCalendarDayComparisons(input.month, comparison, groups, previousGroups),
      selectedDate: input.date ?? null,
      todayComparison: buildCalendarTodayComparison(comparison, groups, previousGroups),
      orders: orders.map(order => ({
        id: order.id,
        orderNo: order.orderNo,
        issuerName: order.issuer.displayName,
        issuerAvatarUrl: order.issuer.profile?.avatarUrl ?? null,
        customerName: order.customerName,
        occurredAt: order.createdAt.toISOString(),
        amount: order.agreedTotalAmount.toFixed(2),
      })),
    }
  }

  /**
   * 标准价小计在数据库内完成乘法与求和，只把订单 ID 和最终金额带入 Node。
   *
   * 按 500 个 ID 分块，避免大筛选结果生成超长 SQL；旧实现会把过滤集的所有明细行
   * 读进内存再逐行乘加，数据量增长后列表接口的耗时和内存都会线性上升。
   */
  private async sumStandardSubtotalUnits(
    where: Prisma.SalesOrderWhereInput,
  ): Promise<bigint> {
    const orders = await this.prisma.salesOrder.findMany({
      where,
      select: { id: true },
    })
    if (orders.length === 0) {
      return 0n
    }

    let totalUnits = 0n
    for (let offset = 0; offset < orders.length; offset += 500) {
      const ids = orders
        .slice(offset, offset + 500)
        .map(row => row.id)
      const rows = await this.prisma.$queryRaw<Array<{
        total: { toFixed: (decimalPlaces: number) => string } | null
      }>>(Prisma.sql`
        SELECT COALESCE(SUM(line."quantity"::numeric * line."standard_unit_price_amount"), 0) AS "total"
        FROM "sales_order_lines" AS line
        WHERE line."removed_at" IS NULL
          AND line."standard_unit_price_amount" IS NOT NULL
          AND line."sales_order_id" IN (${Prisma.join(ids.map(id => Prisma.sql`${id}::uuid`))})
      `)
      totalUnits += parseSalesOrderAmountUnits(rows[0]?.total?.toFixed(2) ?? '0.00')
    }
    return totalUnits
  }

  async list(
    input: SalesOrderListQueryInput,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<SalesOrderPage> {
    const page = input.page ?? 1
    const pageSize = input.pageSize ?? 20
    const scope = await this.dataScope.resolve(actorUserId)
    // 「采购审核中」是采购覆盖事实的派生分桶，不是持久化状态：一次读取全量判定结果，
    // 再用主键集合参与列表过滤与停留原因装配，避免为分桶复制一套原生分页与聚合。
    // 集合规模等于“已被审核中采购占满的待采购订单”，属于瞬时窗口，保持轻量。
    const awaitingReviewByOrder = await readAwaitingPurchaseReviewSalesOrders(this.prisma)
    const usesStatusSelection = input.statusSelection !== undefined || input.view !== undefined
    if (
      usesStatusSelection
      && (input.statusSelection === undefined
        || input.view === undefined
        || input.orderStatus !== undefined
        || input.fulfillmentStatus !== undefined
        || input.purchaseHold !== undefined)
    ) {
      throw new ApiException(
        HttpStatus.UNPROCESSABLE_ENTITY,
        'VALIDATION_FAILED',
        '视图与状态选择必须同时提供，且不能与单状态参数混用',
      )
    }
    const purchaseHoldFilter: Prisma.SalesOrderWhereInput
      = input.purchaseHold === 'AWAITING_PURCHASE_REVIEW'
        ? { id: { in: [...awaitingReviewByOrder.keys()] } }
        : input.purchaseHold === 'EXCLUDE_AWAITING_PURCHASE_REVIEW'
          ? { id: { notIn: [...awaitingReviewByOrder.keys()] } }
          : {}
    const selectionWhere = input.statusSelection !== undefined && input.view !== undefined
      ? buildSalesOrderSelectionWhere(input.view, input.statusSelection, awaitingReviewByOrder)
      : null
    const where: Prisma.SalesOrderWhereInput = {
      ...buildSalesOrderBaseWhere(input),
      ...salesOrderScopeWhere(scope, actorUserId),
      ...(selectionWhere === null
        ? {
            orderStatus: input.orderStatus,
            fulfillmentStatus: input.fulfillmentStatus,
            ...purchaseHoldFilter,
          }
        : { AND: [selectionWhere] }),
    }
    const twdWhere = listCurrencyWhere(where, 'TWD')
    const myrWhere = listCurrencyWhere(where, 'MYR')
    // 支持币种固定为 TWD/MYR，因此使用固定数量聚合查询，避免随列表行数增长的 N+1 查询。
    // 标准价小计在 SQL 内按数量汇总，不再把所有明细行拉进 Node 求和。
    const [
      [total, rows, twdOrders, twdPayments, myrOrders, myrPayments],
      twdStandardSubtotalUnits,
      myrStandardSubtotalUnits,
    ] = await Promise.all([
      this.prisma.$transaction([
        this.prisma.salesOrder.count({ where }),
        this.prisma.salesOrder.findMany({
          where,
          orderBy: { orderNo: 'desc' },
          skip: (page - 1) * pageSize,
          take: pageSize,
          select: SALES_ORDER_LIST_SELECT,
        }),
        this.prisma.salesOrder.aggregate({
          where: twdWhere,
          _count: { _all: true },
          _sum: {
            agreedTotalAmount: true,
            depositDueAmount: true,
            balanceDueAmount: true,
          },
        }),
        this.prisma.salesOrderPayment.aggregate({
          where: {
            voidedAt: null,
            salesOrder: { is: twdWhere },
          },
          _sum: { amount: true },
        }),
        this.prisma.salesOrder.aggregate({
          where: myrWhere,
          _count: { _all: true },
          _sum: {
            agreedTotalAmount: true,
            depositDueAmount: true,
            balanceDueAmount: true,
          },
        }),
        this.prisma.salesOrderPayment.aggregate({
          where: {
            voidedAt: null,
            salesOrder: { is: myrWhere },
          },
          _sum: { amount: true },
        }),
      ]),
      this.sumStandardSubtotalUnits(twdWhere),
      this.sumStandardSubtotalUnits(myrWhere),
    ])
    const summariesByCurrency = [
      mapCurrencySummary('TWD', twdOrders, twdStandardSubtotalUnits, twdPayments),
      mapCurrencySummary('MYR', myrOrders, myrStandardSubtotalUnits, myrPayments),
    ].filter(summary => summary !== null)
    // 停留原因只对待对账订单有意义：一次读取当页全部待对账订单的账单覆盖情况，
    // 避免逐行查询；其它状态的订单不参与读取。
    const reconciliationStates = await readSalesOrderReconciliationCoverage(
      this.prisma,
      rows
        .filter(row => row.orderStatus === 'PENDING_RECONCILIATION')
        .map(row => row.id),
    )
    return {
      items: rows.map((row) => {
        const agreedUnits = parseSalesOrderAmountUnits(
          decimalToFixed2(row.agreedTotalAmount),
        )
        const receivedUnits = sumSalesOrderReceivedUnits(row.payments)
        return {
          id: row.id,
          orderNo: row.orderNo,
          orderDate: row.orderDate.toISOString().slice(0, 10),
          issuer: mapActor(row.issuer) as SalesOrderActor,
          currencyCode: row.currencyCode,
          customerName: row.customerName,
          customerPhone: row.customerPhone,
          customerProvinceStateName: row.customerProvinceStateNameSnapshot,
          customerCityName: row.customerCityNameSnapshot,
          customerFullAddress: row.customerFullAddressSnapshot,
          standardSubtotalAmount: formatSalesOrderAmountUnits(
            standardSubtotalUnits(row.lines),
          ),
          lineSubtotalAmount: decimalToFixed2(row.lineSubtotalAmount),
          agreedTotalAmount: formatSalesOrderAmountUnits(agreedUnits),
          depositDueAmount: decimalToFixed2(row.depositDueAmount),
          balanceDueAmount: decimalToFixed2(row.balanceDueAmount),
          receivedAmount: formatSalesOrderAmountUnits(receivedUnits),
          outstandingAmount: formatSalesOrderAmountUnits(
            agreedUnits - receivedUnits,
          ),
          remark: row.remark,
          isReplacementParts: row.isReplacementParts,
          orderStatus: row.orderStatus,
          fulfillmentStatus: row.fulfillmentStatus,
          paymentStatus: row.paymentStatus,
          completionHold: resolveSalesOrderCompletionHold(row, reconciliationStates.get(row.id)),
          purchaseHold: resolveSalesOrderPurchaseHold(
            row,
            awaitingReviewByOrder.get(row.id),
          ),
          activePurchaseOrderCount: row._count.purchaseOrders,
          paymentRecordCount: row._count.payments,
          validPaymentRecordCount: row.payments.length,
          pendingReceiptRequestCount: row._count.receiptRequests,
          statusChangeRecordCount: row._count.statusHistory,
          amountChangeRecordCount: row._count.amountRevisions,
          version: row.version,
          lineSummary: mapLineSummary(row),
          documentSummary: mapDocumentSummary(row),
          createdAt: row.createdAt.toISOString(),
          updatedAt: row.updatedAt.toISOString(),
        }
      }),
      summariesByCurrency,
      page,
      pageSize,
      total,
    }
  }

  async statusCounts(
    input: SalesOrderStatusCountsQueryInput,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<SalesOrderStatusCounts> {
    const scope = await this.dataScope.resolve(actorUserId)
    const baseWhere: Prisma.SalesOrderWhereInput = {
      ...buildSalesOrderBaseWhere(input),
      ...salesOrderScopeWhere(scope, actorUserId),
    }

    if (input.view === 'all') {
      const statuses = [
        'CONFIRMED',
        'PENDING_RECONCILIATION',
        'CANCELLED',
        'COMPLETED',
        'TERMINATED',
      ] as const
      const rows = await this.prisma.salesOrder.groupBy({
        by: ['orderStatus'] as const,
        where: { AND: [baseWhere, { orderStatus: { in: [...statuses] } }] },
        _count: { _all: true } as const,
      })
      const counts = groupedCount(rows.map(row => ({
        value: row.orderStatus,
        count: row._count._all,
      })), statuses)
      const items = statuses.map(value => ({ value, count: counts.get(value) ?? 0 }))
      return {
        view: 'all',
        items: [
          { value: 'ALL', count: items.reduce((sum, item) => sum + item.count, 0) },
          ...items,
        ],
      }
    }

    const fulfillmentStatuses = [
      'PENDING',
      'PREPARING',
      'LAND_TRANSIT',
      'WAREHOUSE_ARRIVED',
      'SEA_TRANSIT',
    ] as const
    const paymentStatuses = ['UNPAID', 'PARTIALLY_PAID'] as const
    const pendingBaseWhere: Prisma.SalesOrderWhereInput = {
      AND: [baseWhere, { orderStatus: 'CONFIRMED' }],
    }
    const { fulfillmentRows, paymentRows, allCount, awaitingPurchaseReviewCount }
      = await this.prisma.$transaction(
        async (transaction) => {
          const fulfillmentRows = await transaction.salesOrder.groupBy({
            by: ['fulfillmentStatus'],
            where: pendingBaseWhere,
            _count: { _all: true },
          })
          const paymentRows = await transaction.salesOrder.groupBy({
            by: ['paymentStatus'],
            where: pendingBaseWhere,
            _count: { _all: true },
          })
          const allCount = await transaction.salesOrder.count({
            where: {
              AND: [
                pendingBaseWhere,
                { OR: [
                  { fulfillmentStatus: { in: [...fulfillmentStatuses] } },
                  { paymentStatus: { in: [...paymentStatuses] } },
                ] },
              ],
            },
          })
          // 「采购审核中」从待采购计数中扣除，两个分类互斥；覆盖判定与列表共用同一份
          // 只读查询，保证角标与列表条数始终一致。
          const awaitingOrders = await readAwaitingPurchaseReviewSalesOrders(transaction)
          const awaitingPurchaseReviewCount = awaitingOrders.size === 0
            ? 0
            : await transaction.salesOrder.count({
                where: {
                  AND: [
                    pendingBaseWhere,
                    {
                      fulfillmentStatus: 'PENDING',
                      id: { in: [...awaitingOrders.keys()] },
                    },
                  ],
                },
              })
          return { fulfillmentRows, paymentRows, allCount, awaitingPurchaseReviewCount }
        },
        { isolationLevel: Prisma.TransactionIsolationLevel.RepeatableRead },
      )
    const fulfillmentCounts = groupedCount(
      fulfillmentRows.map(row => ({
        value: row.fulfillmentStatus,
        count: row._count._all,
      })),
      fulfillmentStatuses,
    )
    const paymentCounts = groupedCount(
      paymentRows.map(row => ({
        value: row.paymentStatus,
        count: row._count._all,
      })),
      paymentStatuses,
    )

    return {
      view: 'pending',
      items: [
        { value: 'ALL', count: allCount },
        {
          value: 'PENDING',
          // 待采购只保留真正还能发起采购的订单，审核中订单单独成桶。
          count: Math.max(
            0,
            (fulfillmentCounts.get('PENDING') ?? 0) - awaitingPurchaseReviewCount,
          ),
        },
        { value: 'AWAITING_PURCHASE_REVIEW', count: awaitingPurchaseReviewCount },
        ...fulfillmentStatuses
          .filter(value => value !== 'PENDING')
          .map(value => ({
            value,
            count: fulfillmentCounts.get(value) ?? 0,
          })),
        {
          value: 'WAITING_PAYMENT',
          count: paymentStatuses.reduce(
            (sum, value) => sum + (paymentCounts.get(value) ?? 0),
            0,
          ),
        },
      ],
    }
  }

  async productOptions(
    input: SalesOrderProductOptionsQueryInput,
  ): Promise<SalesOrderProductOptionsPage> {
    if (
      input.unclassified === true
      && (input.categoryName !== undefined || input.productHeadName !== undefined)
    ) {
      throw new ApiException(
        422,
        'VALIDATION_FAILED',
        '请求参数校验失败',
        { categoryName: ['未分类筛选不能与分类/产品头筛选同时使用'] },
      )
    }
    const page = input.page ?? 1
    const pageSize = input.pageSize ?? 20
    const keywordSearch = buildKeywordSearch(input.keyword)
    const facetWhere: Prisma.ProductWhereInput = {
      status: 'ACTIVE',
      supplierValue: input.supplierValue,
    }
    const where: Prisma.ProductWhereInput = {
      ...facetWhere,
      ...(input.categoryName === undefined
        ? {}
        : { category: { is: { name: input.categoryName } } }),
      ...(input.productHeadName === undefined
        ? {}
        : { productHead: { is: { name: input.productHeadName } } }),
      ...(input.unclassified === true ? { categoryId: null } : {}),
      ...(keywordSearch.isEmpty
        ? {}
        : {
            OR: keywordSearch.variants.flatMap(variant => [
              { productNo: keywordContains(variant) },
              { name: keywordContains(variant) },
            ]),
          }),
    }
    const [total, rows, facets] = await Promise.all([
      this.prisma.product.count({ where }),
      this.prisma.product.findMany({
        where,
        orderBy: [
          { category: { sortOrder: 'asc' } },
          { category: { name: 'asc' } },
          { productHead: { sortOrder: 'asc' } },
          { productHead: { name: 'asc' } },
          { sortOrder: 'asc' },
          { name: 'asc' },
          { id: 'asc' },
        ],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: {
          id: true,
          productNo: true,
          name: true,
          category: { select: { name: true } },
          productHead: { select: { name: true } },
          supplierValue: true,
          attributes: true,
          twdSalePriceAmount: true,
          myrSalePriceAmount: true,
          // 最多读取两张即可判断主图唯一性；不加载附图、视频或私有存储字段。
          media: {
            where: {
              kind: 'IMAGE',
              isPrimary: true,
              detachedAt: null,
              mediaAsset: { is: { status: 'READY' } },
            },
            orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
            take: 2,
            select: { id: true },
          },
        },
      }),
      readProductOptionCategoryFacets(this.prisma, {
        supplierValue: input.supplierValue,
        productWhere: facetWhere,
      }),
    ])
    const items = rows.map(row => mapSalesOrderProductOption(
      row,
      input.currencyCode,
      (productId, productMediaId) => (
        `/api/sales-orders/product-options/${productId}/main-image/${productMediaId}/content?currencyCode=${input.currencyCode}`
      ),
    ))
    return {
      items,
      page,
      pageSize,
      total,
      categories: facets.categories,
      unclassifiedCount: facets.unclassifiedCount,
    }
  }

  async getById(
    salesOrderId: string,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<SalesOrderDetail> {
    const scope = await this.dataScope.resolve(actorUserId)
    const row = await this.prisma.salesOrder.findFirst({
      where: { id: salesOrderId, ...salesOrderScopeWhere(scope, actorUserId) },
      include: SALES_ORDER_DETAIL_INCLUDE,
    })
    if (row === null) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'SALES_ORDER_NOT_FOUND',
        '销售订单不存在',
      )
    }
    // 非待对账订单不读取覆盖情况（读取器对空入参直接返回空 Map）。
    const reconciliationStates = await readSalesOrderReconciliationCoverage(
      this.prisma,
      row.orderStatus === 'PENDING_RECONCILIATION' ? [salesOrderId] : [],
    )
    return mapSalesOrderDetail(
      row,
      resolveSalesOrderCompletionHold(row, reconciliationStates.get(salesOrderId)),
    )
  }
}

interface CalendarRange {
  readonly start: Date
  readonly next: Date
}

interface CalendarComparison {
  /** 上月整月范围：既服务「同期」汇总，也服务任意选中日的单日对比（含 1 号取上月最后一天）。 */
  readonly previousRange: CalendarRange
  readonly lastYearRange: CalendarRange
  readonly todayDate: string | null
  readonly previousMonthDate: string | null
  /** 当前月按业务今天截断求和；已结束月份为 null，表示整月。 */
  readonly previousThroughDay: number | null
}

interface CalendarAmountGroup {
  readonly orderDate: Date
  readonly _sum: { readonly agreedTotalAmount: Prisma.Decimal | null }
}

interface CalendarDayGroup extends CalendarAmountGroup {
  readonly _count: { readonly _all: number }
}

function calendarRange(year: number, monthNumber: number): CalendarRange {
  return {
    start: new Date(Date.UTC(year, monthNumber - 1, 1)),
    next: new Date(Date.UTC(year, monthNumber, 1)),
  }
}

function shiftCalendarMonth(
  year: number,
  monthNumber: number,
  offset: number,
): { readonly year: number, readonly month: number } {
  const shifted = new Date(Date.UTC(year, monthNumber - 1 + offset, 1))
  return { year: shifted.getUTCFullYear(), month: shifted.getUTCMonth() + 1 }
}

function calendarDaysInMonth(year: number, monthNumber: number): number {
  return new Date(Date.UTC(year, monthNumber, 0)).getUTCDate()
}

function calendarMonthKey(year: number, monthNumber: number): string {
  return `${String(year).padStart(4, '0')}-${String(monthNumber).padStart(2, '0')}`
}

function calendarDayKey(year: number, monthNumber: number, day: number): string {
  return `${calendarMonthKey(year, monthNumber)}-${String(day).padStart(2, '0')}`
}

/**
 * 对比基期统一读取上月整月：汇总口径仍在求和时按业务今天截断，单日对比
 * 则需要上月任意一天（含 1 号的前一日）。未来月没有可解释的对比基数，
 * 直接返回 null，避免 0 对整月出现 -100%。
 */
function resolveCalendarComparison(month: string, now: Date): CalendarComparison | null {
  const [year, monthNumber] = month.split('-').map(Number)
  const today = resolveBusinessDateParts(now)
  const currentMonth = calendarMonthKey(today.year, today.month)
  if (month > currentMonth) {
    return null
  }
  const isCurrentMonth = month === currentMonth
  const previous = shiftCalendarMonth(year, monthNumber, -1)
  const lastYear = shiftCalendarMonth(year, monthNumber, -12)
  // 同比始终对比去年同月整月，不按今天截断。
  const lastYearRange = calendarRange(lastYear.year, lastYear.month)
  const hasPreviousSameDay = today.day <= calendarDaysInMonth(previous.year, previous.month)
  return {
    previousRange: calendarRange(previous.year, previous.month),
    lastYearRange,
    todayDate: isCurrentMonth ? calendarDayKey(today.year, today.month, today.day) : null,
    previousMonthDate: isCurrentMonth && hasPreviousSameDay
      ? calendarDayKey(previous.year, previous.month, today.day)
      : null,
    previousThroughDay: isCurrentMonth ? today.day : null,
  }
}

function percentageChange(current: Prisma.Decimal, base: Prisma.Decimal): string | null {
  // 销售金额与单量都应为非负；基期为 0 时不提供比率，避免除零或无限大。
  if (!base.greaterThan(0)) {
    return null
  }
  const value = current
    .minus(base)
    .div(base)
    .times(100)
    .toDecimalPlaces(2, Prisma.Decimal.ROUND_HALF_UP)
  return value.isZero() ? '0.00' : value.toFixed(2)
}

function buildCalendarTodayComparison(
  comparison: CalendarComparison | null,
  currentGroups: readonly CalendarDayGroup[],
  previousGroups: readonly CalendarAmountGroup[],
): SalesOrderCalendarTodayComparison | null {
  if (comparison === null || comparison.todayDate === null) {
    return null
  }
  const todayAmount = currentGroups.find(group => (
    group.orderDate.toISOString().slice(0, 10) === comparison.todayDate
  ))?._sum.agreedTotalAmount ?? new Prisma.Decimal(0)
  if (comparison.previousMonthDate === null) {
    return {
      date: comparison.todayDate,
      previousMonthDate: null,
      salesAmountMonthOverMonthPercent: null,
    }
  }
  const previousAmount = previousGroups.find(group => (
    group.orderDate.toISOString().slice(0, 10) === comparison.previousMonthDate
  ))?._sum.agreedTotalAmount ?? new Prisma.Decimal(0)
  return {
    date: comparison.todayDate,
    previousMonthDate: comparison.previousMonthDate,
    salesAmountMonthOverMonthPercent: percentageChange(todayAmount, previousAmount),
  }
}

/**
 * 每个可对比的日期生成一条「前一日 + 上月同日」记录：当前月只到业务今天，
 * 已结束月份覆盖整月，未来月份为空。上月不存在同日（如 3 月 31 日）时
 * 同日对比为 null；基期为 0 时百分比为 null。
 */
function buildCalendarDayComparisons(
  month: string,
  comparison: CalendarComparison | null,
  currentGroups: readonly CalendarDayGroup[],
  previousGroups: readonly CalendarAmountGroup[],
): SalesOrderCalendarDayComparison[] {
  if (comparison === null) {
    return []
  }
  const [year, monthNumber] = month.split('-').map(Number)
  const previous = shiftCalendarMonth(year, monthNumber, -1)
  const lastDay = calendarDaysInMonth(year, monthNumber)
  const previousMonthDays = calendarDaysInMonth(previous.year, previous.month)
  const throughDay = comparison.todayDate === null
    ? lastDay
    : Math.min(Number(comparison.todayDate.slice(8, 10)), lastDay)
  const currentByDate = new Map(currentGroups.map(group => [
    group.orderDate.toISOString().slice(0, 10),
    group._sum.agreedTotalAmount ?? new Prisma.Decimal(0),
  ] as const))
  const previousByDate = new Map(previousGroups.map(group => [
    group.orderDate.toISOString().slice(0, 10),
    group._sum.agreedTotalAmount ?? new Prisma.Decimal(0),
  ] as const))
  const zero = new Prisma.Decimal(0)
  const comparisons: SalesOrderCalendarDayComparison[] = []
  for (let day = 1; day <= throughDay; day++) {
    const date = calendarDayKey(year, monthNumber, day)
    const currentAmount = currentByDate.get(date) ?? zero
    // 1 号的前一日落在上个月最后一天，其余日期都在本月。
    const previousDayDate = day === 1
      ? calendarDayKey(previous.year, previous.month, previousMonthDays)
      : calendarDayKey(year, monthNumber, day - 1)
    const previousDayAmount = day === 1
      ? previousByDate.get(previousDayDate)
      : currentByDate.get(previousDayDate)
    const previousMonthSameDayDate = day <= previousMonthDays
      ? calendarDayKey(previous.year, previous.month, day)
      : null
    const previousMonthSameDayAmount = previousMonthSameDayDate === null
      ? undefined
      : previousByDate.get(previousMonthSameDayDate)
    comparisons.push({
      date,
      previousDayDate,
      salesAmountDayOverDayPercent: percentageChange(currentAmount, previousDayAmount ?? zero),
      previousMonthSameDayDate,
      salesAmountPreviousMonthSameDayPercent: previousMonthSameDayDate === null
        ? null
        : percentageChange(currentAmount, previousMonthSameDayAmount ?? zero),
    })
  }
  return comparisons
}

function resolveCalendarRange(month: string): CalendarRange {
  const match = month.match(/^(\d{4})-(0[1-9]|1[0-2])$/u)
  const year = match === null ? Number.NaN : Number(match[1])
  const monthNumber = match === null ? Number.NaN : Number(match[2])
  if (!Number.isInteger(year) || year < 2000 || year > 2100 || !Number.isInteger(monthNumber)) {
    throw new ApiException(
      HttpStatus.UNPROCESSABLE_ENTITY,
      'VALIDATION_FAILED',
      'month 必须为 YYYY-MM',
    )
  }
  return calendarRange(year, monthNumber)
}

function resolveCalendarDate(value: string, range: CalendarRange): Date {
  const match = value.match(/^(\d{4})-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$/u)
  if (match === null) {
    throw new ApiException(
      HttpStatus.UNPROCESSABLE_ENTITY,
      'VALIDATION_FAILED',
      'date 必须属于所查询月份',
    )
  }
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  const parsed = new Date(Date.UTC(year, month - 1, day))
  if (
    parsed.getUTCFullYear() !== year
    || parsed.getUTCMonth() + 1 !== month
    || parsed.getUTCDate() !== day
    || parsed < range.start
    || parsed >= range.next
  ) {
    throw new ApiException(
      HttpStatus.UNPROCESSABLE_ENTITY,
      'VALIDATION_FAILED',
      'date 必须属于所查询月份',
    )
  }
  return parsed
}
