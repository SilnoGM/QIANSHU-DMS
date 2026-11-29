import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { Prisma } from '../../generated/prisma/client'
import type { AccessControlService } from '../access-control/access-control.service'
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
    salesPerformanceTarget: {
      findUnique: jest.fn(),
      findMany: jest.fn(),
    },
  }
  const accessControl = {
    getPermissionCodes: jest.fn(),
  }
  return {
    service: new SalesPerformanceQueryService(
      prisma as unknown as PrismaService,
      accessControl as unknown as AccessControlService,
    ),
    prisma,
    accessControl,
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
    prisma.user.findUnique.mockResolvedValue(person('u3', '丙'))

    const result = await service.leaderboard('MONTH', 'u3', 12)

    expect(result.items.map(item => item.userId)).toEqual(['u2', 'u1'])
    expect(result.items.map(item => item.rank)).toEqual([1, 2])
    expect(result.currentUser).toMatchObject({
      userId: 'u3',
      rank: null,
      amount: '0.00',
      orderCount: 0,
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
  it('prompts only a sales participant when the current month target is missing', async () => {
    const { service, prisma, accessControl } = createFixture()
    prisma.salesPerformanceTarget.findUnique.mockResolvedValue(null)
    prisma.salesOrder.aggregate.mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal('120000.00') },
    })
    accessControl.getPermissionCodes.mockResolvedValue([
      'sales-performance:read',
      'sales-orders:create',
    ])

    const result = await service.currentTargets('u1')

    expect(result.monthly).toBeNull()
    expect(result.annual).toBeNull()
    expect(result.monthlyAchievedAmount).toBe('120000.00')
    expect(result.monthlyProgressPercent).toBeNull()
    expect(result.shouldPromptMonthly).toBe(true)
  })

  it('does not prompt a non-participant and computes progress from the target', async () => {
    const { service, prisma, accessControl } = createFixture()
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
    accessControl.getPermissionCodes.mockResolvedValue(['sales-performance:read'])

    const result = await service.currentTargets('u1')

    expect(result.monthly).toMatchObject({
      periodType: 'MONTH',
      targetAmount: '500000.00',
      currencyCode: 'TWD',
    })
    expect(result.monthlyProgressPercent).toBe('78.5')
    expect(result.shouldPromptMonthly).toBe(false)
  })
})
