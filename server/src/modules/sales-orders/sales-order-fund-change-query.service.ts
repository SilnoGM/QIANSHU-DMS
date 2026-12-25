import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { DataScopeService, dataScopeFallback, resolveDataScopeActor } from '../access-control/data-scope.service'
import {
  FUND_SOURCE_LINK_KINDS,
} from '../fund-accounts/application/fund-source-snapshot'
import { readAllocationSnapshot } from '../slh-reconciliation-batches/slh-reconciliation-allocation.logic'
import { loadSettlementAllocationPartyIssuers } from '../slh-reconciliation-batches/slh-reconciliation-settlement-party-issuer'
import type {
  SalesOrderFundChangeEntryDto,
  SalesOrderFundChangeItemDto,
  SalesOrderFundChangeListQueryDto,
  SalesOrderFundChangePageDto,
  SalesOrderFundChangeSourceDetailDto,
  SalesOrderFundChangeSourceDto,
  SalesOrderFundChangeSourceLinkDto,
} from './dto/sales-order-fund-change.dto'
import {
  buildOriginTransferReferences,
  buildSharedPurchaseReferences,
  mergeSalesOrderFundChangeLinks,
  resolveSalesOrderFundChangeAccountSummary,
  resolveSalesOrderFundChangeAmount,
  sumSalesOrderFundChangeTotals,
  type OriginTransferSource,
  type SalesOrderFundChangeAccountSummary,
  type SalesOrderFundChangeAmountSummary,
  type SalesOrderFundChangeCategory,
  type SalesOrderFundChangeEntryOwner,
  type SalesOrderFundChangeLink,
  type SalesOrderFundChangeSourceRole,
  type SharedPurchasePaymentSource,
} from './sales-order-fund-change.logic'
import { salesOrderScopeWhere } from './sales-order-access'

const SLH_SOURCE_CODES = [
  'SLH_BILL_FINANCE_SETTLEMENT',
  'SLH_BILL_FINANCE_SETTLEMENT_COMPANY',
  'SLH_BILL_FINANCE_SETTLEMENT_COMPANY_FEE',
] as const
const PACKAGING_SOURCE_CODE = 'PACKAGING_COST'
const SLH_FEE_POSTING_TYPE = 'FULL_FLOW_PAYMENT_FEE'
const COD_PAYMENT_ORIGINS = new Set(['COD_SETTLEMENT', 'SEA_EXPRESS_COD_SETTLEMENT'])

const FUND_CHANGE_BATCH_SELECT = {
  id: true,
  batchNo: true,
  businessNo: true,
  summary: true,
  businessOccurredAt: true,
  postedAt: true,
  reversalOfBatchId: true,
  reversalReason: true,
  entries: {
    select: {
      id: true,
      lineNo: true,
      accountTarget: true,
      direction: true,
      amount: true,
      account: {
        select: {
          ownerType: true,
          userId: true,
          user: {
            select: {
              displayName: true,
              profile: { select: { avatarUrl: true } },
            },
          },
        },
      },
    },
    orderBy: { lineNo: 'asc' as const },
  },
  sourceSnapshot: {
    select: {
      headline: true,
      subjectName: true,
      actionLabel: true,
      documentNo: true,
      linkKind: true,
      linkId: true,
      detail: true,
    },
  },
} satisfies Prisma.FundPostingBatchSelect

type FundChangeBatchRow = Prisma.FundPostingBatchGetPayload<{
  select: typeof FUND_CHANGE_BATCH_SELECT
}>

interface MappedFundChangeBatch {
  readonly link: SalesOrderFundChangeLink
  readonly batch: FundChangeBatchRow
  readonly owners: readonly SalesOrderFundChangeEntryOwner[]
  readonly amount: SalesOrderFundChangeAmountSummary
  readonly accountSummary: SalesOrderFundChangeAccountSummary
  readonly visibleEntries: readonly SalesOrderFundChangeEntryDto[]
  readonly reversalStatus: 'NONE' | 'REVERSED' | 'REVERSAL'
  readonly reversalReason: string | null
}

function readStringArray(value: Prisma.JsonValue): string[] {
  if (!Array.isArray(value)) {
    return []
  }
  return value.filter((item): item is string => typeof item === 'string' && item.length > 0)
}

function readFundMetadata(metadata: Prisma.JsonValue): {
  readonly target: string | null
  readonly orderNo: string | null
} {
  if (typeof metadata !== 'object' || metadata === null || Array.isArray(metadata)) {
    return { target: null, orderNo: null }
  }
  const record = metadata as Record<string, unknown>
  return {
    target: typeof record['allocationTarget'] === 'string' ? record['allocationTarget'] : null,
    orderNo: typeof record['allocationOrderNo'] === 'string' ? record['allocationOrderNo'] : null,
  }
}

function readSourceDetails(detail: Prisma.JsonValue): SalesOrderFundChangeSourceDetailDto[] {
  if (!Array.isArray(detail)) {
    return []
  }
  const items: SalesOrderFundChangeSourceDetailDto[] = []
  for (const item of detail) {
    if (typeof item !== 'object' || item === null || Array.isArray(item)) {
      continue
    }
    const record = item as Record<string, unknown>
    if (typeof record['label'] === 'string' && typeof record['value'] === 'string') {
      items.push({ label: record['label'], value: record['value'] })
    }
    if (items.length >= 20) {
      break
    }
  }
  return items
}

function readSourceLink(kind: string | null, id: string | null): SalesOrderFundChangeSourceLinkDto | null {
  if (kind === null || id === null || id === '') {
    return null
  }
  if (!(FUND_SOURCE_LINK_KINDS as readonly string[]).includes(kind)) {
    return null
  }
  return { kind, id }
}

function mapSource(row: FundChangeBatchRow['sourceSnapshot']): SalesOrderFundChangeSourceDto | null {
  if (row === null) {
    return null
  }
  return {
    headline: row.headline,
    subjectName: row.subjectName,
    actionLabel: row.actionLabel,
    documentNo: row.documentNo,
    link: readSourceLink(row.linkKind, row.linkId),
    details: readSourceDetails(row.detail),
  }
}

function storageDirectionLabel(direction: string): string {
  return direction === 'RELEASE'
    ? '寄仓成本退还'
    : direction === 'CLAIM' ? '寄仓成本转入' : '寄仓成本冲正'
}

function sourceRoleFromTarget(target: string | null): SalesOrderFundChangeSourceRole {
  return target === 'CURRENT_ORDER' || target === 'ORIGIN_ORDER' || target === 'COMPANY'
    ? target
    : 'GENERAL'
}

/**
 * 结单核算「资金账户变更」页签的只读聚合。
 *
 * 默认列表按资金批次聚合业务资金流水；账户分录只返回本单出单人与公司账户。
 * 业务净额包含全部账户分录，个人净额只统计本单出单人 USER 分录；
 * 备货采购整单付款与原单转出参考不进入任何净额。
 */
@Injectable()
export class SalesOrderFundChangeQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
    private readonly access: AccessControlService,
  ) {}

  async get(
    salesOrderId: string,
    query: SalesOrderFundChangeListQueryDto,
    actorUserId: string = resolveDataScopeActor(),
  ): Promise<SalesOrderFundChangePageDto> {
    const [scope, permissions] = await Promise.all([
      this.dataScope.resolve(actorUserId),
      this.access.getPermissionCodes(actorUserId),
    ])
    const order = await this.prisma.salesOrder.findFirst({
      where: { id: salesOrderId, ...salesOrderScopeWhere(scope, actorUserId) },
      select: { id: true, orderNo: true, issuerUserId: true },
    })
    if (order === null) {
      throw new ApiException(HttpStatus.NOT_FOUND, 'SALES_ORDER_NOT_FOUND', '销售订单不存在')
    }

    const canPurchase = permissions.includes('purchase-orders:read')
    const canPackaging = permissions.includes('packaging-costs:read')
    const canStorage = permissions.includes('shipment-storage:read')
    const canInvoice = permissions.includes('invoice-requests:read')
    const canManageInvoices = permissions.includes('invoice-requests:read-all')
      || permissions.includes('data-scope:all')
    const hiddenCategories: SalesOrderFundChangeCategory[] = []
    if (!canPurchase) hiddenCategories.push('PURCHASE')
    if (!canPackaging) hiddenCategories.push('PACKAGING')
    if (!canStorage) hiddenCategories.push('STORAGE')
    if (!canInvoice) hiddenCategories.push('INVOICE_COST')

    const candidates: Parameters<typeof mergeSalesOrderFundChangeLinks>[0][number][] = []
    const sharedPurchasePayments: SharedPurchasePaymentSource[] = []

    const payments = await this.prisma.salesOrderPayment.findMany({
      where: { salesOrderId },
      select: {
        origin: true,
        fundPostingBatchId: true,
        fundReversalBatchId: true,
      },
    })
    for (const payment of payments) {
      const codBackfill = COD_PAYMENT_ORIGINS.has(payment.origin)
      if (payment.fundPostingBatchId !== null) {
        candidates.push({
          batchId: payment.fundPostingBatchId,
          category: 'RECEIPT',
          sourceRole: 'GENERAL',
          // COD 回填的批次来自结算；这里只补一条注解，类别由结算批次优先覆盖。
          note: codBackfill ? '含代收回填' : null,
        })
      }
      if (payment.fundReversalBatchId !== null) {
        candidates.push({
          batchId: payment.fundReversalBatchId,
          category: 'RECEIPT',
          sourceRole: 'GENERAL',
          note: '收款冲正',
        })
      }
    }

    if (canPurchase) {
      const salesLinkedPayments = await this.prisma.purchaseOrderPayment.findMany({
        where: { purchaseOrder: { is: { salesOrderId, purchaseType: 'SALES_LINKED' } } },
        select: {
          id: true,
          amount: true,
          paidAt: true,
          paymentType: true,
          voidedAt: true,
          fundPostingBatchId: true,
          fundReversalBatchId: true,
        },
      })
      for (const payment of salesLinkedPayments) {
        if (payment.fundPostingBatchId !== null) {
          candidates.push({
            batchId: payment.fundPostingBatchId,
            category: 'PURCHASE',
            sourceRole: 'GENERAL',
            note: payment.voidedAt === null ? null : '采购付款已作废',
          })
        }
        if (payment.fundReversalBatchId !== null) {
          candidates.push({
            batchId: payment.fundReversalBatchId,
            category: 'PURCHASE',
            sourceRole: 'GENERAL',
            note: '采购付款冲正',
          })
        }
      }

      const stockParts = await this.prisma.purchaseOrderPart.findMany({
        where: {
          status: 'ACTIVE',
          ownershipCurrent: {
            is: {
              ownerType: 'SALES_ORDER',
              ownerSalesOrderId: salesOrderId,
              state: 'ACTIVE',
            },
          },
          purchaseOrder: {
            is: {
              orderStatus: { not: 'CANCELLED' },
              purchaseType: 'STOCK',
            },
          },
        },
        select: { purchaseOrderId: true },
      })
      const stockOrderIds = [...new Set(stockParts.map(part => part.purchaseOrderId))]
      if (stockOrderIds.length > 0) {
        const stockPayments = await this.prisma.purchaseOrderPayment.findMany({
          where: { purchaseOrderId: { in: stockOrderIds }, voidedAt: null },
          select: {
            amount: true,
            paidAt: true,
            paymentType: true,
            voidedAt: true,
            purchaseOrder: { select: { orderNo: true } },
          },
        })
        for (const payment of stockPayments) {
          sharedPurchasePayments.push({
            purchaseOrderNo: payment.purchaseOrder.orderNo,
            amount: payment.amount.toFixed(2),
            paidAt: payment.paidAt.toISOString(),
            paymentType: payment.paymentType,
            voidedAt: payment.voidedAt?.toISOString() ?? null,
          })
        }
      }
    }

    if (canPackaging) {
      const packagingRows = await this.prisma.packagingCostRequest.findMany({
        where: { salesOrderId, status: 'PAID' },
        select: { id: true, shipmentNo: true, packagingTypeName: true },
      })
      const packagingIds = packagingRows.map(row => row.id)
      if (packagingIds.length > 0) {
        const packagingBatches = await this.prisma.fundPostingBatch.findMany({
          where: {
            businessSourceCodeSnapshot: PACKAGING_SOURCE_CODE,
            businessId: { in: packagingIds },
          },
          select: { id: true, businessId: true },
        })
        const packagingById = new Map(packagingRows.map(row => [row.id, row]))
        for (const batch of packagingBatches) {
          const packaging = packagingById.get(batch.businessId)
          candidates.push({
            batchId: batch.id,
            category: 'PACKAGING',
            sourceRole: 'GENERAL',
            note: packaging === undefined
              ? null
              : `${packaging.shipmentNo} · ${packaging.packagingTypeName}`,
          })
        }
      }
    }

    if (canStorage) {
      const storageRecords = await this.prisma.shipmentStorageRecord.findMany({
        where: {
          OR: [
            { originSalesOrderId: salesOrderId },
            { claimedSalesOrderId: salesOrderId },
          ],
        },
        select: { id: true, shipmentNoSnapshot: true },
      })
      const storageIds = storageRecords.map(record => record.id)
      if (storageIds.length > 0) {
        const storageEvents = await this.prisma.shipmentCostEvent.findMany({
          where: { storageRecordId: { in: storageIds } },
          select: {
            id: true,
            storageRecordId: true,
            direction: true,
            fundPostingBatchIds: true,
          },
        })
        const recordById = new Map(storageRecords.map(record => [record.id, record]))
        for (const event of storageEvents) {
          const record = recordById.get(event.storageRecordId)
          const note = `${storageDirectionLabel(event.direction)}${
            record?.shipmentNoSnapshot === null || record?.shipmentNoSnapshot === undefined
              ? ''
              : ` · ${record.shipmentNoSnapshot}`
          }`
          for (const batchId of readStringArray(event.fundPostingBatchIds)) {
            candidates.push({
              batchId,
              category: 'STORAGE',
              sourceRole: 'GENERAL',
              note,
            })
          }
        }
      }
    }

    if (canInvoice) {
      const invoices = await this.prisma.invoiceRequest.findMany({
        where: {
          salesOrderId,
          status: 'SETTLED',
          fundPostingBatchId: { not: null },
          ...(canManageInvoices ? {} : { createdById: actorUserId }),
        },
        select: { fundPostingBatchId: true },
      })
      for (const invoice of invoices) {
        if (invoice.fundPostingBatchId === null) {
          continue
        }
        candidates.push({
          batchId: invoice.fundPostingBatchId,
          category: 'INVOICE_COST',
          sourceRole: 'CURRENT_ORDER',
          note: null,
        })
      }
    }

    const ownSettlements = await this.prisma.slhReconciliationSettlement.findMany({
      where: { salesOrderId },
      select: { id: true, status: true, allocationSnapshot: true },
    })
    const ownSettlementIds = ownSettlements.map(settlement => settlement.id)
    const slhBatchWhere: Prisma.FundPostingBatchWhereInput = {
      businessSourceCodeSnapshot: { in: [...SLH_SOURCE_CODES] },
      OR: [
        ...(ownSettlementIds.length === 0
          ? []
          : [{ businessId: { in: ownSettlementIds } }]),
        {
          businessId: order.id,
          postingTypeCodeSnapshot: SLH_FEE_POSTING_TYPE,
        },
        {
          metadata: {
            path: ['allocationOrderNo'],
            equals: order.orderNo,
          },
        },
      ],
    }
    const slhBatches = await this.prisma.fundPostingBatch.findMany({
      where: slhBatchWhere,
      select: {
        id: true,
        businessId: true,
        postingTypeCodeSnapshot: true,
        metadata: true,
      },
    })
    for (const batch of slhBatches) {
      const metadata = readFundMetadata(batch.metadata)
      const inOwnSettlement = ownSettlementIds.includes(batch.businessId)
      const ownFee = batch.businessId === order.id
        && batch.postingTypeCodeSnapshot === SLH_FEE_POSTING_TYPE
      if (metadata.target === 'ORIGIN_ORDER') {
        // 本单作为原单的批次：账户是本单出单人，进入主列表；
        // 本单结算里转给其他运营的原单部分只进参考区，不展示其账户。
        if (metadata.orderNo === order.orderNo) {
          candidates.push({
            batchId: batch.id,
            category: 'SLH_SETTLEMENT',
            sourceRole: 'ORIGIN_ORDER',
            note: '原单分摊',
          })
        }
        continue
      }
      if (!inOwnSettlement && !ownFee) {
        continue
      }
      candidates.push({
        batchId: batch.id,
        category: 'SLH_SETTLEMENT',
        sourceRole: sourceRoleFromTarget(metadata.target),
        note: metadata.target === 'COMPANY' ? '公司承担' : null,
      })
    }

    const [slhSeaSettlements, youjiSeaSettlements] = await Promise.all([
      this.prisma.slhSeaExpressSettlement.findMany({
        where: { salesOrderId },
        select: { id: true, status: true, postingBatchIds: true },
      }),
      this.prisma.youjiSeaExpressSettlement.findMany({
        where: { salesOrderId },
        select: { id: true, status: true, postingBatchIds: true },
      }),
    ])
    for (const settlement of [...slhSeaSettlements, ...youjiSeaSettlements]) {
      for (const batchId of readStringArray(settlement.postingBatchIds)) {
        candidates.push({
          batchId,
          category: 'SEA_EXPRESS',
          sourceRole: 'CURRENT_ORDER',
          note: settlement.status === 'REVERSED' ? '海快结算已冲正' : '海快结算',
        })
      }
    }

    let links = mergeSalesOrderFundChangeLinks(candidates)
    const reversalRows = links.length === 0
      ? []
      : await this.prisma.fundPostingBatch.findMany({
          where: { reversalOfBatchId: { in: links.map(link => link.batchId) } },
          select: { id: true, reversalOfBatchId: true, reversalReason: true },
        })
    const linkByBatchId = new Map(links.map(link => [link.batchId, link]))
    const reversalCandidates = reversalRows.flatMap((row) => {
      const original = row.reversalOfBatchId === null
        ? undefined
        : linkByBatchId.get(row.reversalOfBatchId)
      return original === undefined
        ? []
        : [{
            batchId: row.id,
            category: original.category,
            sourceRole: original.sourceRole,
            note: '冲正记录',
          }]
    })
    links = mergeSalesOrderFundChangeLinks([...links, ...reversalCandidates])
    const finalLinkByBatchId = new Map(links.map(link => [link.batchId, link]))
    const reversalReasonByOriginalId = new Map(
      reversalRows.flatMap(row => row.reversalOfBatchId === null
        ? []
        : [[row.reversalOfBatchId, row.reversalReason] as const]),
    )

    const batches = links.length === 0
      ? []
      : await this.prisma.fundPostingBatch.findMany({
          where: { id: { in: links.map(link => link.batchId) } },
          select: FUND_CHANGE_BATCH_SELECT,
          orderBy: [{ postedAt: 'desc' }, { id: 'desc' }],
        })
    const reversalIdSet = new Set(reversalRows.map(row => row.id))
    const reversedIdSet = new Set(reversalRows.flatMap(row => (
      row.reversalOfBatchId === null ? [] : [row.reversalOfBatchId]
    )))
    const mappedBatches: MappedFundChangeBatch[] = []
    for (const batch of batches) {
      const link = finalLinkByBatchId.get(batch.id)
      if (link === undefined) {
        continue
      }
      const owners = batch.entries.map(entry => ({
        direction: entry.direction,
        amount: entry.amount.toFixed(2),
        accountTarget: entry.accountTarget,
        accountUserId: entry.account.userId,
      }))
      const amount = resolveSalesOrderFundChangeAmount(owners)
      const reversalStatus = batch.reversalOfBatchId !== null || reversalIdSet.has(batch.id)
        ? 'REVERSAL'
        : reversedIdSet.has(batch.id) ? 'REVERSED' : 'NONE'
      mappedBatches.push({
        link,
        batch,
        owners,
        amount,
        accountSummary: resolveSalesOrderFundChangeAccountSummary(owners, order.issuerUserId),
        visibleEntries: batch.entries
          .filter(entry => (
            entry.accountTarget === 'COMPANY'
            || entry.account.userId === order.issuerUserId
          ))
          .map(entry => ({
            entryId: entry.id,
            lineNo: entry.lineNo,
            accountTarget: entry.accountTarget,
            accountDisplayName: entry.accountTarget === 'COMPANY'
              ? '公司账户'
              : entry.account.user?.displayName ?? '未知用户',
            accountAvatarUrl: entry.accountTarget === 'COMPANY'
              ? null
              : entry.account.user?.profile?.avatarUrl ?? null,
            direction: entry.direction,
            amount: entry.amount.toFixed(2),
          })),
        reversalStatus,
        reversalReason: reversalStatus === 'REVERSAL'
          ? batch.reversalReason
          : reversalStatus === 'REVERSED'
            ? reversalReasonByOriginalId.get(batch.id) ?? null
            : null,
      })
    }

    const categoryCounts: Record<SalesOrderFundChangeCategory, number> = {
      RECEIPT: 0,
      PURCHASE: 0,
      PACKAGING: 0,
      STORAGE: 0,
      SLH_SETTLEMENT: 0,
      SEA_EXPRESS: 0,
      INVOICE_COST: 0,
      OTHER: 0,
    }
    for (const mapped of mappedBatches) {
      categoryCounts[mapped.link.category] += 1
    }

    const category = query.category ?? 'ALL'
    const direction = query.direction ?? 'ALL'
    const filtered = mappedBatches.filter(mapped => (
      (category === 'ALL' || mapped.link.category === category)
      && (direction === 'ALL' || mapped.amount.direction === direction)
    ))
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const items = filtered
      .slice((page - 1) * pageSize, page * pageSize)
      .map(mapped => this.mapItem(mapped))

    const activeOwnSettlements = ownSettlements.filter(settlement => settlement.status === 'ACTIVE')
    const partyIssuers = await loadSettlementAllocationPartyIssuers(
      this.prisma,
      activeOwnSettlements.map(settlement => settlement.allocationSnapshot),
    )
    const originParties: OriginTransferSource[] = []
    for (const settlement of activeOwnSettlements) {
      const allocation = readAllocationSnapshot(settlement.allocationSnapshot)
      for (const party of allocation?.parties ?? []) {
        if (party.target !== 'ORIGIN_ORDER' || party.settlementAmountCny === null) {
          continue
        }
        originParties.push({
          issuerDisplayName: party.salesOrderId === null
            ? null
            : partyIssuers.get(party.salesOrderId)?.displayName ?? null,
          settlementAmountCny: party.settlementAmountCny,
        })
      }
    }

    return {
      items,
      page,
      pageSize,
      total: filtered.length,
      totals: sumSalesOrderFundChangeTotals(
        filtered.map(mapped => ({ entries: mapped.owners })),
        order.issuerUserId,
      ),
      categoryCounts,
      hiddenCategories,
      references: {
        sharedPurchases: canPurchase
          ? buildSharedPurchaseReferences(sharedPurchasePayments)
          : [],
        originTransfers: buildOriginTransferReferences(originParties),
      },
    }
  }

  private mapItem(mapped: MappedFundChangeBatch): SalesOrderFundChangeItemDto {
    return {
      batchId: mapped.batch.id,
      batchNo: mapped.batch.batchNo,
      category: mapped.link.category,
      sourceRole: mapped.link.sourceRole,
      summary: mapped.batch.summary,
      businessNo: mapped.batch.businessNo,
      postedAt: mapped.batch.postedAt.toISOString(),
      businessOccurredAt: mapped.batch.businessOccurredAt.toISOString(),
      signedAmountCny: mapped.amount.signedAmountCny,
      direction: mapped.amount.direction,
      accountSummary: mapped.accountSummary,
      reversalStatus: mapped.reversalStatus,
      reversalReason: mapped.reversalReason,
      source: mapSource(mapped.batch.sourceSnapshot),
      entries: mapped.visibleEntries,
      note: mapped.link.note,
    }
  }
}
