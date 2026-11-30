import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AuditService } from '../audit/audit.service'
import { AnnouncementService } from './announcement.service'

const ANNOUNCEMENT_ID = '3f1c2d4e-5a6b-4c7d-8e9f-0a1b2c3d4e5f'
const ACTOR_ID = '9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d'
const REQUEST_ID = 'req-announcement-update-1'
const CREATED_AT = new Date('2026-01-10T01:00:00.000Z')
const UPDATED_AT = new Date('2026-01-10T02:00:00.000Z')

function announcementRow() {
  return {
    id: ANNOUNCEMENT_ID,
    title: '活动公告',
    subtitle: null,
    badgeText: null,
    ctaLabel: null,
    linkUrl: '/notifications',
    theme: 'GREEN',
    sortOrder: 0,
    enabled: true,
    startsAt: null,
    endsAt: null,
    createdAt: CREATED_AT,
    updatedAt: CREATED_AT,
  }
}

function createFixture() {
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([]),
    announcement: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(announcementRow()),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({
        ...announcementRow(),
        title: '活动公告（修订）',
        enabled: false,
        updatedAt: UPDATED_AT,
      }),
    },
  }
  const prisma = {
    $transaction: jest.fn(
      (callback: (client: typeof transaction) => Promise<unknown>) => callback(transaction),
    ),
  }
  const audit = {
    record: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }

  return {
    audit,
    service: new AnnouncementService(
      prisma as unknown as PrismaService,
      audit as unknown as AuditService,
    ),
    transaction,
  }
}

describe('AnnouncementService update audit', () => {
  it('serializes changed fields as scalar metadata', async () => {
    const { audit, service, transaction } = createFixture()

    await service.update(
      { actorUserId: ACTOR_ID, requestId: REQUEST_ID },
      ANNOUNCEMENT_ID,
      { title: '活动公告（修订）', enabled: false },
    )

    expect(transaction.announcement.update.mock.calls[0]?.[0]).toMatchObject({
      where: { id: ANNOUNCEMENT_ID },
      data: {
        title: '活动公告（修订）',
        enabled: false,
      },
    })
    expect(audit.record).toHaveBeenCalledWith(
      transaction,
      expect.objectContaining({
        eventType: 'ANNOUNCEMENT_UPDATED',
        targetId: ANNOUNCEMENT_ID,
        metadata: { changedFields: 'title,enabled' },
      }),
    )
  })
})
