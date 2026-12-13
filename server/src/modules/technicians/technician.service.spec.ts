import type { PrismaService } from '../../infrastructure/database/prisma.service'
import type { AccessControlService } from '../access-control/access-control.service'
import type { AuditService } from '../audit/audit.service'
import { TechnicianService } from './technician.service'

const OWN_ID = '11111111-1111-4111-8111-111111111111'
const OTHER_ID = '22222222-2222-4222-8222-222222222222'
const COUNTRY_ID = '2e30acdf-7559-5fc2-8e00-c5b069d3df8b'
const PROVINCE_ID = 'ee82c572-f653-51d2-98d4-f11ac5928aa1'
const CITY_ID = '33333333-3333-4333-8333-333333333333'
const ACTOR_ID = '9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d'
const REQUEST_ID = 'req-technician-1'
const CREATED_AT = new Date('2026-12-11T01:00:00.000Z')

function technicianRow(id: string, createdByUserId: string) {
  return {
    id,
    kind: 'REPAIR',
    name: '陈志明',
    area: '台北 · 新北',
    areaCountryRegionId: COUNTRY_ID,
    areaProvinceStateId: PROVINCE_ID,
    areaCityId: CITY_ID,
    address: null,
    phone: '0900-000-001',
    lineId: 'demo-repair-01',
    specialties: ['堆高机', '电动叉车'],
    isStarred: false,
    profileImageMediaAssetId: null,
    createdByUserId,
    createdAt: CREATED_AT,
    updatedAt: CREATED_AT,
  }
}

function createFixture(permissions: string[] = ['technicians:manage-own']) {
  const ownRow = technicianRow(OWN_ID, ACTOR_ID)
  const otherRow = technicianRow(OTHER_ID, '33333333-3333-4333-8333-333333333333')
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([]),
    technicianContact: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(otherRow),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({
        ...otherRow,
        name: '林建成',
      }),
      create: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(ownRow),
      delete: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue(otherRow),
    },
  }
  const prisma = {
    technicianContact: {
      findMany: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue([ownRow, otherRow]),
    },
    $transaction: jest.fn(
      (callback: (client: typeof transaction) => Promise<unknown>) => callback(transaction),
    ),
  }
  const access = {
    getPermissionCodes: jest.fn<Promise<string[]>, [string]>().mockResolvedValue(permissions),
    getPermissionCodesInTransaction: jest
      .fn<Promise<string[]>, [unknown, string]>()
      .mockResolvedValue(permissions),
  }
  const audit = {
    record: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }
  const images = {
    attach: jest.fn<Promise<void>, [unknown, string, string]>().mockResolvedValue(undefined),
  }

  return {
    audit,
    images,
    access,
    service: new TechnicianService(
      prisma as unknown as PrismaService,
      access as unknown as AccessControlService,
      audit as unknown as AuditService,
      images as never,
    ),
    transaction,
  }
}

describe('TechnicianService ownership boundary', () => {
  it('marks only own records manageable when the actor lacks manage-all', async () => {
    const { service } = createFixture(['technicians:manage-own'])

    const result = await service.list(ACTOR_ID, 'REPAIR')

    expect(result.items.map(item => ({ id: item.id, isOwn: item.isOwn, canManage: item.canManage })))
      .toEqual([
        { id: OWN_ID, isOwn: true, canManage: true },
        { id: OTHER_ID, isOwn: false, canManage: false },
      ])
  })

  it('allows manage-all to manage another user record', async () => {
    const { service } = createFixture(['technicians:manage-own', 'technicians:manage-all'])

    const result = await service.list(ACTOR_ID, 'REPAIR')

    expect(result.items.every(item => item.canManage)).toBe(true)
  })

  it('rejects updating another user record without manage-all', async () => {
    const { service } = createFixture(['technicians:manage-own'])

    await expect(service.update(
      { actorUserId: ACTOR_ID, requestId: REQUEST_ID },
      OTHER_ID,
      { name: '林建成' },
    )).rejects.toMatchObject({ code: 'FORBIDDEN' })
  })

  it('creates a record with deduplicated specialties and audit metadata', async () => {
    const { audit, service, transaction } = createFixture(['technicians:manage-own'])

    await service.create(
      { actorUserId: ACTOR_ID, requestId: REQUEST_ID },
      {
        kind: 'REPAIR',
        name: '陈志明',
        area: '台北 · 新北',
        areaCountryRegionId: COUNTRY_ID,
        areaProvinceStateId: PROVINCE_ID,
        areaCityId: CITY_ID,
        address: '信义路一段 100 号',
        phone: '0900-000-001',
        lineId: 'demo-repair-01',
        specialties: [' 堆高机 ', '堆高机', '电动叉车'],
      },
    )

    expect(transaction.technicianContact.create.mock.calls[0]?.[0]).toMatchObject({
      data: {
        kind: 'REPAIR',
        name: '陈志明',
        specialties: ['堆高机', '电动叉车'],
      },
    })
    expect(audit.record).toHaveBeenCalledWith(
      transaction,
      expect.objectContaining({
        eventType: 'TECHNICIAN_CREATED',
        targetId: OWN_ID,
        metadata: { kind: 'REPAIR', createdByUserId: ACTOR_ID },
      }),
    )
  })
})
