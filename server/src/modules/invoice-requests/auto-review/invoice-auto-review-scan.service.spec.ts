/* eslint-disable @typescript-eslint/no-unsafe-assignment -- Jest 匹配器返回 any，用于断言调用参数。 */
import { ApiException } from '../../../infrastructure/http/api.exception'
import type { PrismaService } from '../../../infrastructure/database/prisma.service'
import type { InvoiceRequestService } from '../invoice-request.service'
import { InvoiceAutoReviewScanService } from './invoice-auto-review-scan.service'
import type { InvoiceAutoReviewService } from './invoice-auto-review.service'

const NOW = new Date('2026-12-18T03:00:00.000Z')
const REQUEST_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const JOB_ID = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'

const PENDING_REQUEST = {
  status: 'PENDING_REVIEW',
  version: 1,
  submittedOnBehalfByUserId: null,
}

function harness(options: {
  readonly enabled?: boolean
  readonly due?: readonly { id: string, invoiceRequestId: string, requestVersion: number, attempts: number }[]
  readonly request?: Record<string, unknown> | null
  readonly requestLookups?: readonly (Record<string, unknown> | null)[]
  readonly notify?: () => Promise<unknown>
} = {}) {
  const claims = options.due ?? [{ id: JOB_ID, invoiceRequestId: REQUEST_ID, requestVersion: 1, attempts: 1 }]
  const requests = options.requestLookups ?? [options.request ?? PENDING_REQUEST]
  const requestMock = jest.fn()
  for (const row of requests) requestMock.mockResolvedValueOnce(row)
  requestMock.mockResolvedValue(requests[requests.length - 1] ?? null)

  const job = {
    update: jest.fn().mockResolvedValue({}),
    updateMany: jest.fn().mockResolvedValue({ count: 0 }),
    count: jest.fn().mockResolvedValue(0),
  }
  const transaction = {
    invoiceRequestAutoReviewJob: { update: jest.fn().mockResolvedValue({}) },
  }
  const prisma = {
    $queryRaw: jest.fn().mockResolvedValue(claims),
    $executeRaw: jest.fn().mockResolvedValue(1),
    $transaction: jest.fn(async (work: (tx: unknown) => Promise<unknown>) => work(transaction)),
    invoiceRequest: { findUnique: requestMock },
    invoiceRequestAutoReviewJob: job,
  }
  const autoReview = {
    read: jest.fn().mockResolvedValue({
      enabled: options.enabled ?? true,
      version: 1,
      updatedAt: NOW.toISOString(),
      updatedBy: null,
      lastScanAt: null,
      pendingJobCount: 0,
      failedJobCount: 0,
    }),
    isEnabled: jest.fn().mockResolvedValue(options.enabled ?? true),
    enqueueForRequest: jest.fn().mockResolvedValue(undefined),
    cancelPendingForRequest: jest.fn().mockResolvedValue(undefined),
    touchLastScan: jest.fn().mockResolvedValue(undefined),
    update: jest.fn(),
  }
  const commands = {
    notify: jest.fn(options.notify ?? (() => Promise.resolve({}))),
  }
  const audit = { record: jest.fn().mockResolvedValue({}) }

  return {
    audit,
    autoReview,
    commands,
    job,
    prisma,
    service: new InvoiceAutoReviewScanService(
      prisma as unknown as PrismaService,
      autoReview as unknown as InvoiceAutoReviewService,
      commands as unknown as InvoiceRequestService,
      audit,
    ),
    transaction,
  }
}

describe('InvoiceAutoReviewScanService', () => {
  it('cancels pending jobs and writes a heartbeat when the setting is off', async () => {
    const fixture = harness({ enabled: false })
    const result = await fixture.service.run({ dryRun: false, now: () => NOW })

    expect(result).toMatchObject({ enabled: false, claimed: 0, cancelled: 0 })
    expect(fixture.job.updateMany).toHaveBeenCalledWith({
      where: { state: 'PENDING' },
      data: { state: 'CANCELLED', completedAt: NOW, leaseExpiresAt: null },
    })
    expect(fixture.autoReview.touchLastScan).toHaveBeenCalledWith(NOW)
    expect(fixture.prisma.$queryRaw).not.toHaveBeenCalled()
  })

  it('lists due jobs without claiming them in dry-run mode', async () => {
    const fixture = harness()
    const result = await fixture.service.run({ dryRun: true, now: () => NOW })

    expect(result.candidates).toEqual([REQUEST_ID])
    expect(fixture.job.update).not.toHaveBeenCalled()
    expect(fixture.autoReview.touchLastScan).not.toHaveBeenCalled()
  })

  it('notifies with the automation actor and marks the job succeeded', async () => {
    const fixture = harness()
    const result = await fixture.service.run({ dryRun: false, now: () => NOW })

    expect(result).toMatchObject({ enabled: true, claimed: 1, succeeded: 1, cancelled: 0, retried: 0, failed: 0 })
    expect(fixture.commands.notify).toHaveBeenCalledWith(
      { actorUserId: '00000000-0000-4000-8000-000000002449', requestId: JOB_ID },
      REQUEST_ID,
      { expectedVersion: 1 },
    )
    expect(fixture.job.update).toHaveBeenCalledWith(expect.objectContaining({
      where: { id: JOB_ID },
      data: expect.objectContaining({ state: 'SUCCEEDED', completedAt: NOW, leaseExpiresAt: null }),
    }))
  })

  it('treats an already notified request as done without calling notify', async () => {
    const fixture = harness({ request: { status: 'NOTIFIED', version: 2, submittedOnBehalfByUserId: null } })
    const result = await fixture.service.run({ dryRun: false, now: () => NOW })

    expect(result.succeeded).toBe(1)
    expect(fixture.commands.notify).not.toHaveBeenCalled()
  })

  it('cancels superseded jobs when the request was resubmitted at a newer version', async () => {
    const fixture = harness({ request: { ...PENDING_REQUEST, version: 3 } })
    const result = await fixture.service.run({ dryRun: false, now: () => NOW })

    expect(result.cancelled).toBe(1)
    expect(fixture.commands.notify).not.toHaveBeenCalled()
    expect(fixture.job.update).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ state: 'CANCELLED' }),
    }))
  })

  it('retries retryable failures and records audit when attempts are exhausted', async () => {
    const retryFixture = harness({
      notify: () => Promise.reject(new ApiException(500, 'UNEXPECTED', '临时故障')),
    })
    const retryResult = await retryFixture.service.run({ dryRun: false, now: () => NOW })
    expect(retryResult.retried).toBe(1)
    expect(retryFixture.job.update).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ state: 'PENDING', lastErrorCode: 'UNEXPECTED' }),
    }))

    const failedFixture = harness({
      due: [{ id: JOB_ID, invoiceRequestId: REQUEST_ID, requestVersion: 1, attempts: 4 }],
      notify: () => Promise.reject(new ApiException(500, 'UNEXPECTED', '临时故障')),
    })
    const failedResult = await failedFixture.service.run({ dryRun: false, now: () => NOW })
    expect(failedResult.failed).toBe(1)
    expect(failedFixture.transaction.invoiceRequestAutoReviewJob.update).toHaveBeenCalledWith(expect.objectContaining({
      data: expect.objectContaining({ state: 'FAILED' }),
    }))
    expect(failedFixture.audit.record).toHaveBeenCalledWith(
      expect.anything(),
      expect.objectContaining({ eventType: 'INVOICE_REQUEST_AUTO_REVIEW_FAILED' }),
    )
  })

  it('treats a concurrent manual review as success after re-reading state', async () => {
    const fixture = harness({
      requestLookups: [PENDING_REQUEST, { status: 'NOTIFIED', version: 2, submittedOnBehalfByUserId: null }],
      notify: () => Promise.reject(new ApiException(409, 'INVOICE_REQUEST_STATE_CHANGED', '已变化')),
    })
    const result = await fixture.service.run({ dryRun: false, now: () => NOW })

    expect(result.succeeded).toBe(1)
    expect(fixture.audit.record).not.toHaveBeenCalled()
  })
})
