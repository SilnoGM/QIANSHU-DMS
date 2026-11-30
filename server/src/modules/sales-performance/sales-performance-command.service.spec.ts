import { HttpStatus } from '@nestjs/common'

import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { AuditEventType } from '../../generated/prisma/enums'
import { ApiException } from '../../infrastructure/http/api.exception'
import { SalesPerformanceCommandService } from './sales-performance-command.service'

const ACTOR_ID = '00000000-0000-4000-8000-000000000001'
const TARGET_USER_ID = '00000000-0000-4000-8000-000000000002'

interface AuditRecordInput {
  readonly eventType: unknown
  readonly metadata: { readonly periods?: unknown }
}

function firstAuditInput(audit: { record: jest.Mock }): AuditRecordInput {
  const call = audit.record.mock.calls[0] as [unknown, AuditRecordInput] | undefined
  if (call === undefined) {
    throw new Error('audit.record was not called')
  }
  return call[1]
}

function createFixture(existing: { targetAmount: { toFixed: () => string } } | null = null) {
  const transaction = {
    $queryRaw: jest.fn().mockResolvedValue([]),
    salesPerformanceTarget: {
      findUnique: jest.fn().mockResolvedValue(existing),
      upsert: jest.fn().mockResolvedValue({}),
      delete: jest.fn().mockResolvedValue({}),
    },
    salesPerformanceTargetNotice: {
      upsert: jest.fn().mockResolvedValue({}),
    },
  }
  const prisma = {
    $transaction: jest.fn(async (callback: (client: typeof transaction) => Promise<unknown>) => callback(transaction)),
    user: {
      findUnique: jest.fn().mockResolvedValue({
        id: TARGET_USER_ID,
        roles: [{ userId: TARGET_USER_ID }],
      }),
    },
    userRole: {
      count: jest.fn().mockResolvedValue(1),
    },
    salesPerformanceTargetNotice: {
      findUnique: jest.fn().mockResolvedValue(null),
      updateMany: jest.fn().mockResolvedValue({ count: 0 }),
    },
  }
  const audit = { record: jest.fn().mockResolvedValue({}) }
  return {
    service: new SalesPerformanceCommandService(
      prisma as unknown as PrismaService,
      audit,
    ),
    prisma,
    transaction,
    audit,
  }
}

describe('SalesPerformanceCommandService', () => {
  it('upserts the current month target and records changed periods as a scalar', async () => {
    const { service, transaction, audit } = createFixture()

    await service.updateSelf(
      { actorUserId: ACTOR_ID, requestId: 'req-target-1' },
      { monthlyTargetAmount: '500000' },
    )

    const upsertCall = transaction.salesPerformanceTarget.upsert.mock.calls[0] as [{
      create: { targetAmount: string, createdByUserId: string, updatedByUserId: string }
      update: { targetAmount: string, updatedByUserId: string }
    }]
    expect(upsertCall[0].create.targetAmount).toBe('500000.00')
    expect(upsertCall[0].create.createdByUserId).toBe(ACTOR_ID)
    expect(upsertCall[0].create.updatedByUserId).toBe(ACTOR_ID)
    expect(upsertCall[0].update.targetAmount).toBe('500000.00')
    expect(upsertCall[0].update.updatedByUserId).toBe(ACTOR_ID)

    const auditInput = firstAuditInput(audit)
    expect(auditInput.eventType).toBe(AuditEventType.SALES_PERFORMANCE_TARGET_UPDATED)
    expect(typeof auditInput.metadata.periods).toBe('string')
    expect(auditInput.metadata.periods).toMatch(/^MONTH:\d{4}-\d{2}-01$/u)
    expect(transaction.salesPerformanceTargetNotice.upsert).not.toHaveBeenCalled()
  })

  it('allows an admin to clear an existing target', async () => {
    const { service, transaction, audit } = createFixture({
      targetAmount: { toFixed: () => '500000.00' },
    })

    await service.updateForUser(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2' },
      TARGET_USER_ID,
      { year: 2026, monthlyTargets: [{ month: 11, targetAmount: null }] },
    )

    expect(transaction.salesPerformanceTarget.delete).toHaveBeenCalledTimes(1)
    expect(firstAuditInput(audit).metadata.periods).toBe('MONTH:2026-11-01')
    const noticeCall = transaction.salesPerformanceTargetNotice.upsert.mock.calls[0] as [{
      update: { changes: unknown[] }
    }]
    expect(noticeCall[0].update.changes).toEqual([{
      periodType: 'MONTH',
      periodStart: '2026-11-01',
      previousAmount: '500000.00',
      newAmount: null,
    }])
  })

  it('rejects a self update that changes or clears an existing period', async () => {
    const { service, transaction, prisma } = createFixture({
      targetAmount: { toFixed: () => '500000.00' },
    })

    await expect(service.updateSelf(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2b' },
      { monthlyTargetAmount: '600000' },
    )).rejects.toMatchObject({
      status: HttpStatus.CONFLICT,
      code: 'SALES_PERFORMANCE_TARGET_LOCKED',
    })

    expect(transaction.salesPerformanceTarget.upsert).not.toHaveBeenCalled()
    expect(transaction.salesPerformanceTargetNotice.upsert).not.toHaveBeenCalled()
    expect(prisma.userRole.count).toHaveBeenCalled()
  })

  it('still allows a self update to add a period that has no target yet', async () => {
    const { service, transaction } = createFixture()
    transaction.salesPerformanceTarget.findUnique
      .mockResolvedValueOnce({ targetAmount: { toFixed: () => '500000.00' } })
      .mockResolvedValueOnce(null)

    await service.updateSelf(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2c' },
      { monthlyTargetAmount: '500000', annualTargetAmount: '6000000' },
    )

    expect(transaction.salesPerformanceTarget.upsert).toHaveBeenCalledTimes(1)
    const upsertCall = transaction.salesPerformanceTarget.upsert.mock.calls[0] as [{
      create: { periodType: string, targetAmount: string }
    }]
    expect(upsertCall[0].create.periodType).toBe('YEAR')
    expect(upsertCall[0].create.targetAmount).toBe('6000000.00')
  })

  it('records an admin notice with previous and new amounts', async () => {
    const { service, transaction } = createFixture({
      targetAmount: { toFixed: () => '500000.00' },
    })

    await service.updateForUser(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2d' },
      TARGET_USER_ID,
      { year: 2026, annualTargetAmount: '7000000' },
    )

    const noticeCall = transaction.salesPerformanceTargetNotice.upsert.mock.calls[0] as [{
      create: { version: number, changes: unknown[] }
      update: { version: { increment: number }, acknowledgedAt: null, changes: unknown[] }
    }]
    expect(noticeCall[0].create.version).toBe(1)
    expect(noticeCall[0].update.version).toEqual({ increment: 1 })
    expect(noticeCall[0].update.acknowledgedAt).toBeNull()
    expect(noticeCall[0].update.changes).toEqual([{
      periodType: 'YEAR',
      periodStart: '2026-01-01',
      previousAmount: '500000.00',
      newAmount: '7000000.00',
    }])
  })

  it('acknowledges only the current notice version and is idempotent', async () => {
    const { service, prisma } = createFixture()
    prisma.salesPerformanceTargetNotice.findUnique
      .mockResolvedValueOnce({ version: 4, acknowledgedAt: null })
      .mockResolvedValueOnce({ version: 4, acknowledgedAt: null })
      .mockResolvedValueOnce({ version: 4, acknowledgedAt: new Date() })
    prisma.salesPerformanceTargetNotice.updateMany.mockResolvedValue({ count: 1 })

    await expect(service.acknowledgeNotice(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2e' },
      3,
    )).rejects.toMatchObject({
      status: HttpStatus.CONFLICT,
      code: 'SALES_PERFORMANCE_TARGET_NOTICE_STALE',
    })
    await service.acknowledgeNotice(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2f' },
      4,
    )
    await service.acknowledgeNotice(
      { actorUserId: ACTOR_ID, requestId: 'req-target-2g' },
      4,
    )
    expect(prisma.salesPerformanceTargetNotice.updateMany).toHaveBeenCalledTimes(1)
  })

  it('rejects a self update without any target field', async () => {
    const { service } = createFixture()

    await expect(service.updateSelf(
      { actorUserId: ACTOR_ID, requestId: 'req-target-3' },
      {},
    )).rejects.toMatchObject({ status: HttpStatus.UNPROCESSABLE_ENTITY })
  })

  it('rejects an admin update for a missing user', async () => {
    const { service, transaction } = createFixture()
    const prisma = (service as unknown as { prisma: { user: { findUnique: jest.Mock } } }).prisma
    prisma.user.findUnique.mockResolvedValue(null)

    await expect(service.updateForUser(
      { actorUserId: ACTOR_ID, requestId: 'req-target-4' },
      TARGET_USER_ID,
      { year: 2026, annualTargetAmount: '6000000' },
    )).rejects.toBeInstanceOf(ApiException)
    expect(transaction.salesPerformanceTarget.upsert).not.toHaveBeenCalled()
  })

  it('rejects a self update from a non-operations user', async () => {
    const { service, prisma, transaction } = createFixture()
    prisma.userRole.count.mockResolvedValue(0)

    await expect(service.updateSelf(
      { actorUserId: ACTOR_ID, requestId: 'req-target-5' },
      { monthlyTargetAmount: '500000' },
    )).rejects.toMatchObject({
      status: HttpStatus.FORBIDDEN,
      code: 'SALES_PERFORMANCE_PARTICIPANT_ONLY',
    })
    expect(transaction.salesPerformanceTarget.upsert).not.toHaveBeenCalled()
  })

  it('rejects an admin update for a user without the operations role', async () => {
    const { service, prisma, transaction } = createFixture()
    prisma.user.findUnique.mockResolvedValue({
      id: TARGET_USER_ID,
      roles: [],
    })

    await expect(service.updateForUser(
      { actorUserId: ACTOR_ID, requestId: 'req-target-6' },
      TARGET_USER_ID,
      { year: 2026, annualTargetAmount: '6000000' },
    )).rejects.toMatchObject({
      status: HttpStatus.NOT_FOUND,
      code: 'SALES_PERFORMANCE_TARGET_USER_NOT_FOUND',
    })
    expect(transaction.salesPerformanceTarget.upsert).not.toHaveBeenCalled()
  })
})
