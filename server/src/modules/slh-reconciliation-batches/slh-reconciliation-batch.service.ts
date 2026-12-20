import { createHash } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import {
  SLH_BILL_COMPANY_ALLOCATION_POSTING_TYPE,
  SLH_BILL_COMPANY_FEE_ALLOCATION_POSTING_TYPE,
  SLH_BILL_FINANCE_SETTLEMENT_COMPANY_CONSUMER,
  SLH_BILL_FINANCE_SETTLEMENT_COMPANY_FEE_CONSUMER,
  SLH_BILL_FINANCE_SETTLEMENT_COMPANY_FEE_SOURCE,
  SLH_BILL_FINANCE_SETTLEMENT_COMPANY_SOURCE,
  SLH_BILL_FINANCE_SETTLEMENT_FEE_CONSUMER,
  SLH_BILL_FINANCE_SETTLEMENT_RECONCILE_CONSUMER,
  SLH_BILL_FINANCE_SETTLEMENT_SOURCE,
  SLH_BILL_SETTLEMENT_FEE_POSTING_TYPE,
  SLH_BILL_SETTLEMENT_POSTING_TYPE,
} from '../fund-accounts/application/fund-bill-settlement'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import type { FundBusinessTransactionContext, PostBusinessEventInput } from '../fund-accounts/application/fund-posting.contract'
import { truncateFundSourceText, type FundSourceDescriptor } from '../fund-accounts/application/fund-source-snapshot'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import { formatNotificationDateTime } from '../notifications/notification-display-labels'
import {
  deriveSalesOrderPaymentStatus,
  formatSalesOrderAmountUnits,
  sumSalesOrderReceivedUnits,
} from '../sales-orders/domain/sales-order-decimal'
import { assertSalesOrderCompletionReopen } from '../sales-orders/domain/sales-order-state-machine'
import { SALES_RECEIPT_IN_FLIGHT_STATUSES } from '../sales-orders/receipts/sales-receipt-status'
import { SalesOrderAutomaticStateService } from '../sales-orders/sales-order-automatic-state.service'
import { slhBillUuid } from '../slh-bills/slh-bill.normalizer'
import { mapSlhReconciliationBatchError, slhReconciliationBatchFailure } from './slh-reconciliation-batch.errors'
import { matchBillUnreconciledLines } from './slh-reconciliation-batch.matcher'
import { slhReconciliationBatchUuid } from './slh-reconciliation-batch.normalizer'
import {
  compareSettlementAmounts, isSameSettlement,
  PAYMENT_FEE_RATE, SETTLEMENT_BILL_AMOUNT_CURRENCY, SETTLEMENT_CURRENCY, SETTLEMENT_SYSTEM_RATE_CURRENCY,
  resolveSettlementAmounts,
} from './slh-reconciliation-settlement.logic'
import {
  buildSlhSettlementAllocation,
  canonicalAllocationJson,
  readAllocationSnapshot,
  SlhAllocationError,
  type SlhAllocationResult,
} from './slh-reconciliation-allocation.logic'
import { SlhReconciliationBatchQueryService } from './slh-reconciliation-batch-query.service'
import { SlhReconciliationIssueService } from './slh-reconciliation-issue.service'
import { SlhReconciliationPostGroupStatusDto, SlhReconciliationPostSkipReasonDto, SlhReconciliationSettlementRateSourceDto } from './slh-reconciliation-batch.dto'
import { loadSettlementAllocationPartyIssuers, withSettlementAllocationPartyIssuers } from './slh-reconciliation-settlement-party-issuer'
import type {
  SlhReconciliationBatchCompleteDto, SlhReconciliationBatchCreateDto, SlhReconciliationBatchDetailDto,
  SlhReconciliationPostGroupDto, SlhReconciliationPostReconciledRequestDto, SlhReconciliationPostReconciledResultDto,
  SlhReconciliationSettlementAllocationDto,
  SlhReconciliationSettlementCreateDto, SlhReconciliationSettlementDto,
} from './slh-reconciliation-batch.dto'

const PERMISSION = 'slh-bills:reconcile'
/** 批次编号域与消费方：规则由管理员在编号管理页配置，迁移不预置规则。 */
const BATCH_RULE = 'SLH_RECON_BATCH_NO'
const BATCH_CONSUMER = 'SLH_RECON_BATCH.CREATE'
/** 创建语义指纹的格式标记：改口径时必须同时改版本号，避免新旧请求被当成同一个意图。 */
const CREATE_PAYLOAD_FORMAT = 'slh-reconciliation-batch.create.v1'
/** 结算语义指纹的格式标记：口径（含金额与汇率）变化时必须递增。 */
const SETTLEMENT_PAYLOAD_FORMAT = 'slh-reconciliation-settlement.create.v2'
/** 完成批次入账的摘要：结算与金流费用是两个独立动作、两条资金流水。 */
const COMPLETION_SETTLEMENT_SUMMARY = '顺联航账单对账结算'
const COMPLETION_FEE_SUMMARY = '顺联航账单全流程金流费用'
/** 代收回填收款的收款方式：受控字典值，数据库形状约束锁定同一值。 */
const COD_SETTLEMENT_PAYMENT_METHOD = 'BILL_COD_SETTLEMENT'
/** 代收回填收款的固定备注。 */
const COD_SETTLEMENT_PAYMENT_REMARK = 'COD代收货款顺联航账单结算'

/** 完成/部分入账共用的批次读取形状：成员、有效结算与当前销售归属。 */
const completionBatchSelect = {
  id: true, batchNo: true, completedAt: true,
  bill: { select: { slhBillNo: true } },
  members: {
    // 成员按账单行号排序：同一事务写入的成员行 created_at 完全相同，只用主键兜底
    // 会让「费用归属哪一行」随随机 uuid 漂移；账单行号是用户可见的稳定顺序。
    orderBy: [{ line: { lineNumber: 'asc' } }, { id: 'asc' }],
    select: {
      id: true, lineId: true, reconciledAt: true, fundPostedAt: true,
      line: {
        select: {
          lineNumber: true, shippingMarkText: true, codAmountTwd: true, correctionOfLineId: true, correctionReason: true,
          // 提前入账要判断「已入账代收冲正」：这类组必须走完成批次并显式确认作废收款。
          correctionOf: {
            select: {
              reconciliationSettlements: {
                where: { status: 'ACTIVE' },
                orderBy: { createdAt: 'desc' },
                take: 1,
                select: { codBackfillPolicy: true, batchLine: { select: { fundPostedAt: true, batch: { select: { completedAt: true } } } } },
              },
            },
          },
        },
      },
      matchedLoadingItem: {
        select: {
          shipment: {
            select: {
              ownershipCurrent: { select: { ownerType: true, ownerSalesOrderId: true } },
            },
          },
        },
      },
      settlements: {
        where: { status: 'ACTIVE' },
        orderBy: { createdAt: 'asc' },
        select: {
          id: true, salesOrderId: true, settlementAmountCny: true, paymentFeeAmountCny: true,
          codAmountTwd: true, createdAt: true,
          rateSource: true, foreignUnitsPerCny: true,
          codBackfillPolicy: true,
          // 来源说明需要结算行上已冻结的账单/柜次/唛头，避免回查账单表。
          slhBillNo: true, containerBatchNo: true, shipmentNo: true,
          salesOrderNo: true, purchaseOrderNo: true, shippingMarkText: true,
          allocationSnapshot: true,
        },
      },
    },
  },
} satisfies Prisma.SlhReconciliationBatchSelect

type CompletionBatchRow = Prisma.SlhReconciliationBatchGetPayload<{ select: typeof completionBatchSelect }>
type CompletionMemberRow = CompletionBatchRow['members'][number]
type CompletionSettlementEntry = { readonly member: CompletionMemberRow, readonly settlement: CompletionMemberRow['settlements'][number] }

/**
 * 顺联航来源说明的公共部分：结算行已冻结账单号、柜次、货件与唛头，
 * 客户名取本次分摊目标销售单的当前名称。只服务展示，不参与幂等指纹。
 */
function slhSourceDescriptor(input: {
  readonly headline: string
  readonly customerName: string | null
  readonly slhBillNo: string
  readonly containerBatchNo: string
  readonly shipmentNo: string | null
  readonly salesOrderNo: string
  readonly purchaseOrderNo: string
  readonly shippingMarkText: string | null
  readonly linkId: string
  readonly extra: readonly { readonly label: string, readonly value: string }[]
}): FundSourceDescriptor {
  return {
    headline: `${input.headline} · ${input.slhBillNo}`,
    ...(input.customerName === null ? {} : { subject: input.customerName }),
    action: input.headline,
    ...(input.customerName === null ? {} : { customerName: input.customerName }),
    documentNo: input.slhBillNo,
    link: { kind: 'SLH_RECONCILIATION', id: input.linkId },
    detail: [
      ...input.extra,
      { label: '柜次', value: input.containerBatchNo },
      { label: '销售单', value: input.salesOrderNo },
      { label: '采购单', value: input.purchaseOrderNo },
      ...(input.shipmentNo === null ? [] : [{ label: '货件', value: input.shipmentNo }]),
      ...(input.shippingMarkText === null
        ? []
        : [{ label: '唛头', value: truncateFundSourceText(input.shippingMarkText) }]),
    ],
  }
}

export interface SlhReconciliationBatchCommandContext { actorUserId: string, requestId: string }

/**
 * 完成批次逐行入账所需的最小事实：成员行 + 该行当前有效（ACTIVE）的结算记录。
 * 同一成员行的历史记录已被取代，不作为入账依据。
 */
interface CompletedBatchMemberRecord {
  readonly id: string
  readonly lineId: string
  readonly reconciledAt: Date | null
  readonly line: {
    readonly lineNumber: number
    readonly codAmountTwd: Prisma.Decimal | null
    readonly correctionOfLineId: string | null
    readonly correctionReason: string | null
    readonly correctionOf: {
      readonly reconciliationSettlements: readonly {
        readonly codBackfillPolicy: 'BACKFILL' | 'NO_BACKFILL'
        readonly batchLine: { readonly fundPostedAt: Date | null, readonly batch: { readonly completedAt: Date | null } }
      }[]
    } | null
  }
  readonly settlements: readonly {
    readonly id: string
    readonly salesOrderId: string
    readonly settlementAmountCny: Prisma.Decimal | null
    readonly paymentFeeAmountCny: Prisma.Decimal | null
    readonly codAmountTwd: Prisma.Decimal | null
    readonly codBackfillPolicy: 'BACKFILL' | 'NO_BACKFILL'
    readonly createdAt: Date
    readonly rateSource: string
    readonly foreignUnitsPerCny: Prisma.Decimal
    /** 来源说明所需的冻结快照：账单号、柜次、货件与唛头。 */
    readonly slhBillNo: string
    readonly containerBatchNo: string
    readonly shipmentNo: string | null
    readonly salesOrderNo: string
    readonly purchaseOrderNo: string
    readonly shippingMarkText: string | null
    readonly allocationSnapshot: Prisma.JsonValue
  }[]
}

/** 完成事务里成员与它当前有效结算的配对：回填、入账与超收退回都以它为最小单位。 */
type ReconciledMemberSettlement = {
  readonly member: CompletedBatchMemberRecord
  readonly settlement: CompletedBatchMemberRecord['settlements'][number]
}

interface PostGroupEvaluation {
  readonly salesOrderId: string | null
  readonly salesOrderNo: string | null
  readonly members: readonly CompletionMemberRow[]
  readonly memberIds: readonly string[]
  readonly memberCount: number
  readonly shippingMarkTexts: readonly string[]
  readonly settlementAmountCny: string
  readonly status: SlhReconciliationPostGroupStatusDto
  readonly reason: SlhReconciliationPostSkipReasonDto | null
}

function currentOrderIdOf(member: CompletionMemberRow): string | null {
  const current = member.matchedLoadingItem.shipment?.ownershipCurrent
  return current?.ownerType === 'SALES_ORDER' ? current.ownerSalesOrderId : null
}

/** 入账分组以有效结算冻结的销售订单为准；未核对行才回落到当前归属。 */
function postingOrderIdOf(member: CompletionMemberRow): string | null {
  return member.settlements[0]?.salesOrderId ?? currentOrderIdOf(member)
}

/**
 * 批量锁定销售订单行后再推进状态：自动状态服务本身不做加锁，调用方必须持有订单行锁，
 * 否则与收款审核/批次完成并发时会各自基于旧快照推进。锁序与既有约定一致（按 id 升序）。
 */
async function lockSalesOrdersForAdvance(
  tx: Prisma.TransactionClient,
  orderIds: readonly string[],
): Promise<string[]> {
  const unique = [...new Set(orderIds)].sort()
  if (unique.length === 0) {
    return unique
  }
  await tx.$queryRaw(Prisma.sql`
    SELECT "id" FROM "sales_orders"
    WHERE "id" IN (${Prisma.join(unique.map(orderId => Prisma.sql`${orderId}::uuid`))})
    ORDER BY "id" FOR UPDATE
  `)
  return unique
}

function evaluatePostGroup(
  salesOrderId: string | null,
  members: readonly CompletionMemberRow[],
  orderById: ReadonlyMap<string, { readonly orderNo: string, readonly currencyCode: string, readonly orderStatus: string }>,
  heldMemberIds: ReadonlySet<string>,
): PostGroupEvaluation {
  const memberIds = members.map(member => member.id)
  const shippingMarkTexts = [...new Set(members
    .map(member => member.line.shippingMarkText?.trim() ?? '')
    .filter(mark => mark !== ''))]
  const settlementAmountCny = members
    .flatMap(member => member.settlements)
    .reduce((sum, settlement) => sum.add(settlement.settlementAmountCny ?? 0), new Prisma.Decimal(0))
    .toFixed(2)
  const base = {
    salesOrderId,
    salesOrderNo: salesOrderId === null ? null : orderById.get(salesOrderId)?.orderNo ?? null,
    members,
    memberIds,
    memberCount: members.length,
    shippingMarkTexts,
    settlementAmountCny,
  }
  const skip = (reason: SlhReconciliationPostSkipReasonDto): PostGroupEvaluation => ({
    ...base,
    status: SlhReconciliationPostGroupStatusDto.SKIPPED,
    reason,
  })
  if (members.some(member => member.fundPostedAt !== null)) {
    return skip(SlhReconciliationPostSkipReasonDto.ALREADY_POSTED)
  }
  if (members.some(member => heldMemberIds.has(member.id))) {
    return skip(SlhReconciliationPostSkipReasonDto.HELD)
  }
  if (members.some(member => member.reconciledAt === null || member.settlements.length === 0)) {
    return skip(SlhReconciliationPostSkipReasonDto.NOT_ALL_RECONCILED)
  }
  // 已入账代收冲正不在提前入账里静默作废收款：整组留给「完成批次」，由确认弹窗显式确认。
  if (members.some(member => member.line.correctionOf?.reconciliationSettlements.some(
    settlement => settlement.codBackfillPolicy === 'BACKFILL'
      && (settlement.batchLine.fundPostedAt !== null || settlement.batchLine.batch.completedAt !== null),
  ) === true)) {
    return skip(SlhReconciliationPostSkipReasonDto.CORRECTION_REQUIRES_COMPLETE)
  }
  const order = salesOrderId === null ? undefined : orderById.get(salesOrderId)
  if (order === undefined) {
    return skip(SlhReconciliationPostSkipReasonDto.SOURCE_MISSING)
  }
  if (order.currencyCode !== 'TWD' || order.orderStatus === 'CANCELLED') {
    return skip(SlhReconciliationPostSkipReasonDto.ORDER_NOT_POSTABLE)
  }
  return {
    ...base,
    status: SlhReconciliationPostGroupStatusDto.READY,
    reason: null,
  }
}

function buildPostResult(
  batchId: string,
  dryRun: boolean,
  evaluations: readonly PostGroupEvaluation[],
  postedMemberIds: ReadonlySet<string>,
  autoCompleted: boolean,
): SlhReconciliationPostReconciledResultDto {
  const groups: SlhReconciliationPostGroupDto[] = evaluations.map((group) => {
    const posted = group.memberIds.length > 0 && group.memberIds.every(id => postedMemberIds.has(id))
    return {
      salesOrderId: group.salesOrderId,
      salesOrderNo: group.salesOrderNo,
      memberIds: [...group.memberIds],
      memberCount: group.memberCount,
      shippingMarkTexts: [...group.shippingMarkTexts],
      settlementAmountCny: group.settlementAmountCny,
      status: group.status === SlhReconciliationPostGroupStatusDto.READY
        ? (posted ? SlhReconciliationPostGroupStatusDto.POSTED : SlhReconciliationPostGroupStatusDto.READY)
        : SlhReconciliationPostGroupStatusDto.SKIPPED,
      reason: group.reason,
    }
  })
  const readyGroups = evaluations.filter(group => group.status === SlhReconciliationPostGroupStatusDto.READY)
  const postedGroups = groups.filter(group => group.status === SlhReconciliationPostGroupStatusDto.POSTED)
  const skippedGroups = groups.filter(group => group.status === SlhReconciliationPostGroupStatusDto.SKIPPED)
  return {
    batchId,
    dryRun,
    groups,
    readyGroupCount: readyGroups.length,
    readyMemberCount: readyGroups.reduce((sum, group) => sum + group.memberCount, 0),
    postedGroupCount: postedGroups.length,
    postedMemberCount: postedGroups.reduce((sum, group) => sum + group.memberCount, 0),
    skippedGroupCount: skippedGroups.length,
    skippedMemberCount: skippedGroups.reduce((sum, group) => sum + group.memberCount, 0),
    autoCompleted,
  }
}

const hash = (input: unknown) => createHash('sha256').update(JSON.stringify(input)).digest('hex')
/** 幂等键与指纹都以 SHA-256 落库，两者都必须是 32 字节。 */
const digest = (value: string) => Buffer.from(createHash('sha256').update(value).digest('hex'), 'hex')

@Injectable()
export class SlhReconciliationBatchService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: SlhReconciliationBatchQueryService,
    private readonly numbering: NumberingGeneratorService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly funds: FundPostingService,
    private readonly salesOrderStates: SalesOrderAutomaticStateService,
    private readonly issues: SlhReconciliationIssueService,
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {}

  /** 与账单写路径同一口径：事务内复核用户状态与权限，前端条件不可信。 */
  private async authorize(tx: Prisma.TransactionClient, actorUserId: string, permission: string) {
    slhReconciliationBatchUuid(actorUserId)
    const user = await tx.user.findUnique({ where: { id: actorUserId }, select: { status: true } })
    const codes = await this.access.getPermissionCodesInTransaction(tx, actorUserId)
    if (user?.status !== 'ACTIVE' || !this.access.hasAll(codes, [permission])) {
      return slhReconciliationBatchFailure('FORBIDDEN', '权限不足', 403)
    }
  }

  /**
   * 本批次成员行归属的销售订单（与入账归组同源：有效结算优先、否则当前归属）。
   * 覆盖/推进都以它为准，避免「钱记给 B、状态推进 A」。
   */
  private async batchOrderIds(tx: Prisma.TransactionClient, batchId: string): Promise<string[]> {
    const members = await tx.slhReconciliationBatchLine.findMany({
      where: { batchId },
      select: {
        settlements: { where: { status: 'ACTIVE' }, select: { salesOrderId: true } },
        matchedLoadingItem: {
          select: {
            shipment: {
              select: {
                ownershipCurrent: { select: { ownerType: true, ownerSalesOrderId: true } },
              },
            },
          },
        },
      },
    })
    const orderIds = new Set<string>()
    for (const member of members) {
      const settledOrderId = member.settlements[0]?.salesOrderId
      if (settledOrderId !== undefined) {
        orderIds.add(settledOrderId)
        continue
      }
      const current = member.matchedLoadingItem.shipment?.ownershipCurrent
      if (current?.ownerType === 'SALES_ORDER' && current.ownerSalesOrderId !== null) {
        orderIds.add(current.ownerSalesOrderId)
      }
    }
    return [...orderIds]
  }

  /**
   * 开始对账：为一张账单创建批次，并把当前匹配命中的明细行冻结为成员。
   *
   * 事务顺序即不变量顺序：幂等键 → 账单行锁 → 准入复检 → 重跑匹配 → 范围比对 → 取号 → 落库。
   * 匹配在事务内重跑，前端「当前可核对」的结果只用于比对，不参与创建决策。
   */
  async create(context: SlhReconciliationBatchCommandContext, input: SlhReconciliationBatchCreateDto, key: unknown): Promise<SlhReconciliationBatchDetailDto> {
    const billId = slhBillUuid(input.billId)
    const requestKey = slhReconciliationBatchUuid(key)
    // 指纹只描述创建语义（哪张账单）；可核对行集合是客户端的比对依据，不参与指纹。
    const payloadFingerprint = hash({ format: CREATE_PAYLOAD_FORMAT, billId })
    const payloadBytes = Buffer.from(payloadFingerprint, 'hex')
    try {
      const created = await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, PERMISSION)
        // 幂等锁在发号之前：网络重试只恢复同一批次，不再次消耗编号。
        await tx.$queryRaw(Prisma.sql`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${`slh-reconciliation-batch.create:${context.actorUserId}:${requestKey}`}, 0))`)
        const previous = await tx.slhReconciliationBatch.findUnique({
          where: {
            createdById_creationRequestKeyHash: {
              createdById: context.actorUserId,
              creationRequestKeyHash: digest(requestKey),
            },
          },
          select: { id: true, creationPayloadHash: true },
        })
        if (previous) {
          if (!Buffer.from(previous.creationPayloadHash).equals(payloadBytes)) {
            return slhReconciliationBatchFailure('SLH_RECON_BATCH_IDEMPOTENCY_CONFLICT', '该提交标识已用于另一个对账批次', 409)
          }
          return previous.id
        }
        // 锁账单行：并发为同一账单建批次时串行化，配合下面的占用复检保证「一张账单同时只有一个进行中批次」。
        const locked = await tx.$queryRaw<Array<{ id: string }>>(Prisma.sql`SELECT id FROM slh_bills WHERE id = ${billId}::uuid FOR UPDATE`)
        if (locked.length === 0) {
          return slhReconciliationBatchFailure('SLH_BILL_NOT_FOUND', '账单不存在', 404)
        }
        const bill = await tx.slhBill.findUnique({
          where: { id: billId },
          select: { id: true, slhBillNo: true, supersededById: true },
        })
        if (!bill) {
          return slhReconciliationBatchFailure('SLH_BILL_NOT_FOUND', '账单不存在', 404)
        }
        if (bill.supersededById !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_CONFLICT', '该账单已被取代，不能再发起对账', 409)
        }
        const inProgress = await tx.slhReconciliationBatch.count({ where: { billId, completedAt: null } })
        if (inProgress > 0) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_CONFLICT', '该账单正在对账中，请先结束当前对账批次', 409)
        }
        const matches = await matchBillUnreconciledLines(tx, billId)
        const matched = matches.flatMap(match => match.loadingItemId === null || match.source === null
          ? []
          : [{ lineId: match.line.id, loadingItemId: match.loadingItemId, source: match.source }])
        if (matched.length === 0) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NO_LINES_TO_RECONCILE', '该账单当前没有可核对的明细行', 409)
        }
        if (input.reconcilableLineIds !== undefined) {
          // 静默算与创建之间柜次数据可能变化：范围不一致就让用户重看，不静默少核对几行。
          const seen = [...input.reconcilableLineIds].sort()
          const current = matched.map(item => item.lineId).sort()
          if (seen.length !== current.length || seen.some((lineId, index) => lineId !== current[index])) {
            return slhReconciliationBatchFailure('SLH_RECON_BATCH_SCOPE_CHANGED', '可核对的行已发生变化，请重新查看核对范围', 409)
          }
        }
        // 顺联航对账域只支持台币销售单与台币账单（代收回填按 1:1）。非台币订单在创建口拒绝，
        // 不进入批次后静默按 1:1 回填；销售来源缺失的行不在此断言范围（结算与完成时会单独拦）。
        const foreignCurrency = await tx.containerLoadingItem.findFirst({
          where: {
            id: { in: matched.map(item => item.loadingItemId) },
            shipment: { purchaseOrder: { salesOrder: { currencyCode: { not: 'TWD' } } } },
          },
          select: { id: true },
        })
        if (foreignCurrency !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_CURRENCY_UNSUPPORTED', '该账单匹配到非台币销售订单，当前对账仅支持台币订单', 409)
        }

        const issuance = await this.numbering.generateScopedInTransaction(tx, {
          ruleCode: BATCH_RULE, consumerCode: BATCH_CONSUMER,
          idempotencyKey: `${context.actorUserId}:${requestKey}`, requestFingerprint: payloadFingerprint,
        })
        const batch = await tx.slhReconciliationBatch.create({
          data: {
            batchNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            billId,
            creationRequestKeyHash: digest(requestKey),
            creationPayloadHash: payloadBytes,
            createdById: context.actorUserId,
            updatedById: context.actorUserId,
            members: {
              create: matched.map(item => ({
                lineId: item.lineId,
                matchedLoadingItemId: item.loadingItemId,
                matchSource: item.source,
              })),
            },
          },
          select: { id: true },
        })
        await this.audit.record(tx, {
          eventType: 'SLH_RECONCILIATION_BATCH_CREATED', outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'SLH_RECONCILIATION_BATCH', targetId: batch.id,
          metadata: { batchNo: issuance.number, slhBillNo: bill.slhBillNo, memberCount: matched.length },
        })
        // 覆盖即重算：订单只要进了账单，已签收且已付清就不应再被批次进度扣住。
        // 新成员还没有结算，归属按货件当前销售归属判定（与 batchOrderIds 同源）。
        for (const orderId of await lockSalesOrdersForAdvance(
          tx,
          await this.batchOrderIds(tx, batch.id),
        )) {
          await this.salesOrderStates.advanceWhenEligible(tx, context, orderId, 'RECONCILIATION')
        }
        return batch.id
      }, { timeout: 60_000 })
      return await this.queries.detail(created)
    }
    catch (error) { return mapSlhReconciliationBatchError(error) }
  }

  /**
   * 完成批次对账：结束本次对账，解除账单占用，把每行的核对结果入账并回填代收货款收款。
   *
   * 允许账单仍有未核对的行：剩余行留给下一次对账重新发起。结束是单次动作，
   * 已结束的批次不能再次结束。全部校验、回填、入账与完成同一事务：任一失败整体回滚，
   * 批次保持进行中。唯一的例外是代收超收——同一事务内先把相关行退回未核对、作废其结算记录，
   * 提交这份重置后再以业务失败响应（批次同样保持进行中，等待重新核对）。
   */
  async complete(context: SlhReconciliationBatchCommandContext, id: string, input: SlhReconciliationBatchCompleteDto = {}): Promise<SlhReconciliationBatchDetailDto> {
    const batchId = slhReconciliationBatchUuid(id)
    try {
      const rejection = await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, PERMISSION)
        // 批次行锁：与「确认结算」串行化，并挡住两个并发完成。
        const lockedBatch = await tx.$queryRaw<Array<{ id: string, completed_at: Date | null }>>(Prisma.sql`
          SELECT "id", "completed_at"
          FROM "slh_reconciliation_batches"
          WHERE "id" = ${batchId}::uuid
          FOR UPDATE
        `)
        const batchRow = lockedBatch[0]
        if (batchRow === undefined) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
        }
        if (batchRow.completed_at !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_IN_PROGRESS', '该批次已经结束', 409)
        }
        const batch = await tx.slhReconciliationBatch.findUnique({
          where: { id: batchId },
          select: completionBatchSelect,
        })
        if (!batch) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
        }
        // 完成前必须全部已核对，或由 OPEN 问题单挂起：挂起是「暂时无法核对」的唯一豁免凭证。
        const openIssues = await tx.slhReconciliationIssue.findMany({
          where: { batchId, status: 'OPEN' },
          select: { batchLineId: true },
        })
        const heldMemberIds = new Set(openIssues.map(issue => issue.batchLineId))
        if (batch.members.some(member => member.reconciledAt === null && !heldMemberIds.has(member.id))) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_UNRECONCILED_MEMBERS', '还有明细行未完成核对，不能完成批次对账', 409)
        }
        const reconciledMembers = batch.members.filter(member => member.reconciledAt !== null)
        const heldMemberCount = batch.members.filter(member => member.reconciledAt === null && heldMemberIds.has(member.id)).length
        const reconciled = reconciledMembers.flatMap(member => member.settlements.map(settlement => ({ member, settlement })))
        if (reconciled.length !== reconciledMembers.length) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_STATE_CHANGED', '批次核对留痕不完整，请刷新后重试', 409)
        }
        // 已通过「入账已核对项」提前入账的行不再重复入账/回填；只有未入账行走原有完成回填。
        const posted = reconciled.filter(entry => entry.member.fundPostedAt !== null)
        const unposted = reconciled.filter(entry => entry.member.fundPostedAt === null)
        const postedOrderIds = new Set(posted.map(entry => entry.settlement.salesOrderId))
        if (unposted.some(entry => postedOrderIds.has(entry.settlement.salesOrderId))) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_STATE_CHANGED', '同一销售订单同时存在已入账与未入账行，请刷新后重试', 409)
        }
        let postingBatchIds: readonly string[] = []
        let backfilledPaymentCount = 0
        if (unposted.length > 0) {
          const writeBack = await this.postCompletionSettlement(tx, context, batch, unposted, {
            acknowledgePostedCodReversal: input.acknowledgePostedCodReversal === true,
          })
          if (writeBack.kind === 'REJECTED') {
            return writeBack
          }
          postingBatchIds = writeBack.postingBatchIds
          backfilledPaymentCount = writeBack.backfilledPaymentCount
        }
        await this.finalizeBatchCompletion(tx, context, batch, {
          reconciled,
          heldMemberCount,
          postingBatchIds,
          backfilledPaymentCount,
          previouslyPostedMemberCount: posted.length,
        })
        return null
      }, { timeout: 60_000 })
      if (rejection !== null) {
        return slhReconciliationBatchFailure(rejection.code, rejection.message, 409)
      }
      return await this.queries.detail(batchId)
    }
    catch (error) { return mapSlhReconciliationBatchError(error) }
  }

  /**
   * 入账已核对项：按订单组把已核对且未入账的行提前入账并回填 COD，不完成批次。
   * 整次请求一个事务：任一订单组入账失败则全部回滚；执行后若所有成员均已入账则同事务收尾完成批次。
   */
  async postReconciled(
    context: SlhReconciliationBatchCommandContext,
    id: string,
    input: SlhReconciliationPostReconciledRequestDto,
  ): Promise<SlhReconciliationPostReconciledResultDto> {
    const batchId = slhReconciliationBatchUuid(id)
    const dryRun = input.dryRun !== false
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, PERMISSION)
        const lockedBatch = await tx.$queryRaw<Array<{ id: string, completed_at: Date | null }>>(Prisma.sql`
          SELECT "id", "completed_at"
          FROM "slh_reconciliation_batches"
          WHERE "id" = ${batchId}::uuid
          FOR UPDATE
        `)
        const batchRow = lockedBatch[0]
        if (batchRow === undefined) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
        }
        if (batchRow.completed_at !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_IN_PROGRESS', '该批次已经结束', 409)
        }
        const batch = await tx.slhReconciliationBatch.findUnique({
          where: { id: batchId },
          select: completionBatchSelect,
        })
        if (batch === null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
        }
        const openIssues = await tx.slhReconciliationIssue.findMany({
          where: { batchId, status: 'OPEN' },
          select: { batchLineId: true },
        })
        const heldMemberIds = new Set(openIssues.map(issue => issue.batchLineId))
        const orderIds = [...new Set(batch.members
          .map(member => postingOrderIdOf(member))
          .filter((value): value is string => value !== null))]
        const orders = await tx.salesOrder.findMany({
          where: { id: { in: orderIds } },
          select: { id: true, orderNo: true, currencyCode: true, orderStatus: true },
        })
        const orderById = new Map(orders.map(order => [order.id, order]))
        const grouped = new Map<string, CompletionMemberRow[]>()
        for (const member of batch.members) {
          const orderId = postingOrderIdOf(member)
          const key = orderId ?? '__missing__'
          const existing = grouped.get(key)
          if (existing === undefined) {
            grouped.set(key, [member])
          }
          else {
            existing.push(member)
          }
        }
        const evaluations = [...grouped.entries()]
          .map(([orderId, members]) => evaluatePostGroup(orderId === '__missing__' ? null : orderId, members, orderById, heldMemberIds))
          .sort((left, right) => (left.salesOrderNo ?? '~') < (right.salesOrderNo ?? '~') ? -1 : 1)
        const ready = evaluations.filter(group => group.status === SlhReconciliationPostGroupStatusDto.READY)
        if (dryRun) {
          return buildPostResult(batchId, true, evaluations, new Set(), false)
        }
        const postedMemberIds = new Set<string>()
        let postingBatchIds: readonly string[] = []
        let backfilledPaymentCount = 0
        let autoCompleted = false
        const previouslyPostedMemberCount = batch.members.filter(member => member.fundPostedAt !== null).length
        if (ready.length > 0) {
          const entries = ready.flatMap(group => group.members.flatMap(member => (
            member.settlements.map(settlement => ({ member, settlement }))
          )))
          const writeBack = await this.postCompletionSettlement(tx, context, batch, entries, {
            acknowledgePostedCodReversal: input.acknowledgePostedCodReversal === true,
          })
          if (writeBack.kind === 'REJECTED') {
            return slhReconciliationBatchFailure(writeBack.code, writeBack.message, 409)
          }
          postingBatchIds = writeBack.postingBatchIds
          backfilledPaymentCount = writeBack.backfilledPaymentCount
          const postedAt = new Date()
          const memberIds = ready.flatMap(group => group.members.map(member => member.id))
          await tx.slhReconciliationBatchLine.updateMany({
            where: { id: { in: memberIds }, fundPostedAt: null },
            data: { fundPostedAt: postedAt, fundPostedById: context.actorUserId },
          })
          for (const memberId of memberIds) {
            postedMemberIds.add(memberId)
          }
        }
        // 所有成员都已入账（没有挂起/未核对）时同事务收尾：不再做任何资金动作，只标记完成。
        const allMembersPosted = batch.members.every(
          member => member.fundPostedAt !== null || postedMemberIds.has(member.id),
        )
        if (allMembersPosted) {
          const reconciled = batch.members.flatMap(member => (
            member.settlements.map(settlement => ({ member, settlement }))
          ))
          if (reconciled.length !== batch.members.length) {
            return slhReconciliationBatchFailure('SLH_RECON_BATCH_STATE_CHANGED', '批次核对留痕不完整，请刷新后重试', 409)
          }
          await this.finalizeBatchCompletion(tx, context, batch, {
            reconciled,
            heldMemberCount: 0,
            postingBatchIds,
            backfilledPaymentCount,
            previouslyPostedMemberCount,
          })
          autoCompleted = true
        }
        else {
          // 批次继续进行时同样要重算订单状态：本次入账/回填可能刚把订单变成已付清，
          // 不能等「完成批次」才变已完成。推进范围取本批次全部成员订单（含本次 SKIPPED 组），
          // 否则上一次已入账的订单在后续调用里永远轮不到。
          for (const orderId of await lockSalesOrdersForAdvance(
            tx,
            await this.batchOrderIds(tx, batch.id),
          )) {
            await this.salesOrderStates.advanceWhenEligible(tx, context, orderId, 'RECONCILIATION')
          }
        }
        return buildPostResult(batchId, false, evaluations, postedMemberIds, autoCompleted)
      }, { timeout: 60_000 })
    }
    catch (error) { return mapSlhReconciliationBatchError(error) }
  }

  /** 收尾完成：只标记批次完成、推进订单状态、写完成审计与通知；不碰资金与收款。 */
  private async finalizeBatchCompletion(
    tx: Prisma.TransactionClient,
    context: SlhReconciliationBatchCommandContext,
    batch: CompletionBatchRow,
    input: {
      readonly reconciled: readonly CompletionSettlementEntry[]
      readonly heldMemberCount: number
      readonly postingBatchIds: readonly string[]
      readonly backfilledPaymentCount: number
      readonly previouslyPostedMemberCount: number
    },
  ): Promise<void> {
    const completedAt = new Date()
    await tx.slhReconciliationBatch.update({
      where: { id: batch.id },
      data: {
        completedAt, completedById: context.actorUserId,
        updatedById: context.actorUserId, version: { increment: 1 },
      },
    })
    // 订单状态收敛必须放在批次标记完成之后：本批次的完成事实要先在同一事务里落库。
    // 推进范围取全部成员订单（含只有挂起行的订单）——覆盖判定只看「有没有成员行」，
    // 只推进有结算的订单会让挂起行所属订单永远轮不到重算。
    let autoCompletedOrderCount = 0
    for (const orderId of await lockSalesOrdersForAdvance(tx, await this.batchOrderIds(tx, batch.id))) {
      if (await this.salesOrderStates.advanceWhenEligible(tx, context, orderId, 'RECONCILIATION') === 'COMPLETED') {
        autoCompletedOrderCount += 1
      }
    }
    const settlementTotalCny = input.reconciled
      .reduce((sum, entry) => sum.add(entry.settlement.settlementAmountCny ?? 0), new Prisma.Decimal(0))
      .toFixed(2)
    const reconciledMemberCount = batch.members.filter(member => member.reconciledAt !== null).length
    await this.audit.record(tx, {
      eventType: 'SLH_RECONCILIATION_BATCH_COMPLETED', outcome: 'SUCCESS', actorType: 'USER',
      actorUserId: context.actorUserId, requestId: context.requestId,
      targetType: 'SLH_RECONCILIATION_BATCH', targetId: batch.id,
      metadata: {
        batchNo: batch.batchNo, slhBillNo: batch.bill.slhBillNo,
        memberCount: batch.members.length,
        reconciledMemberCount,
        heldMemberCount: input.heldMemberCount,
        // 审计 metadata 只收标量：单笔入账直接记批次 id，多笔只记数量。
        // 逐笔关联在资金侧可回查（资金批次的 business_id = 结算记录 id）。
        fundPostingCount: input.postingBatchIds.length,
        fundPostingBatchId: input.postingBatchIds.length === 1 ? input.postingBatchIds[0] ?? null : null,
        backfilledPaymentCount: input.backfilledPaymentCount,
        previouslyPostedMemberCount: input.previouslyPostedMemberCount,
        autoCompletedOrderCount,
      },
    })
    await this.notifications.publish({
      eventType: 'SLH_RECONCILIATION_COMPLETED',
      source: { type: 'SLH_RECONCILIATION_BATCH', id: batch.id },
      target: { kind: 'PERMISSION', permissionCode: 'slh-bills:reconcile' },
      variables: {
        batchNo: batch.batchNo,
        completedAt: formatNotificationDateTime(completedAt),
        fundPostingCount: input.postingBatchIds.length,
        memberCount: batch.members.length,
        reconciledMemberCount,
        settlementTotalCny,
        slhBillNo: batch.bill.slhBillNo,
      },
      dedupeKey: `slh-reconciliation-completed:${batch.id}`,
      priority: 'NORMAL',
      requestedByUserId: context.actorUserId,
    }, { transaction: tx })
  }

  /**
   * 完成批次的结算回填：锁内校验（订单可用/币种/取消/待审收款/超收）→ 逐行入账 → 回填 COD 收款
   * → 重算付款状态并驱动「已签收且已付清 → 待对账」的自动推进。
   *
   * 超收不封顶：账单代收合计超出订单实际待收款时，把该订单在本批次的全部已核对行退回未核对、
   * 作废其结算记录，然后拒绝本次完成（重置与检测在同一事务提交，入账与回填都不执行）；
   * 少收只写实收金额，差额留给直付渠道追收。
   * 调用方须已持有批次行锁；销售订单行锁在本方法内按既有锁序取得。
   */
  private async postCompletionSettlement(
    tx: Prisma.TransactionClient,
    context: SlhReconciliationBatchCommandContext,
    batch: { readonly id: string, readonly batchNo: string, readonly bill: { readonly slhBillNo: string } },
    reconciled: readonly ReconciledMemberSettlement[],
    options: { readonly acknowledgePostedCodReversal: boolean },
  ): Promise<
    | { readonly kind: 'REJECTED', readonly code: string, readonly message: string }
    | { readonly kind: 'POSTED', readonly postingBatchIds: readonly string[], readonly backfilledPaymentCount: number, readonly correctedPaymentCount: number }
  > {
    const orderIds = [...new Set(reconciled.map(entry => entry.settlement.salesOrderId))].sort()
    // 锁序：批次行 → 销售订单行（升序）→ 资金账户，与收款审核/采购付款的「业务行先于账户」一致。
    // 回填的残额判定必须在订单行锁内，否则并发完成或收款审核可能各写一笔越过约定总额。
    await lockSalesOrdersForAdvance(tx, orderIds)
    const orders = await tx.salesOrder.findMany({
      where: { id: { in: orderIds } },
      select: {
        id: true, orderNo: true, orderStatus: true, currencyCode: true, agreedTotalAmount: true,
        payments: { select: { amount: true, voidedAt: true } },
        // 额度占用按三步在途计算：只统计待发群会让已发群/已确认到账的申请脱离预检，
        // 回填时撞数据库预留约束（23514）变成 500，而不是这里可解释的 409。
        receiptRequests: { where: { status: { in: [...SALES_RECEIPT_IN_FLIGHT_STATUSES] } }, select: { amount: true } },
      },
    })
    const orderById = new Map(orders.map(order => [order.id, order]))
    // 已入账冲正：红字行对应的原行若已按 BACKFILL 入账，要在同一事务里作废原 COD 收款。
    // 资金对销由红字行结算本身完成，这里只改收款事实，不生成资金冲正批次。
    const corrections: Array<{
      readonly entry: ReconciledMemberSettlement
      readonly payment: { readonly id: string, readonly amount: Prisma.Decimal, readonly salesOrderId: string }
    }> = []
    for (const entry of reconciled) {
      if (entry.settlement.codBackfillPolicy !== 'NO_BACKFILL' || entry.member.line.correctionOfLineId === null) {
        continue
      }
      const originalSettlement = await tx.slhReconciliationSettlement.findFirst({
        where: { billLineId: entry.member.line.correctionOfLineId, status: 'ACTIVE' },
        orderBy: { createdAt: 'desc' },
        select: { id: true, codBackfillPolicy: true, batchLine: { select: { fundPostedAt: true, batch: { select: { completedAt: true } } } } },
      })
      if (originalSettlement === null) {
        return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE', '红字行对应的原账单行入账状态已变化，请刷新后重试', 409)
      }
      // 原行 NO_BACKFILL 属于「未入账回填」的正常配对，完成批次时只需两条结算一起入账，没有收款可作废。
      if (originalSettlement.codBackfillPolicy === 'NO_BACKFILL') {
        continue
      }
      if (originalSettlement.batchLine.fundPostedAt === null && originalSettlement.batchLine.batch.completedAt === null) {
        return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE', '红字行对应的原账单行入账状态已变化，请刷新后重试', 409)
      }
      const payment = await tx.salesOrderPayment.findFirst({
        where: { slhReconciliationSettlementId: originalSettlement.id },
        select: { id: true, amount: true, salesOrderId: true, voidedAt: true },
      })
      if (payment === null || payment.voidedAt !== null) {
        return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE', '红字行对应的代收回填收款已不可用，请刷新后重试', 409)
      }
      if (payment.salesOrderId !== entry.settlement.salesOrderId) {
        return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_ORDER_MISMATCH', '原代收回填收款的销售订单与红字行不一致', 409)
      }
      corrections.push({ entry, payment })
    }
    if (corrections.length > 0) {
      // 作废已入账收入收款是敏感动作：既要求对账权限（方法入口已校验），也要求收款作废权限，
      // 并且必须在请求里显式确认；否则整批回滚，资金与收款都不动。
      const codes = await this.access.getPermissionCodesInTransaction(tx, context.actorUserId)
      if (!this.access.hasAll(codes, ['sales-receipts:void'])) {
        return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_VOID_FORBIDDEN', '作废已入账代收回填收款需要「收款作废」权限', 403)
      }
      if (!options.acknowledgePostedCodReversal) {
        return slhReconciliationBatchFailure(
          'SLH_RECON_CORRECTION_CONFIRMATION_REQUIRED',
          `该批次包含 ${corrections.length} 笔已入账代收冲正；确认作废原代收回填收款后才能完成`,
          409,
        )
      }
      const paymentIds = corrections.map(correction => correction.payment.id).sort()
      await tx.$queryRaw(Prisma.sql`
        SELECT "id" FROM "sales_order_payments"
        WHERE "id" IN (${Prisma.join(paymentIds.map(id => Prisma.sql`${id}::uuid`))})
        ORDER BY "id" FOR UPDATE
      `)
    }
    // 超收检测：账单代收合计（本批次该订单全部已核对行）对比实际待收款（锁内重读）。
    const overcollected: Array<{
      readonly orderId: string
      readonly orderNo: string
      readonly lineNumbers: readonly number[]
      readonly collected: Prisma.Decimal
      readonly outstanding: Prisma.Decimal
    }> = []
    for (const orderId of orderIds) {
      const order = orderById.get(orderId)
      if (order === undefined) {
        return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行的销售订单已不可用，暂时无法入账', 409)
      }
      // 创建与结算都已断言台币；这里再挡一次，避免非台币订单被按 1:1 回填。
      if (order.currencyCode !== 'TWD') {
        return slhReconciliationBatchFailure('SLH_RECON_SALES_CURRENCY_UNSUPPORTED', '销售订单不是台币，暂不支持对账', 409)
      }
      if (order.orderStatus === 'CANCELLED') {
        return slhReconciliationBatchFailure('SLH_RECON_BATCH_STATE_CHANGED', `销售订单 ${order.orderNo} 已取消，请刷新核对`, 409)
      }
      const entries = reconciled.filter(entry => entry.settlement.salesOrderId === orderId)
      // 只有 BACKFILL 的 COD 会生成收款，才参与额度与超收判定；NO_BACKFILL 只走资金对销。
      let collected = new Prisma.Decimal(0)
      for (const entry of entries) {
        if (entry.settlement.codBackfillPolicy === 'BACKFILL' && entry.settlement.codAmountTwd !== null) {
          collected = collected.plus(entry.settlement.codAmountTwd)
        }
      }
      const received = new Prisma.Decimal(formatSalesOrderAmountUnits(sumSalesOrderReceivedUnits(order.payments)))
      // 本批次将作废的 COD 收款要从「已收」里扣除后再判断额度，否则在途表外收款会误挡冲正。
      const correctionVoids = corrections
        .filter(correction => correction.payment.salesOrderId === orderId)
        .reduce((sum, correction) => sum.plus(correction.payment.amount), new Prisma.Decimal(0))
      const receivedAfterCorrections = received.minus(correctionVoids)
      const outstanding = order.agreedTotalAmount.minus(receivedAfterCorrections)
      // 回填会顶到数据库的「待审核收款预留金额」不变量：叠加后超过约定总额时先让财务处理申请，
      // 否则收尾的订单更新会以延迟约束失败回滚，报出无法理解的系统错误。
      const pending = order.receiptRequests.reduce((sum, request) => sum.plus(request.amount), new Prisma.Decimal(0))
      if (pending.gt(0) && receivedAfterCorrections.plus(collected).plus(pending).gt(order.agreedTotalAmount)) {
        return slhReconciliationBatchFailure('SLH_RECON_BATCH_PENDING_RECEIPTS', `销售订单 ${order.orderNo} 的待审核收款与代收回填金额叠加超过约定总额，请先处理收款申请`, 409)
      }
      if (collected.gt(outstanding)) {
        overcollected.push({
          orderId, orderNo: order.orderNo,
          lineNumbers: entries.map(entry => entry.member.line.lineNumber),
          collected, outstanding,
        })
      }
    }
    // 原销售订单（甲）只承担本次分摊的费用，不改订单状态、不回填收款；已终止/取消也允许扣费，
    // 但资金层要求出单人存在资金账户，这里先给出可理解的业务错误，避免批量入账时抛出资金层错误。
    const originOrderIds = [...new Set(reconciled.flatMap(({ settlement }) => (
      readAllocationSnapshot(settlement.allocationSnapshot)?.parties ?? []
    ).filter(party => party.target === 'ORIGIN_ORDER' && party.salesOrderId !== null
      && ((party.settlementAmountCny !== null && !new Prisma.Decimal(party.settlementAmountCny).isZero())
        || (party.paymentFeeAmountCny !== null && new Prisma.Decimal(party.paymentFeeAmountCny).gt(0))))
      .map(party => party.salesOrderId as string)))].filter(orderId => !orderIds.includes(orderId))
    if (originOrderIds.length > 0) {
      const originOrders = await tx.salesOrder.findMany({
        where: { id: { in: originOrderIds } },
        select: { id: true, orderNo: true, issuerUserId: true },
      })
      if (originOrders.length !== originOrderIds.length) {
        return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '分摊到原销售订单的订单已不可用，暂时无法入账', 409)
      }
      const issuerIds = [...new Set(originOrders.map(order => order.issuerUserId))]
      const accounts = await tx.fundAccount.findMany({
        where: { ownerType: 'USER', userId: { in: issuerIds } },
        select: { userId: true },
      })
      const withAccount = new Set(accounts.map(account => account.userId))
      const missing = originOrders.filter(order => !withAccount.has(order.issuerUserId))
      if (missing.length > 0) {
        return slhReconciliationBatchFailure(
          'SLH_RECON_SETTLEMENT_ORIGIN_ACCOUNT_MISSING',
          `原销售订单 ${missing.map(order => order.orderNo).join('、')} 的出单人没有资金账户，无法扣费`,
          409,
        )
      }
    }
    if (overcollected.length > 0) {
      // 重置范围＝该订单在本批次的全部已核对行：金额互相牵连，只退回触发行重新核对仍可能对不上。
      const rejectedOrderIds = new Set(overcollected.map(item => item.orderId))
      const rejected = reconciled.filter(entry => rejectedOrderIds.has(entry.settlement.salesOrderId))
      await tx.slhReconciliationBatchLine.updateMany({
        where: { id: { in: rejected.map(entry => entry.member.id) } },
        data: { reconciledAt: null, reconciledById: null },
      })
      // 账单行的核对标记是账单三态的唯一来源，与批次进度一起退回。
      await tx.slhBillLine.updateMany({
        where: { id: { in: rejected.map(entry => entry.member.lineId) } },
        data: { reconciledAt: null },
      })
      // 已核对记录作废：结算记录只允许 ACTIVE → SUPERSEDED 的受控转换，历史留在核对记录里可查。
      await tx.slhReconciliationSettlement.updateMany({
        where: { batchLineId: { in: rejected.map(entry => entry.member.id) }, status: 'ACTIVE' },
        data: { status: 'SUPERSEDED' },
      })
      const detail = overcollected
        .map(item => `第 ${item.lineNumbers.join('、')} 行（订单 ${item.orderNo}）：账单代收合计 NT$${item.collected.toFixed(2)} 超出实际待收款 NT$${item.outstanding.toFixed(2)}`)
        .join('；')
      const message = [...`${detail}，本行未核对正确，已退回重新核对`].slice(0, 500).join('')
      await this.audit.record(tx, {
        eventType: 'SLH_RECONCILIATION_BATCH_COMPLETION_REJECTED', outcome: 'SUCCESS', actorType: 'USER',
        actorUserId: context.actorUserId, requestId: context.requestId,
        targetType: 'SLH_RECONCILIATION_BATCH', targetId: batch.id,
        metadata: {
          batchNo: batch.batchNo, slhBillNo: batch.bill.slhBillNo,
          rejectedOrderCount: overcollected.length,
          rejectedMemberCount: rejected.length,
          firstRejectedOrderNo: overcollected[0]?.orderNo ?? null,
          firstCollectedTwd: overcollected[0]?.collected.toFixed(2) ?? null,
          firstOutstandingTwd: overcollected[0]?.outstanding.toFixed(2) ?? null,
        },
      })
      return { kind: 'REJECTED', code: 'SLH_RECON_SETTLEMENT_COD_OVERCOLLECTED', message }
    }
    // 入账先于回填：回填收款要绑定该行 RECONCILE 入账的资金批次（金额为零的结算行没有批次，绑空）。
    const posted = await this.postCompletedMembers(tx, context, batch, reconciled)
    let backfilledPaymentCount = 0
    for (const entry of reconciled) {
      // NO_BACKFILL（红字行/被冲减原行）只入资金账，不生成销售收款。
      if (entry.settlement.codBackfillPolicy === 'NO_BACKFILL') {
        continue
      }
      const cod = entry.settlement.codAmountTwd
      if (cod === null || cod.isZero()) {
        continue
      }
      await tx.salesOrderPayment.create({
        data: {
          salesOrderId: entry.settlement.salesOrderId,
          paymentType: 'COD_BALANCE',
          amount: cod,
          // 收款时间＝结算时间；备注固定文案，来源靠 origin 标识。
          receivedAt: entry.settlement.createdAt,
          paymentMethod: COD_SETTLEMENT_PAYMENT_METHOD,
          remark: COD_SETTLEMENT_PAYMENT_REMARK,
          createdByUserId: context.actorUserId,
          origin: 'COD_SETTLEMENT',
          slhReconciliationSettlementId: entry.settlement.id,
          fundPostingBatchId: posted.reconcileBatchIdBySettlementId.get(entry.settlement.id) ?? null,
        },
      })
      backfilledPaymentCount += 1
    }
    // 已入账冲正：资金对销已由红字行结算完成，这里只作废原 COD 回填收款；
    // 不生成资金冲正批次（fund_reversal_batch_id 保持为空），收款的事实来源链由 correction_settlement_id 锚定。
    let correctedPaymentCount = 0
    for (const correction of corrections) {
      const voidedAt = new Date()
      const voidReason = `顺联航红字冲减 ${batch.bill.slhBillNo} 第 ${correction.entry.member.line.lineNumber} 行`
      await tx.salesOrderPayment.update({
        where: { id: correction.payment.id },
        data: {
          voidedAt,
          voidedByUserId: context.actorUserId,
          voidReason,
          correctionSettlementId: correction.entry.settlement.id,
        },
      })
      await this.audit.record(tx, {
        eventType: 'SALES_ORDER_PAYMENT_VOIDED',
        outcome: 'SUCCESS',
        actorType: 'USER',
        actorUserId: context.actorUserId,
        requestId: context.requestId,
        targetType: 'SALES_ORDER_PAYMENT',
        targetId: correction.payment.id,
        metadata: {
          salesOrderId: correction.payment.salesOrderId,
          slhBillNo: batch.bill.slhBillNo,
          correctionSettlementId: correction.entry.settlement.id,
          correctionLineNumber: correction.entry.member.line.lineNumber,
          reason: voidReason,
        },
      })
      correctedPaymentCount += 1
    }
    // 回填/冲减后按订单重算付款状态并驱动自动推进（与收款审核同一条派生链路）。
    const correctionOrderIds = new Set(corrections.map(correction => correction.payment.salesOrderId))
    for (const orderId of orderIds) {
      await this.refreshSalesOrderPaymentStatus(
        tx, context, batch, orderId,
        correctionOrderIds.has(orderId) ? 'CORRECTION' : 'BACKFILL',
      )
    }
    return { kind: 'POSTED', postingBatchIds: posted.postingBatchIds, backfilledPaymentCount, correctedPaymentCount }
  }

  /**
   * 回填后重算订单付款状态：与销售域的派生口径同源（未作废收款累加对约定总额）。
   * 订单状态收敛不在这里做——完成批次要先落批次的 completed_at（本批次行据此视为已入账），
   * 再由收尾逻辑统一驱动（见 complete() 的时序说明）。
   */
  private async refreshSalesOrderPaymentStatus(
    tx: Prisma.TransactionClient,
    context: SlhReconciliationBatchCommandContext,
    batch: { readonly bill: { readonly slhBillNo: string } },
    salesOrderId: string,
    reasonKind: 'BACKFILL' | 'CORRECTION' = 'BACKFILL',
  ): Promise<void> {
    const order = await tx.salesOrder.findUnique({
      where: { id: salesOrderId },
      select: {
        id: true, orderStatus: true, paymentStatus: true, agreedTotalAmount: true,
        payments: { select: { amount: true, voidedAt: true } },
      },
    })
    if (order === null) {
      return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行的销售订单已不可用，暂时无法入账', 409)
    }
    const received = formatSalesOrderAmountUnits(sumSalesOrderReceivedUnits(order.payments))
    const newStatus = deriveSalesOrderPaymentStatus(order.agreedTotalAmount.toFixed(2), received)
    // 作废已入账 COD 收款后，已完成订单必须与付款状态在同一条 UPDATE 里回退；
    // 数据库的「已完成必须已签收且已付清」约束不接受分两步写。
    const reopen = order.orderStatus === 'COMPLETED' && newStatus !== 'PAID'
    if (reopen) assertSalesOrderCompletionReopen('COMPLETED', 'PENDING_RECONCILIATION')
    if (newStatus !== order.paymentStatus || reopen) {
      await tx.salesOrder.update({
        where: { id: order.id },
        data: {
          paymentStatus: newStatus,
          ...(reopen ? { orderStatus: 'PENDING_RECONCILIATION' as const } : {}),
          version: { increment: 1 },
        },
      })
      await tx.salesOrderStatusHistory.create({
        data: {
          salesOrderId: order.id,
          dimension: 'PAYMENT',
          fromStatus: order.paymentStatus,
          toStatus: newStatus,
          reason: reasonKind === 'CORRECTION'
            ? `顺联航账单 ${batch.bill.slhBillNo} 红字冲减代收货款收款后重算累计有效收款 ${received}，约定总额 ${order.agreedTotalAmount.toFixed(2)}`
            : `顺联航账单 ${batch.bill.slhBillNo} 结算回填代收货款，重算累计有效收款 ${received}，约定总额 ${order.agreedTotalAmount.toFixed(2)}`,
          changedByUserId: context.actorUserId,
        },
      })
    }
  }

  /**
   * 逐行入账：每行的依据是它最新的有效核对（ACTIVE 结算记录）。
   *
   * 结算金额与金流费用各成一条独立资金流水，不做同出单人合并；资金归属人取销售订单出单人
   * （不是当前操作人）。2026-11 起结算按「结算头 + 费用分摊快照」入账：
   * - 甲（原销售单）与乙（当前销售单）分别入到各自出单人的资金账户，公司目标只入公司账户；
   * - 历史结算没有快照，仍按单据上的 `salesOrderId` 单笔入账，保持旧口径；
   * - 甲的订单可以已终止/取消，资金层只要求出单人存在资金账户（完成事务里已预检）；
   * - 代收货款恒归乙，回填收款也回到当前销售单。
   *
   * **结算与费用的记账单位不同**：结算金额是本行的钱（代收/杂费/应付），逐行各入一笔；
   * 金流费用是对**整张销售订单的销售金额**收的（销售金额 ÷ 汇率 × 费率），而一个销售单可能
   * 对应多行账单（多货件，或一个货件装柜时拆成多个唛头/装柜行），逐行入账会按行数翻倍。
   * 因此费用按当前销售单去重：同一销售单只入一次，以**首次遇到的那一行**的汇率快照与费用为准，
   * 入到哪一个目标也以该行分摊快照为准；已入过就跳过（不重算、不补差）。
   *
   * 返回值同时给出「结算记录 id → 当前销售单 RECONCILE 入账批次 id」的映射：代收回填收款要绑定它。
   */
  private async postCompletedMembers(
    tx: Prisma.TransactionClient,
    context: SlhReconciliationBatchCommandContext,
    batch: { readonly id: string, readonly batchNo: string, readonly bill: { readonly slhBillNo: string } },
    reconciled: readonly ReconciledMemberSettlement[],
  ): Promise<{ postingBatchIds: string[], reconcileBatchIdBySettlementId: Map<string, string> }> {
    if (reconciled.length === 0) {
      return { postingBatchIds: [], reconcileBatchIdBySettlementId: new Map() }
    }
    const salesOrderIds = [...new Set(reconciled.map(entry => entry.settlement.salesOrderId))]
    const allocations = new Map(reconciled.map(({ settlement }) => [
      settlement.id,
      readAllocationSnapshot(settlement.allocationSnapshot),
    ]))
    const partyOrderIds = new Set<string>()
    for (const { settlement } of reconciled) {
      const allocation = allocations.get(settlement.id) ?? null
      for (const party of allocation?.parties ?? []) {
        if (party.salesOrderId !== null) partyOrderIds.add(party.salesOrderId)
      }
    }
    const orders = await tx.salesOrder.findMany({
      where: { id: { in: [...new Set([...salesOrderIds, ...partyOrderIds])] } },
      select: { id: true, orderNo: true, issuerUserId: true, customerName: true },
    })
    const orderById = new Map(orders.map(order => [order.id, order]))
    // 已收过费用的销售单：按业务身份查（source + consumer + business_id = 当前销售单），
    // 不能只靠幂等键——不同结算记录触发的费用 memo 不同，同键会被资金层判为幂等冲突而不是重放。
    // 公司目标的费用也以当前销售单为 businessId，保证换目标后仍能识别「这一单已收过费用」。
    const charged = await tx.fundPostingBatch.findMany({
      where: {
        OR: [
          {
            businessSourceCodeSnapshot: SLH_BILL_FINANCE_SETTLEMENT_SOURCE,
            consumerCode: SLH_BILL_FINANCE_SETTLEMENT_FEE_CONSUMER,
            businessId: { in: salesOrderIds },
          },
          {
            businessSourceCodeSnapshot: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_SOURCE,
            consumerCode: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_CONSUMER,
            businessId: { in: salesOrderIds },
          },
        ],
      },
      select: { businessId: true },
    })
    const feeChargedOrderIds = new Set(charged.map(row => row.businessId))
    const metadata = (
      memberId: string,
      settlementId: string,
      salesOrderNo: string | null,
      rateSource: string,
      foreignUnitsPerCny: string,
      allocationTarget: string,
      allocationOrderNo: string | null,
    ) => ({
      slhReconciliationBatchId: batch.id,
      slhReconciliationBatchNo: batch.batchNo,
      slhReconciliationBatchLineId: memberId,
      slhReconciliationSettlementId: settlementId,
      slhReconciliationSalesOrderNo: salesOrderNo,
      slhBillNo: batch.bill.slhBillNo,
      rateSource,
      foreignUnitsPerCny,
      allocationTarget,
      allocationOrderNo,
    })
    const entries: Array<{
      readonly kind: 'RECONCILE' | 'FEE'
      readonly settlementId: string | null
      readonly target: 'ORIGIN_ORDER' | 'CURRENT_ORDER' | 'COMPANY'
      readonly context: FundBusinessTransactionContext
      readonly input: PostBusinessEventInput
    }> = []
    for (const { member, settlement } of reconciled) {
      const currentOrder = orderById.get(settlement.salesOrderId)
      if (currentOrder === undefined) {
        return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行的销售订单已不可用，暂时无法入账', 409)
      }
      const rateSource = settlement.rateSource
      const foreignUnitsPerCny = settlement.foreignUnitsPerCny.toFixed(4)
      const allocation = allocations.get(settlement.id) ?? null
      const parties = allocation?.parties ?? [{
        target: 'CURRENT_ORDER' as const,
        salesOrderId: settlement.salesOrderId,
        settlementAmountCny: settlement.settlementAmountCny?.toFixed(2) ?? null,
      }]
      for (const party of parties) {
        const settlementAmount = party.settlementAmountCny
        if (settlementAmount === null || new Prisma.Decimal(settlementAmount).isZero()) {
          continue
        }
        const target = party.target
        const targetOrder = party.salesOrderId === null ? null : orderById.get(party.salesOrderId)
        if (target !== 'COMPANY' && targetOrder === undefined) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '分摊目标的销售订单已不可用，暂时无法入账', 409)
        }
        if (target === 'COMPANY') {
          entries.push({
            kind: 'RECONCILE',
            settlementId: settlement.id,
            target,
            context: {
              ...context,
              sourceCode: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_SOURCE,
              consumerCode: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_CONSUMER,
            },
            input: {
              postingTypeCode: SLH_BILL_COMPANY_ALLOCATION_POSTING_TYPE,
              amount: settlementAmount, businessId: settlement.id, businessNo: batch.batchNo,
              summary: COMPLETION_SETTLEMENT_SUMMARY,
              source: slhSourceDescriptor({
                headline: COMPLETION_SETTLEMENT_SUMMARY,
                customerName: currentOrder.customerName,
                slhBillNo: settlement.slhBillNo,
                containerBatchNo: settlement.containerBatchNo,
                shipmentNo: settlement.shipmentNo,
                salesOrderNo: settlement.salesOrderNo,
                purchaseOrderNo: settlement.purchaseOrderNo,
                shippingMarkText: settlement.shippingMarkText,
                linkId: batch.id,
                extra: [{ label: '分摊目标', value: '公司账户' }],
              }),
              metadata: metadata(member.id, settlement.id, null, rateSource, foreignUnitsPerCny, target, null),
              idempotencyKey: `${settlement.id}:RECONCILE:${target}`,
            },
          })
          continue
        }
        const order = targetOrder!
        entries.push({
          kind: 'RECONCILE',
          settlementId: settlement.id,
          target,
          context: { ...context, sourceCode: SLH_BILL_FINANCE_SETTLEMENT_SOURCE, consumerCode: SLH_BILL_FINANCE_SETTLEMENT_RECONCILE_CONSUMER },
          input: {
            postingTypeCode: SLH_BILL_SETTLEMENT_POSTING_TYPE, userId: order.issuerUserId,
            amount: settlementAmount, businessId: settlement.id, businessNo: batch.batchNo,
            summary: COMPLETION_SETTLEMENT_SUMMARY,
            source: slhSourceDescriptor({
              headline: COMPLETION_SETTLEMENT_SUMMARY,
              customerName: order.customerName,
              slhBillNo: settlement.slhBillNo,
              containerBatchNo: settlement.containerBatchNo,
              shipmentNo: settlement.shipmentNo,
              salesOrderNo: settlement.salesOrderNo,
              purchaseOrderNo: settlement.purchaseOrderNo,
              shippingMarkText: settlement.shippingMarkText,
              linkId: batch.id,
              extra: [{
                label: '分摊目标',
                value: target === 'ORIGIN_ORDER' ? '原销售单出单人' : '当前销售单出单人',
              }],
            }),
            metadata: metadata(member.id, settlement.id, order.orderNo, rateSource, foreignUnitsPerCny, target, order.orderNo),
            // 历史结算没有快照、只有一笔当前单入账，沿用旧键避免与既有批次语义漂移。
            idempotencyKey: allocation === null
              ? `${settlement.id}:RECONCILE`
              : `${settlement.id}:RECONCILE:${target}`,
          },
        })
      }
      const feeAmount = settlement.paymentFeeAmountCny
      if (feeAmount !== null && feeAmount.gt(0) && !feeChargedOrderIds.has(currentOrder.id)) {
        feeChargedOrderIds.add(currentOrder.id)
        const feeTarget = allocation?.items.find(item => item.sourceType === 'PAYMENT_FEE')?.target ?? 'CURRENT_ORDER'
        if (feeTarget === 'COMPANY') {
          entries.push({
            kind: 'FEE',
            settlementId: null,
            target: feeTarget,
            context: {
              ...context,
              sourceCode: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_FEE_SOURCE,
              consumerCode: SLH_BILL_FINANCE_SETTLEMENT_COMPANY_FEE_CONSUMER,
            },
            input: {
              postingTypeCode: SLH_BILL_COMPANY_FEE_ALLOCATION_POSTING_TYPE,
              amount: feeAmount.toFixed(2), businessId: currentOrder.id, businessNo: currentOrder.orderNo,
              summary: COMPLETION_FEE_SUMMARY,
              source: slhSourceDescriptor({
                headline: COMPLETION_FEE_SUMMARY,
                customerName: currentOrder.customerName,
                slhBillNo: settlement.slhBillNo,
                containerBatchNo: settlement.containerBatchNo,
                shipmentNo: settlement.shipmentNo,
                salesOrderNo: settlement.salesOrderNo,
                purchaseOrderNo: settlement.purchaseOrderNo,
                shippingMarkText: settlement.shippingMarkText,
                linkId: batch.id,
                extra: [{ label: '分摊目标', value: '公司账户' }],
              }),
              metadata: metadata(member.id, settlement.id, currentOrder.orderNo, rateSource, foreignUnitsPerCny, feeTarget, null),
              idempotencyKey: `${currentOrder.id}:FEE`,
            },
          })
        }
        else {
          const feeOrder = feeTarget === 'ORIGIN_ORDER'
            ? orderById.get(allocation?.parties.find(party => party.target === 'ORIGIN_ORDER')?.salesOrderId ?? '')
            : currentOrder
          if (feeOrder === undefined) {
            return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '金流费用的承担订单已不可用，暂时无法入账', 409)
          }
          entries.push({
            kind: 'FEE',
            settlementId: null,
            target: feeTarget,
            context: { ...context, sourceCode: SLH_BILL_FINANCE_SETTLEMENT_SOURCE, consumerCode: SLH_BILL_FINANCE_SETTLEMENT_FEE_CONSUMER },
            input: {
              postingTypeCode: SLH_BILL_SETTLEMENT_FEE_POSTING_TYPE, userId: feeOrder.issuerUserId,
              amount: feeAmount.toFixed(2), businessId: currentOrder.id, businessNo: currentOrder.orderNo,
              summary: COMPLETION_FEE_SUMMARY,
              source: slhSourceDescriptor({
                headline: COMPLETION_FEE_SUMMARY,
                customerName: feeOrder.customerName,
                slhBillNo: settlement.slhBillNo,
                containerBatchNo: settlement.containerBatchNo,
                shipmentNo: settlement.shipmentNo,
                salesOrderNo: settlement.salesOrderNo,
                purchaseOrderNo: settlement.purchaseOrderNo,
                shippingMarkText: settlement.shippingMarkText,
                linkId: batch.id,
                extra: [{
                  label: '分摊目标',
                  value: feeTarget === 'ORIGIN_ORDER' ? '原销售单出单人' : '当前销售单出单人',
                }],
              }),
              metadata: metadata(member.id, settlement.id, currentOrder.orderNo, rateSource, foreignUnitsPerCny, feeTarget, feeOrder.orderNo),
              idempotencyKey: `${currentOrder.id}:FEE`,
            },
          })
        }
      }
    }
    if (entries.length === 0) {
      return { postingBatchIds: [], reconcileBatchIdBySettlementId: new Map() }
    }
    // 跨行批量入账先取齐账户集合并统一排序加锁：逐笔锁用户/公司组合可能形成反序等待。
    await this.funds.lockBusinessEventAccountsInTransaction(tx, entries)
    const postingBatchIds: string[] = []
    const reconcileBatchIdBySettlementId = new Map<string, string>()
    for (const entry of entries) {
      // 预览与入账共用当前事务：规则版本、比例、账户金额任一并发变化都会以并发冲突失败并整体回滚。
      const preview = await this.funds.previewBusinessEventInTransaction(tx, entry.context, entry.input)
      const posting = await this.funds.postBusinessEventInTransaction(tx, entry.context, entry.input, preview)
      postingBatchIds.push(posting.batchId)
      if (entry.kind === 'RECONCILE' && entry.settlementId !== null && entry.target === 'CURRENT_ORDER') {
        reconcileBatchIdBySettlementId.set(entry.settlementId, posting.batchId)
      }
    }
    return { postingBatchIds, reconcileBatchIdBySettlementId }
  }

  /**
   * 确认结算：把这一行的结算结果留痕。
   *
   * 事务顺序即不变量顺序：幂等键 → 批次行锁 → 准入复检（含批次状态）→ 回表取事实 →
   * 按来源取汇率并与界面值比对 → 重算六个金额并与界面值比对 → 取代旧有效记录 →
   * 写入新记录 → 首次核对时标记成员行与账单行 → 审计。
   * 金额一律由服务端重算：客户端传来的是「界面上看到的」，不一致就拒绝，不静默纠正。
   */
  async settle(
    context: SlhReconciliationBatchCommandContext,
    id: string,
    input: SlhReconciliationSettlementCreateDto,
    key: unknown,
  ): Promise<SlhReconciliationSettlementDto> {
    const batchId = slhReconciliationBatchUuid(id)
    const requestKey = slhReconciliationBatchUuid(key)
    const payloadFingerprint = hash({
      format: SETTLEMENT_PAYLOAD_FORMAT,
      batchLineId: input.batchLineId,
      rateSource: input.rateSource,
      rate: input.rate,
      amounts: input.amounts,
      // 手动分摊目标也是结算语义：同一提交标识换了目标必须判为冲突，不能静默复用旧结果。
      allocationTargets: [...(input.allocationTargets ?? [])]
        .map(target => ({ key: target.key, target: target.target, reason: target.reason ?? null }))
        .sort((left, right) => left.key < right.key ? -1 : left.key > right.key ? 1 : 0),
      // 可解释差异备注会生成一条 EXPLAINED 问题单，属于结算语义的一部分。
      differenceNote: input.differenceNote ?? null,
    })
    const payloadBytes = Buffer.from(payloadFingerprint, 'hex')
    try {
      const settlementId = await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, PERMISSION)
        // 幂等锁在落库之前：双击或网络重试只会恢复同一条记录。
        await tx.$queryRaw(Prisma.sql`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${`slh-reconciliation-settlement.create:${context.actorUserId}:${requestKey}`}, 0))`)
        const replay = await tx.slhReconciliationSettlement.findUnique({
          where: {
            createdById_requestKeyHash: {
              createdById: context.actorUserId,
              requestKeyHash: digest(requestKey),
            },
          },
          select: { id: true, payloadHash: true },
        })
        if (replay !== null) {
          if (Buffer.from(replay.payloadHash).equals(payloadBytes)) {
            return replay.id
          }
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_KEY_REUSED', '提交标识已被使用，请刷新后重试', 409)
        }
        const batchLineId = slhReconciliationBatchUuid(input.batchLineId)
        const locked = await tx.$queryRaw<Array<{ id: string, completed_at: Date | null }>>(Prisma.sql`SELECT id, completed_at FROM slh_reconciliation_batches WHERE id = ${batchId}::uuid FOR UPDATE`)
        const batchRow = locked[0]
        if (batchRow === undefined) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '对账批次不存在', 404)
        }
        if (batchRow.completed_at !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_IN_PROGRESS', '该批次已经结束，不能再确认结算', 409)
        }
        const batch = await tx.slhReconciliationBatch.findUnique({
          where: { id: batchId },
          select: {
            batchNo: true,
            billId: true,
            bill: { select: { slhBillNo: true, embeddedForeignUnitsPerCny: true } },
            members: {
              where: { id: batchLineId },
              select: {
                id: true, lineId: true, reconciledAt: true, fundPostedAt: true,
                line: {
                  select: {
                    reconciledAt: true, codAmountTwd: true, ntdSurchargeAmountTwd: true,
                    payableAmountCny: true, surchargeAmountCny: true,
                    freightAmountCny: true, codHandlingAmountCny: true,
                    warehouseReceiptReference: true, shippingMarkText: true,
                    correctionOfLineId: true, correctionReason: true,
                    correctionOf: {
                      select: {
                        id: true, lineNumber: true, codAmountTwd: true,
                        bill: { select: { id: true, slhBillNo: true, supersededById: true } },
                      },
                    },
                    correctedBy: { select: { id: true, lineNumber: true, correctionReason: true } },
                    charges: {
                      select: { id: true, chargeType: true, currencyCode: true, amount: true },
                      orderBy: { id: 'asc' },
                    },
                  },
                },
                matchedLoadingItem: {
                  select: {
                    id: true, containerBatchId: true,
                    containerBatch: { select: { containerBatchName: true } },
                    shipment: {
                      select: {
                        shipmentNo: true,
                        purchaseOrder: {
                          select: {
                            id: true, orderNo: true,
                            salesOrder: { select: { id: true, orderNo: true, currencyCode: true, agreedTotalAmount: true } },
                          },
                        },
                        ownershipCurrent: {
                          select: {
                            ownerType: true,
                            ownerSalesOrder: {
                              select: { id: true, orderNo: true, currencyCode: true, agreedTotalAmount: true },
                            },
                          },
                        },
                      },
                    },
                  },
                },
              },
            },
          },
        })
        const member = batch?.members[0]
        if (batch === null || member === undefined) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '批次成员行不存在', 404)
        }
        if (member.fundPostedAt !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_BATCH_ALREADY_POSTED', '该行已入账，不能再重新结算', 409)
        }
        const purchaseOrder = member.matchedLoadingItem.shipment?.purchaseOrder ?? null
        const salesOrder = purchaseOrder?.salesOrder ?? null
        if (purchaseOrder === null || salesOrder === null) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行的采购或销售来源缺失，暂时无法结算', 409)
        }
        if (salesOrder.currencyCode !== 'TWD') {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_CURRENCY_UNSUPPORTED', '销售订单不是台币，暂不支持对账', 409)
        }
        const ownership = member.matchedLoadingItem.shipment?.ownershipCurrent ?? null
        const currentSalesOrder = ownership?.ownerSalesOrder ?? null
        if (currentSalesOrder === null || ownership?.ownerType !== 'SALES_ORDER') {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '这一行没有当前销售归属，暂时无法结算', 409)
        }
        if (currentSalesOrder.currencyCode !== 'TWD') {
          return slhReconciliationBatchFailure('SLH_RECON_SALES_CURRENCY_UNSUPPORTED', '当前销售订单不是台币，暂不支持对账', 409)
        }
        // 回填策略由账单行链接强制派生：红字行、以及被红字行冲减的原行都不生成收款；
        // 其它行仍按原口径回填。人工只选择原账单行与原因，不直接勾选策略。
        const codBackfillPolicy = member.line.correctionOfLineId !== null || member.line.correctedBy !== null
          ? 'NO_BACKFILL'
          : 'BACKFILL'
        const codBackfillReason = member.line.correctionOfLineId !== null
          ? member.line.correctionReason
          : member.line.correctedBy?.correctionReason ?? null
        const rate = await this.resolveSettlementRate(tx, input.rateSource, batch.billId, batch.bill.embeddedForeignUnitsPerCny)
        if (!new Prisma.Decimal(rate).equals(new Prisma.Decimal(input.rate))) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_RATE_CHANGED', '该来源的汇率已变化，请重新打开结算弹窗', 409)
        }
        const amounts = resolveSettlementAmounts({
          codAmountTwd: member.line.codAmountTwd?.toFixed(2) ?? null,
          ntdSurchargeAmountTwd: member.line.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
          payableAmountCny: member.line.payableAmountCny?.toFixed(2) ?? null,
          salesAmount: currentSalesOrder.agreedTotalAmount.toFixed(2),
          rate,
          paymentFeeRate: PAYMENT_FEE_RATE,
        })
        // 红字行结算前校验原行：必须已结算、同一销售订单、COD 金额相反；
        // 原行未入账时要求同批次一起入账（跨批次则必须已入账）；
        // 原行已按 BACKFILL 入账时要求存在可作废的 COD 收款，且红字行结算金额非零。
        if (member.line.correctionOfLineId !== null) {
          const original = member.line.correctionOf
          if (original === null || original.bill.supersededById !== null) {
            return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '原账单行已不可用或所属账单已被取代', 409)
          }
          const originalCod = original.codAmountTwd
          const creditCod = member.line.codAmountTwd
          if ((originalCod === null) !== (creditCod === null)
            || (originalCod !== null && creditCod !== null && !originalCod.plus(creditCod).isZero())) {
            return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_SOURCE_MISSING', '原账单行与红字行的代收金额不一致', 409)
          }
          const originalSettlement = await tx.slhReconciliationSettlement.findFirst({
            where: { billLineId: original.id, status: 'ACTIVE' },
            orderBy: { createdAt: 'desc' },
            select: {
              id: true, batchId: true, salesOrderId: true,
              codBackfillPolicy: true,
              batchLine: { select: { fundPostedAt: true, batch: { select: { completedAt: true } } } },
            },
          })
          if (originalSettlement === null) {
            return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_ORIGINAL_NOT_SETTLED', '请先结算原账单行，再结算红字行', 409)
          }
          if (originalSettlement.salesOrderId !== currentSalesOrder.id) {
            return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_ORDER_MISMATCH', '原账单行与红字行不属于同一当前销售订单，暂不支持自动冲减', 409)
          }
          const originalPosted = originalSettlement.batchLine.fundPostedAt !== null
            || originalSettlement.batchLine.batch.completedAt !== null
          if (originalSettlement.codBackfillPolicy === 'NO_BACKFILL') {
            const sameBatch = originalSettlement.batchId === batchId
            if (!sameBatch && !originalPosted) {
              return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_ORIGINAL_NOT_POSTED', '原账单行结算尚未入账，请先完成原批次后再结算红字行', 409)
            }
          }
          else {
            if (!originalPosted) {
              return slhReconciliationBatchFailure(
                'SLH_RECON_CORRECTION_ORIGINAL_UNPOSTED_BACKFILL',
                '原账单行已按代收回填结算但尚未入账；请先撤销该行核对并重新结算为“代收不回填”',
                409,
              )
            }
            if (amounts.settlementAmountCny === null || new Prisma.Decimal(amounts.settlementAmountCny).isZero()) {
              return slhReconciliationBatchFailure('SLH_RECON_CORRECTION_ZERO_SETTLEMENT', '红字行结算金额为 0，无法冲正已入账的代收回填收款', 409)
            }
            const payment = await tx.salesOrderPayment.findFirst({
              where: { slhReconciliationSettlementId: originalSettlement.id },
              select: { id: true, amount: true, voidedAt: true, fundPostingBatchId: true },
            })
            if (payment === null || payment.voidedAt !== null || payment.fundPostingBatchId === null
              || creditCod === null || !payment.amount.equals(creditCod.negated())) {
              return slhReconciliationBatchFailure(
                'SLH_RECON_CORRECTION_PAYMENT_UNAVAILABLE',
                '原账单行已入账，但找不到金额匹配且可作废的代收回填收款；请人工处理',
                409,
              )
            }
          }
        }
        let allocation: SlhAllocationResult
        try {
          allocation = buildSlhSettlementAllocation({
            charges: member.line.charges.map(charge => ({
              id: charge.id,
              chargeType: charge.chargeType,
              currencyCode: charge.currencyCode as 'CNY' | 'TWD',
              amount: charge.amount.toFixed(2),
            })),
            freightAmountCny: member.line.freightAmountCny?.toFixed(2) ?? null,
            codHandlingAmountCny: member.line.codHandlingAmountCny?.toFixed(2) ?? null,
            surchargeAmountCny: member.line.surchargeAmountCny?.toFixed(2) ?? null,
            codAmountTwd: member.line.codAmountTwd?.toFixed(2) ?? null,
            ntdSurchargeAmountTwd: member.line.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
            payableAmountCny: member.line.payableAmountCny?.toFixed(2) ?? null,
            originSalesOrder: {
              id: salesOrder.id,
              orderNo: salesOrder.orderNo,
              currencyCode: salesOrder.currencyCode,
              agreedTotalAmount: salesOrder.agreedTotalAmount.toFixed(2),
            },
            currentSalesOrder: {
              id: currentSalesOrder.id,
              orderNo: currentSalesOrder.orderNo,
              currencyCode: currentSalesOrder.currencyCode,
              agreedTotalAmount: currentSalesOrder.agreedTotalAmount.toFixed(2),
            },
            rate,
            paymentFeeRate: PAYMENT_FEE_RATE,
            overrides: input.allocationTargets?.map(target => ({
              key: target.key,
              target: target.target,
              reason: target.reason ?? null,
            })),
          })
        }
        catch (error) {
          if (error instanceof SlhAllocationError) {
            return slhReconciliationBatchFailure(error.code, error.publicMessage, 409)
          }
          throw error
        }
        const allocationSnapshot = JSON.stringify(allocation)
        const mismatched = compareSettlementAmounts(amounts, input.amounts)
        if (mismatched.length > 0) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_MISMATCH', `结算金额与重算结果不一致：${mismatched.join('、')}`, 409)
        }
        const active = await tx.slhReconciliationSettlement.findFirst({
          where: { batchLineId, status: 'ACTIVE' },
          select: {
            id: true, rateSource: true, foreignUnitsPerCny: true, paymentFeeRate: true,
            codAmountTwd: true, ntdSurchargeAmountTwd: true, payableAmountCny: true,
            settlementAmountCny: true, salesAmount: true, paymentFeeAmountCny: true,
            allocationSnapshot: true,
          },
        })
        if (active !== null && isSameSettlement({
          rateSource: active.rateSource,
          foreignUnitsPerCny: active.foreignUnitsPerCny.toFixed(4),
          paymentFeeRate: active.paymentFeeRate.toFixed(3),
          codAmountTwd: active.codAmountTwd?.toFixed(2) ?? null,
          ntdSurchargeAmountTwd: active.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
          payableAmountCny: active.payableAmountCny?.toFixed(2) ?? null,
          settlementAmountCny: active.settlementAmountCny?.toFixed(2) ?? null,
          salesAmount: active.salesAmount?.toFixed(2) ?? null,
          paymentFeeAmountCny: active.paymentFeeAmountCny?.toFixed(2) ?? null,
        }, input.rateSource, rate, amounts)
          && canonicalAllocationJson(readAllocationSnapshot(active.allocationSnapshot))
            === canonicalAllocationJson(allocation)) {
          return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_UNCHANGED', '已有相同的结算结果，未重复记录', 409)
        }
        // 先失效旧记录再写新的有效记录：部分唯一索引保证同一行最多一条有效。
        if (active !== null) {
          await tx.slhReconciliationSettlement.update({
            where: { id: active.id },
            data: { status: 'SUPERSEDED' },
          })
        }
        const created = await tx.slhReconciliationSettlement.create({
          data: {
            batchId,
            batchLineId,
            billId: batch.billId,
            billLineId: member.lineId,
            loadingItemId: member.matchedLoadingItem.id,
            containerBatchId: member.matchedLoadingItem.containerBatchId,
            purchaseOrderId: purchaseOrder.id,
            salesOrderId: currentSalesOrder.id,
            origin: 'MANUAL',
            rateSource: input.rateSource,
            foreignUnitsPerCny: rate,
            paymentFeeRate: PAYMENT_FEE_RATE,
            salesOrderNo: currentSalesOrder.orderNo,
            purchaseOrderNo: purchaseOrder.orderNo,
            containerBatchNo: member.matchedLoadingItem.containerBatch.containerBatchName,
            shipmentNo: member.matchedLoadingItem.shipment?.shipmentNo ?? null,
            slhBillNo: batch.bill.slhBillNo,
            warehouseReceiptReference: member.line.warehouseReceiptReference,
            shippingMarkText: member.line.shippingMarkText,
            codAmountTwd: amounts.codAmountTwd,
            codAmountCurrency: SETTLEMENT_BILL_AMOUNT_CURRENCY,
            ntdSurchargeAmountTwd: amounts.ntdSurchargeAmountTwd,
            ntdSurchargeCurrency: SETTLEMENT_BILL_AMOUNT_CURRENCY,
            payableAmountCny: amounts.payableAmountCny,
            payableCurrency: SETTLEMENT_CURRENCY,
            settlementAmountCny: amounts.settlementAmountCny,
            settlementCurrency: SETTLEMENT_CURRENCY,
            salesAmount: amounts.salesAmount,
            salesCurrency: currentSalesOrder.currencyCode,
            paymentFeeAmountCny: amounts.paymentFeeAmountCny,
            paymentFeeCurrency: SETTLEMENT_CURRENCY,
            codBackfillPolicy,
            codBackfillReason,
            allocationSnapshot: JSON.parse(allocationSnapshot) as Prisma.InputJsonValue,
            requestKeyHash: digest(requestKey),
            payloadHash: payloadBytes,
            createdById: context.actorUserId,
          },
          select: { id: true },
        })
        // 首次核对才写核对留痕：重新结算不刷新「首次核对时刻」，批次进度与账单三态都按首次计。
        const reconciledAt = new Date()
        if (member.reconciledAt === null) {
          await tx.slhReconciliationBatchLine.update({
            where: { id: member.id },
            data: { reconciledAt, reconciledById: context.actorUserId },
          })
        }
        if (member.line.reconciledAt === null) {
          await tx.slhBillLine.update({
            where: { id: member.lineId },
            // 账单行的「凭证不可改」触发器只放行 reconciled_at 等白名单列，这里也只改这一列。
            data: { reconciledAt },
          })
        }
        // 挂起问题单与可解释备注都在核对成功这一刻收口：挂起自动解决，备注留一条 EXPLAINED。
        await this.issues.resolveAfterSettlement(tx, {
          billLineId: member.lineId,
          settlementId: created.id,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
        })
        if (input.differenceNote !== undefined && input.differenceNote !== null) {
          await this.issues.recordExplained(tx, {
            batchId,
            batchLineId: member.id,
            billLineId: member.lineId,
            salesOrderId: currentSalesOrder.id,
            loadingItemId: member.matchedLoadingItem.id,
            note: input.differenceNote,
            settlementId: created.id,
            actorUserId: context.actorUserId,
            requestId: context.requestId,
          })
        }
        await this.audit.record(tx, {
          eventType: 'SLH_BILL_LINES_RECONCILED', outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'SLH_RECONCILIATION_SETTLEMENT', targetId: created.id,
          metadata: {
            batchNo: batch.batchNo, slhBillNo: batch.bill.slhBillNo, batchLineId,
            rateSource: input.rateSource, foreignUnitsPerCny: rate,
            settlementAmountCny: amounts.settlementAmountCny,
            paymentFeeAmountCny: amounts.paymentFeeAmountCny,
            supersededSettlementId: active?.id ?? null,
            // 分摊快照已在结算记录里留全量；审计只补几个便于检索的目标汇总。
            allocationOverrideCount: allocation.items.filter(item => item.overridden).length,
            allocationOriginAmountCny: allocation.parties.find(party => party.target === 'ORIGIN_ORDER')?.settlementAmountCny ?? null,
            allocationCompanyAmountCny: allocation.parties.find(party => party.target === 'COMPANY')?.settlementAmountCny ?? null,
            allocationFeeTarget: allocation.items.find(item => item.sourceType === 'PAYMENT_FEE')?.target ?? null,
          },
        })
        return created.id
      }, { timeout: 60_000 })
      return await this.readSettlement(settlementId)
    }
    catch (error) { return mapSlhReconciliationBatchError(error) }
  }

  /** 按来源取当前汇率：系统汇率表口径为台币，账单内置汇率在账单头冻结。 */
  private async resolveSettlementRate(
    tx: Prisma.TransactionClient,
    source: SlhReconciliationSettlementCreateDto['rateSource'],
    billId: string,
    embeddedRate: Prisma.Decimal | null,
  ): Promise<string> {
    if (source === SlhReconciliationSettlementRateSourceDto.EMBEDDED) {
      if (embeddedRate === null) {
        return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_RATE_UNAVAILABLE', '该账单没有内嵌汇率，请改用系统当前汇率', 409)
      }
      return embeddedRate.toFixed(4)
    }
    const rate = await tx.exchangeRate.findFirst({
      where: { currency: { code: SETTLEMENT_SYSTEM_RATE_CURRENCY } },
      select: { foreignUnitsPerCny: true },
    })
    if (rate === null) {
      return slhReconciliationBatchFailure('SLH_RECON_SETTLEMENT_RATE_UNAVAILABLE', '当前没有可用的系统汇率', 409)
    }
    return rate.foreignUnitsPerCny.toFixed(4)
  }

  /** 读回刚写入的结算结果，供接口返回（不额外暴露列表读接口）。 */
  private async readSettlement(id: string): Promise<SlhReconciliationSettlementDto> {
    const row = await this.prisma.slhReconciliationSettlement.findUnique({
      where: { id },
      select: {
        id: true, batchLineId: true, status: true, rateSource: true,
        foreignUnitsPerCny: true, paymentFeeRate: true, createdAt: true, allocationSnapshot: true,
        codBackfillPolicy: true, codBackfillReason: true,
        createdBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
      },
    })
    if (row === null) {
      return slhReconciliationBatchFailure('SLH_RECON_BATCH_NOT_FOUND', '结算结果不存在', 404)
    }
    const allocationIssuers = await loadSettlementAllocationPartyIssuers(this.prisma, [row.allocationSnapshot])
    return {
      id: row.id,
      batchLineId: row.batchLineId,
      status: row.status as SlhReconciliationSettlementDto['status'],
      rateSource: row.rateSource as SlhReconciliationSettlementDto['rateSource'],
      foreignUnitsPerCny: row.foreignUnitsPerCny.toFixed(4),
      paymentFeeRate: row.paymentFeeRate.toFixed(3),
      codBackfillPolicy: row.codBackfillPolicy,
      codBackfillReason: row.codBackfillReason,
      createdByDisplayName: row.createdBy.displayName,
      createdByAvatarUrl: row.createdBy.profile?.avatarUrl ?? null,
      createdAt: row.createdAt.toISOString(),
      allocations: (readAllocationSnapshot(row.allocationSnapshot)?.items ?? []) as SlhReconciliationSettlementAllocationDto[],
      allocationParties: withSettlementAllocationPartyIssuers(row.allocationSnapshot, allocationIssuers),
    }
  }
}
