import { Prisma } from '../../generated/prisma/client'
import type { StoredDictionaryValueResolution } from '../dictionaries/dictionary-lookup.service'
import { purchaseOrderSupplierFromSources } from '../purchase-orders/purchase-order-query.service'
import {
  formatPurchaseOrderAmountUnits,
  parsePurchaseOrderAmountUnits,
  sumPurchaseOrderPaidUnits,
} from '../purchase-orders/domain/purchase-order-decimal'
import {
  formatSalesOrderAmountUnits,
  parseSalesOrderAmountUnits,
  sumSalesOrderAmounts,
  sumSalesOrderReceivedUnits,
} from '../sales-orders/domain/sales-order-decimal'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from '../sales-orders/receipts/sales-receipt-status'
import { resolveSlhBillReconciliationStatus } from '../slh-bills/slh-bill-reconciliation'
import { serializeSlhBillLine, serializeStoredFindings, slhBillLineLinkInclude } from '../slh-bills/slh-bill.serializer'
import type { SlhBillReconciliationStatusDto } from '../slh-bills/slh-bill.dto'
import type {
  SlhBillLineMatchSourceDto, SlhReconciliationBatchDetailDto, SlhReconciliationBatchListItemDto,
  SlhReconciliationBatchMemberDto, SlhReconciliationIssueKindDto, SlhReconciliationIssueStatusDto,
  SlhReconciliationTransferRecordDto,
} from './slh-reconciliation-batch.dto'
import { SlhReconciliationBatchStatusDto, SlhReconciliationSettlementOriginDto } from './slh-reconciliation-batch.dto'

const iso = (value: Date): string => value.toISOString()
const isoDate = (value: Date): string => value.toISOString().slice(0, 10)

/**
 * 批次头与账单摘要。账单三态仍由明细行派生（与账单列表共用同一个派生函数），
 * 批次自己只提供「成员数 / 已核对成员数」两个计数。
 */
const batchHeaderInclude = {
  bill: {
    select: {
      id: true, slhBillNo: true, billName: true, periodStart: true, periodEnd: true, lineCount: true,
      _count: { select: { lines: { where: { reconciledAt: { not: null } } } } },
    },
  },
  createdBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
  completedBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
  members: { select: { reconciledAt: true } },
} satisfies Prisma.SlhReconciliationBatchInclude

export const slhReconciliationBatchListInclude = batchHeaderInclude

/** 详情多取成员行本身与账单导入快照的 findings（成员为空时两者分别是空数组）。 */
export const slhReconciliationBatchDetailInclude = {
  ...batchHeaderInclude,
  bill: { select: { ...batchHeaderInclude.bill.select, importFindings: true } },
  members: {
    // 账单行号顺序：与批次完成时的成员遍历同序（见 service 的完成查询），
    // 保证「详情第一行」与「费用归属那一行」是同一行，展示顺序也与账单原表一致。
    orderBy: [{ line: { lineNumber: 'asc' } }, { id: 'asc' }],
    include: {
      line: { include: { charges: { orderBy: { id: 'asc' } }, ...slhBillLineLinkInclude } },
      matchedLoadingItem: {
        select: {
          version: true,
          lineNumber: true, warehouseReceiptReference: true, oceanShippingMarkText: true, goodsName: true,
          packageCount: true, packageUnit: true, grossWeightKg: true, lengthCm: true, widthCm: true, heightCm: true,
          volumeCai: true, chargeableVolumeCai: true, reportedVolumeCai: true, codAmountTwd: true,
          recipientName: true, recipientPhone: true, recipientAddress: true, remark: true,
          containerBatch: { select: { containerBatchName: true } },
          // 来源链路与匹配器的合格判定同一条：装柜行 → 货件 → 采购订单 → 销售订单。
          // 只取对账页要展示的列，采购/销售的金额聚合口径不在这里重复实现。
          shipment: {
            select: {
              id: true,
              shipmentNo: true,
              purchaseOrder: {
                select: {
                  id: true, orderNo: true, orderStatus: true, purchaseTotalAmount: true,
                  depositDueAmount: true, balanceDueAmount: true,
                  fulfillmentStatus: true, paymentStatus: true, shippingMarkText: true,
                  supplierValue: true, customSupplierName: true,
                  // 实际已付款沿用采购域的累加口径，需要未作废的付款记录。
                  payments: { select: { amount: true, voidedAt: true } },
                  // 采购人是采购列表那一列的同源字段。
                  createdBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
                  salesOrder: {
                    select: {
                      id: true, orderNo: true, orderStatus: true,
                      version: true,
                      currencyCode: true, customerName: true, customerPhone: true,
                      customerFullAddressSnapshot: true,
                      agreedTotalAmount: true, depositDueAmount: true, balanceDueAmount: true,
                      fulfillmentStatus: true, paymentStatus: true,
                      lines: {
                        where: { removedAt: null },
                        orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
                        select: { id: true, lineNumber: true, productNameSnapshot: true, quantity: true, actualUnitPriceAmount: true, lineTotalAmount: true },
                      },
                      // 实际已收款沿用销售域的累加口径，需要未作废的收款记录。
                      payments: { select: { amount: true, voidedAt: true } },
                      // 在途表外收款只用于提示：三步状态合计，不计入实际已收款。
                      receiptRequests: {
                        where: { status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } },
                        select: { amount: true },
                      },
                      issuer: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
                    },
                  },
                },
              },
              ownershipCurrent: {
                select: {
                  ownerType: true,
                  ownerSalesOrder: {
                    select: {
                      id: true, orderNo: true, orderStatus: true,
                      version: true,
                      currencyCode: true, customerName: true, customerPhone: true,
                      customerFullAddressSnapshot: true,
                      agreedTotalAmount: true, depositDueAmount: true, balanceDueAmount: true,
                      fulfillmentStatus: true, paymentStatus: true,
                      issuerUserId: true,
                      lines: {
                        where: { removedAt: null },
                        orderBy: [{ lineNumber: 'asc' }, { id: 'asc' }],
                        select: { id: true, lineNumber: true, productNameSnapshot: true, quantity: true, actualUnitPriceAmount: true, lineTotalAmount: true },
                      },
                      payments: { select: { amount: true, voidedAt: true } },
                      // 调货行的核对对象是乙：在途表外收款与已收/待收同源。
                      receiptRequests: {
                        where: { status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } },
                        select: { amount: true },
                      },
                      issuer: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
                    },
                  },
                },
              },
            },
          },
        },
      },
      reconciledBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
      fundPostedBy: { select: { displayName: true } },
      issues: {
        where: { status: 'OPEN' },
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: 1,
        select: {
          id: true, kind: true, status: true, description: true, createdAt: true,
          createdBy: { select: { displayName: true } },
        },
      },
      settlements: {
        where: { status: 'ACTIVE' },
        take: 1,
        select: { origin: true },
      },
    },
  },
} satisfies Prisma.SlhReconciliationBatchInclude

type BatchHeaderRow = Prisma.SlhReconciliationBatchGetPayload<{ include: typeof batchHeaderInclude }>
export type SlhReconciliationBatchDetailRow = Prisma.SlhReconciliationBatchGetPayload<{ include: typeof slhReconciliationBatchDetailInclude }>
type BatchMemberRow = SlhReconciliationBatchDetailRow['members'][number]

function batchStatus(completedAt: Date | null): SlhReconciliationBatchStatusDto {
  return completedAt === null ? SlhReconciliationBatchStatusDto.IN_PROGRESS : SlhReconciliationBatchStatusDto.COMPLETED
}

function serializeBatchHeader(row: BatchHeaderRow): SlhReconciliationBatchListItemDto {
  return {
    id: row.id,
    batchNo: row.batchNo,
    status: batchStatus(row.completedAt),
    bill: {
      id: row.bill.id,
      slhBillNo: row.bill.slhBillNo,
      billName: row.bill.billName,
      periodStart: isoDate(row.bill.periodStart),
      periodEnd: isoDate(row.bill.periodEnd),
      reconciliationStatus: resolveSlhBillReconciliationStatus({
        lineCount: row.bill.lineCount,
        reconciledLineCount: row.bill._count.lines,
      }) as SlhBillReconciliationStatusDto,
      lineCount: row.bill.lineCount,
      reconciledLineCount: row.bill._count.lines,
    },
    memberCount: row.members.length,
    reconciledMemberCount: row.members.filter(member => member.reconciledAt !== null).length,
    createdByDisplayName: row.createdBy.displayName,
    createdByAvatarUrl: row.createdBy.profile?.avatarUrl ?? null,
    createdAt: iso(row.createdAt),
    completedAt: row.completedAt === null ? null : iso(row.completedAt),
    completedByDisplayName: row.completedBy?.displayName ?? null,
    completedByAvatarUrl: row.completedBy?.profile?.avatarUrl ?? null,
  }
}

/** 销售产品行摘要：页内修正金额时逐行展示与调整，金额保持两位小数。 */
function serializeSalesLines(
  lines: readonly {
    readonly id: string
    readonly lineNumber: number
    readonly productNameSnapshot: string
    readonly quantity: number
    readonly actualUnitPriceAmount: Prisma.Decimal
    readonly lineTotalAmount: Prisma.Decimal
  }[],
): { readonly id: string, readonly lineNumber: number, readonly productName: string, readonly quantity: number, readonly unitPriceAmount: string, readonly lineTotalAmount: string }[] {
  return lines.map(line => ({
    id: line.id,
    lineNumber: line.lineNumber,
    productName: line.productNameSnapshot,
    quantity: line.quantity,
    unitPriceAmount: line.actualUnitPriceAmount.toFixed(2),
    lineTotalAmount: line.lineTotalAmount.toFixed(2),
  }))
}

/**
 * 成员行：账单行全部字段 + 本批次匹配依据 + 柜次侧可比字段 + 来源摘要 + 核对留痕。
 *
 * `supplierResolutions` 由查询服务先经 DictionaryLookupService 解析（同一字典码与采购域共用），
 * 序列化本身保持纯函数：字典解析结果没命中时按采购域的同一兜底显示原值。
 */
function serializeBatchMember(
  row: BatchMemberRow,
  supplierResolutions: ReadonlyMap<string, StoredDictionaryValueResolution>,
  transferRecord: SlhReconciliationTransferRecordDto | null,
  batchCompletedAt: Date | null,
): SlhReconciliationBatchMemberDto {
  const item = row.matchedLoadingItem
  const purchaseOrderRow = item.shipment?.purchaseOrder ?? null
  const salesOrderRow = purchaseOrderRow?.salesOrder ?? null
  const currentSalesOrderRow = item.shipment?.ownershipCurrent?.ownerSalesOrder ?? null
  return {
    ...serializeSlhBillLine(
      row.line,
      // 与账单明细页同一口径：已核对且（提前入账或随本批次完成入账）。
      row.reconciledAt !== null && (row.fundPostedAt !== null || batchCompletedAt !== null),
    ),
    id: row.id,
    lineId: row.lineId,
    matchSource: row.matchSource as SlhBillLineMatchSourceDto,
    matchedLoadingItemId: row.matchedLoadingItemId,
    matchedContainerBatchName: item.containerBatch.containerBatchName,
    matchedLoadingItemLineNumber: item.lineNumber,
    // 两侧金额同口径落字符串：空值一律 null（本行不涉及），零保留 0.00。
    matchedLoadingItem: {
      version: item.version,
      warehouseReceiptReference: item.warehouseReceiptReference,
      oceanShippingMarkText: item.oceanShippingMarkText,
      goodsName: item.goodsName,
      packageCount: item.packageCount,
      packageUnit: item.packageUnit,
      grossWeightKg: item.grossWeightKg?.toFixed(2) ?? null,
      lengthCm: item.lengthCm?.toFixed(0) ?? null,
      widthCm: item.widthCm?.toFixed(0) ?? null,
      heightCm: item.heightCm?.toFixed(0) ?? null,
      volumeCai: item.volumeCai?.toFixed(2) ?? null,
      chargeableVolumeCai: item.chargeableVolumeCai?.toNumber() ?? null,
      reportedVolumeCai: item.reportedVolumeCai?.toFixed(2) ?? null,
      codAmountTwd: item.codAmountTwd?.toFixed(2) ?? null,
      recipientName: item.recipientName,
      recipientPhone: item.recipientPhone,
      recipientAddress: item.recipientAddress,
      remark: item.remark,
      shipmentNo: item.shipment?.shipmentNo ?? null,
    },
    purchaseOrder: purchaseOrderRow === null ? null : {
      id: purchaseOrderRow.id,
      orderNo: purchaseOrderRow.orderNo,
      orderStatus: purchaseOrderRow.orderStatus,
      // 采购金额与采购域同口径：两位小数人民币。
      purchaseTotalAmount: purchaseOrderRow.purchaseTotalAmount.toFixed(2),
      depositDueAmount: purchaseOrderRow.depositDueAmount.toFixed(2),
      balanceDueAmount: purchaseOrderRow.balanceDueAmount.toFixed(2),
      // 实际已付款/未付款沿用采购域口径：未作废付款累加，未付＝采购金额 − 已付。
      paidAmount: formatPurchaseOrderAmountUnits(sumPurchaseOrderPaidUnits(purchaseOrderRow.payments)),
      outstandingAmount: formatPurchaseOrderAmountUnits(
        parsePurchaseOrderAmountUnits(purchaseOrderRow.purchaseTotalAmount.toFixed(2))
        - sumPurchaseOrderPaidUnits(purchaseOrderRow.payments),
      ),
      fulfillmentStatus: purchaseOrderRow.fulfillmentStatus,
      paymentStatus: purchaseOrderRow.paymentStatus,
      shippingMarkText: purchaseOrderRow.shippingMarkText,
      supplier: purchaseOrderSupplierFromSources(
        purchaseOrderRow,
        supplierResolutions.get(purchaseOrderRow.id),
      ),
      creatorDisplayName: purchaseOrderRow.createdBy.displayName,
      creatorAvatarUrl: purchaseOrderRow.createdBy.profile?.avatarUrl ?? null,
    },
    salesOrder: salesOrderRow === null ? null : {
      id: salesOrderRow.id,
      orderNo: salesOrderRow.orderNo,
      version: salesOrderRow.version,
      orderStatus: salesOrderRow.orderStatus,
      currencyCode: salesOrderRow.currencyCode,
      customerName: salesOrderRow.customerName,
      customerPhone: salesOrderRow.customerPhone,
      customerFullAddress: salesOrderRow.customerFullAddressSnapshot,
      // 销售金额与销售域同口径：四位小数订单币种金额。
      agreedTotalAmount: salesOrderRow.agreedTotalAmount.toFixed(2),
      depositDueAmount: salesOrderRow.depositDueAmount.toFixed(2),
      balanceDueAmount: salesOrderRow.balanceDueAmount.toFixed(2),
      // 实际已收款/待收款沿用销售域的同一处口径：未作废收款累加，待收＝约定总额 − 已收。
      receivedAmount: formatSalesOrderAmountUnits(sumSalesOrderReceivedUnits(salesOrderRow.payments)),
      outstandingAmount: formatSalesOrderAmountUnits(
        parseSalesOrderAmountUnits(salesOrderRow.agreedTotalAmount.toFixed(2))
        - sumSalesOrderReceivedUnits(salesOrderRow.payments),
      ),
      // 在途表外收款只做提示：三步状态合计，不进入实际已收/待收。
      inFlightReceiptAmount: sumSalesOrderAmounts(salesOrderRow.receiptRequests.map(request => request.amount.toFixed(2))),
      inFlightReceiptCount: salesOrderRow.receiptRequests.length,
      fulfillmentStatus: salesOrderRow.fulfillmentStatus,
      paymentStatus: salesOrderRow.paymentStatus,
      issuerDisplayName: salesOrderRow.issuer.displayName,
      issuerAvatarUrl: salesOrderRow.issuer.profile?.avatarUrl ?? null,
      lines: serializeSalesLines(salesOrderRow.lines),
    },
    currentSalesOrder: currentSalesOrderRow === null ? null : {
      id: currentSalesOrderRow.id,
      orderNo: currentSalesOrderRow.orderNo,
      version: currentSalesOrderRow.version,
      orderStatus: currentSalesOrderRow.orderStatus,
      currencyCode: currentSalesOrderRow.currencyCode,
      customerName: currentSalesOrderRow.customerName,
      customerPhone: currentSalesOrderRow.customerPhone,
      customerFullAddress: currentSalesOrderRow.customerFullAddressSnapshot,
      agreedTotalAmount: currentSalesOrderRow.agreedTotalAmount.toFixed(2),
      depositDueAmount: currentSalesOrderRow.depositDueAmount.toFixed(2),
      balanceDueAmount: currentSalesOrderRow.balanceDueAmount.toFixed(2),
      receivedAmount: formatSalesOrderAmountUnits(sumSalesOrderReceivedUnits(currentSalesOrderRow.payments)),
      outstandingAmount: formatSalesOrderAmountUnits(
        parseSalesOrderAmountUnits(currentSalesOrderRow.agreedTotalAmount.toFixed(2))
        - sumSalesOrderReceivedUnits(currentSalesOrderRow.payments),
      ),
      inFlightReceiptAmount: sumSalesOrderAmounts(currentSalesOrderRow.receiptRequests.map(request => request.amount.toFixed(2))),
      inFlightReceiptCount: currentSalesOrderRow.receiptRequests.length,
      fulfillmentStatus: currentSalesOrderRow.fulfillmentStatus,
      paymentStatus: currentSalesOrderRow.paymentStatus,
      issuerDisplayName: currentSalesOrderRow.issuer.displayName,
      issuerAvatarUrl: currentSalesOrderRow.issuer.profile?.avatarUrl ?? null,
      lines: serializeSalesLines(currentSalesOrderRow.lines),
    },
    transferRecord,
    reconciledAt: row.reconciledAt === null ? null : iso(row.reconciledAt),
    reconciledByDisplayName: row.reconciledBy?.displayName ?? null,
    reconciledByAvatarUrl: row.reconciledBy?.profile?.avatarUrl ?? null,
    settlementOrigin: row.reconciledAt === null
      ? null
      : (row.settlements[0]?.origin as SlhReconciliationSettlementOriginDto | undefined) ?? null,
    fundPostedAt: row.fundPostedAt === null ? null : iso(row.fundPostedAt),
    fundPostedByDisplayName: row.fundPostedBy?.displayName ?? null,
    issue: row.issues[0] === undefined
      ? null
      : {
          id: row.issues[0].id,
          kind: row.issues[0].kind as SlhReconciliationIssueKindDto,
          status: row.issues[0].status as SlhReconciliationIssueStatusDto,
          description: row.issues[0].description,
          createdByDisplayName: row.issues[0].createdBy.displayName,
          createdAt: iso(row.issues[0].createdAt),
        },
  }
}

export function serializeSlhReconciliationBatchListItem(row: BatchHeaderRow): SlhReconciliationBatchListItemDto {
  return serializeBatchHeader(row)
}

export function serializeSlhReconciliationBatchDetail(
  row: SlhReconciliationBatchDetailRow,
  supplierResolutions: ReadonlyMap<string, StoredDictionaryValueResolution> = new Map(),
  transferRecords: ReadonlyMap<string, SlhReconciliationTransferRecordDto> = new Map(),
): SlhReconciliationBatchDetailDto {
  return {
    ...serializeBatchHeader(row),
    findings: serializeStoredFindings(row.bill.importFindings),
    heldMemberCount: row.members.filter(member => member.reconciledAt === null && member.issues.length > 0).length,
    postedMemberCount: row.members.filter(member => member.fundPostedAt !== null).length,
    members: row.members.map(member => serializeBatchMember(
      member,
      supplierResolutions,
      transferRecords.get(member.id) ?? null,
      row.completedAt,
    )),
  }
}

/** 成员行里出现的采购订单及其供应商原值：查询服务据此一次解析字典标签。 */
export function collectMemberPurchaseOrderSuppliers(
  row: SlhReconciliationBatchDetailRow,
): readonly { readonly id: string, readonly supplierValue: string | null, readonly customSupplierName: string | null }[] {
  return row.members.flatMap((member) => {
    const purchaseOrder = member.matchedLoadingItem.shipment?.purchaseOrder
    return purchaseOrder === undefined || purchaseOrder === null
      ? []
      : [{
          id: purchaseOrder.id,
          supplierValue: purchaseOrder.supplierValue,
          customSupplierName: purchaseOrder.customSupplierName,
        }]
  })
}

/**
 * 参与匹配的账单明细行：只取匹配与展示需要的列，不加载费用明细。
 * 匹配算法（slh-bill-line-matching）与「静默算可核对行数」共用这一份选择。
 */
export interface SlhReconciliationMatchLineSource {
  id: string
  lineNumber: number
  sourceRowNumber: number
  loadingDate: Date
  containerBatchNameText: string | null
  shippingMarkText: string | null
  warehouseReceiptReference: string | null
  goodsName: string
  recipientName: string | null
}

export const slhReconciliationMatchLineSelect = {
  id: true, lineNumber: true, sourceRowNumber: true, loadingDate: true, containerBatchNameText: true,
  shippingMarkText: true, warehouseReceiptReference: true, goodsName: true, recipientName: true,
} satisfies Prisma.SlhBillLineSelect
