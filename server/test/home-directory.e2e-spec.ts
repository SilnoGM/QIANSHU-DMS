import { randomUUID } from 'node:crypto'

import type { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import request from 'supertest'

import { AppModule } from '../src/app.module'
import { configureApplication } from '../src/app.setup'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { PasswordProvider } from '../src/modules/auth/providers/password.provider'

const APP_ORIGIN = 'http://127.0.0.1:9000'
const CSRF_HEADERS = {
  Origin: APP_ORIGIN,
  'X-Qianshu-CSRF': '1',
  'Sec-Fetch-Site': 'same-origin',
} as const

interface IdBody {
  id: string
}

interface TechnicianItemBody {
  id: string
  canManage: boolean
}

interface TechnicianListBody {
  items: TechnicianItemBody[]
}

describe('Home directory API with a real PostgreSQL connection', () => {
  let application: INestApplication
  let prisma: PrismaService
  let passwordProvider: PasswordProvider
  let operationsRoleId: string
  const createdUserIds: string[] = []
  const createdLinkIds: string[] = []
  const createdTechnicianIds: string[] = []

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile()
    application = moduleRef.createNestApplication()
    configureApplication(application, { nodeEnvironment: 'test' })
    await application.init()
    prisma = application.get(PrismaService)
    passwordProvider = application.get(PasswordProvider)

    const permission = await prisma.permission.findUniqueOrThrow({
      where: { code: 'technicians:manage-own' },
    })
    const role = await prisma.role.create({
      data: {
        code: `home-directory-e2e-${randomUUID()}`,
        name: 'Home Directory E2E Operations',
        permissions: { create: [{ permissionId: permission.id }] },
      },
    })
    operationsRoleId = role.id
  })

  afterEach(async () => {
    await prisma.technicianContact.deleteMany({
      where: { id: { in: createdTechnicianIds.splice(0) } },
    })
    await prisma.externalLink.deleteMany({
      where: { id: { in: createdLinkIds.splice(0) } },
    })
    await prisma.authRateLimit.deleteMany()

    if (createdUserIds.length > 0) {
      const userIds = createdUserIds.splice(0)
      await prisma.auditEvent.deleteMany({ where: { actorUserId: { in: userIds } } })
      await prisma.authSession.deleteMany({ where: { userId: { in: userIds } } })
      await prisma.user.updateMany({
        where: { id: { in: userIds } },
        data: {
          status: 'ACTIVE',
          disabledAt: null,
          disabledByUserId: null,
        },
      })
      await prisma.user.deleteMany({ where: { id: { in: userIds } } })
    }
  })

  afterAll(async () => {
    await prisma.role.deleteMany({ where: { id: operationsRoleId } })
    await application.close()
  })

  async function createUser(roleId: string | null) {
    const suffix = randomUUID()
    const password = `Home-${suffix.slice(0, 8)}`
    const user = await prisma.user.create({
      data: {
        username: `home-e2e-${suffix}`,
        usernameNormalized: `home-e2e-${suffix}`,
        displayName: 'Home Directory E2E',
        passwordHash: await passwordProvider.hash(password),
        passwordChangedAt: new Date(),
        mustChangePassword: false,
        profile: { create: {} },
      },
    })
    if (roleId !== null) {
      await prisma.userRole.create({ data: { userId: user.id, roleId } })
    }
    createdUserIds.push(user.id)
    return { user, password }
  }

  async function login(agent: ReturnType<typeof request.agent>, username: string, password: string) {
    await agent
      .post('/api/auth/login')
      .set(CSRF_HEADERS)
      .send({ username, password })
      .expect(200)
  }

  it('lets the administrator manage external links while an ordinary user cannot list them', async () => {
    const adminRole = await prisma.role.findUniqueOrThrow({ where: { code: 'system_admin' } })
    const admin = await createUser(adminRole.id)
    const ordinary = await createUser(null)
    const adminAgent = request.agent(application.getHttpServer())
    const ordinaryAgent = request.agent(application.getHttpServer())
    await login(adminAgent, admin.user.username, admin.password)
    await login(ordinaryAgent, ordinary.user.username, ordinary.password)

    await ordinaryAgent.get('/api/external-links').expect(403)

    const created = await adminAgent
      .post('/api/external-links')
      .set(CSRF_HEADERS)
      .send({
        name: 'E2E 顺联航账单',
        url: 'https://example.com/slh',
        iconKey: 'file',
        sortOrder: 10,
      })
      .expect(201)
    const createdBody = created.body as IdBody
    createdLinkIds.push(createdBody.id)

    const active = await ordinaryAgent.get('/api/external-links/active').expect(200)
    expect(active.body).toEqual({
      items: [
        expect.objectContaining({
          id: createdBody.id,
          name: 'E2E 顺联航账单',
          iconKey: 'file',
        }),
      ],
    })

    await adminAgent
      .patch(`/api/external-links/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({ name: 'E2E 顺联航对账', enabled: false })
      .expect(200)

    const hidden = await ordinaryAgent.get('/api/external-links/active').expect(200)
    expect(hidden.body).toEqual({ items: [] })

    await adminAgent
      .delete(`/api/external-links/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({})
      .expect(204)
  })

  it('enforces technician ownership and lets the administrator manage every record', async () => {
    const adminRole = await prisma.role.findUniqueOrThrow({ where: { code: 'system_admin' } })
    const admin = await createUser(adminRole.id)
    const owner = await createUser(operationsRoleId)
    const other = await createUser(operationsRoleId)
    const adminAgent = request.agent(application.getHttpServer())
    const ownerAgent = request.agent(application.getHttpServer())
    const otherAgent = request.agent(application.getHttpServer())
    await login(adminAgent, admin.user.username, admin.password)
    await login(ownerAgent, owner.user.username, owner.password)
    await login(otherAgent, other.user.username, other.password)

    const created = await ownerAgent
      .post('/api/technicians')
      .set(CSRF_HEADERS)
      .send({
        kind: 'REPAIR',
        name: 'E2E 陈师傅',
        area: '台湾 台北市',
        areaCountryRegionId: '2e30acdf-7559-5fc2-8e00-c5b069d3df8b',
        areaProvinceStateId: 'ee82c572-f653-51d2-98d4-f11ac5928aa1',
        areaCityId: '4426a27c-072e-54e6-9ff9-ce4624aa526e',
        address: '信义路一段 100 号',
        phone: '0900-000-901',
        lineId: 'e2e-repair-01',
        specialties: ['堆高机', '电动叉车'],
      })
      .expect(201)
    const createdBody = created.body as IdBody & {
      isOwn: boolean
      canManage: boolean
      specialties: string[]
    }
    createdTechnicianIds.push(createdBody.id)
    expect(createdBody).toMatchObject({
      isOwn: true,
      canManage: true,
      specialties: ['堆高机', '电动叉车'],
    })

    const ownerList = await ownerAgent.get('/api/technicians?kind=REPAIR').expect(200)
    const ownerListBody = ownerList.body as TechnicianListBody
    expect(ownerListBody.items).toEqual([
      expect.objectContaining({ id: createdBody.id, canManage: true }),
    ])

    const otherList = await otherAgent.get('/api/technicians?kind=REPAIR').expect(200)
    const otherListBody = otherList.body as TechnicianListBody
    expect(otherListBody.items).toEqual([
      expect.objectContaining({ id: createdBody.id, canManage: false }),
    ])

    await otherAgent
      .patch(`/api/technicians/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({ name: '越权修改' })
      .expect(403)

    await ownerAgent
      .patch(`/api/technicians/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({ name: 'E2E 陈师傅（已更新）' })
      .expect(200)

    await adminAgent
      .patch(`/api/technicians/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({ name: 'E2E 陈师傅（管理员更新）' })
      .expect(200)

    await adminAgent
      .delete(`/api/technicians/${createdBody.id}`)
      .set(CSRF_HEADERS)
      .send({})
      .expect(204)
  })
})
