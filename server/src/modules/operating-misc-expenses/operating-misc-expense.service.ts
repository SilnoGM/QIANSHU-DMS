import { randomUUID } from 'node:crypto'

import { Injectable } from '@nestjs/common'
import { ConfigService } from '@nestjs/config'

import type { AuthConfiguration } from '../../config/auth.config'
import { Prisma } from '../../generated/prisma/client'
import { AuditEventType } from '../../generated/prisma/enums'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditService } from '../audit/audit.service'
import {
  OPERATING_MISC_EXPENSE_FUND_SOURCE,
  OPERATING_MISC_EXPENSE_PAY_CONSUMER_BY_MODE,
  OPERATING_MISC_EXPENSE_POSTING_TYPE_BY_MODE,
  OPERATING_MISC_EXPENSE_SUMMARY,
  OPERATING_MISC_EXPENSE_VOID_CONSUMER_BY_MODE,
} from '../fund-accounts/application/fund-operating-misc-expense'
import type {
  FundBusinessTransactionContext,
  PostBusinessEventInput,
} from '../fund-accounts/application/fund-posting.contract'
import { FundPostingService } from '../fund-accounts/application/fund-posting.contract'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { noopSystemNotifications } from '../notifications/noop-system-notification'
import { SystemNotificationService } from '../notifications/system-notification.service'
import {
  OPERATING_MISC_EXPENSE_CATEGORY_LABELS,
  OPERATING_MISC_EXPENSE_NO_CONSUMER_CODE,
  OPERATING_MISC_EXPENSE_NO_RULE_CODE,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS,
  type OperatingMiscExpenseCategoryValue,
  type OperatingMiscExpenseSettlementModeValue,
} from './operating-misc-expense.contract'
import {
  OPERATING_MISC_EXPENSE_ERROR_CODES,
  mapOperatingMiscExpenseError,
  operatingMiscExpenseFailure,
} from './operating-misc-expense.errors'
import {
  buildOperatingMiscExpenseDetailUrl,
  hashOperatingMiscExpenseNumberFingerprint,
  hashOperatingMiscExpenseRequestFingerprint,
  hashOperatingMiscExpenseRequestKey,
  normalizeOperatingMiscExpenseDraft,
  normalizeOperatingMiscExpenseReason,
  requireOperatingMiscRequestKey,
  type NormalizedOperatingMiscExpenseDraft,
} from './operating-misc-expense.logic'
import type {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseDto,
  VoidOperatingMiscExpenseDto,
} from './operating-misc-expense.dto'
import { OperatingMiscExpenseDocumentService } from './operating-misc-expense-document.service'
import { OperatingMiscExpenseQueryService } from './operating-misc-expense-query.service'

export interface OperatingMiscExpenseCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface PostingPlan {
  readonly id: string
  readonly userId: string | null
  readonly userDisplayName: string | null
  readonly amount: string
  readonly sortOrder: number
}

const NOTIFICATION_TIME_FORMAT = new Intl.DateTimeFormat('en-CA-u-ca-gregory-nu-latn', {
  day: '2-digit', hour: '2-digit', hourCycle: 'h23', minute: '2-digit', month: '2-digit', timeZone: 'Asia/Shanghai', year: 'numeric',
})

function notificationTime(value: Date): string {
  const parts = new Map(NOTIFICATION_TIME_FORMAT.formatToParts(value).map(part => [part.type, part.value]))
  return `${parts.get('year')}-${parts.get('month')}-${parts.get('day')} ${parts.get('hour')}:${parts.get('minute')}`
}

@Injectable()
export class OperatingMiscExpenseService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly queries: OperatingMiscExpenseQueryService,
    private readonly documents: OperatingMiscExpenseDocumentService,
    private readonly funds: FundPostingService,
    private readonly numbering: NumberingGeneratorService,
    private readonly audit: AuditService,
    private readonly config: ConfigService,
    private readonly notifications: SystemNotificationService = noopSystemNotifications,
  ) {}

  private get appOrigin(): string {
    return this.config.getOrThrow<AuthConfiguration>('auth').appOrigin
  }

  /**
   * 录入即入账：校验类别与金额、认领付款截图、发号、锁定全部相关资金账户后逐笔过账，
   * 记录、明细、资金批次、审计与通知在同一事务提交；任一用户失败整单回滚。
   */
  async create(
    context: OperatingMiscExpenseCommandContext,
    input: CreateOperatingMiscExpenseDto,
    key: unknown,
  ): Promise<OperatingMiscExpenseDto> {
    let requestKey: string
    let draft: NormalizedOperatingMiscExpenseDraft
    try {
      requestKey = requireOperatingMiscRequestKey(key)
      draft = normalizeOperatingMiscExpenseDraft(input)
    }
    catch {
      operatingMiscExpenseFailure(
        OPERATING_MISC_EXPENSE_ERROR_CODES.VALIDATION_FAILED,
        '运营杂费内容无效，请检查类别、结算对象、金额与付款截图',
      )
    }
    const requestKeyHash = hashOperatingMiscExpenseRequestKey(requestKey)
    const requestFingerprint = hashOperatingMiscExpenseRequestFingerprint(context.actorUserId, requestKey, draft)
    const numberFingerprint = hashOperatingMiscExpenseNumberFingerprint(context.actorUserId, requestKey, draft)
    const itemUserIds = [...new Set(draft.items.map(item => item.userId))]

    try {
      const id = await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        await transaction.$executeRaw(Prisma.sql`
          SELECT pg_advisory_xact_lock(
            hashtextextended(${['operating-misc-expense.create:', context.actorUserId, ':', requestKey].join('')}, 0)
          )
        `)
        const previous = await transaction.operatingMiscExpense.findUnique({
          where: { submittedByUserId_requestKeyHash: { submittedByUserId: context.actorUserId, requestKeyHash } },
          select: { id: true, requestFingerprintHash: true },
        })
        if (previous !== null) {
          if (!Buffer.from(previous.requestFingerprintHash).equals(Buffer.from(requestFingerprint))) {
            operatingMiscExpenseFailure(
              OPERATING_MISC_EXPENSE_ERROR_CODES.IDEMPOTENCY_CONFLICT,
              '同一个提交标识已用于不同的运营杂费内容',
              409,
            )
          }
          return previous.id
        }

        const submitter = await transaction.user.findUnique({
          where: { id: context.actorUserId },
          select: { displayName: true },
        })
        const itemUsers = itemUserIds.length === 0
          ? []
          : await transaction.user.findMany({
              where: { id: { in: itemUserIds } },
              select: { id: true, displayName: true, status: true },
            })
        if (itemUsers.length !== itemUserIds.length) {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.VALIDATION_FAILED,
            '存在不可用的结算对象，请刷新后重新选择',
          )
        }
        if (itemUsers.some(user => user.status !== 'ACTIVE')) {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.VALIDATION_FAILED,
            '结算对象已停用，不能作为结算对象',
          )
        }
        const userNames = new Map(itemUsers.map(user => [user.id, user.displayName]))

        await this.documents.attach(transaction, {
          actorUserId: context.actorUserId,
          mediaAssetId: draft.paymentProofMediaAssetId,
        })

        const issuance = await this.numbering.generateScopedInTransaction(transaction, {
          ruleCode: OPERATING_MISC_EXPENSE_NO_RULE_CODE,
          consumerCode: OPERATING_MISC_EXPENSE_NO_CONSUMER_CODE,
          idempotencyKey: [context.actorUserId, ':', requestKey].join(''),
          requestFingerprint: numberFingerprint,
        })
        const expenseId = randomUUID()
        const now = new Date()
        await transaction.operatingMiscExpense.create({
          data: {
            id: expenseId,
            expenseNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            category: draft.category,
            settlementMode: draft.settlementMode,
            totalAmountCny: draft.totalAmountCny,
            remark: draft.remark,
            paymentProofMediaAssetId: draft.paymentProofMediaAssetId,
            status: 'POSTED',
            submittedByUserId: context.actorUserId,
            submittedAt: now,
            requestKeyHash,
            requestFingerprintHash: requestFingerprint,
            version: 1,
          },
        })

        const postingPlans: PostingPlan[] = draft.settlementMode === 'COMPANY_FULL'
          ? [{
              id: randomUUID(),
              userId: null,
              userDisplayName: null,
              amount: draft.totalAmountCny,
              sortOrder: 0,
            }]
          : draft.items.map((item, index) => ({
              id: randomUUID(),
              userId: item.userId,
              userDisplayName: userNames.get(item.userId) ?? null,
              amount: item.amount,
              sortOrder: index,
            }))

        const categoryLabel = OPERATING_MISC_EXPENSE_CATEGORY_LABELS[draft.category]
        const modeLabel = OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS[draft.settlementMode]
        const fundEntries: Array<{ context: FundBusinessTransactionContext, input: PostBusinessEventInput }> = postingPlans.map(plan => {
          const subjectName = plan.userDisplayName ?? submitter?.displayName ?? '财务'
          return {
            context: {
              actorUserId: context.actorUserId,
              consumerCode: OPERATING_MISC_EXPENSE_PAY_CONSUMER_BY_MODE[draft.settlementMode],
              requestId: context.requestId,
              sourceCode: OPERATING_MISC_EXPENSE_FUND_SOURCE,
            },
            input: {
              postingTypeCode: OPERATING_MISC_EXPENSE_POSTING_TYPE_BY_MODE[draft.settlementMode],
              ...(plan.userId === null ? {} : { userId: plan.userId }),
              amount: plan.amount,
              businessId: expenseId,
              businessNo: issuance.number,
              summary: OPERATING_MISC_EXPENSE_SUMMARY,
              source: {
                headline: `${subjectName} · 运营杂费 · ${categoryLabel}`,
                subject: subjectName,
                action: OPERATING_MISC_EXPENSE_SUMMARY,
                documentNo: issuance.number,
                link: { kind: 'OPERATING_MISC_EXPENSE', id: expenseId },
                detail: [
                  { label: '杂费类别', value: categoryLabel },
                  { label: '结算方式', value: modeLabel },
                  ...(draft.remark === null ? [] : [{ label: '备注', value: draft.remark }]),
                ],
              },
              metadata: {
                expenseId,
                postingId: plan.id,
                category: draft.category,
                settlementMode: draft.settlementMode,
              },
              idempotencyKey: `operating-misc-expense:${expenseId}:${plan.id}:pay`,
            },
          }
        })

        await this.funds.lockBusinessEventAccountsInTransaction(transaction, fundEntries)
        const batchIds: string[] = []
        for (const entry of fundEntries) {
          const preview = await this.funds.previewBusinessEventInTransaction(transaction, entry.context, entry.input)
          const posting = await this.funds.postBusinessEventInTransaction(transaction, entry.context, entry.input, preview)
          batchIds.push(posting.batchId)
        }

        await transaction.operatingMiscExpensePosting.createMany({
          data: postingPlans.map((plan, index) => ({
            id: plan.id,
            expenseId,
            userId: plan.userId,
            amount: plan.amount,
            sortOrder: plan.sortOrder,
            fundPostingBatchId: batchIds[index],
          })),
        })

        await this.audit.record(transaction, {
          eventType: AuditEventType.OPERATING_MISC_EXPENSE_POSTED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'OperatingMiscExpense',
          targetId: expenseId,
          metadata: {
            expenseNo: issuance.number,
            category: draft.category,
            settlementMode: draft.settlementMode,
            totalAmountCny: draft.totalAmountCny,
            postingCount: postingPlans.length,
            submittedByUserId: context.actorUserId,
          },
        })

        await this.publishPosted(transaction, {
          expenseId,
          expenseNo: issuance.number,
          category: draft.category,
          settlementMode: draft.settlementMode,
          totalAmountCny: draft.totalAmountCny,
          remark: draft.remark,
          occurredAt: now,
          plans: postingPlans,
          requestedByUserId: context.actorUserId,
        })
        return expenseId
      }, { timeout: 60_000 })
      return await this.queries.get(id)
    }
    catch (error) {
      return mapOperatingMiscExpenseError(error)
    }
  }

  /**
   * 作废：锁记录并逐条反向冲正原资金批次，回填冲正批次号；记录保留原付款事实，
   * 仅追加作废与冲正信息。全部明细与通知在同一事务提交。
   */
  async void(
    context: OperatingMiscExpenseCommandContext,
    id: string,
    input: VoidOperatingMiscExpenseDto,
  ): Promise<OperatingMiscExpenseDto> {
    let reason: string
    try {
      reason = normalizeOperatingMiscExpenseReason(input.reason)
    }
    catch {
      operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.VALIDATION_FAILED, '请填写作废原因')
    }
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        const locks = await transaction.$queryRaw<Array<{ readonly id: string }>>(Prisma.sql`
          SELECT id FROM operating_misc_expenses WHERE id = CAST(${id} AS uuid) FOR UPDATE
        `)
        if (locks.length !== 1) {
          operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.NOT_FOUND, '运营杂费记录不存在', 404)
        }
        const row = await transaction.operatingMiscExpense.findUnique({
          where: { id },
          include: {
            postings: { orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }] },
            submittedBy: { select: { displayName: true } },
          },
        })
        if (row === null) {
          operatingMiscExpenseFailure(OPERATING_MISC_EXPENSE_ERROR_CODES.NOT_FOUND, '运营杂费记录不存在', 404)
        }
        if (row.version !== input.expectedVersion) {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.STATE_CHANGED,
            '运营杂费记录已被其他人处理，请刷新后重试',
            409,
          )
        }
        if (row.status !== 'POSTED') {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.STATUS_NOT_ALLOWED,
            '只有已入账的运营杂费可以作废',
            409,
          )
        }
        if (row.postings.length === 0 || row.postings.some(posting => posting.fundReversalBatchId !== null)) {
          operatingMiscExpenseFailure(
            OPERATING_MISC_EXPENSE_ERROR_CODES.STATE_CHANGED,
            '运营杂费记录缺少可冲正的资金批次，请刷新后核对',
            409,
          )
        }

        for (const posting of row.postings) {
          const reversal = await this.funds.reverseBusinessEventInTransaction(
            transaction,
            {
              actorUserId: context.actorUserId,
              consumerCode: OPERATING_MISC_EXPENSE_VOID_CONSUMER_BY_MODE[row.settlementMode],
              requestId: context.requestId,
              sourceCode: OPERATING_MISC_EXPENSE_FUND_SOURCE,
            },
            {
              originalBatchId: posting.fundPostingBatchId,
              amount: posting.amount.toFixed(2),
              reason,
              idempotencyKey: `operating-misc-expense:${id}:${posting.id}:void`,
            },
          )
          await transaction.operatingMiscExpensePosting.update({
            where: { id: posting.id },
            data: { fundReversalBatchId: reversal.batchId },
          })
        }

        const voidedAt = new Date()
        await transaction.operatingMiscExpense.update({
          where: { id },
          data: {
            status: 'VOIDED',
            voidedAt,
            voidedByUserId: context.actorUserId,
            voidReason: reason,
            version: { increment: 1 },
          },
        })

        await this.audit.record(transaction, {
          eventType: AuditEventType.OPERATING_MISC_EXPENSE_VOIDED,
          outcome: 'SUCCESS',
          actorType: 'USER',
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'OperatingMiscExpense',
          targetId: id,
          metadata: {
            expenseNo: row.expenseNo,
            reason,
            totalAmountCny: row.totalAmountCny.toFixed(2),
            postingCount: row.postings.length,
          },
        })

        await this.publishVoided(transaction, {
          expenseId: id,
          expenseNo: row.expenseNo,
          category: row.category,
          settlementMode: row.settlementMode,
          totalAmountCny: row.totalAmountCny.toFixed(2),
          remark: row.remark,
          reason,
          occurredAt: voidedAt,
          postings: row.postings,
          submitterUserId: row.submittedByUserId,
          version: row.version + 1,
          requestedByUserId: context.actorUserId,
        })
      }, { timeout: 60_000 })
      return await this.queries.get(id)
    }
    catch (error) {
      return mapOperatingMiscExpenseError(error)
    }
  }

  private async publishPosted(
    transaction: Prisma.TransactionClient,
    input: {
      readonly expenseId: string
      readonly expenseNo: string
      readonly category: OperatingMiscExpenseCategoryValue
      readonly settlementMode: OperatingMiscExpenseSettlementModeValue
      readonly totalAmountCny: string
      readonly remark: string | null
      readonly occurredAt: Date
      readonly plans: readonly PostingPlan[]
      readonly requestedByUserId: string
    },
  ): Promise<void> {
    const userPlans = input.plans.filter((plan): plan is PostingPlan & { userId: string } => plan.userId !== null)
    if (userPlans.length === 0) {
      // 公司全担没有个人结算对象，按约定不发个人通知。
      return
    }
    const detailUrl = buildOperatingMiscExpenseDetailUrl(this.appOrigin, input.expenseId)
    const categoryName = OPERATING_MISC_EXPENSE_CATEGORY_LABELS[input.category]
    const settlementModeName = OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS[input.settlementMode]
    for (const plan of userPlans) {
      await this.notifications.publish({
        eventType: 'OPERATING_MISC_EXPENSE_POSTED',
        source: { type: 'OPERATING_MISC_EXPENSE', id: input.expenseId },
        target: { kind: 'USERS', userIds: [plan.userId] },
        variables: {
          expenseNo: input.expenseNo,
          categoryName,
          settlementModeName,
          amount: plan.amount,
          totalAmountCny: input.totalAmountCny,
          expenseRemark: input.remark ?? '',
          occurredAt: notificationTime(input.occurredAt),
          detailUrl,
        },
        dedupeKey: `operating-misc-expense-posted:${input.expenseId}:${plan.userId}:v1`,
        priority: 'NORMAL',
        requestedByUserId: input.requestedByUserId,
      }, { transaction })
    }
  }

  private async publishVoided(
    transaction: Prisma.TransactionClient,
    input: {
      readonly expenseId: string
      readonly expenseNo: string
      readonly category: OperatingMiscExpenseCategoryValue
      readonly settlementMode: OperatingMiscExpenseSettlementModeValue
      readonly totalAmountCny: string
      readonly remark: string | null
      readonly reason: string
      readonly occurredAt: Date
      readonly postings: ReadonlyArray<{
        readonly userId: string | null
        readonly amount: Prisma.Decimal
      }>
      readonly submitterUserId: string
      readonly version: number
      readonly requestedByUserId: string
    },
  ): Promise<void> {
    const detailUrl = buildOperatingMiscExpenseDetailUrl(this.appOrigin, input.expenseId)
    const categoryName = OPERATING_MISC_EXPENSE_CATEGORY_LABELS[input.category]
    const settlementModeName = OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS[input.settlementMode]
    const variablesBase = {
      expenseNo: input.expenseNo,
      categoryName,
      settlementModeName,
      totalAmountCny: input.totalAmountCny,
      expenseRemark: input.remark ?? '',
      reason: input.reason,
      occurredAt: notificationTime(input.occurredAt),
      detailUrl,
    }
    const notified = new Set<string>()
    for (const posting of input.postings) {
      if (posting.userId === null) continue
      notified.add(posting.userId)
      await this.notifications.publish({
        eventType: 'OPERATING_MISC_EXPENSE_VOIDED',
        source: { type: 'OPERATING_MISC_EXPENSE', id: input.expenseId },
        target: { kind: 'USERS', userIds: [posting.userId] },
        variables: { ...variablesBase, amount: posting.amount.toFixed(2) },
        dedupeKey: `operating-misc-expense-voided:${input.expenseId}:${posting.userId}:v${input.version}`,
        priority: 'NORMAL',
        requestedByUserId: input.requestedByUserId,
      }, { transaction })
    }
    if (!notified.has(input.submitterUserId)) {
      await this.notifications.publish({
        eventType: 'OPERATING_MISC_EXPENSE_VOIDED',
        source: { type: 'OPERATING_MISC_EXPENSE', id: input.expenseId },
        target: { kind: 'USERS', userIds: [input.submitterUserId] },
        variables: { ...variablesBase, amount: input.totalAmountCny },
        dedupeKey: `operating-misc-expense-voided:${input.expenseId}:${input.submitterUserId}:v${input.version}`,
        priority: 'NORMAL',
        requestedByUserId: input.requestedByUserId,
      }, { transaction })
    }
  }
}
