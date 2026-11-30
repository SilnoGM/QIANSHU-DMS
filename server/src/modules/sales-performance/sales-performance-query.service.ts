import { Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { PERSON_REFERENCE_SELECT, toPersonReference, type PersonReference } from '../../infrastructure/database/person-reference'
import { AccessControlService } from '../access-control/access-control.service'
import {
  SALES_PERFORMANCE_CURRENCY_CODE,
  SALES_PERFORMANCE_ORDER_STATUSES,
  SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE,
  SALES_PERFORMANCE_READ_TEAM_PERMISSION,
  type SalesPerformancePeriod,
} from './sales-performance.contract'
import type {
  SalesPerformanceAdminTargetListDto,
  SalesPerformanceAdminTargetUserDto,
  SalesPerformanceCurrentTargetsDto,
  SalesPerformanceLeaderboardDto,
  SalesPerformanceLeaderboardItemDto,
  SalesPerformanceMonthlyTargetDto,
  SalesPerformanceTargetAdminListQueryDto,
  SalesPerformanceTargetDto,
  SalesPerformanceTargetNoticeDto,
  SalesPerformanceTargetNoticeResponseDto,
} from './sales-performance.dto'
import {
  compareAmountUnits,
  formatAmountUnits,
  parseAmountUnits,
  parseTargetNoticeChanges,
  periodRange,
  periodStartForYear,
  progressPercent,
  resolveBusinessDateParts,
} from './sales-performance.logic'

const MONTH_NUMBERS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] as const

const TARGET_SELECT = {
  periodType: true,
  periodStart: true,
  targetAmount: true,
} as const satisfies Prisma.SalesPerformanceTargetSelect

type TargetRow = Prisma.SalesPerformanceTargetGetPayload<{
  select: typeof TARGET_SELECT
}>

interface LeaderboardAggregate {
  readonly userId: string
  readonly amount: string
  readonly amountUnits: bigint
  readonly orderCount: number
  readonly person: PersonReference
}

@Injectable()
export class SalesPerformanceQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly access: AccessControlService,
  ) {}

  async currentTargets(userId: string): Promise<SalesPerformanceCurrentTargetsDto> {
    // 运营参与人始终优先看本人；团队汇总只对额外持有 read-team 的只读角色生效。
    const [isParticipant, permissionCodes] = await Promise.all([
      this.isOperationsStaff(userId),
      this.access.getPermissionCodes(userId),
    ])
    if (!isParticipant && permissionCodes.includes(SALES_PERFORMANCE_READ_TEAM_PERMISSION)) {
      return this.teamTargets()
    }
    return this.selfTargets(userId, isParticipant)
  }

  private async selfTargets(
    userId: string,
    isParticipant: boolean,
  ): Promise<SalesPerformanceCurrentTargetsDto> {
    const monthRange = periodRange('MONTH')
    const yearRange = periodRange('YEAR')
    const [monthly, annual, monthlyAggregate, annualAggregate, pendingTargetUpdate] = await Promise.all([
      this.findTarget(userId, 'MONTH', monthRange.periodStart),
      this.findTarget(userId, 'YEAR', yearRange.periodStart),
      this.sumOrders(userId, monthRange),
      this.sumOrders(userId, yearRange),
      this.findPendingNotice(userId),
    ])

    const monthlyAchievedAmount = monthlyAggregate
    const annualAchievedAmount = annualAggregate
    return {
      monthStart: monthRange.periodStart,
      yearStart: yearRange.periodStart,
      monthly: monthly === null ? null : this.toTargetDto(monthly),
      annual: annual === null ? null : this.toTargetDto(annual),
      monthlyAchievedAmount,
      annualAchievedAmount,
      monthlyProgressPercent: progressPercent(monthlyAchievedAmount, monthly?.targetAmount.toFixed(2)),
      annualProgressPercent: progressPercent(annualAchievedAmount, annual?.targetAmount.toFixed(2)),
      isParticipant,
      shouldPromptMonthly: isParticipant && monthly === null,
      monthlySelfEditable: isParticipant && monthly === null,
      annualSelfEditable: isParticipant && annual === null,
      pendingTargetUpdate,
    }
  }

  /**
   * 运营团队汇总：包含已禁用/离职运营人员的历史业绩。
   *
   * 目标与订单使用同一批「当前仍持有运营角色关系」的用户，避免分子分母人群不一致；
   * 不按用户状态过滤是刻意行为，这样离职人员的历史订单仍计入年度达成。
   */
  private async teamTargets(): Promise<SalesPerformanceCurrentTargetsDto> {
    const monthRange = periodRange('MONTH')
    const yearRange = periodRange('YEAR')
    const participants = await this.prisma.user.findMany({
      where: {
        roles: { some: { role: { code: SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE } } },
      },
      select: { id: true },
    })
    const participantIds = participants.map(participant => participant.id)
    const [monthlyTarget, annualTarget, monthlyAchieved, annualAchieved] = await Promise.all([
      this.sumTeamTargets(participantIds, 'MONTH', monthRange.periodStart),
      this.sumTeamTargets(participantIds, 'YEAR', yearRange.periodStart),
      this.sumTeamOrders(participantIds, monthRange),
      this.sumTeamOrders(participantIds, yearRange),
    ])
    const monthly = this.toTeamTargetDto('MONTH', monthRange.periodStart, monthlyTarget)
    const annual = this.toTeamTargetDto('YEAR', yearRange.periodStart, annualTarget)

    return {
      monthStart: monthRange.periodStart,
      yearStart: yearRange.periodStart,
      monthly,
      annual,
      monthlyAchievedAmount: monthlyAchieved,
      annualAchievedAmount: annualAchieved,
      monthlyProgressPercent: progressPercent(monthlyAchieved, monthly?.targetAmount ?? null),
      annualProgressPercent: progressPercent(annualAchieved, annual?.targetAmount ?? null),
      isParticipant: false,
      shouldPromptMonthly: false,
      monthlySelfEditable: false,
      annualSelfEditable: false,
      pendingTargetUpdate: null,
    }
  }

  async targetNotice(userId: string): Promise<SalesPerformanceTargetNoticeResponseDto> {
    return { notice: await this.findPendingNotice(userId) }
  }

  private async findPendingNotice(userId: string): Promise<SalesPerformanceTargetNoticeDto | null> {
    const notice = await this.prisma.salesPerformanceTargetNotice.findUnique({
      where: { userId },
      select: {
        version: true,
        changes: true,
        changedAt: true,
        acknowledgedAt: true,
        changedBy: { select: { displayName: true } },
      },
    })
    if (notice === null || notice.acknowledgedAt !== null) {
      return null
    }
    const changes = parseTargetNoticeChanges(notice.changes)
    if (changes.length === 0) {
      return null
    }
    return {
      version: notice.version,
      changedAt: notice.changedAt.toISOString(),
      changedByName: notice.changedBy.displayName,
      changes,
    }
  }

  async leaderboard(
    period: SalesPerformancePeriod,
    currentUserId: string,
    limit: number,
  ): Promise<SalesPerformanceLeaderboardDto> {
    const range = periodRange(period)
    const [participants, groups] = await Promise.all([
      this.prisma.user.findMany({
        where: {
          status: 'ACTIVE',
          roles: { some: { role: { code: SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE } } },
        },
        select: PERSON_REFERENCE_SELECT,
      }),
      this.prisma.salesOrder.groupBy({
        by: ['issuerUserId'],
        where: {
          currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
          orderStatus: { in: [...SALES_PERFORMANCE_ORDER_STATUSES] },
          orderDate: {
            gte: toDateOnly(range.periodStart),
            lt: toDateOnly(range.nextPeriodStart),
          },
        },
        _sum: { agreedTotalAmount: true },
        _count: { _all: true },
      }),
    ])

    const groupsByUser = new Map(groups.map(group => [group.issuerUserId, group]))
    const rows: LeaderboardAggregate[] = participants.map((user) => {
      const person = toPersonReference(user)
      const group = groupsByUser.get(person.id)
      const amount = group?._sum.agreedTotalAmount?.toFixed(2) ?? '0.00'
      return {
        userId: person.id,
        amount,
        amountUnits: parseAmountUnits(amount),
        orderCount: group?._count._all ?? 0,
        person,
      }
    })

    rows.sort((left, right) => {
      const amountOrder = compareAmountUnits(left.amountUnits, right.amountUnits)
      if (amountOrder !== 0) {
        return -amountOrder
      }
      if (left.orderCount !== right.orderCount) {
        return right.orderCount - left.orderCount
      }
      return left.person.displayName.localeCompare(right.person.displayName)
    })

    const top = rows.slice(0, limit)
    const currentIndex = rows.findIndex(row => row.userId === currentUserId)
    const currentRow = currentIndex >= 0 ? rows[currentIndex] : null
    const items: SalesPerformanceLeaderboardItemDto[] = top.map((row, index) => ({
      rank: index + 1,
      userId: row.userId,
      displayName: row.person.displayName,
      avatarUrl: row.person.avatarUrl,
      amount: row.amount,
      orderCount: row.orderCount,
      isCurrentUser: row.userId === currentUserId,
    }))
    const currentUser = currentRow === null
      ? null
      : {
          rank: currentIndex + 1,
          userId: currentRow.userId,
          displayName: currentRow.person.displayName,
          avatarUrl: currentRow.person.avatarUrl,
          amount: currentRow.amount,
          orderCount: currentRow.orderCount,
          isCurrentUser: true,
        }

    return {
      period,
      periodStart: range.periodStart,
      periodEnd: range.periodEnd,
      currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
      participantCount: rows.length,
      teamTotalAmount: formatAmountUnits(
        rows.reduce((total, row) => total + row.amountUnits, 0n),
      ),
      items,
      currentUser,
    }
  }

  async adminTargets(query: SalesPerformanceTargetAdminListQueryDto): Promise<SalesPerformanceAdminTargetListDto> {
    const year = query.year ?? resolveBusinessDateParts().year
    const page = query.page ?? 1
    const pageSize = query.pageSize ?? 20
    const keyword = query.keyword?.trim() ?? ''
    const where: Prisma.UserWhereInput = {
      status: 'ACTIVE',
      roles: { some: { role: { code: SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE } } },
      ...(keyword === ''
        ? {}
        : {
            OR: [
              { displayName: { contains: keyword, mode: 'insensitive' } },
              { username: { contains: keyword, mode: 'insensitive' } },
            ],
          }),
    }
    const [total, users] = await Promise.all([
      this.prisma.user.count({ where }),
      this.prisma.user.findMany({
        where,
        orderBy: [{ displayName: 'asc' }, { username: 'asc' }],
        skip: (page - 1) * pageSize,
        take: pageSize,
        select: {
          id: true,
          displayName: true,
          username: true,
          profile: { select: { avatarUrl: true } },
        },
      }),
    ])

    if (users.length === 0) {
      return { year, page, pageSize, total, items: [] }
    }

    const yearStart = periodStartForYear(year)
    const nextYearStart = periodStartForYear(year + 1)
    const userIds = users.map(user => user.id)
    const [targets, orderGroups] = await Promise.all([
      this.prisma.salesPerformanceTarget.findMany({
        where: {
          userId: { in: userIds },
          periodStart: {
            gte: toDateOnly(yearStart),
            lt: toDateOnly(nextYearStart),
          },
        },
        select: { userId: true, ...TARGET_SELECT },
      }),
      this.prisma.salesOrder.groupBy({
        by: ['issuerUserId', 'orderDate'],
        where: {
          issuerUserId: { in: userIds },
          currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
          orderStatus: { in: [...SALES_PERFORMANCE_ORDER_STATUSES] },
          orderDate: {
            gte: toDateOnly(yearStart),
            lt: toDateOnly(nextYearStart),
          },
        },
        _sum: { agreedTotalAmount: true },
      }),
    ])
    const targetsByUser = new Map<string, { annual: string | null, months: Map<number, string> }>()
    for (const target of targets) {
      const entry = targetsByUser.get(target.userId) ?? { annual: null, months: new Map<number, string>() }
      if (target.periodType === 'YEAR') {
        entry.annual = target.targetAmount.toFixed(2)
      }
      else {
        entry.months.set(target.periodStart.getUTCMonth() + 1, target.targetAmount.toFixed(2))
      }
      targetsByUser.set(target.userId, entry)
    }
    const achievedByUser = new Map<string, { annual: Prisma.Decimal, months: Map<number, Prisma.Decimal> }>()
    for (const group of orderGroups) {
      const amount = group._sum.agreedTotalAmount ?? new Prisma.Decimal(0)
      const entry = achievedByUser.get(group.issuerUserId) ?? {
        annual: new Prisma.Decimal(0),
        months: new Map<number, Prisma.Decimal>(),
      }
      entry.annual = entry.annual.plus(amount)
      const month = group.orderDate.getUTCMonth() + 1
      entry.months.set(month, (entry.months.get(month) ?? new Prisma.Decimal(0)).plus(amount))
      achievedByUser.set(group.issuerUserId, entry)
    }

    const items: SalesPerformanceAdminTargetUserDto[] = users.map((user) => {
      const entry = targetsByUser.get(user.id)
      const achieved = achievedByUser.get(user.id)
      const monthlyTargets: SalesPerformanceMonthlyTargetDto[] = MONTH_NUMBERS.map(month => ({
        month,
        targetAmount: entry?.months.get(month) ?? null,
        achievedAmount: achieved?.months.get(month)?.toFixed(2) ?? '0.00',
      }))
      return {
        userId: user.id,
        displayName: user.displayName,
        username: user.username,
        avatarUrl: user.profile?.avatarUrl ?? null,
        annualTargetAmount: entry?.annual ?? null,
        annualAchievedAmount: achieved?.annual.toFixed(2) ?? '0.00',
        monthlyTargets,
      }
    })

    return { year, page, pageSize, total, items }
  }

  private async findTarget(
    userId: string,
    periodType: SalesPerformancePeriod,
    periodStart: string,
  ): Promise<TargetRow | null> {
    return this.prisma.salesPerformanceTarget.findUnique({
      where: {
        userId_periodType_periodStart: {
          userId,
          periodType,
          periodStart: toDateOnly(periodStart),
        },
      },
      select: TARGET_SELECT,
    })
  }

  private async sumOrders(
    userId: string,
    range: ReturnType<typeof periodRange>,
  ): Promise<string> {
    const aggregate = await this.prisma.salesOrder.aggregate({
      where: {
        issuerUserId: userId,
        currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
        orderStatus: { in: [...SALES_PERFORMANCE_ORDER_STATUSES] },
        orderDate: {
          gte: toDateOnly(range.periodStart),
          lt: toDateOnly(range.nextPeriodStart),
        },
      },
      _sum: { agreedTotalAmount: true },
    })
    return aggregate._sum.agreedTotalAmount?.toFixed(2) ?? '0.00'
  }

  private async sumTeamTargets(
    userIds: readonly string[],
    periodType: SalesPerformancePeriod,
    periodStart: string,
  ): Promise<string> {
    if (userIds.length === 0) {
      return '0.00'
    }
    const aggregate = await this.prisma.salesPerformanceTarget.aggregate({
      where: {
        userId: { in: [...userIds] },
        periodType,
        periodStart: toDateOnly(periodStart),
      },
      _sum: { targetAmount: true },
    })
    return aggregate._sum.targetAmount?.toFixed(2) ?? '0.00'
  }

  private async sumTeamOrders(
    userIds: readonly string[],
    range: ReturnType<typeof periodRange>,
  ): Promise<string> {
    if (userIds.length === 0) {
      return '0.00'
    }
    const aggregate = await this.prisma.salesOrder.aggregate({
      where: {
        issuerUserId: { in: [...userIds] },
        currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
        orderStatus: { in: [...SALES_PERFORMANCE_ORDER_STATUSES] },
        orderDate: {
          gte: toDateOnly(range.periodStart),
          lt: toDateOnly(range.nextPeriodStart),
        },
      },
      _sum: { agreedTotalAmount: true },
    })
    return aggregate._sum.agreedTotalAmount?.toFixed(2) ?? '0.00'
  }

  private toTeamTargetDto(
    periodType: SalesPerformancePeriod,
    periodStart: string,
    targetAmount: string,
  ): SalesPerformanceTargetDto | null {
    // 目标金额恒大于 0；汇总为 0 表示团队当前周期没有任何目标行。
    if (targetAmount === '0.00') {
      return null
    }
    return {
      periodType,
      periodStart,
      targetAmount,
      currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
    }
  }

  private toTargetDto(row: TargetRow): SalesPerformanceTargetDto {
    return {
      periodType: row.periodType,
      periodStart: row.periodStart.toISOString().slice(0, 10),
      targetAmount: row.targetAmount.toFixed(2),
      currencyCode: SALES_PERFORMANCE_CURRENCY_CODE,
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
}

export function toDateOnly(value: string): Date {
  return new Date(`${value}T00:00:00.000Z`)
}
