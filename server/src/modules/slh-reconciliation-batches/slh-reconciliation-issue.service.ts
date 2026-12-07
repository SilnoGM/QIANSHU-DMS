import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { formatNotificationDateTime } from '../notifications/notification-display-labels'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  SlhReconciliationIssueCancelDto, SlhReconciliationIssueCreateDto,
  SlhReconciliationIssueKindDto, SlhReconciliationIssueListQueryDto,
  SlhReconciliationIssuePageDto, SlhReconciliationIssueStatusDto,
  SlhReconciliationIssueSummaryDto,
} from './slh-reconciliation-batch.dto'
import {
  mapSlhReconciliationBatchError,
  slhReconciliationBatchFailure,
} from './slh-reconciliation-batch.errors'
import { slhReconciliationBatchUuid } from './slh-reconciliation-batch.normalizer'
import {
  assertSlhReconciliationMemberNotFundPosted,
  lockSlhReconciliationBatch,
  loadSlhReconciliationMember,
  revertSlhReconciliationMember,
  slhReconciliationDigest,
  slhReconciliationHash,
  type SlhReconciliationCommandContext,
} from './slh-reconciliation-command'

/** 挂起语义指纹的格式标记：归因或说明变化时必须视为不同意图。 */
const HOLD_PAYLOAD_FORMAT = 'slh-reconciliation-issue.hold.v1'
/** 挂起通知里归因的中文标签；键与持久化枚举一致。 */
const ISSUE_KIND_LABELS: Readonly<Record<string, string>> = {
  LOADING_ITEM: '装柜信息有误',
  SALES_AMOUNT: '销售金额有误',
  MATCHING: '匹配错误',
  OTHER: '其他差异',
}

/** 摘要只取展示字段；由 readSummary 统一装配，避免 create/update 的 select 推断漂移。 */

@Injectable()
export class SlhReconciliationIssueService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
    private readonly notifications: SystemNotificationService,
  ) {}

  /** 读回问题单摘要：create/update 只取主键，展示字段统一从这里装配。 */
  private async readSummary(tx: Prisma.TransactionClient, id: string): Promise<SlhReconciliationIssueSummaryDto> {
    const row = await tx.slhReconciliationIssue.findUniqueOrThrow({
      where: { id },
      select: {
        id: true, kind: true, status: true, description: true, createdAt: true,
        createdBy: { select: { displayName: true } },
      },
    })
    return serializeIssueSummary(row)
  }

  /**
   * 撤销本行核对：已核对的行在处置前先退回未核对，避免旧结算快照留在完成入账里。
   * 重复调用（已经是未核对）返回同一结果，不额外报错。
   */
  async revert(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    rawBatchLineId: string,
  ): Promise<{ batchLineId: string, reconciledAt: null }> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const batchLineId = slhReconciliationBatchUuid(rawBatchLineId)
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        const member = await loadSlhReconciliationMember(tx, batchId, batchLineId)
        assertSlhReconciliationMemberNotFundPosted(member)
        const reverted = await revertSlhReconciliationMember(tx, member)
        if (reverted) {
          await this.audit.record(tx, {
            eventType: 'SLH_RECONCILIATION_SETTLEMENT_REVERTED',
            outcome: 'SUCCESS', actorType: 'USER',
            actorUserId: context.actorUserId, requestId: context.requestId,
            targetType: 'SLH_RECONCILIATION_BATCH_LINE', targetId: member.id,
            metadata: { batchId, batchLineId: member.id, lineId: member.lineId },
          })
        }
        return { batchLineId: member.id, reconciledAt: null }
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }

  /**
   * 挂起：为成员行写一条 OPEN 问题单，完成批次时允许跳过。
   * 已核对的行先撤销本行结算；同一成员行已存在 OPEN 时拒绝，避免重复挂起。
   */
  async hold(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    rawBatchLineId: string,
    input: SlhReconciliationIssueCreateDto,
    key: unknown,
  ): Promise<SlhReconciliationIssueSummaryDto> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const batchLineId = slhReconciliationBatchUuid(rawBatchLineId)
    const requestKey = slhReconciliationBatchUuid(key)
    const requestKeyHash = slhReconciliationDigest(requestKey)
    const payloadBytes = slhReconciliationDigest(slhReconciliationHash({
      format: HOLD_PAYLOAD_FORMAT, batchId, batchLineId, kind: input.kind, description: input.description,
    }))
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        const batch = await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        const member = await loadSlhReconciliationMember(tx, batchId, batchLineId)
        const replay = await tx.slhReconciliationIssue.findUnique({
          where: { createdById_requestKeyHash: { createdById: context.actorUserId, requestKeyHash } },
          select: {
            id: true, kind: true, status: true, description: true, createdAt: true,
            createdBy: { select: { displayName: true } },
            payloadHash: true,
          },
        })
        if (replay !== null) {
          if (!Buffer.from(replay.payloadHash).equals(Buffer.from(payloadBytes))) {
            return slhReconciliationBatchFailure('SLH_RECON_BATCH_IDEMPOTENCY_CONFLICT', '该提交标识已用于另一次挂起，请重新操作', 409)
          }
          return serializeIssueSummary(replay)
        }
        const open = await tx.slhReconciliationIssue.findFirst({
          where: { batchLineId: member.id, status: 'OPEN' },
          select: { id: true },
        })
        if (open !== null) {
          return slhReconciliationBatchFailure('SLH_RECON_ISSUE_ALREADY_OPEN', '这一行已经挂起，请先处理或取消原问题单', 409)
        }
        assertSlhReconciliationMemberNotFundPosted(member)
        await revertSlhReconciliationMember(tx, member)
        const ownership = member.matchedLoadingItem.shipment?.ownershipCurrent ?? null
        const salesOrder = ownership?.ownerType === 'SALES_ORDER' ? ownership.ownerSalesOrder : null
        const heldAt = new Date()
        const created = await tx.slhReconciliationIssue.create({
          data: {
            batchId,
            batchLineId: member.id,
            billLineId: member.lineId,
            salesOrderId: salesOrder?.id ?? null,
            loadingItemId: member.matchedLoadingItemId,
            kind: input.kind,
            status: 'OPEN',
            description: input.description,
            createdById: context.actorUserId,
            requestKeyHash,
            payloadHash: payloadBytes,
          },
          select: { id: true },
        })
        await this.audit.record(tx, {
          eventType: 'SLH_RECONCILIATION_ISSUE_HELD',
          outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'SLH_RECONCILIATION_ISSUE', targetId: created.id,
          metadata: {
            batchId, batchNo: batch.batchNo, batchLineId: member.id,
            lineNumber: member.line.lineNumber, kind: input.kind,
            slhBillNo: batch.bill.slhBillNo, salesOrderNo: salesOrder?.orderNo ?? null,
          },
        })
        if (salesOrder !== null) {
          await this.notifications.publish({
            eventType: 'SLH_RECONCILIATION_ISSUE_HELD',
            source: { type: 'SLH_RECONCILIATION_ISSUE', id: created.id },
            target: { kind: 'USERS', userIds: [salesOrder.issuerUserId] },
            variables: {
              batchNo: batch.batchNo,
              slhBillNo: batch.bill.slhBillNo,
              lineNumber: member.line.lineNumber,
              orderNo: salesOrder.orderNo,
              kindLabel: ISSUE_KIND_LABELS[input.kind] ?? input.kind,
              description: input.description,
              heldAt: formatNotificationDateTime(heldAt),
            },
            dedupeKey: `slh-reconciliation-issue-held:${created.id}`,
            priority: 'NORMAL',
            requestedByUserId: context.actorUserId,
          }, { transaction: tx })
        }
        return this.readSummary(tx, created.id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }

  /** 取消问题单：仅在 OPEN 时可取消；取消不自动回到已核对，需重新核对或继续挂起。 */
  async cancel(
    context: SlhReconciliationCommandContext,
    rawBatchId: string,
    rawBatchLineId: string,
    rawIssueId: string,
    input: SlhReconciliationIssueCancelDto,
  ): Promise<SlhReconciliationIssueSummaryDto> {
    const batchId = slhReconciliationBatchUuid(rawBatchId)
    const batchLineId = slhReconciliationBatchUuid(rawBatchLineId)
    const issueId = slhReconciliationBatchUuid(rawIssueId)
    try {
      return await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        await lockSlhReconciliationBatch(tx, this.access, context.actorUserId, batchId)
        const member = await loadSlhReconciliationMember(tx, batchId, batchLineId)
        const issue = await tx.slhReconciliationIssue.findFirst({
          where: { id: issueId, batchId, batchLineId: member.id },
          select: { id: true, status: true },
        })
        if (issue === null) {
          return slhReconciliationBatchFailure('SLH_RECON_ISSUE_NOT_FOUND', '问题单不存在', 404)
        }
        if (issue.status !== 'OPEN') {
          return slhReconciliationBatchFailure('SLH_RECON_ISSUE_STATE_CHANGED', '问题单已经处理，不能重复取消', 409)
        }
        const resolved = await tx.slhReconciliationIssue.update({
          where: { id: issue.id },
          data: {
            status: 'CANCELLED',
            resolvedAt: new Date(),
            resolvedById: context.actorUserId,
            resolution: input.reason ?? '人工取消挂起',
          },
          select: { id: true },
        })
        await this.audit.record(tx, {
          eventType: 'SLH_RECONCILIATION_ISSUE_RESOLVED',
          outcome: 'SUCCESS', actorType: 'USER',
          actorUserId: context.actorUserId, requestId: context.requestId,
          targetType: 'SLH_RECONCILIATION_ISSUE', targetId: issue.id,
          metadata: { batchId, batchLineId: member.id, status: 'CANCELLED' },
        })
        return this.readSummary(tx, resolved.id)
      }, { timeout: 30_000 })
    }
    catch (error) {
      return mapSlhReconciliationBatchError(error)
    }
  }

  /** 问题单列表：跨批次按状态/归因筛选，默认最新在前。 */
  async list(query: SlhReconciliationIssueListQueryDto): Promise<SlhReconciliationIssuePageDto> {
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const keyword = query.keyword?.trim() ?? ''
    // 状态计数与「关键词 + 归因」同口径，忽略状态筛选；分页只叠加当前状态。
    const baseWhere: Prisma.SlhReconciliationIssueWhereInput = {
      ...(query.kind === undefined ? {} : { kind: query.kind }),
      ...(keyword === '' ? {} : {
        OR: [
          { description: { contains: keyword, mode: 'insensitive' } },
          { batch: { is: { batchNo: { contains: keyword, mode: 'insensitive' } } } },
          { batch: { is: { bill: { is: { slhBillNo: { contains: keyword, mode: 'insensitive' } } } } } },
          { salesOrder: { is: { orderNo: { contains: keyword, mode: 'insensitive' } } } },
        ],
      }),
    }
    const where: Prisma.SlhReconciliationIssueWhereInput = {
      ...baseWhere,
      ...(query.status === undefined ? {} : { status: query.status }),
    }
    const [total, rows, grouped] = await Promise.all([
      this.prisma.slhReconciliationIssue.count({ where }),
      this.prisma.slhReconciliationIssue.findMany({
        where,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: {
          id: true, kind: true, status: true, description: true, resolution: true,
          createdAt: true, resolvedAt: true,
          batch: { select: { batchNo: true, bill: { select: { slhBillNo: true, billName: true } } } },
          batchLine: {
            select: {
              line: { select: { lineNumber: true, shippingMarkText: true } },
              matchedLoadingItem: { select: { containerBatch: { select: { containerBatchName: true } } } },
            },
          },
          salesOrder: { select: { orderNo: true } },
          createdBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
          resolvedBy: { select: { displayName: true, profile: { select: { avatarUrl: true } } } },
        },
      }),
      this.prisma.slhReconciliationIssue.groupBy({
        by: ['status'],
        where: baseWhere,
        _count: { _all: true },
      }),
    ])
    const counts = new Map(grouped.map(row => [row.status, row._count._all]))
    return {
      items: rows.map(row => ({
        id: row.id,
        kind: row.kind as SlhReconciliationIssueKindDto,
        status: row.status as SlhReconciliationIssueStatusDto,
        description: row.description,
        resolution: row.resolution,
        batchNo: row.batch.batchNo,
        slhBillNo: row.batch.bill.slhBillNo,
        billName: row.batch.bill.billName,
        lineNumber: row.batchLine.line.lineNumber,
        containerBatchName: row.batchLine.matchedLoadingItem.containerBatch.containerBatchName,
        shippingMarkText: row.batchLine.line.shippingMarkText,
        salesOrderNo: row.salesOrder?.orderNo ?? null,
        createdByDisplayName: row.createdBy.displayName,
        createdByAvatarUrl: row.createdBy.profile?.avatarUrl ?? null,
        createdAt: row.createdAt.toISOString(),
        resolvedByDisplayName: row.resolvedBy?.displayName ?? null,
        resolvedByAvatarUrl: row.resolvedBy?.profile?.avatarUrl ?? null,
        resolvedAt: row.resolvedAt?.toISOString() ?? null,
      })),
      total,
      page,
      pageSize,
      statusCounts: [
        SlhReconciliationIssueStatusDto.OPEN,
        SlhReconciliationIssueStatusDto.RESOLVED,
        SlhReconciliationIssueStatusDto.CANCELLED,
      ].map(status => ({ status, count: counts.get(status) ?? 0 })),
    }
  }

  /**
   * 重新核对成功时自动关闭该账单行的所有 OPEN 问题单：
   * 挂起是「暂时无法核对」，核对成功即代表问题已解决，不再需要人工关单。
   */
  async resolveAfterSettlement(
    tx: Prisma.TransactionClient,
    input: {
      readonly billLineId: string
      readonly settlementId: string
      readonly actorUserId: string
      readonly requestId: string
    },
  ): Promise<void> {
    const open = await tx.slhReconciliationIssue.findMany({
      where: { billLineId: input.billLineId, status: 'OPEN' },
      select: { id: true },
    })
    if (open.length === 0) {
      return
    }
    await tx.slhReconciliationIssue.updateMany({
      where: { id: { in: open.map(issue => issue.id) }, status: 'OPEN' },
      data: {
        status: 'RESOLVED',
        resolvedAt: new Date(),
        resolvedById: input.actorUserId,
        resolvedSettlementId: input.settlementId,
        resolution: '重新核对成功，系统自动关闭',
      },
    })
    await this.audit.record(tx, {
      eventType: 'SLH_RECONCILIATION_ISSUE_RESOLVED',
      outcome: 'SUCCESS', actorType: 'USER',
      actorUserId: input.actorUserId, requestId: input.requestId,
      targetType: 'SLH_BILL_LINE', targetId: input.billLineId,
      metadata: {
        billLineId: input.billLineId,
        settlementId: input.settlementId,
        resolvedIssueCount: open.length,
        status: 'RESOLVED',
      },
    })
  }

  /** 可解释放行：核对正确时把差异说明写成一条已解决的 EXPLAINED 问题单，不占挂起名额。 */
  async recordExplained(
    tx: Prisma.TransactionClient,
    input: {
      readonly batchId: string
      readonly batchLineId: string
      readonly billLineId: string
      readonly salesOrderId: string | null
      readonly loadingItemId: string | null
      readonly note: string
      readonly settlementId: string
      readonly actorUserId: string
      readonly requestId: string
    },
  ): Promise<void> {
    await tx.slhReconciliationIssue.create({
      data: {
        batchId: input.batchId,
        batchLineId: input.batchLineId,
        billLineId: input.billLineId,
        salesOrderId: input.salesOrderId,
        loadingItemId: input.loadingItemId,
        kind: 'EXPLAINED',
        status: 'RESOLVED',
        description: input.note,
        resolution: '可解释差异，按账单核对正确',
        resolvedById: input.actorUserId,
        resolvedAt: new Date(),
        resolvedSettlementId: input.settlementId,
        createdById: input.actorUserId,
        requestKeyHash: slhReconciliationDigest(`explained:${input.settlementId}`),
        payloadHash: slhReconciliationDigest(`explained:${input.settlementId}:${input.note}`),
      },
    })
    await this.audit.record(tx, {
      eventType: 'SLH_RECONCILIATION_ISSUE_RESOLVED',
      outcome: 'SUCCESS', actorType: 'USER',
      actorUserId: input.actorUserId, requestId: input.requestId,
      targetType: 'SLH_RECONCILIATION_SETTLEMENT', targetId: input.settlementId,
      metadata: { batchId: input.batchId, batchLineId: input.batchLineId, kind: 'EXPLAINED' },
    })
  }
}

function serializeIssueSummary(row: {
  readonly id: string
  readonly kind: string
  readonly status: string
  readonly description: string
  readonly createdAt: Date
  readonly createdBy: { readonly displayName: string }
}): SlhReconciliationIssueSummaryDto {
  return {
    id: row.id,
    kind: row.kind as SlhReconciliationIssueKindDto,
    status: row.status as SlhReconciliationIssueStatusDto,
    description: row.description,
    createdByDisplayName: row.createdBy.displayName,
    createdAt: row.createdAt.toISOString(),
  }
}
