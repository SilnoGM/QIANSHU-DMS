/* eslint-disable @typescript-eslint/no-unsafe-assignment, @typescript-eslint/no-unsafe-return -- Jest 匹配器与 catch 结果用于断言。 */
import { createHash, randomUUID } from 'node:crypto'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { Readable } from 'node:stream'

import type { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import sharp from 'sharp'

import { AppModule } from '../src/app.module'
import { scanMachineViewingNotifications } from '../src/commands/machine-viewing-notification-scan'
import mediaConfig, { createMediaConfiguration } from '../src/config/media.config'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { AuditService } from '../src/modules/audit/audit.service'
import { MachineViewingPhotoService } from '../src/modules/machine-viewings/machine-viewing-photo.service'
import { MachineViewingQueryService } from '../src/modules/machine-viewings/machine-viewing-query.service'
import { MachineViewingService } from '../src/modules/machine-viewings/machine-viewing.service'
import { MediaAssetService } from '../src/modules/media/media-asset.service'
import { MediaContentValidator } from '../src/modules/media/media-content-validator'
import { SystemNotificationService } from '../src/modules/notifications/system-notification.service'
import { seedNotificationEventChannel } from './fixtures/notification-event-channel'

jest.setTimeout(60_000)

const USER_PREFIX = 'machine_viewing_e2e_'
const NOW = new Date('2026-11-05T02:00:00.000Z') // 10:00 上海
const BEFORE_NOTIFICATION_TIME = new Date('2026-11-05T00:00:00.000Z') // 08:00 上海

describe('machine viewing appointments against PostgreSQL', () => {
  let application: INestApplication
  let prisma: PrismaService
  let service: MachineViewingService
  let queries: MachineViewingQueryService
  let operationsId: string
  let otherOperationsId: string
  let purchasingId: string
  let notificationRecipientId: string
  let roleIds: string[] = []
  let mediaRoot = ''
  let media: MediaAssetService
  let photoService: MachineViewingPhotoService

  beforeAll(async () => {
    mediaRoot = await mkdtemp(join(homedir(), '.qianshu-machine-viewing-media-'))
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(mediaConfig.KEY)
      .useValue(createMediaConfiguration({ MEDIA_STORAGE_ROOT: mediaRoot }))
      // Jest 29 不能解析 ESM-only file-type；媒体写入、摘要/大小一致性与数据库引用仍走真实实现。
      .overrideProvider(MediaContentValidator)
      .useValue({
        validate: async (input: { declaredMimeType: string, sourcePath: string }) => {
          const bytes = await readFile(input.sourcePath)
          return {
            canonicalExtension: '.png',
            checksumSha256: createHash('sha256').update(bytes).digest('hex'),
            height: 120,
            mediaType: 'IMAGE',
            mimeType: input.declaredMimeType,
            sizeBytes: BigInt(bytes.length),
            width: 160,
          }
        },
      })
      .compile()
    application = moduleRef.createNestApplication()
    await application.init()
    prisma = application.get(PrismaService)
    service = application.get(MachineViewingService)
    queries = application.get(MachineViewingQueryService)
    media = application.get(MediaAssetService)
    photoService = application.get(MachineViewingPhotoService)

    const permissions = await prisma.permission.findMany({
      where: {
        code: {
          in: [
            'machine-viewings:read',
            'machine-viewings:create',
            'machine-viewings:update',
            'data-scope:self',
            'data-scope:all',
          ],
        },
      },
      select: { id: true, code: true },
    })
    const permissionId = (code: string): string => {
      const found = permissions.find(item => item.code === code)
      if (found === undefined) throw new Error(`permission ${code} missing`)
      return found.id
    }

    const operationsRole = await prisma.role.create({
      data: {
        code: `${USER_PREFIX}ops_${randomUUID().slice(0, 8)}`,
        name: '看机预约 E2E 运营',
        permissions: {
          create: [
            { permissionId: permissionId('machine-viewings:read') },
            { permissionId: permissionId('machine-viewings:create') },
            { permissionId: permissionId('machine-viewings:update') },
            { permissionId: permissionId('data-scope:self') },
          ],
        },
      },
      select: { id: true },
    })
    const purchasingRole = await prisma.role.create({
      data: {
        code: `${USER_PREFIX}purchasing_${randomUUID().slice(0, 8)}`,
        name: '看机预约 E2E 采运',
        permissions: {
          create: [
            { permissionId: permissionId('machine-viewings:read') },
            { permissionId: permissionId('machine-viewings:update') },
            { permissionId: permissionId('data-scope:all') },
          ],
        },
      },
      select: { id: true },
    })
    // 通知目标按真实角色 code `purchasing_staff` 解析；E2E 临时库不跑 seed，这里补一个收件角色。
    const notificationRole = await prisma.role.create({
      data: {
        code: 'purchasing_staff',
        name: '看机预约 E2E 通知收件角色',
      },
      select: { id: true },
    })
    roleIds = [operationsRole.id, purchasingRole.id, notificationRole.id]

    operationsId = await createUser('ops', operationsRole.id)
    otherOperationsId = await createUser('ops_other', operationsRole.id)
    purchasingId = await createUser('purchasing', purchasingRole.id)
    notificationRecipientId = await createUser('notification', notificationRole.id)

    // 生产默认模板由管理员配置；E2E 临时启用事件渠道，保证创建/改期通知可发布。
    await seedNotificationEventChannel(prisma, {
      eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
      channel: 'IN_APP',
      sendMethod: 'IN_APP',
      allowSensitive: true,
      messages: [{
        kind: 'TEXT',
        payload: {
          title: '看机预约 {{appointmentNo}}',
          content: '时间：{{appointmentDate}} {{period}} {{hour}}\n客户：{{customerName}}',
          linkUrl: null,
        },
      }],
    })
    await seedNotificationEventChannel(prisma, {
      eventType: 'MACHINE_VIEWING_APPOINTMENT_RESCHEDULED',
      channel: 'IN_APP',
      sendMethod: 'IN_APP',
      allowSensitive: true,
      messages: [{
        kind: 'TEXT',
        payload: {
          title: '看机预约改期 {{appointmentNo}}',
          content: '原时间：{{previousAppointmentTime}}\n新时间：{{appointmentTime}}\n客户：{{customerName}}',
          linkUrl: null,
        },
      }],
    })
    await seedNotificationEventChannel(prisma, {
      eventType: 'MACHINE_VIEWING_APPOINTMENT_FEEDBACK',
      channel: 'IN_APP',
      sendMethod: 'IN_APP',
      messages: [{
        kind: 'TEXT',
        payload: {
          title: '看机预约反馈 {{appointmentNo}}',
          content: '时间：{{appointmentTime}}\n反馈：{{feedback}}',
          linkUrl: null,
        },
      }],
    })
  })

  afterAll(async () => {
    try {
      const userIds = [operationsId, otherOperationsId, purchasingId, notificationRecipientId].filter(Boolean)
      await prisma.machineViewingAppointment.deleteMany({ where: { createdByUserId: { in: userIds } } })
      await prisma.auditEvent.deleteMany({ where: { actorUserId: { in: userIds } } })
      await prisma.user.deleteMany({ where: { id: { in: userIds } } })
      await prisma.role.deleteMany({ where: { id: { in: roleIds } } })
      await application?.close()
    }
    catch {
      // 隔离 CI 数据库会在本次运行后销毁；清理失败不掩盖测试结论。
    }
    finally {
      if (mediaRoot !== '') {
        await rm(mediaRoot, { force: true, recursive: true }).catch(() => undefined)
      }
    }
  })

  async function createUser(label: string, roleId: string): Promise<string> {
    const suffix = randomUUID().replaceAll('-', '')
    const username = `${USER_PREFIX}${label}_${suffix}`
    const user = await prisma.user.create({
      data: {
        username,
        usernameNormalized: username,
        displayName: `看机 E2E ${label}`,
        passwordHash: 'not-a-real-hash',
        passwordChangedAt: new Date('2026-01-01T00:00:00.000Z'),
        profile: { create: {} },
        roles: { create: { roleId } },
      },
      select: { id: true },
    })
    return user.id
  }

  function commandContext(actorUserId: string) {
    return { actorUserId, requestId: `req_${randomUUID()}` }
  }

  function input(overrides: Record<string, unknown> = {}) {
    return {
      site: 'NEW_TAIPEI_LINKOU' as const,
      machineType: 'MINI_TILLER' as const,
      appointmentMonth: 11,
      appointmentDay: 5,
      period: 'PM' as const,
      hour: 3,
      customerName: '陈先生',
      customerPhone: '0912-345-678',
      contactPerson: '李华',
      ...overrides,
    }
  }

  it('persists the resolved year, optional hour and audit event', async () => {
    const created = await service.create(commandContext(operationsId), input(), randomUUID(), NOW)

    expect(created).toMatchObject({
      site: 'NEW_TAIPEI_LINKOU',
      machineType: 'MINI_TILLER',
      appointmentDate: '2026-11-05',
      period: 'PM',
      hour: 3,
      customerName: '陈先生',
      customerPhone: '0912-345-678',
      contactPerson: '李华',
      // 今天 08:30 后创建：立即通知并把状态推进到已预约。
      status: 'APPOINTED',
      feedback: null,
      createdBy: { id: operationsId },
    })
    expect(created.appointmentNo).toMatch(/^MV\/\d{8}-\d{4}$/u)

    const audit = await prisma.auditEvent.findFirst({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED', targetId: created.id },
    })
    expect(audit).not.toBeNull()

    const withoutHour = await service.create(
      commandContext(operationsId),
      input({ appointmentDay: 20, hour: undefined, period: 'AM' }),
      randomUUID(),
      NOW,
    )
    expect(withoutHour.hour).toBeNull()
    expect(withoutHour.appointmentDate).toBe('2026-11-20')
    expect(withoutHour.status).toBe('PENDING_APPOINTMENT')
    expect(withoutHour.appointmentNo).toMatch(/^MV\/\d{8}-\d{4}$/u)
    expect(withoutHour.appointmentNo).not.toBe(created.appointmentNo)
  })

  it('rolls a past month/day into the next year and rejects an impossible day', async () => {
    const rolled = await service.create(
      commandContext(operationsId),
      input({ appointmentMonth: 1, appointmentDay: 5 }),
      randomUUID(),
      NOW,
    )
    expect(rolled.appointmentDate).toBe('2027-01-05')

    await expect(service.create(
      commandContext(operationsId),
      input({ appointmentMonth: 2, appointmentDay: 31 }),
      randomUUID(),
      NOW,
    )).rejects.toMatchObject({ code: 'MACHINE_VIEWING_VALIDATION_FAILED' })
  })

  it('replays the same idempotency key and rejects changed content', async () => {
    const key = randomUUID()
    const first = await service.create(commandContext(operationsId), input({ customerName: '幂等客户' }), key, NOW)
    const replay = await service.create(commandContext(operationsId), input({ customerName: '幂等客户' }), key, NOW)
    expect(replay.id).toBe(first.id)
    // 重放不能二次发号：编号必须与原单一致。
    expect(replay.appointmentNo).toBe(first.appointmentNo)

    await expect(service.create(
      commandContext(operationsId),
      input({ customerName: '换了客户' }),
      key,
      NOW,
    )).rejects.toMatchObject({ code: 'MACHINE_VIEWING_IDEMPOTENCY_CONFLICT' })
  })

  it('scopes operations to its own rows and purchasing to all rows', async () => {
    const mine = await service.create(commandContext(operationsId), input({ customerName: '我的客户' }), randomUUID(), NOW)
    const others = await service.create(
      commandContext(otherOperationsId),
      input({ customerName: '他人客户' }),
      randomUUID(),
      NOW,
    )

    const own = await queries.listForActor(operationsId, { page: 1, pageSize: 100 })
    expect(own.items.some(item => item.id === mine.id)).toBe(true)
    expect(own.items.some(item => item.id === others.id)).toBe(false)
    expect(own.items.every(item => item.createdBy.id === operationsId)).toBe(true)

    const all = await queries.listForActor(purchasingId, { page: 1, pageSize: 100 })
    expect(all.items.some(item => item.id === mine.id)).toBe(true)
    expect(all.items.some(item => item.id === others.id)).toBe(true)
  })

  it('lists by appointment number descending so the newest registration is first', async () => {
    const first = await service.create(commandContext(purchasingId), input({ customerName: '分页一' }), randomUUID(), NOW)
    const second = await service.create(commandContext(purchasingId), input({ customerName: '分页二' }), randomUUID(), NOW)
    // 编号由同一规则按序派发，后登记的编号一定更大。
    expect(second.appointmentNo > first.appointmentNo).toBe(true)

    const page = await queries.listForActor(purchasingId, { page: 1, pageSize: 100 })
    const ids = page.items.map(item => item.id)
    expect(ids.indexOf(second.id)).toBeLessThan(ids.indexOf(first.id))
    expect(page.total).toBe(ids.length)
  })

  it('reads back a manually recorded status and feedback', async () => {
    // 旧数据可能由脚本直接写入；序列化链路仍需兼容任意已存在状态。
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '反馈读取' }),
      randomUUID(),
      NOW,
    )
    await prisma.machineViewingAppointment.update({
      where: { id: created.id },
      data: { status: 'FEEDBACK_GIVEN', feedback: '客户到场，已看过微耕机，倾向年底下单。' },
    })

    const page = await queries.listForActor(purchasingId, { page: 1, pageSize: 100 })
    const row = page.items.find(item => item.id === created.id)
    expect(row).toMatchObject({
      status: 'FEEDBACK_GIVEN',
      feedback: '客户到场，已看过微耕机，倾向年底下单。',
    })
  })

  it('updates editable content without changing the appointment number', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '编辑前' }),
      randomUUID(),
      NOW,
    )
    const updated = await service.update(commandContext(operationsId), created.id, {
      site: 'TAICHUNG_LONGJING',
      machineType: 'SHREDDER',
      appointmentDate: '2026-11-20',
      period: 'AM',
      customerName: '编辑后',
      contactPerson: '王五',
    }, NOW)

    expect(updated).toMatchObject({
      id: created.id,
      appointmentNo: created.appointmentNo,
      site: 'TAICHUNG_LONGJING',
      machineType: 'SHREDDER',
      appointmentDate: '2026-11-20',
      period: 'AM',
      hour: null,
      customerName: '编辑后',
      customerPhone: null,
      contactPerson: '王五',
      status: 'PENDING_APPOINTMENT',
    })
    const audit = await prisma.auditEvent.findFirst({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_UPDATED', targetId: created.id },
      orderBy: { occurredAt: 'desc' },
    })
    expect(audit?.metadata).toMatchObject({ changedFields: expect.stringContaining('customerName') })
  })

  it('runs the strict status flow, edits feedback in place and locks cancellation afterwards', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '状态流转' }),
      randomUUID(),
      BEFORE_NOTIFICATION_TIME,
    )

    await expect(service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'FEEDBACK_GIVEN', feedback: '跳步' },
    )).rejects.toMatchObject({ code: 'MACHINE_VIEWING_STATE_CHANGED', status: 409 })

    const appointed = await service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'APPOINTED' },
      NOW,
    )
    expect(appointed.status).toBe('APPOINTED')

    const fedBack = await service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'FEEDBACK_GIVEN', feedback: '客户到场，已看过微耕机。' },
    )
    expect(fedBack).toMatchObject({ status: 'FEEDBACK_GIVEN', feedback: '客户到场，已看过微耕机。' })

    const edited = await service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'FEEDBACK_GIVEN', feedback: '客户到场，已看过微耕机，倾向年底下单。' },
    )
    expect(edited.feedback).toBe('客户到场，已看过微耕机，倾向年底下单。')
    expect(edited.status).toBe('FEEDBACK_GIVEN')

    await expect(service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'CANCELLED' },
    )).rejects.toMatchObject({ code: 'MACHINE_VIEWING_STATE_CHANGED', status: 409 })

    const lockedEdit = await service.update(commandContext(operationsId), created.id, {
      site: created.site,
      machineType: created.machineType,
      appointmentDate: created.appointmentDate,
      period: created.period,
      hour: created.hour ?? undefined,
      customerName: '改名',
      customerPhone: created.customerPhone ?? undefined,
      contactPerson: created.contactPerson,
    }, NOW).catch(error => error)
    expect(lockedEdit).toMatchObject({ code: 'MACHINE_VIEWING_STATE_CHANGED', status: 409 })
  })

  it('notifies the appointment submitter only on the first feedback submission', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '反馈通知' }),
      randomUUID(),
      NOW,
    )
    expect(created.status).toBe('APPOINTED')

    const fedBack = await service.transition(
      commandContext(purchasingId),
      created.id,
      { status: 'FEEDBACK_GIVEN', feedback: '客户到场，倾向年底下单。' },
    )
    expect(fedBack).toMatchObject({ status: 'FEEDBACK_GIVEN', feedback: '客户到场，倾向年底下单。' })

    const notification = await prisma.notification.findFirst({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_FEEDBACK', sourceId: created.id },
      select: { id: true, status: true, variables: true },
    })
    expect(notification).not.toBeNull()
    expect(notification?.status).toBe('COMPLETED')
    expect(notification?.variables).toMatchObject({
      appointmentNo: created.appointmentNo,
      customerName: '反馈通知',
      feedback: '客户到场，倾向年底下单。',
    })

    const inboxItems = await prisma.notificationInboxItem.findMany({
      where: { notificationId: notification!.id },
      select: { userId: true },
    })
    expect(inboxItems.map(item => item.userId)).toEqual([operationsId])

    await service.transition(
      commandContext(purchasingId),
      created.id,
      { status: 'FEEDBACK_GIVEN', feedback: '客户到场，已经下单。' },
    )
    await expect(prisma.notification.count({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_FEEDBACK', sourceId: created.id },
    })).resolves.toBe(1)
  })

  it('cancels before feedback and records the optional reason only in audit', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '取消预约' }),
      randomUUID(),
      BEFORE_NOTIFICATION_TIME,
    )
    const cancelled = await service.transition(
      commandContext(operationsId),
      created.id,
      { status: 'CANCELLED', cancelReason: '客户临时有事' },
    )
    expect(cancelled).toMatchObject({ status: 'CANCELLED', feedback: null })

    const audit = await prisma.auditEvent.findFirst({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED', targetId: created.id },
      orderBy: { occurredAt: 'desc' },
    })
    expect(audit?.metadata).toMatchObject({
      fromStatus: 'PENDING_APPOINTMENT',
      toStatus: 'CANCELLED',
      cancelReason: '客户临时有事',
    })
  })

  it('scopes updates by data scope: operations cannot touch another operator row, purchasing can', async () => {
    const created = await service.create(
      commandContext(otherOperationsId),
      input({ customerName: '他人预约' }),
      randomUUID(),
      NOW,
    )
    const update = {
      site: 'NEW_TAIPEI_LINKOU' as const,
      machineType: 'MINI_TILLER' as const,
      appointmentDate: '2026-11-20',
      period: 'PM' as const,
      customerName: '被改名字',
      contactPerson: '李华',
    }

    await expect(service.update(commandContext(operationsId), created.id, update, NOW))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_NOT_FOUND', status: 404 })

    const updatedByPurchasing = await service.update(commandContext(purchasingId), created.id, update, NOW)
    expect(updatedByPurchasing.customerName).toBe('被改名字')
  })

  it('runs the 08:30 scan for today PENDING appointments and advances them', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ customerName: '批次客户' }),
      randomUUID(),
      BEFORE_NOTIFICATION_TIME,
    )
    expect(created.status).toBe('PENDING_APPOINTMENT')

    const result = await scanMachineViewingNotifications(
      prisma,
      application.get(SystemNotificationService),
      new AuditService(),
      { now: () => NOW },
    )
    expect(result.status).toBe('completed')
    expect(result.advanced).toBeGreaterThanOrEqual(1)

    const row = await prisma.machineViewingAppointment.findUnique({
      where: { id: created.id },
      select: { status: true },
    })
    expect(row?.status).toBe('APPOINTED')

    const notification = await prisma.notification.findFirst({
      where: {
        eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
        sourceId: created.id,
      },
      select: { id: true },
    })
    expect(notification).not.toBeNull()

    const audit = await prisma.auditEvent.findFirst({
      where: {
        actorType: 'SYSTEM',
        eventType: 'MACHINE_VIEWING_APPOINTMENT_STATUS_CHANGED',
        targetId: created.id,
      },
      select: { id: true },
    })
    expect(audit).not.toBeNull()
  })

  it('only sends the reschedule event for an APPOINTED future appointment and returns it to PENDING', async () => {
    const created = await service.create(
      commandContext(operationsId),
      input({ appointmentDay: 5, customerName: '未来改期' }),
      randomUUID(),
      NOW,
    )
    expect(created.status).toBe('APPOINTED')

    const updated = await service.update(commandContext(operationsId), created.id, {
      site: created.site,
      machineType: created.machineType,
      appointmentDate: '2026-11-20',
      period: 'AM',
      customerName: created.customerName,
      customerPhone: created.customerPhone ?? undefined,
      contactPerson: created.contactPerson,
    }, NOW)
    expect(updated).toMatchObject({
      appointmentDate: '2026-11-20',
      status: 'PENDING_APPOINTMENT',
    })

    const rescheduleNotification = await prisma.notification.findFirst({
      where: {
        eventType: 'MACHINE_VIEWING_APPOINTMENT_RESCHEDULED',
        sourceId: created.id,
      },
      select: { id: true },
    })
    expect(rescheduleNotification).not.toBeNull()

    const appointmentNotification = await prisma.notification.findFirst({
      where: {
        eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED',
        dedupeKey: { contains: ':r2' },
        sourceId: created.id,
      },
      select: { id: true },
    })
    expect(appointmentNotification).toBeNull()
  })

  it('returns status counts that keep non-status filters and ignore the selected status', async () => {
    await service.create(
      commandContext(purchasingId),
      input({ customerName: '计数客户' }),
      randomUUID(),
      BEFORE_NOTIFICATION_TIME,
    )

    await expect(queries.statusCounts(purchasingId, { keyword: '计数客户' })).resolves.toEqual({
      statuses: [
        { value: 'ALL', count: 1 },
        { value: 'PENDING_APPOINTMENT', count: 1 },
        { value: 'APPOINTED', count: 0 },
        { value: 'FEEDBACK_GIVEN', count: 0 },
        { value: 'CANCELLED', count: 0 },
      ],
    })
  })

  it('filters by keyword, status, site, machine type and appointment date range', async () => {
    const earlier = await service.create(
      commandContext(purchasingId),
      input({ appointmentDay: 5, customerName: '筛选甲', site: 'NEW_TAIPEI_LINKOU', machineType: 'MINI_TILLER' }),
      randomUUID(),
      NOW,
    )
    const later = await service.create(
      commandContext(purchasingId),
      input({ appointmentDay: 20, customerName: '筛选乙', site: 'TAICHUNG_LONGJING', machineType: 'SHREDDER' }),
      randomUUID(),
      NOW,
    )

    const keyword = await queries.listForActor(purchasingId, { page: 1, pageSize: 100, keyword: '筛选甲' })
    expect(keyword.items.map(item => item.id)).toEqual([earlier.id])

    const byStatus = await queries.listForActor(purchasingId, { page: 1, pageSize: 100, status: 'APPOINTED' })
    expect(byStatus.items.some(item => item.id === earlier.id)).toBe(true)
    expect(byStatus.items.some(item => item.id === later.id)).toBe(false)

    const bySiteAndType = await queries.listForActor(purchasingId, {
      page: 1,
      pageSize: 100,
      site: 'TAICHUNG_LONGJING',
      machineType: 'SHREDDER',
    })
    expect(bySiteAndType.items.some(item => item.id === later.id)).toBe(true)
    expect(bySiteAndType.items.some(item => item.id === earlier.id)).toBe(false)

    const byDate = await queries.listForActor(purchasingId, {
      page: 1,
      pageSize: 100,
      dateFrom: '2026-11-20',
      dateTo: '2026-11-20',
    })
    expect(byDate.items.some(item => item.id === later.id)).toBe(true)
    expect(byDate.items.some(item => item.id === earlier.id)).toBe(false)

    await expect(queries.listForActor(purchasingId, { page: 1, pageSize: 100, dateFrom: '2026-02-31' }))
      .rejects.toMatchObject({ code: 'MACHINE_VIEWING_VALIDATION_FAILED', status: 422 })
  })

  it('matches simplified and traditional customer names in both directions', async () => {
    const traditional = await service.create(
      commandContext(purchasingId),
      input({ appointmentDay: 6, customerName: '陳大文' }),
      randomUUID(),
      NOW,
    )
    const simplified = await service.create(
      commandContext(purchasingId),
      input({ appointmentDay: 7, customerName: '陈大文' }),
      randomUUID(),
      NOW,
    )

    const bySimplified = await queries.listForActor(purchasingId, {
      page: 1,
      pageSize: 100,
      keyword: '陈大文',
    })
    expect(bySimplified.items.map(item => item.id)).toEqual(
      expect.arrayContaining([traditional.id, simplified.id]),
    )

    const byTraditional = await queries.listForActor(purchasingId, {
      page: 1,
      pageSize: 100,
      keyword: '陳大文',
    })
    expect(byTraditional.items.map(item => item.id)).toEqual(
      expect.arrayContaining([traditional.id, simplified.id]),
    )
  })

  it('binds stamped photos, re-renders toggled photos and releases removed media through database triggers', async () => {
    const imageBytes = await sharp({
      create: { width: 160, height: 120, channels: 3, background: '#ffffff' },
    }).png().toBuffer()
    async function uploadSource(label: string): Promise<string> {
      const prepared = await media.prepare({
        actorUserId: operationsId,
        allowedTypes: ['IMAGE'],
        requestedType: 'IMAGE',
        declaredMimeType: 'image/png',
        originalFilename: `${label}.png`,
        pool: 'machine-viewing',
        stream: Readable.from(imageBytes),
      })
      await prisma.mediaAsset.update({
        where: { id: prepared.id },
        data: { uploadPurpose: 'MACHINE_VIEWING_PHOTO_SOURCE' },
      })
      return prepared.id
    }
    const sourceA = await uploadSource('a')
    const sourceB = await uploadSource('b')
    const assetIds = new Set<string>([sourceA, sourceB])

    const created = await service.create(
      commandContext(operationsId),
      input({
        customerName: '照片客户',
        remark: ' 想试机 ',
        photos: [
          { sourceMediaAssetId: sourceA },
          { sourceMediaAssetId: sourceB, canTestRun: true },
        ],
      }),
      randomUUID(),
      NOW,
    )
    expect(created.remark).toBe('想试机')
    expect(created.photos).toHaveLength(2)
    expect(created.photos.map(photo => ({
      sourceMediaAssetId: photo.sourceMediaAssetId,
      canTestRun: photo.canTestRun,
      sortOrder: photo.sortOrder,
    }))).toEqual([
      { sourceMediaAssetId: sourceA, canTestRun: false, sortOrder: 0 },
      { sourceMediaAssetId: sourceB, canTestRun: true, sortOrder: 1 },
    ])
    const renderedA = created.photos[0].mediaAssetId
    const renderedB = created.photos[1].mediaAssetId
    assetIds.add(renderedA)
    assetIds.add(renderedB)
    expect(renderedA).not.toBe(sourceA)
    expect(renderedB).not.toBe(sourceB)

    const assets = await prisma.mediaAsset.findMany({
      where: { id: { in: [sourceA, sourceB, renderedA, renderedB] } },
      select: { id: true, status: true, uploadPurpose: true, mimeType: true },
    })
    expect(assets).toEqual(expect.arrayContaining([
      expect.objectContaining({ id: sourceA, status: 'READY', uploadPurpose: 'MACHINE_VIEWING_PHOTO_SOURCE', mimeType: 'image/png' }),
      expect.objectContaining({ id: renderedA, status: 'READY', uploadPurpose: 'MACHINE_VIEWING_PHOTO', mimeType: 'image/png' }),
      expect.objectContaining({ id: renderedB, status: 'READY', uploadPurpose: 'MACHINE_VIEWING_PHOTO', mimeType: 'image/png' }),
    ]))

    const createdAtNotification = await prisma.notification.findFirst({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED', sourceId: created.id },
      select: { variables: true },
    })
    expect(createdAtNotification?.variables).toMatchObject({ remark: '想试机' })

    // 合成图与源图字节不同，且内容接口可返回带标签展示图。
    const content = await photoService.content(operationsId, renderedA, 'GET')
    const chunks: Buffer[] = []
    for await (const chunk of content.stream!) chunks.push(chunk as Buffer)
    expect(Buffer.concat(chunks).equals(imageBytes)).toBe(false)
    const otherContent = photoService.content(otherOperationsId, renderedA, 'GET')
    await expect(otherContent).rejects.toMatchObject({ code: 'MACHINE_VIEWING_PHOTO_NOT_FOUND', status: 404 })

    const updated = await service.update(
      commandContext(operationsId),
      created.id,
      {
        ...input({ customerName: '照片客户' }),
        appointmentDate: created.appointmentDate,
        remark: ' 改备注 ',
        photos: [
          { sourceMediaAssetId: sourceB, canTestRun: false },
          { sourceMediaAssetId: sourceA, canTestRun: true },
        ],
      },
      NOW,
    )
    expect(updated.remark).toBe('改备注')
    expect(updated.photos.map(photo => ({
      sourceMediaAssetId: photo.sourceMediaAssetId,
      canTestRun: photo.canTestRun,
      sortOrder: photo.sortOrder,
    }))).toEqual([
      { sourceMediaAssetId: sourceB, canTestRun: false, sortOrder: 0 },
      { sourceMediaAssetId: sourceA, canTestRun: true, sortOrder: 1 },
    ])
    const newRenderedB = updated.photos[0].mediaAssetId
    const newRenderedA = updated.photos[1].mediaAssetId
    assetIds.add(newRenderedB)
    assetIds.add(newRenderedA)
    expect(newRenderedB).not.toBe(renderedB)
    expect(newRenderedA).not.toBe(renderedA)
    const released = await prisma.mediaAsset.findUniqueOrThrow({
      where: { id: renderedA },
      select: { status: true },
    })
    expect(released.status).toBe('TRASHED')
    const notificationCountAfterEdit = await prisma.notification.count({
      where: { eventType: 'MACHINE_VIEWING_APPOINTMENT_CREATED', sourceId: created.id },
    })
    expect(notificationCountAfterEdit).toBe(1)

    await service.update(
      commandContext(operationsId),
      created.id,
      {
        ...input({ customerName: '照片客户' }),
        appointmentDate: created.appointmentDate,
        remark: '改备注',
        photos: [],
      },
      NOW,
    )
    await expect(prisma.machineViewingPhoto.count({ where: { appointmentId: created.id } })).resolves.toBe(0)
    const allAssets = await prisma.mediaAsset.findMany({
      where: { id: { in: [...assetIds] } },
      select: { status: true },
    })
    expect(allAssets.every(asset => asset.status === 'TRASHED')).toBe(true)
    // 全部照片移除后可物理清理测试媒体，避免阻塞用户删除。
    await prisma.mediaAsset.deleteMany({ where: { id: { in: [...assetIds] } } })
  })
})
