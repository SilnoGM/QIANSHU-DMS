import { Injectable } from '@nestjs/common'

import { Prisma } from '../../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
} from '../../../generated/prisma/enums'
import { PrismaService } from '../../../infrastructure/database/prisma.service'
import { ApiException } from '../../../infrastructure/http/api.exception'
import { AuditService } from '../../audit/audit.service'
import { InvoiceRequestService } from '../invoice-request.service'
import {
  INVOICE_AUTO_REVIEW_ACTOR_ID,
  INVOICE_AUTO_REVIEW_DEFAULT_LIMIT,
  INVOICE_AUTO_REVIEW_LEASE_MS,
  INVOICE_AUTO_REVIEW_MAX_LIMIT,
} from './invoice-auto-review.constants'
import {
  classifyInvoiceAutoReviewFailure,
  classifyInvoiceAutoReviewRequest,
  invoiceAutoReviewRetryDelayMs,
  type InvoiceAutoReviewRequestState,
} from './invoice-auto-review.logic'
import { InvoiceAutoReviewService } from './invoice-auto-review.service'

export interface InvoiceAutoReviewScanOptions {
  readonly dryRun: boolean
  readonly limit?: number
  readonly now?: () => Date
}

export interface InvoiceAutoReviewScanSummary {
  readonly status: 'completed'
  readonly dryRun: boolean
  readonly enabled: boolean
  readonly claimed: number
  readonly succeeded: number
  readonly cancelled: number
  readonly retried: number
  readonly failed: number
  readonly candidates: readonly string[]
}

interface ClaimedJob {
  readonly id: string
  readonly invoiceRequestId: string
  readonly requestVersion: number
  readonly attempts: number
}

type AutoReviewStage = 'PREFLIGHT' | 'REVIEW'

interface JobOutcome {
  readonly state: 'SUCCEEDED' | 'CANCELLED' | 'RETRIED' | 'FAILED'
}

const ACTOR_ID = INVOICE_AUTO_REVIEW_ACTOR_ID

function normalizeLimit(value: number | undefined): number {
  if (value === undefined) return INVOICE_AUTO_REVIEW_DEFAULT_LIMIT
  if (!Number.isSafeInteger(value) || value < 1) {
    return INVOICE_AUTO_REVIEW_DEFAULT_LIMIT
  }
  return Math.min(value, INVOICE_AUTO_REVIEW_MAX_LIMIT)
}

function errorCode(error: unknown): string {
  return error instanceof ApiException ? error.code : 'INVOICE_AUTO_REVIEW_UNEXPECTED'
}

function errorMessage(error: unknown): string {
  return error instanceof ApiException ? error.message : '自动审核执行失败'
}

function truncateError(message: string): string {
  return [...message].slice(0, 500).join('')
}

/**
 * 开票审核自动托管扫描任务。
 *
 * 每次运行领取到期任务并调用 InvoiceRequestService.notify，以 DMS 系统托管账号完成
 * 「审核中 → 已通知开票」；成功、并发人工处理和失败转人工的结果都只回写任务表，
 * 待审核通知已在提交时发送，这里失败转人工不再重复发通知。
 */
@Injectable()
export class InvoiceAutoReviewScanService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly autoReview: InvoiceAutoReviewService,
    private readonly commands: InvoiceRequestService,
    private readonly audit: AuditService,
  ) {}

  async run(options: InvoiceAutoReviewScanOptions): Promise<InvoiceAutoReviewScanSummary> {
    const now = options.now?.() ?? new Date()
    const limit = normalizeLimit(options.limit)
    const setting = await this.autoReview.read()

    if (options.dryRun) {
      const candidates = setting.enabled ? await this.listDue(now, limit) : []
      return {
        status: 'completed',
        dryRun: true,
        enabled: setting.enabled,
        claimed: 0,
        succeeded: 0,
        cancelled: 0,
        retried: 0,
        failed: 0,
        candidates,
      }
    }

    if (!setting.enabled) {
      // 关闭端点已取消未开始的任务；这里兜底处理切换与扫描之间的并发窗口。
      await this.prisma.invoiceRequestAutoReviewJob.updateMany({
        where: { state: 'PENDING' },
        data: { state: 'CANCELLED', completedAt: now, leaseExpiresAt: null },
      })
      await this.autoReview.touchLastScan(now)
      return {
        status: 'completed',
        dryRun: false,
        enabled: false,
        claimed: 0,
        succeeded: 0,
        cancelled: 0,
        retried: 0,
        failed: 0,
        candidates: [],
      }
    }

    const jobs = await this.claim(now, limit)
    const counts = { succeeded: 0, cancelled: 0, retried: 0, failed: 0 }
    for (const job of jobs) {
      const outcome = await this.process(job, now)
      if (outcome.state === 'SUCCEEDED') counts.succeeded += 1
      else if (outcome.state === 'CANCELLED') counts.cancelled += 1
      else if (outcome.state === 'RETRIED') counts.retried += 1
      else counts.failed += 1
    }
    await this.autoReview.touchLastScan(now)
    return {
      status: 'completed',
      dryRun: false,
      enabled: true,
      claimed: jobs.length,
      ...counts,
      candidates: [],
    }
  }

  private async listDue(now: Date, limit: number): Promise<string[]> {
    const rows = await this.prisma.$queryRaw<Array<{ invoiceRequestId: string }>>(Prisma.sql`
      SELECT "invoice_request_id" AS "invoiceRequestId"
      FROM "invoice_request_auto_review_jobs"
      WHERE (
          "state" = 'PENDING'::"invoice_auto_review_job_state"
          AND "next_attempt_at" <= ${now}
        )
        OR (
          "state" = 'PROCESSING'::"invoice_auto_review_job_state"
          AND "lease_expires_at" IS NOT NULL
          AND "lease_expires_at" < ${now}
        )
      ORDER BY "next_attempt_at" ASC, "created_at" ASC
      LIMIT ${limit}
    `)
    return rows.map(row => row.invoiceRequestId)
  }

  private async claim(now: Date, limit: number): Promise<ClaimedJob[]> {
    const leaseUntil = new Date(now.getTime() + INVOICE_AUTO_REVIEW_LEASE_MS)
    // 单条语句领取：并发运行靠 SKIP LOCKED 互斥，崩溃导致的 PROCESSING 由租约回收。
    return this.prisma.$queryRaw<ClaimedJob[]>(Prisma.sql`
      WITH candidate AS (
        SELECT "id"
        FROM "invoice_request_auto_review_jobs"
        WHERE (
            "state" = 'PENDING'::"invoice_auto_review_job_state"
            AND "next_attempt_at" <= ${now}
          )
          OR (
            "state" = 'PROCESSING'::"invoice_auto_review_job_state"
            AND "lease_expires_at" IS NOT NULL
            AND "lease_expires_at" < ${now}
          )
        ORDER BY "next_attempt_at" ASC, "created_at" ASC
        LIMIT ${limit}
        FOR UPDATE SKIP LOCKED
      )
      UPDATE "invoice_request_auto_review_jobs" AS job
      SET "state" = 'PROCESSING'::"invoice_auto_review_job_state",
          "lease_expires_at" = ${leaseUntil},
          "attempts" = job."attempts" + 1,
          "updated_at" = ${now}
      FROM candidate
      WHERE job."id" = candidate."id"
      RETURNING
        job."id" AS "id",
        job."invoice_request_id" AS "invoiceRequestId",
        job."request_version" AS "requestVersion",
        job."attempts" AS "attempts"
    `)
  }

  private async loadRequestState(invoiceRequestId: string): Promise<InvoiceAutoReviewRequestState | null> {
    const row = await this.prisma.invoiceRequest.findUnique({
      where: { id: invoiceRequestId },
      select: {
        status: true,
        version: true,
        submittedOnBehalfByUserId: true,
      },
    })
    if (row === null) return null
    return {
      status: row.status,
      version: row.version,
      submittedOnBehalfByUserId: row.submittedOnBehalfByUserId,
    }
  }

  private async process(job: ClaimedJob, now: Date): Promise<JobOutcome> {
    const context = {
      actorUserId: ACTOR_ID,
      // 请求标识复用任务 ID：长度固定、可在审计里与任务一一对应。
      requestId: job.id,
    }
    const state = await this.loadRequestState(job.invoiceRequestId)
    if (state === null) {
      return this.finishFailure(
        job,
        now,
        'PREFLIGHT',
        'INVOICE_REQUEST_NOT_FOUND',
        '开票申请不存在',
        false,
      )
    }
    const preflight = classifyInvoiceAutoReviewRequest(state, job.requestVersion)
    if (preflight.action === 'DONE') {
      await this.markSucceeded(job.id, now)
      return { state: 'SUCCEEDED' }
    }
    if (preflight.action === 'CANCELLED') {
      await this.markCancelled(job.id, now)
      return { state: 'CANCELLED' }
    }
    if (preflight.action === 'BLOCKED') {
      return this.finishFailure(
        job,
        now,
        'PREFLIGHT',
        preflight.code,
        preflight.message,
        preflight.retryable,
      )
    }

    try {
      await this.commands.notify(context, job.invoiceRequestId, {
        expectedVersion: job.requestVersion,
      })
      await this.markSucceeded(job.id, now)
      return { state: 'SUCCEEDED' }
    }
    catch (error) {
      const code = errorCode(error)
      const message = errorMessage(error)
      // 状态冲突后重读：人工已审核/已取消或已重新提交不算失败，避免把并发人工操作记成自动任务错误。
      if (code === 'INVOICE_REQUEST_STATE_CHANGED' || code === 'INVOICE_REQUEST_STATUS_NOT_ALLOWED') {
        const latest = await this.loadRequestState(job.invoiceRequestId)
        if (latest !== null) {
          const recheck = classifyInvoiceAutoReviewRequest(latest, job.requestVersion)
          if (recheck.action === 'DONE') {
            await this.markSucceeded(job.id, now)
            return { state: 'SUCCEEDED' }
          }
          if (recheck.action === 'CANCELLED') {
            await this.markCancelled(job.id, now)
            return { state: 'CANCELLED' }
          }
        }
      }
      return this.finishFailure(
        job,
        now,
        'REVIEW',
        code,
        message,
        classifyInvoiceAutoReviewFailure(code) === 'RETRYABLE',
      )
    }
  }

  private async markSucceeded(jobId: string, now: Date): Promise<void> {
    await this.prisma.invoiceRequestAutoReviewJob.update({
      where: { id: jobId },
      data: {
        state: 'SUCCEEDED',
        completedAt: now,
        leaseExpiresAt: null,
        lastErrorCode: null,
        lastErrorMessage: null,
      },
    })
  }

  private async markCancelled(jobId: string, now: Date): Promise<void> {
    await this.prisma.invoiceRequestAutoReviewJob.update({
      where: { id: jobId },
      data: {
        state: 'CANCELLED',
        completedAt: now,
        leaseExpiresAt: null,
      },
    })
  }

  private async finishFailure(
    job: ClaimedJob,
    now: Date,
    stage: AutoReviewStage,
    code: string,
    message: string,
    retryable: boolean,
  ): Promise<JobOutcome> {
    const delay = retryable ? invoiceAutoReviewRetryDelayMs(job.attempts) : null
    if (delay !== null) {
      await this.prisma.invoiceRequestAutoReviewJob.update({
        where: { id: job.id },
        data: {
          state: 'PENDING',
          nextAttemptAt: new Date(now.getTime() + delay),
          leaseExpiresAt: null,
          lastErrorCode: code.slice(0, 64),
          lastErrorMessage: truncateError(message),
        },
      })
      return { state: 'RETRIED' }
    }

    // 任务终态与审计同事务：审计写不进去时租约到期可重试，不会出现「已转人工但无审计」。
    await this.prisma.$transaction(async (transaction) => {
      await transaction.invoiceRequestAutoReviewJob.update({
        where: { id: job.id },
        data: {
          state: 'FAILED',
          completedAt: now,
          leaseExpiresAt: null,
          lastErrorCode: code.slice(0, 64),
          lastErrorMessage: truncateError(message),
        },
      })
      await this.audit.record(transaction, {
        eventType: AuditEventType.INVOICE_REQUEST_AUTO_REVIEW_FAILED,
        outcome: AuditOutcome.FAILURE,
        actorType: AuditActorType.USER,
        actorUserId: ACTOR_ID,
        requestId: job.id,
        targetType: 'INVOICE_REQUEST',
        targetId: job.invoiceRequestId,
        reasonCode: code.slice(0, 128),
        metadata: {
          stage,
          errorCode: code.slice(0, 128),
          attempts: job.attempts,
        },
      })
    })
    return { state: 'FAILED' }
  }
}
