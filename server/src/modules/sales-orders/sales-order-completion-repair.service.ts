import { randomUUID } from 'node:crypto'
import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import {
  AuditActorType,
  AuditEventType,
  AuditOutcome,
} from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AuditService } from '../audit/audit.service'
import { assertSalesOrderCompletionReopen } from './domain/sales-order-state-machine'

/**
 * 存量修复：把「已完成但没有任何有效顺联航结算」的订单回退到待对账。
 *
 * 背景：完成口径改为「已签收 + 已付清 + 全部归属对账成员行均已核对并入账」后，
 * 历史上在仅被对账批次覆盖时就被自动完成、且至今没有产生任何有效结算的订单需要回到
 * 待对账，按正常对账流程核对入账后再由自动状态服务推进为已完成。
 *
 * 候选范围（只处理零结算单）：
 * - `orderStatus = COMPLETED` 且不存在 ACTIVE 的 `slh_reconciliation_settlements`；
 * - 已有有效结算（含部分结算）的已完成订单不在此工具范围，保持现状。
 *
 * 约束：
 * - 默认 dry-run，只有 `apply=true` 才写库；每单独立事务，单笔失败不影响其它订单；
 * - 只接受 ACTIVE 的 system_admin 作为操作人，状态历史与审计记在真实人名下；
 * - 事务内锁订单行并重新确认「仍为已完成且仍无有效结算」，避免与对账写路径并发时误回退；
 * - 不发送通知，避免修复历史状态制造推送噪音；
 * - 幂等：已回退或期间产生结算的订单再次运行时会判定跳过。
 */
export interface SalesOrderCompletionRepairOptions {
  /** 是否真正写库；缺省为 dry-run。 */
  readonly apply?: boolean
  /** 单次处理的订单数上限。 */
  readonly limit?: number
  /** 写历史与审计的操作人；必须是 ACTIVE 的 system_admin。 */
  readonly actorUserId: string
}

export type SalesOrderCompletionRepairOutcome = 'REOPENED' | 'SKIPPED'

export interface SalesOrderCompletionRepairItem {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly fromStatus: string
  readonly outcome: SalesOrderCompletionRepairOutcome
}

export interface SalesOrderCompletionRepairResult {
  readonly mode: 'DRY_RUN' | 'APPLY'
  readonly candidates: number
  readonly reopened: number
  readonly skipped: number
  readonly items: readonly SalesOrderCompletionRepairItem[]
}

@Injectable()
export class SalesOrderCompletionRepairService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly audit: AuditService,
  ) {}

  /** 与回填命令一致：操作人必须启用且拥有 system_admin 角色。 */
  private async assertActor(actorUserId: string): Promise<void> {
    const actor = await this.prisma.user.findUnique({
      where: { id: actorUserId },
      select: {
        status: true,
        roles: { select: { role: { select: { code: true } } } },
      },
    })
    const isAdmin = actor?.roles.some(userRole => userRole.role.code === 'system_admin') ?? false
    if (actor === null || actor.status !== 'ACTIVE' || !isAdmin) {
      throw new ApiException(
        HttpStatus.FORBIDDEN,
        'SALES_ORDER_COMPLETION_REPAIR_ACTOR_INVALID',
        '修复操作人必须是启用状态的 system_admin',
      )
    }
  }

  async run(options: SalesOrderCompletionRepairOptions): Promise<SalesOrderCompletionRepairResult> {
    const apply = options.apply === true
    const limit = options.limit ?? 1000
    await this.assertActor(options.actorUserId)
    const candidates = await this.prisma.salesOrder.findMany({
      where: {
        orderStatus: 'COMPLETED',
        reconciliationSettlements: { none: { status: 'ACTIVE' } },
      },
      select: { id: true, orderNo: true, orderStatus: true },
      orderBy: { id: 'asc' },
      take: limit,
    })
    const items: SalesOrderCompletionRepairItem[] = []
    if (!apply) {
      for (const order of candidates) {
        items.push({
          salesOrderId: order.id,
          orderNo: order.orderNo,
          fromStatus: order.orderStatus,
          outcome: 'REOPENED',
        })
      }
      return this.summarize('DRY_RUN', items)
    }
    const context = {
      actorUserId: options.actorUserId,
      requestId: `completion-repair:${randomUUID()}`,
    }
    for (const order of candidates) {
      const outcome = await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        // 与业务写入同序：先锁订单行，再读事务内最新事实（状态与有效结算都可能被并发改变）。
        await tx.$queryRaw(Prisma.sql`SELECT "id" FROM "sales_orders" WHERE "id" = ${order.id}::uuid FOR UPDATE`)
        const current = await tx.salesOrder.findUnique({
          where: { id: order.id },
          select: { id: true, orderStatus: true },
        })
        if (current === null || current.orderStatus !== 'COMPLETED') {
          return 'SKIPPED' as const
        }
        const activeSettlement = await tx.slhReconciliationSettlement.findFirst({
          where: { salesOrderId: order.id, status: 'ACTIVE' },
          select: { id: true },
        })
        if (activeSettlement !== null) {
          return 'SKIPPED' as const
        }
        assertSalesOrderCompletionReopen(current.orderStatus, 'PENDING_RECONCILIATION')
        await tx.salesOrder.update({
          where: { id: order.id },
          data: { orderStatus: 'PENDING_RECONCILIATION', version: { increment: 1 } },
        })
        await tx.salesOrderStatusHistory.create({
          data: {
            salesOrderId: order.id,
            dimension: 'ORDER',
            fromStatus: 'COMPLETED',
            toStatus: 'PENDING_RECONCILIATION',
            reason: '完成口径调整：顺联航对账尚无有效结算，回退待对账',
            changedByUserId: context.actorUserId,
          },
        })
        await this.audit.record(tx, {
          eventType: AuditEventType.SALES_ORDER_ORDER_STATUS_CHANGED,
          outcome: AuditOutcome.SUCCESS,
          actorType: AuditActorType.USER,
          actorUserId: context.actorUserId,
          requestId: context.requestId,
          targetType: 'SALES_ORDER',
          targetId: order.id,
          metadata: {
            automatic: true,
            fromStatus: 'COMPLETED',
            toStatus: 'PENDING_RECONCILIATION',
            trigger: 'COMPLETION_REPAIR',
          },
        })
        return 'REOPENED' as const
      }, { timeout: 60_000 })
      items.push({
        salesOrderId: order.id,
        orderNo: order.orderNo,
        fromStatus: order.orderStatus,
        outcome,
      })
    }
    return this.summarize('APPLY', items)
  }

  private summarize(
    mode: SalesOrderCompletionRepairResult['mode'],
    items: readonly SalesOrderCompletionRepairItem[],
  ): SalesOrderCompletionRepairResult {
    return {
      mode,
      candidates: items.length,
      reopened: items.filter(item => item.outcome === 'REOPENED').length,
      skipped: items.filter(item => item.outcome === 'SKIPPED').length,
      items,
    }
  }
}
