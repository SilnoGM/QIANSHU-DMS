import { HttpStatus, Injectable } from '@nestjs/common'

import type { Prisma } from '../../generated/prisma/client'
import { AuditActorType, AuditEventType, AuditOutcome } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import { SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE } from './sales-performance.contract'
import {
  currentPeriodStart,
  normalizeTargetAmount,
  periodStartForYear,
  periodStartForYearMonth,
  type SalesPerformanceTargetChange,
  SalesPerformanceValidationError,
} from './sales-performance.logic'
import type {
  SalesPerformanceTargetAdminUpdateDto,
  SalesPerformanceTargetSelfUpdateDto,
} from './sales-performance.dto'

export interface SalesPerformanceCommandContext {
  readonly actorUserId: string
  readonly requestId: string
}

interface TargetWrite {
  readonly periodType: 'MONTH' | 'YEAR'
  readonly periodStart: string
  readonly targetAmount: string | null
}

interface TargetWriteOptions {
  readonly allowOverwrite: boolean
  readonly notifyAdminChange: boolean
}

@Injectable()
export class SalesPerformanceCommandService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  async updateSelf(
    context: SalesPerformanceCommandContext,
    input: SalesPerformanceTargetSelfUpdateDto,
  ): Promise<void> {
    if (!await this.isOperationsStaff(context.actorUserId)) {
      throw new ApiException(
        HttpStatus.FORBIDDEN,
        'SALES_PERFORMANCE_PARTICIPANT_ONLY',
        '仅运营人员可设置业绩目标',
      )
    }
    const monthlyProvided = input.monthlyTargetAmount !== undefined
    const annualProvided = input.annualTargetAmount !== undefined
    if (!monthlyProvided && !annualProvided) {
      throw new ApiException(
        HttpStatus.UNPROCESSABLE_ENTITY,
        'SALES_PERFORMANCE_TARGET_INVALID',
        '至少需要提供一项目标',
      )
    }

    const writes: TargetWrite[] = []
    if (monthlyProvided) {
      writes.push({
        periodType: 'MONTH',
        periodStart: currentPeriodStart('MONTH'),
        targetAmount: this.normalizeOptionalAmount(input.monthlyTargetAmount),
      })
    }
    if (annualProvided) {
      writes.push({
        periodType: 'YEAR',
        periodStart: currentPeriodStart('YEAR'),
        targetAmount: this.normalizeOptionalAmount(input.annualTargetAmount),
      })
    }

    await this.writeTargets(context, context.actorUserId, writes, {
      allowOverwrite: false,
      notifyAdminChange: false,
    })
  }

  async updateForUser(
    context: SalesPerformanceCommandContext,
    targetUserId: string,
    input: SalesPerformanceTargetAdminUpdateDto,
  ): Promise<void> {
    const targetUser = await this.prisma.user.findUnique({
      where: { id: targetUserId },
      select: {
        id: true,
        roles: {
          where: { role: { code: SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE } },
          select: { userId: true },
        },
      },
    })
    if (targetUser === null || targetUser.roles.length === 0) {
      throw new ApiException(
        HttpStatus.NOT_FOUND,
        'SALES_PERFORMANCE_TARGET_USER_NOT_FOUND',
        '目标用户不存在或不是运营人员',
      )
    }

    const annualProvided = input.annualTargetAmount !== undefined
    const monthlyProvided = input.monthlyTargets !== undefined
    if (!annualProvided && !monthlyProvided) {
      throw new ApiException(
        HttpStatus.UNPROCESSABLE_ENTITY,
        'SALES_PERFORMANCE_TARGET_INVALID',
        '至少需要提供一项目标',
      )
    }

    const writes: TargetWrite[] = []
    if (annualProvided) {
      writes.push({
        periodType: 'YEAR',
        periodStart: periodStartForYear(input.year),
        targetAmount: this.normalizeOptionalAmount(input.annualTargetAmount),
      })
    }
    if (monthlyProvided) {
      const seenMonths = new Set<number>()
      for (const monthly of input.monthlyTargets ?? []) {
        if (seenMonths.has(monthly.month)) {
          throw new ApiException(
            HttpStatus.UNPROCESSABLE_ENTITY,
            'SALES_PERFORMANCE_TARGET_INVALID',
            '月度目标月份不能重复',
          )
        }
        seenMonths.add(monthly.month)
        writes.push({
          periodType: 'MONTH',
          periodStart: periodStartForYearMonth(input.year, monthly.month),
          targetAmount: this.normalizeOptionalAmount(monthly.targetAmount),
        })
      }
    }

    await this.writeTargets(context, targetUserId, writes, {
      allowOverwrite: true,
      notifyAdminChange: true,
    })
  }

  private async writeTargets(
    context: SalesPerformanceCommandContext,
    targetUserId: string,
    writes: readonly TargetWrite[],
    options: TargetWriteOptions,
  ): Promise<void> {
    try {
      await this.prisma.$transaction(async (transaction) => {
        await applyTransactionTimeouts(transaction)
        // 自助锁定检查与管理员确认提醒共用同一把事务锁，避免同一用户并发写入互相覆盖。
        await transaction.$queryRaw`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${`sales-performance.target:${targetUserId}`}, 0))`
        const changedPeriods: string[] = []
        const changes: SalesPerformanceTargetChange[] = []

        for (const write of writes) {
          const key = `${write.periodType}:${write.periodStart}`
          const existing = await transaction.salesPerformanceTarget.findUnique({
            where: {
              userId_periodType_periodStart: {
                userId: targetUserId,
                periodType: write.periodType,
                periodStart: new Date(`${write.periodStart}T00:00:00.000Z`),
              },
            },
            select: { targetAmount: true },
          })

          const existingAmount = existing?.targetAmount.toFixed(2) ?? null
          const nextAmount = write.targetAmount
          if (existingAmount === nextAmount) {
            continue
          }

          // 自助更新只允许首次设置；已有目标的不同金额与清除都只能由管理员操作。
          if (!options.allowOverwrite && existing !== null) {
            throw new ApiException(
              HttpStatus.CONFLICT,
              'SALES_PERFORMANCE_TARGET_LOCKED',
              '业绩目标已锁定，如需调整请联系管理员',
            )
          }

          changes.push({
            periodType: write.periodType,
            periodStart: write.periodStart,
            previousAmount: existingAmount,
            newAmount: nextAmount,
          })

          if (nextAmount === null) {
            await transaction.salesPerformanceTarget.delete({
              where: {
                userId_periodType_periodStart: {
                  userId: targetUserId,
                  periodType: write.periodType,
                  periodStart: new Date(`${write.periodStart}T00:00:00.000Z`),
                },
              },
            })
          }
          else {
            await transaction.salesPerformanceTarget.upsert({
              where: {
                userId_periodType_periodStart: {
                  userId: targetUserId,
                  periodType: write.periodType,
                  periodStart: new Date(`${write.periodStart}T00:00:00.000Z`),
                },
              },
              create: {
                userId: targetUserId,
                periodType: write.periodType,
                periodStart: new Date(`${write.periodStart}T00:00:00.000Z`),
                targetAmount: nextAmount,
                createdByUserId: context.actorUserId,
                updatedByUserId: context.actorUserId,
              },
              update: {
                targetAmount: nextAmount,
                updatedByUserId: context.actorUserId,
              },
            })
          }
          changedPeriods.push(key)
        }

        if (changedPeriods.length === 0) {
          return
        }

        await this.audit.record(transaction, {
          eventType: AuditEventType.SALES_PERFORMANCE_TARGET_UPDATED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'User',
          targetId: targetUserId,
          metadata: {
            // 审计元数据只接受标量；用逗号串联周期，避免数组被全局校验拒绝。
            periods: changedPeriods.join(','),
          },
        })

        if (options.notifyAdminChange) {
          const changedAt = new Date()
          const changesJson = changes as unknown as Prisma.InputJsonValue
          await transaction.salesPerformanceTargetNotice.upsert({
            where: { userId: targetUserId },
            create: {
              userId: targetUserId,
              version: 1,
              changes: changesJson,
              changedByUserId: context.actorUserId,
              changedAt,
            },
            update: {
              version: { increment: 1 },
              changes: changesJson,
              changedByUserId: context.actorUserId,
              changedAt,
              acknowledgedAt: null,
            },
          })
        }
      })
    }
    catch (error) {
      if (error instanceof SalesPerformanceValidationError) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          error.code,
          error.message,
        )
      }
      throw error
    }
  }

  async acknowledgeNotice(
    context: SalesPerformanceCommandContext,
    version: number,
  ): Promise<void> {
    const stale = (): ApiException => new ApiException(
      HttpStatus.CONFLICT,
      'SALES_PERFORMANCE_TARGET_NOTICE_STALE',
      '业绩目标已再次调整，请刷新后重新确认',
    )
    const notice = await this.prisma.salesPerformanceTargetNotice.findUnique({
      where: { userId: context.actorUserId },
      select: { version: true, acknowledgedAt: true },
    })
    if (notice === null || notice.version !== version) {
      throw stale()
    }
    if (notice.acknowledgedAt !== null) {
      return
    }
    const result = await this.prisma.salesPerformanceTargetNotice.updateMany({
      where: {
        userId: context.actorUserId,
        version,
        acknowledgedAt: null,
      },
      data: { acknowledgedAt: new Date() },
    })
    if (result.count === 0) {
      throw stale()
    }
  }

  private async isOperationsStaff(userId: string): Promise<boolean> {
    const count = await this.prisma.userRole.count({
      where: {
        userId,
        role: { code: SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE },
      },
    })
    return count > 0
  }

  private normalizeOptionalAmount(value: string | null | undefined): string | null {
    if (value === undefined) {
      return null
    }
    if (value === null) {
      return null
    }
    try {
      return normalizeTargetAmount(value)
    }
    catch (error) {
      if (error instanceof SalesPerformanceValidationError) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          error.code,
          error.message,
        )
      }
      throw error
    }
  }
}
