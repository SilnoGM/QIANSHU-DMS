import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
} from '../../../generated/prisma/enums'
import { PrismaService } from '../../../infrastructure/database/prisma.service'
import { PERSON_REFERENCE_SELECT, toNullablePersonReference } from '../../../infrastructure/database/person-reference'
import { applyTransactionTimeouts } from '../../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../../infrastructure/http/api.exception'
import { AuditService } from '../../audit/audit.service'
import { INVOICE_AUTO_REVIEW_SETTINGS_ID } from './invoice-auto-review.constants'
import type { InvoiceAutoReviewSettingDto } from './invoice-auto-review.dto'

const REQUEST_ID_MAXIMUM_CODE_POINTS = 64
const ACTOR_UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

/** 开票自动托管设置读写与任务入队的可信命令上下文。 */
export interface InvoiceAutoReviewContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface InvoiceAutoReviewUpdateInput {
  readonly enabled: boolean
  readonly expectedVersion: number
}

function internalError(): ApiException {
  return new ApiException(
    HttpStatus.INTERNAL_SERVER_ERROR,
    'INTERNAL_ERROR',
    '服务器内部错误',
  )
}

function validateContext(
  context: InvoiceAutoReviewContext,
): InvoiceAutoReviewContext {
  if (
    typeof context.actorUserId !== 'string'
    || !ACTOR_UUID_V4_PATTERN.test(context.actorUserId)
    || typeof context.requestId !== 'string'
    || context.requestId.length < 1
    || [...context.requestId].length > REQUEST_ID_MAXIMUM_CODE_POINTS
  ) {
    throw internalError()
  }
  return context
}

function normalizeUpdateInput(input: unknown): InvoiceAutoReviewUpdateInput {
  if (input === null || typeof input !== 'object' || Array.isArray(input)) {
    throw new ApiException(422, 'VALIDATION_FAILED', '请求参数不合法')
  }
  const body = input as Record<string, unknown>
  if (Object.keys(body).some(key => !['enabled', 'expectedVersion'].includes(key))) {
    throw new ApiException(422, 'VALIDATION_FAILED', '请求参数不合法')
  }
  if (typeof body.enabled !== 'boolean') {
    throw new ApiException(422, 'VALIDATION_FAILED', 'enabled 必须是布尔值')
  }
  if (
    typeof body.expectedVersion !== 'number'
    || !Number.isSafeInteger(body.expectedVersion)
    || body.expectedVersion < 1
  ) {
    throw new ApiException(422, 'VALIDATION_FAILED', 'expectedVersion 必须是正整数')
  }
  return { enabled: body.enabled, expectedVersion: body.expectedVersion }
}

/**
 * 开票审核自动托管设置与任务入队。
 *
 * 开关只影响此后提交或重新提交的开票申请；任务与申请单在同一事务落库，
 * 失败时由扫描任务按退避重试并最终转人工。
 */
@Injectable()
export class InvoiceAutoReviewService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  /**
   * 提交事务开始前读取快照：值在本次请求内固定，保证「是否入队」与
   * 审计记录一致，也避免与管理员切换开关产生额外锁冲突。
   */
  async isEnabled(): Promise<boolean> {
    const row = await this.prisma.invoiceAutoReviewSettings.findUnique({
      where: { id: INVOICE_AUTO_REVIEW_SETTINGS_ID },
      select: { enabled: true },
    })
    return row?.enabled === true
  }

  /** 与提交/重新提交同一事务写入，保证「申请单进入待审核」与「任务存在」原子一致。 */
  async enqueueForRequest(
    transaction: Prisma.TransactionClient,
    invoiceRequestId: string,
    requestVersion: number,
  ): Promise<void> {
    await transaction.invoiceRequestAutoReviewJob.create({
      data: { invoiceRequestId, requestVersion },
    })
  }

  /** 退回或取消时取消该申请单尚未开始的自动任务；处理中的任务由扫描预检兜底。 */
  async cancelPendingForRequest(
    transaction: Prisma.TransactionClient,
    invoiceRequestId: string,
  ): Promise<void> {
    await transaction.invoiceRequestAutoReviewJob.updateMany({
      where: { invoiceRequestId, state: 'PENDING' },
      data: {
        state: 'CANCELLED',
        completedAt: new Date(),
        leaseExpiresAt: null,
      },
    })
  }

  async read(): Promise<InvoiceAutoReviewSettingDto> {
    const [row, pendingJobCount, failedJobCount] = await Promise.all([
      this.prisma.invoiceAutoReviewSettings.findUnique({
        where: { id: INVOICE_AUTO_REVIEW_SETTINGS_ID },
        select: {
          enabled: true,
          version: true,
          updatedAt: true,
          lastScanAt: true,
          updatedBy: { select: PERSON_REFERENCE_SELECT },
        },
      }),
      this.prisma.invoiceRequestAutoReviewJob.count({
        where: { state: { in: ['PENDING', 'PROCESSING'] } },
      }),
      this.prisma.invoiceRequestAutoReviewJob.count({
        where: { state: 'FAILED' },
      }),
    ])
    if (row === null) throw internalError()
    return {
      enabled: row.enabled,
      version: row.version,
      updatedAt: row.updatedAt.toISOString(),
      updatedBy: toNullablePersonReference(row.updatedBy),
      lastScanAt: row.lastScanAt?.toISOString() ?? null,
      pendingJobCount,
      failedJobCount,
    }
  }

  async update(
    context: InvoiceAutoReviewContext,
    input: unknown,
  ): Promise<InvoiceAutoReviewSettingDto> {
    const trusted = validateContext(context)
    const command = normalizeUpdateInput(input)
    await this.prisma.$transaction(async (transaction) => {
      await applyTransactionTimeouts(transaction)
      // 行锁保证并发切换只有一个版本推进；版本不一致由调用方刷新后重试。
      const rows = await transaction.$queryRaw<Array<{ enabled: boolean, version: number }>>(
        Prisma.sql`
          SELECT "enabled", "version"
          FROM "invoice_auto_review_settings"
          WHERE "id" = ${INVOICE_AUTO_REVIEW_SETTINGS_ID}
          FOR UPDATE
        `,
      )
      const current = rows[0]
      if (current === undefined) throw internalError()
      if (current.version !== command.expectedVersion) {
        throw new ApiException(
          HttpStatus.CONFLICT,
          'INVOICE_AUTO_REVIEW_STATE_CHANGED',
          '自动托管设置已变化，请刷新后重试',
        )
      }
      if (current.enabled === command.enabled) return
      await transaction.invoiceAutoReviewSettings.update({
        where: { id: INVOICE_AUTO_REVIEW_SETTINGS_ID },
        data: {
          enabled: command.enabled,
          version: { increment: 1 },
          updatedByUserId: trusted.actorUserId,
        },
      })
      // 关闭即停止未开始的任务；处理中的任务让本轮跑完，预检与事务校验可安全续跑。
      if (!command.enabled) {
        await transaction.invoiceRequestAutoReviewJob.updateMany({
          where: { state: 'PENDING' },
          data: {
            state: 'CANCELLED',
            completedAt: new Date(),
            leaseExpiresAt: null,
          },
        })
      }
      await this.audit.record(transaction, {
        eventType: AuditEventType.INVOICE_AUTO_REVIEW_SETTING_UPDATED,
        outcome: AuditOutcome.SUCCESS,
        actorType: AuditActorType.USER,
        actorUserId: trusted.actorUserId,
        requestId: trusted.requestId,
        targetType: 'INVOICE_AUTO_REVIEW_SETTING',
        targetId: INVOICE_AUTO_REVIEW_SETTINGS_ID,
        metadata: {
          enabled: command.enabled,
          previousEnabled: current.enabled,
        },
      })
    })
    return this.read()
  }

  /**
   * 心跳只写 last_scan_at，绕过 Prisma 的 @updatedAt，避免设置页把每分钟的
   * 扫描误报成「设置最后修改时间」。
   */
  async touchLastScan(at: Date): Promise<void> {
    await this.prisma.$executeRaw(Prisma.sql`
      UPDATE "invoice_auto_review_settings"
      SET "last_scan_at" = ${at}
      WHERE "id" = ${INVOICE_AUTO_REVIEW_SETTINGS_ID}
    `)
  }
}

/** 直接构造开票命令服务的测试夹具默认关闭自动托管；Nest 运行时会注入真实服务。 */
export const noopInvoiceAutoReview = {
  isEnabled: () => Promise.resolve(false),
  enqueueForRequest: () => Promise.resolve(),
  cancelPendingForRequest: () => Promise.resolve(),
} as unknown as InvoiceAutoReviewService
