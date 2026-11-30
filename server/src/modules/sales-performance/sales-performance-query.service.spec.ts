import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AccessControlService } from '../access-control/access-control.service'
import { Prisma } from '../../generated/prisma/client'
import { SalesPerformanceQueryService } from './sales-performance-query.service'

type PrismaMock = {
  salesOrder: {
    groupBy: jest.Mock
    aggregate: jest.Mock
  }
  user: {
    findMany: jest.Mock
    findUnique: jest.Mock
    count: jest.Mock
  }
  userRole: {
    count: jest.Mock
  }
  salesPerformanceTarget: {
    findUnique: jest.Mock
    findMany: jest.Mock
    aggregate: jest.Mock
  }
  salesPerformanceTargetNotice: {
    findUnique: jest.Mock
  }
}

function createFixture() {
  const prisma: PrismaMock = {
    salesOrder: {
      groupBy: jest.fn(),
      aggregate: jest.fn(),
    },
    user: {
      findMany: jest.fn(),
      findUnique: jest.fn(),
      count: jest.fn(),
    },
    userRole: {
      count: jest.fn().mockResolvedValue(0),
    },
    salesPerformanceTarget: {
      findUnique: jest.fn(),
      findMany: jest.fn(),
      aggregate: jest.fn(),
    },
    salesPerformanceTargetNotice: {
      findUnique: jest.fn().mockResolvedValue(null),
    },
  }
  const access = {
    getPermissionCodes: jest.fn().mockResolvedValue([]),
  }
  return {
    service: new SalesPerformanceQueryService(
      prisma as unknown as PrismaService,
      access as unknown as AccessControlService,
    ),
    prisma,
    access,
  }
}

function person(id: string, displayName: string) {
  return { id, displayName, profile: { avatarUrl: null } }
}

describe('SalesPerformanceQueryService leaderboard', () => {
  it('filters TWD and the three confirmed statuses, then ranks by amount', async () => {
    const { service, prisma } = createFixture()
    prisma.salesOrder.groupBy.mockResolvedValue([
      {
        issuerUserId: 'u1',
        _sum: { agreedTotalAmount: new Prisma.Decimal('1000.00') },
        _count: { _all: 2 },
      },
      {
        issuerUserId: 'u2',
        _sum: { agreedTotalAmount: new Prisma.Decimal('2000.00') },
        _count: { _all: 3 },
      },
    ])
    prisma.user.findMany.mockResolvedValue([
      person('u1', '甲'),
      person('u2', '乙'),
    ])

    const result = await service.leaderboard('MONTH', 'u3', 12)

    expect(result.items.map(item => item.userId)).toEqual(['u2', 'u1'])
    expect(result.items.map(item => item.rank)).toEqual([1, 2])
    expect(result.participantCount).toBe(2)
    expect(result.teamTotalAmount).toBe('3000.00')
    // 非运营人员不在参与人列表中，即使有订单也不参与排名。
    expect(result.currentUser).toBeNull()

    const participantCall = prisma.user.findMany.mock.calls[0] as [{
      where: {
        status: string
        roles: { some: { role: { code: string } } }
      }
    }]
    const participantWhere = participantCall[0].where
    expect(participantWhere).toMatchObject({
      status: 'ACTIVE',
      roles: { some: { role: { code: 'operations_staff' } } },
    })

    const call = prisma.salesOrder.groupBy.mock.calls[0] as [{
      where: {
        currencyCode: string
        orderStatus: { in: string[] }
        orderDate: { gte: Date, lt: Date }
      }
    }]
    const where = call[0].where
    expect(where.currencyCode).toBe('TWD')
    expect(where.orderStatus.in).toEqual([
      'CONFIRMED',
      'PENDING_RECONCILIATION',
      'COMPLETED',
    ])
    expect(where.orderDate.gte).toBeInstanceOf(Date)
    expect(where.orderDate.lt).toBeInstanceOf(Date)
  })

  it('includes active operations staff with no orders in the participant pool', async () => {
    const { service, prisma } = createFixture()
    prisma.salesOrder.groupBy.mockResolvedValue([
      {
        issuerUserId: 'u2',
        _sum: { agreedTotalAmount: new Prisma.Decimal('2000.00') },
        _count: { _all: 3 },
      },
    ])
    prisma.user.findMany.mockResolvedValue([
      person('u1', '甲'),
      person('u2', '乙'),
      person('u3', '丙'),
    ])

    const result = await service.leaderboard('MONTH', 'u3', 12)

    expect(result.items).toHaveLength(3)
    expect(result.participantCount).toBe(3)
    expect(result.teamTotalAmount).toBe('2000.00')
    expect(result.items[0]).toMatchObject({ userId: 'u2', rank: 1, amount: '2000.00' })
    expect(result.items.find(item => item.userId === 'u3')).toMatchObject({
      amount: '0.00',
      orderCount: 0,
    })
    expect(result.currentUser).toMatchObject({
      userId: 'u3',
      amount: '0.00',
      orderCount: 0,
      isCurrentUser: true,
    })
  })

  it('returns the real rank for the current user outside the top limit', async () => {
    const { service, prisma } = createFixture()
    prisma.salesOrder.groupBy.mockResolvedValue([
      {
        issuerUserId: 'u1',
        _sum: { agreedTotalAmount: new Prisma.Decimal('1000.00') },
        _count: { _all: 2 },
      },
      {
        issuerUserId: 'u2',
        _sum: { agreedTotalAmount: new Prisma.Decimal('2000.00') },
        _count: { _all: 3 },
      },
    ])
    prisma.user.findMany.mockResolvedValue([
      person('u1', '甲'),
      person('u2', '乙'),
    ])

    const result = await service.leaderboard('MONTH', 'u1', 1)

    expect(result.items.map(item => item.userId)).toEqual(['u2'])
    expect(result.participantCount).toBe(2)
    expect(result.teamTotalAmount).toBe('3000.00')
    expect(result.currentUser).toMatchObject({
      userId: 'u1',
      rank: 2,
      amount: '1000.00',
      orderCount: 2,
      isCurrentUser: true,
    })
  })
})

describe('SalesPerformanceQueryService current targets', () => {
  it('prompts only an operations participant when the current month target is missing', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTarget.findUnique.mockResolvedValue(null)
    prisma.salesOrder.aggregate.mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal('120000.00') },
    })
    prisma.userRole.count.mockResolvedValue(1)

    const result = await service.currentTargets('u1')

    expect(result.monthly).toBeNull()
    expect(result.annual).toBeNull()
    expect(result.monthlyAchievedAmount).toBe('120000.00')
    expect(result.monthlyProgressPercent).toBeNull()
    expect(result.isParticipant).toBe(true)
    expect(result.shouldPromptMonthly).toBe(true)
  })

  it('returns self editable flags and the pending admin target notice', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTarget.findUnique
      .mockResolvedValueOnce({
        periodType: 'MONTH',
        periodStart: new Date('2026-11-01T00:00:00.000Z'),
        targetAmount: new Prisma.Decimal('500000.00'),
      })
      .mockResolvedValueOnce(null)
    prisma.salesOrder.aggregate
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('100.00') } })
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('100.00') } })
    prisma.userRole.count.mockResolvedValue(1)
    prisma.salesPerformanceTargetNotice.findUnique.mockResolvedValue({
      version: 3,
      changes: [{
        periodType: 'MONTH',
        periodStart: '2026-11-01',
        previousAmount: '400000.00',
        newAmount: '500000.00',
      }],
      changedAt: new Date('2026-11-30T01:00:00.000Z'),
      acknowledgedAt: null,
      changedBy: { displayName: '管理员甲' },
    })

    const result = await service.currentTargets('u1')

    expect(result.monthlySelfEditable).toBe(false)
    expect(result.annualSelfEditable).toBe(true)
    expect(result.pendingTargetUpdate).toEqual({
      version: 3,
      changedAt: '2026-11-30T01:00:00.000Z',
      changedByName: '管理员甲',
      changes: [{
        periodType: 'MONTH',
        periodStart: '2026-11-01',
        previousAmount: '400000.00',
        newAmount: '500000.00',
      }],
    })
  })

  it('does not expose malformed notice changes', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTarget.findUnique.mockResolvedValue(null)
    prisma.salesOrder.aggregate.mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal('0.00') },
    })
    prisma.userRole.count.mockResolvedValue(1)
    prisma.salesPerformanceTargetNotice.findUnique.mockResolvedValue({
      version: 1,
      changes: [{ periodType: 'INVALID' }],
      changedAt: new Date('2026-11-30T01:00:00.000Z'),
      acknowledgedAt: null,
      changedBy: { displayName: '管理员甲' },
    })

    const result = await service.currentTargets('u1')

    expect(result.pendingTargetUpdate).toBeNull()
  })

  it('does not prompt a non-participant even when the current month target is missing', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTarget.findUnique.mockResolvedValue(null)
    prisma.salesOrder.aggregate.mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal('0.00') },
    })
    prisma.userRole.count.mockResolvedValue(0)

    const result = await service.currentTargets('u1')

    expect(result.isParticipant).toBe(false)
    expect(result.shouldPromptMonthly).toBe(false)
    // 没有 read-team 的普通读者仍走本人视角，不得偷偷拿到团队汇总。
    expect(prisma.user.findMany).not.toHaveBeenCalled()
    expect(prisma.salesPerformanceTarget.aggregate).not.toHaveBeenCalled()
  })

  it('returns the operations team sum for a team reader, including disabled participants', async () => {
    const { service, prisma, access } = createFixture()
    prisma.userRole.count.mockResolvedValue(0)
    access.getPermissionCodes.mockResolvedValue([
      'sales-performance:read',
      'sales-performance:read-team',
    ])
    prisma.user.findMany.mockResolvedValue([{ id: 'u1' }, { id: 'u2' }])
    prisma.salesPerformanceTarget.aggregate
      .mockResolvedValueOnce({ _sum: { targetAmount: new Prisma.Decimal('500000.00') } })
      .mockResolvedValueOnce({ _sum: { targetAmount: new Prisma.Decimal('6000000.00') } })
    prisma.salesOrder.aggregate
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('392500.00') } })
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('4700000.00') } })

    const result = await service.currentTargets('team-reader')

    expect(result.isParticipant).toBe(false)
    expect(result.shouldPromptMonthly).toBe(false)
    expect(result.monthly).toMatchObject({
      periodType: 'MONTH',
      targetAmount: '500000.00',
      currencyCode: 'TWD',
    })
    expect(result.annual).toMatchObject({
      periodType: 'YEAR',
      targetAmount: '6000000.00',
    })
    expect(result.monthlyAchievedAmount).toBe('392500.00')
    expect(result.annualAchievedAmount).toBe('4700000.00')
    expect(result.monthlyProgressPercent).toBe('78.5')

    const participantCall = prisma.user.findMany.mock.calls[0] as [{
      where: {
        status?: string
        roles: { some: { role: { code: string } } }
      }
    }]
    // 汇总包含已禁用/离职运营：刻意不加 status 过滤。
    expect(participantCall[0].where.status).toBeUndefined()
    expect(participantCall[0].where.roles).toEqual({
      some: { role: { code: 'operations_staff' } },
    })

    const targetCall = prisma.salesPerformanceTarget.aggregate.mock.calls[0] as [{
      where: {
        userId: { in: string[] }
        periodType: string
      }
    }]
    expect(targetCall[0].where.userId).toEqual({ in: ['u1', 'u2'] })
    expect(targetCall[0].where.periodType).toBe('MONTH')

    const orderCall = prisma.salesOrder.aggregate.mock.calls[0] as [{
      where: {
        issuerUserId: { in: string[] }
        currencyCode: string
        orderStatus: { in: string[] }
      }
    }]
    expect(orderCall[0].where.issuerUserId).toEqual({ in: ['u1', 'u2'] })
    expect(orderCall[0].where.currencyCode).toBe('TWD')
    expect(orderCall[0].where.orderStatus.in).toEqual([
      'CONFIRMED',
      'PENDING_RECONCILIATION',
      'COMPLETED',
    ])
  })

  it('keeps an operations participant on the self view even with team permission', async () => {
    const { service, prisma, access } = createFixture()
    prisma.userRole.count.mockResolvedValue(1)
    access.getPermissionCodes.mockResolvedValue(['sales-performance:read-team'])
    prisma.salesPerformanceTarget.findUnique.mockResolvedValue(null)
    prisma.salesOrder.aggregate.mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal('100.00') },
    })

    const result = await service.currentTargets('ops-user')

    expect(result.isParticipant).toBe(true)
    expect(result.shouldPromptMonthly).toBe(true)
    expect(prisma.user.findMany).not.toHaveBeenCalled()
    expect(prisma.salesPerformanceTarget.aggregate).not.toHaveBeenCalled()
    expect(prisma.salesOrder.aggregate).toHaveBeenCalledTimes(2)
  })

  it('returns null team targets when no operations target is configured', async () => {
    const { service, prisma, access } = createFixture()
    prisma.userRole.count.mockResolvedValue(0)
    access.getPermissionCodes.mockResolvedValue(['sales-performance:read-team'])
    prisma.user.findMany.mockResolvedValue([{ id: 'u1' }])
    prisma.salesPerformanceTarget.aggregate.mockResolvedValue({ _sum: { targetAmount: null } })
    prisma.salesOrder.aggregate.mockResolvedValue({ _sum: { agreedTotalAmount: null } })

    const result = await service.currentTargets('team-reader')

    expect(result.monthly).toBeNull()
    expect(result.annual).toBeNull()
    expect(result.monthlyAchievedAmount).toBe('0.00')
    expect(result.annualAchievedAmount).toBe('0.00')
    expect(result.monthlyProgressPercent).toBeNull()
    expect(result.annualProgressPercent).toBeNull()
  })

  it('computes progress for an operations participant with a target', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTarget.findUnique
      .mockResolvedValueOnce({
        periodType: 'MONTH',
        periodStart: new Date('2026-11-01T00:00:00.000Z'),
        targetAmount: new Prisma.Decimal('500000.00'),
      })
      .mockResolvedValueOnce(null)
    prisma.salesOrder.aggregate
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('392500.00') } })
      .mockResolvedValueOnce({ _sum: { agreedTotalAmount: new Prisma.Decimal('392500.00') } })
    prisma.userRole.count.mockResolvedValue(1)

    const result = await service.currentTargets('u1')

    expect(result.isParticipant).toBe(true)
    expect(result.monthly).toMatchObject({
      periodType: 'MONTH',
      targetAmount: '500000.00',
      currencyCode: 'TWD',
    })
    expect(result.monthlyProgressPercent).toBe('78.5')
    expect(result.shouldPromptMonthly).toBe(false)
  })
})

describe('SalesPerformanceQueryService admin target list', () => {
  it('limits the configurable users to active operations staff', async () => {
    const { service, prisma } = createFixture()
    prisma.user.count.mockResolvedValue(0)
    prisma.user.findMany.mockResolvedValue([])

    const result = await service.adminTargets({ year: 2026 })

    expect(result.items).toEqual([])
    const countCall = prisma.user.count.mock.calls[0] as [{
      where: {
        status: string
        roles: { some: { role: { code: string } } }
      }
    }]
    expect(countCall[0].where).toMatchObject({
      status: 'ACTIVE',
      roles: { some: { role: { code: 'operations_staff' } } },
    })
  })

  it('returns annual and monthly achieved amounts for the selected year', async () => {
    const { service, prisma } = createFixture()
    prisma.user.count.mockResolvedValue(1)
    prisma.user.findMany.mockResolvedValue([{
      id: 'u1',
      displayName: '甲',
      username: 'u1',
      profile: { avatarUrl: null },
    }])
    prisma.salesPerformanceTarget.findMany.mockResolvedValue([
      {
        userId: 'u1',
        periodType: 'YEAR',
        periodStart: new Date('2026-01-01T00:00:00.000Z'),
        targetAmount: new Prisma.Decimal('6000000.00'),
      },
      {
        userId: 'u1',
        periodType: 'MONTH',
        periodStart: new Date('2026-11-01T00:00:00.000Z'),
        targetAmount: new Prisma.Decimal('500000.00'),
      },
    ])
    prisma.salesOrder.groupBy.mockResolvedValue([
      {
        issuerUserId: 'u1',
        orderDate: new Date('2026-11-03T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('300000.00') },
      },
      {
        issuerUserId: 'u1',
        orderDate: new Date('2026-11-05T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('92500.00') },
      },
      {
        issuerUserId: 'u1',
        orderDate: new Date('2026-10-31T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('100000.00') },
      },
    ])

    const result = await service.adminTargets({ year: 2026 })

    expect(result.items[0]?.annualAchievedAmount).toBe('492500.00')
    expect(result.items[0]?.monthlyTargets.find(month => month.month === 10)?.achievedAmount).toBe('100000.00')
    expect(result.items[0]?.monthlyTargets.find(month => month.month === 11)).toMatchObject({
      targetAmount: '500000.00',
      achievedAmount: '392500.00',
    })
    expect(result.items[0]?.monthlyTargets.find(month => month.month === 12)?.achievedAmount).toBe('0.00')

    const orderCall = prisma.salesOrder.groupBy.mock.calls[0] as [{
      where: {
        issuerUserId: { in: string[] }
        currencyCode: string
        orderStatus: { in: string[] }
        orderDate: { gte: Date, lt: Date }
      }
    }]
    expect(orderCall[0].where.issuerUserId).toEqual({ in: ['u1'] })
    expect(orderCall[0].where.currencyCode).toBe('TWD')
    expect(orderCall[0].where.orderStatus.in).toEqual([
      'CONFIRMED',
      'PENDING_RECONCILIATION',
      'COMPLETED',
    ])
  })
})
