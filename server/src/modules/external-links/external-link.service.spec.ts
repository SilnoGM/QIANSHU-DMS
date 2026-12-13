import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AuditService } from '../audit/audit.service'
import { ExternalLinkService } from './external-link.service'

const LINK_ID = '0f1e2d3c-4b5a-4968-8776-5a4b3c2d1e0f'
const ACTOR_ID = '9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d'
const REQUEST_ID = 'req-external-link-update-1'
const CREATED_AT = new Date('2026-12-11T01:00:00.000Z')
const UPDATED_AT = new Date('2026-12-11T02:00:00.000Z')

function linkRow() {
  return {
    id: LINK_ID,
    name: '顺联航账单',
    url: 'https://example.com/slh',
    description: null,
    iconKey: 'file',
    sortOrder: 0,
    enabled: true,
    createdAt: CREATED_AT,
    updatedAt: CREATED_AT,
  }
}

function createFixture() {
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([]),
    externalLink: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(linkRow()),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({
        ...linkRow(),
        name: '顺联航对账',
        sortOrder: 10,
        updatedAt: UPDATED_AT,
      }),
      create: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(linkRow()),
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
    service: new ExternalLinkService(
      prisma as unknown as PrismaService,
      audit as unknown as AuditService,
    ),
    transaction,
  }
}

describe('ExternalLinkService', () => {
  it('updates an external link and records changed fields as scalar metadata', async () => {
    const { audit, service, transaction } = createFixture()

    const updated = await service.update(
      { actorUserId: ACTOR_ID, requestId: REQUEST_ID },
      LINK_ID,
      { name: '顺联航对账', sortOrder: 10 },
    )

    expect(updated.name).toBe('顺联航对账')
    expect(transaction.externalLink.update.mock.calls[0]?.[0]).toMatchObject({
      where: { id: LINK_ID },
      data: { name: '顺联航对账', sortOrder: 10 },
    })
    expect(audit.record).toHaveBeenCalledWith(
      transaction,
      expect.objectContaining({
        eventType: 'EXTERNAL_LINK_UPDATED',
        targetId: LINK_ID,
        metadata: { changedFields: 'name,sortOrder' },
      }),
    )
  })

  it('rejects non-http urls before writing', async () => {
    const { service, transaction } = createFixture()

    await expect(service.create(
      { actorUserId: ACTOR_ID, requestId: REQUEST_ID },
      { name: '危险链接', url: 'javascript:alert(1)', iconKey: 'link' },
    )).rejects.toMatchObject({ code: 'EXTERNAL_LINK_INVALID' })

    expect(transaction.externalLink.create).not.toHaveBeenCalled()
  })
})
