import type { PrismaService } from '../../infrastructure/database/prisma.service'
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
    },
  }
  return {
    service: new SalesPerformanceQueryService(prisma as unknown as PrismaService),
    prisma,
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
})
