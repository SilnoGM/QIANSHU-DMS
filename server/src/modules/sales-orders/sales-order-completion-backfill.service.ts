import { randomUUID } from 'node:crypto'
import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { readSalesOrderReconciliationCoverage } from './domain/sales-order-reconciliation-state'
import { SalesOrderAutomaticStateService } from './sales-order-automatic-state.service'

/**
 * 存量修复：把「已签收 + 已付清」但停在已确认/待对账的订单重放一次完成判定。
 *
 * 当前完成判定：已签收 + 已付清 + 全部归属对账成员行均已核对并入账（ACTIVE 结算且
 * fund_posted_at 非空或所属批次已完成）。工具按当前事实重算：满足完成条件的推到已完成，
 * 已确认且已签收付清的推进到待对账，其余保持跳过。
 *
 * 约束：
 * - 默认 dry-run，只有 `--apply` 才写库；每单独立事务，单笔失败不影响其它订单；
 * - 必须指定操作人（ACTIVE 且 system_admin）：状态历史与审计记在真实人名下；
 * - 默认静音完成通知，避免一次性重放几十上百单制造推送噪音；
 * - 幂等：已完成/已不再付清的订单会被判定跳过，不会重复写历史。
 */
export interface SalesOrderCompletionBackfillOptions {
  /** 是否真正写库；缺省为 dry-run。 */
  readonly apply?: boolean
  /** 单次处理的订单数上限。 */
  readonly limit?: number
  /** 写历史与审计的操作人；必须是 ACTIVE 的 system_admin。 */
  readonly actorUserId: string
  /** 是否逐单发送「订单已完成」通知；缺省静音。 */
  readonly notify?: boolean
}

export type SalesOrderCompletionBackfillOutcome
  = | 'COMPLETED'
    | 'PENDING_RECONCILIATION'
    | 'SKIPPED'

export interface SalesOrderCompletionBackfillItem {
  readonly salesOrderId: string
  readonly orderNo: string
  readonly fromStatus: string
  readonly covered: boolean
  readonly allLinesPosted: boolean
  readonly outcome: SalesOrderCompletionBackfillOutcome
}

export interface SalesOrderCompletionBackfillResult {
  readonly mode: 'DRY_RUN' | 'APPLY'
  readonly candidates: number
  readonly completed: number
  readonly advancedToReconciliation: number
  readonly skipped: number
  readonly items: readonly SalesOrderCompletionBackfillItem[]
}

@Injectable()
export class SalesOrderCompletionBackfillService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly automaticState: SalesOrderAutomaticStateService,
  ) {}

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
        'SALES_ORDER_COMPLETION_BACKFILL_ACTOR_INVALID',
        '修复操作人必须是启用状态的 system_admin',
      )
    }
  }

  async run(options: SalesOrderCompletionBackfillOptions): Promise<SalesOrderCompletionBackfillResult> {
    const apply = options.apply === true
    const limit = options.limit ?? 1000
    await this.assertActor(options.actorUserId)
    const candidates = await this.prisma.salesOrder.findMany({
      where: {
        orderStatus: { in: ['CONFIRMED', 'PENDING_RECONCILIATION'] },
        fulfillmentStatus: 'SIGNED',
        paymentStatus: 'PAID',
      },
      select: { id: true, orderNo: true, orderStatus: true },
      orderBy: { id: 'asc' },
      take: limit,
    })
    const coverage = await readSalesOrderReconciliationCoverage(
      this.prisma,
      candidates.map(order => order.id),
    )
    const items: SalesOrderCompletionBackfillItem[] = []
    if (!apply) {
      for (const order of candidates) {
        const state = coverage.get(order.id)
        const covered = state?.covered === true
        const allLinesPosted = state?.allLinesPosted === true
        // 预览必须与执行同口径：已待对账但尚未全部核对入账的订单不会产生状态变化
        // （执行时是 SKIPPED），只有「已确认」才会被推进到待对账；全部行核对入账才完成。
        const outcome: SalesOrderCompletionBackfillOutcome = allLinesPosted
          ? 'COMPLETED'
          : order.orderStatus === 'CONFIRMED' ? 'PENDING_RECONCILIATION' : 'SKIPPED'
        items.push({
          salesOrderId: order.id,
          orderNo: order.orderNo,
          fromStatus: order.orderStatus,
          covered,
          allLinesPosted,
          outcome,
        })
      }
      return this.summarize('DRY_RUN', items)
    }
    const context = {
      actorUserId: options.actorUserId,
      requestId: `completion-backfill:${randomUUID()}`,
    }
    for (const order of candidates) {
      const state = coverage.get(order.id)
      const covered = state?.covered === true
      const allLinesPosted = state?.allLinesPosted === true
      const outcome = await this.prisma.$transaction(async (tx) => {
        await applyTransactionTimeouts(tx)
        // 与业务写入同序：先锁订单行，再读事务内最新事实。
        await tx.$queryRaw(Prisma.sql`SELECT "id" FROM "sales_orders" WHERE "id" = ${order.id}::uuid FOR UPDATE`)
        const advanced = await this.automaticState.advanceWhenEligible(
          tx,
          context,
          order.id,
          'COMPLETION_BACKFILL',
          { notify: options.notify === true },
        )
        return advanced === 'NONE' ? 'SKIPPED' as const : advanced
      }, { timeout: 60_000 })
      items.push({
        salesOrderId: order.id,
        orderNo: order.orderNo,
        fromStatus: order.orderStatus,
        covered,
        allLinesPosted,
        outcome,
      })
    }
    return this.summarize('APPLY', items)
  }

  private summarize(
    mode: SalesOrderCompletionBackfillResult['mode'],
    items: readonly SalesOrderCompletionBackfillItem[],
  ): SalesOrderCompletionBackfillResult {
    return {
      mode,
      candidates: items.length,
      completed: items.filter(item => item.outcome === 'COMPLETED').length,
      advancedToReconciliation: items.filter(item => item.outcome === 'PENDING_RECONCILIATION').length,
      skipped: items.filter(item => item.outcome === 'SKIPPED').length,
      items,
    }
  }
}
