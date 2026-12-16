import { ensureReceiptNumberingRule } from './fixtures/sales-receipt-numbering-service.fixture'
import { NumberingCommandService } from '../src/modules/numbering/numbering-command.service'
import { Prisma } from '../src/generated/prisma/client'
import { SalesOrderProductEditService } from '../src/modules/sales-orders/sales-order-product-edit.service'
import { ConfigService } from '@nestjs/config'
import { createReceiptTestDatabase } from './fixtures/receipt-test-database'
import { FundPostingApplicationService } from '../src/modules/fund-accounts/application/fund-posting.service'
import { MediaContentDeliveryService } from '../src/modules/media/media-content-delivery.service'
import { chmod, mkdir, mkdtemp, rm, writeFile, rename } from 'node:fs/promises'
import { join } from 'node:path'
import { homedir } from 'node:os'
import mediaConfig, { createMediaConfiguration } from '../src/config/media.config'
import { randomUUID } from 'node:crypto'
import { Client } from 'pg'
import { Test } from '@nestjs/testing'
import type { INestApplication } from '@nestjs/common'
import { AppModule } from '../src/app.module'
import { configureApplication } from '../src/app.setup'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { AuditService } from '../src/modules/audit/audit.service'
import { SalesReceiptService } from '../src/modules/sales-orders/receipts/sales-receipt.service'
import { SalesReceiptQueryService } from '../src/modules/sales-orders/receipts/sales-receipt-query.service'
import { SalesOrderMutationService } from '../src/modules/sales-orders/sales-order-mutation.service'
import { FundAccountCommandService } from '../src/modules/fund-accounts/application/fund-account-command.service'
import { insertFixture, insertRequest } from './fixtures/sales-receipt-schema.fixture'
import { seedNotificationEventChannel } from './fixtures/notification-event-channel'
import { SalesReceiptStatusDto, SalesReceiptViewDto, type SalesReceiptRequestCreateDto } from '../src/modules/sales-orders/dto/sales-receipt.dto'

describe('sales receipt atomic posting in isolated PostgreSQL', () => {
  jest.setTimeout(90000)
  let app: INestApplication
  let prisma: PrismaService
  let service: SalesReceiptService
  let query: SalesReceiptQueryService
  let client: Client
  let database: Awaited<ReturnType<typeof createReceiptTestDatabase>>
  let mediaRoot: string
  beforeAll(async () => {
    // 凭证使用用户目录下独占测试目录，遵守媒体禁止系统临时目录的约束，结束后清理。
    mediaRoot = await mkdtemp(join(homedir(), '.qianshu-receipt-media-'))
    database = await createReceiptTestDatabase()
    const isolated = new PrismaService(new ConfigService({ DATABASE_URL: database.databaseUrl }))
    const module = await Test.createTestingModule({ imports: [AppModule] }).overrideProvider(PrismaService).useValue(isolated)
      .overrideProvider(mediaConfig.KEY).useValue(createMediaConfiguration({ MEDIA_STORAGE_ROOT: mediaRoot })).compile()
    app = module.createNestApplication()
    configureApplication(app, { nodeEnvironment: 'test' })
    await app.init()
    prisma = app.get(PrismaService)
    service = app.get(SalesReceiptService)
    query = app.get(SalesReceiptQueryService)
    client = new Client({ connectionString: database.databaseUrl })
    await client.connect()
    const currency = await prisma.currency.findUniqueOrThrow({ where: { code: 'TWD' } })
    await prisma.exchangeRate.upsert({ where: { currencyId: currency.id }, create: { currencyId: currency.id, foreignUnitsPerCny: '4.8' }, update: { foreignUnitsPerCny: '4.8', version: { increment: 1 } } })
    await prisma.currency.update({ where: { code: 'TWD' }, data: { enabled: true } })
    await prisma.$transaction(async tx => {
    const dictionary = await tx.dictionaryType.upsert({ where: { code: 'payment.method' }, create: { code: 'payment.method', name: '收款方式', enabled: false }, update: {} })
    if (!await tx.dictionaryItem.findFirst({ where: { dictionaryTypeId: dictionary.id, value: 'RECEIPT_TEST_TRANSFER' } })) await tx.dictionaryItem.create({ data: { dictionaryTypeId: dictionary.id, value: 'RECEIPT_TEST_TRANSFER', label: '测试转账', enabled: true } })
      await tx.dictionaryType.update({ where: { id: dictionary.id }, data: { enabled: true } })
    })
    // 表外水单发送要求真实企业微信群通知链路：渠道、应用、群目标、模板与策略缺一不可，
    // 缺少任一项都会被严格闸门拒绝并保持「待发群」。
    await prisma.notificationChannelSettings.upsert({
      where: { channel: 'WECOM' },
      create: { channel: 'WECOM', enabled: true },
      update: { enabled: true },
    })
    const wecomApp = await prisma.wecomApp.findUniqueOrThrow({ where: { key: 'default' } })
    await prisma.wecomApp.update({
      where: { id: wecomApp.id },
      data: { enabled: true, status: 'ACTIVE' },
    })
    await prisma.wecomTarget.upsert({
      where: { key: 'receipt-e2e-finance' },
      create: {
        key: 'receipt-e2e-finance',
        name: '收款 E2E 财务群',
        webhookKeyEncrypted: 'e2e-webhook-key',
        internalOnly: true,
        enabled: true,
      },
      update: { enabled: true, internalOnly: true },
    })
    await seedNotificationEventChannel(prisma, {
      eventType: 'SALES_RECEIPT_VOUCHER_SENT',
      channel: 'WECOM',
      sendMethod: 'ROBOT',
      targetMode: 'GROUP',
      targetConfig: { targetKeys: ['receipt-e2e-finance'] },
      allowSensitive: true,
      messages: [
        {
          kind: 'TEXT',
          payload: { title: null, content: '表外收款：{{amount}}', linkUrl: null },
        },
        {
          kind: 'IMAGE',
          payload: {},
          mediaPolicy: { sourceKeys: ['salesReceipt.voucher'], maxCount: 1 },
        },
      ],
    })
    await seedNotificationEventChannel(prisma, {
      eventType: 'SALES_RECEIPT_CANCELLED',
      channel: 'WECOM',
      sendMethod: 'ROBOT',
      targetMode: 'GROUP',
      targetConfig: { targetKeys: ['receipt-e2e-finance'] },
      allowSensitive: true,
      messages: [
        {
          kind: 'TEXT',
          payload: { title: null, content: '收款取消：{{collectionNo}} {{reason}}', linkUrl: null },
        },
      ],
    })
  })
  afterAll(async () => { await client?.end(); await app?.close(); await database?.close(); if (mediaRoot) await rm(mediaRoot, { recursive: true, force: true }) })
  function context(userId: string) { return { actorUserId: userId, requestId: randomUUID() } }
  /** 把申请推进到「待入账」：发送水单 → 确认收到，供只关心入账的用例复用。 */
  async function advanceToPosting(id: string, actorUserId: string) {
    await service.sendVoucher(context(actorUserId), id, { expectedVersion: 1 })
    await service.confirm(context(actorUserId), id, { expectedVersion: 2 })
  }
  async function fixture(share = '30') {
    await client.query('BEGIN')
    let fixture: Awaited<ReturnType<typeof insertFixture>>
    try {
      fixture = await insertFixture(client)
      await client.query(`INSERT INTO sales_order_documents (sales_order_id,media_asset_id,document_type,title,created_by_user_id) VALUES ($1,$2,'ORDER_ISSUANCE_VOUCHER','测试开单凭证',$3)`, [fixture.salesOrderId, fixture.assetId, fixture.userId])
      await client.query('COMMIT')
    } catch (error) { await client.query('ROLLBACK'); throw error }
    const role = await prisma.role.findUniqueOrThrow({ where: { code: 'system_admin' } })
    await prisma.userRole.create({ data: { userId: fixture.userId, roleId: role.id } })
    await ensureReceiptNumberingRule(prisma, fixture.userId)
    const account = await app.get(FundAccountCommandService).createUserAccount(context(fixture.userId), { userId: fixture.userId, userShareRate: share })
    const media = await prisma.mediaAsset.create({ data: { createdByUserId: fixture.userId, mediaType: 'IMAGE', status: 'UPLOADING', width: 1, height: 1, originalFilename: 'receipt.png', objectKey: `assets/${randomUUID()}.png`, mimeType: 'image/png', sizeBytes: 128n, checksumSha256: 'b'.repeat(64), uploadExpiresAt: new Date(Date.now() + 3600000) } })
    const root = mediaRoot
    await mkdir(join(root, 'assets'), { recursive: true, mode: 0o700 })
    await chmod(root, 0o700)
    await chmod(join(root, 'assets'), 0o700)
    await writeFile(join(root, media.objectKey!), Buffer.alloc(128), { mode: 0o600 })
    await app.get(MediaContentDeliveryService).stat(media.objectKey!)
    const method = await prisma.dictionaryItem.findFirstOrThrow({ where: { dictionaryType: { code: 'payment.method' }, enabled: true } })
    const input: SalesReceiptRequestCreateDto = { paymentType: 'DEPOSIT', amount: '1000', receivedAt: new Date(Date.now() - 1000).toISOString(), paymentMethod: method.value, remark: null, voucher: { mediaAssetId: media.id } }
    return { ...fixture, account, input }
  }
  it('submits without posting, replays once, approves once, and reverses original split after ratio/rate change', async () => {
    const f = await fixture()
    const reviewer = (await fixture()).userId
    const key = randomUUID()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, key)
    expect(submitted.status).toBe('PENDING_REVIEW')
    expect(submitted.collectionNo).toMatch(/^SC\d{8}$/u)
    expect(submitted.numberingIssuanceId).toEqual(expect.any(String))
    const issued = await prisma.numberingIssuance.findUniqueOrThrow({ where: { id: submitted.numberingIssuanceId! } })
    expect(issued.consumerCode).toBe('SALES_COLLECTION.CREATE')
    expect(issued.generatedNumber).toBe(submitted.collectionNo)
    expect(submitted.accountOwner.id).toBe(f.userId)
    expect(submitted.accountOwner.id).not.toBe(reviewer)
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect((await prisma.fundAccount.findUniqueOrThrow({ where: { id: f.account.id } })).balance.toFixed(2)).toBe('0.00')
    const replay = await service.submit(context(f.userId), f.salesOrderId, f.input, key)
    expect(replay).toMatchObject({ id: submitted.id, collectionNo: submitted.collectionNo, numberingIssuanceId: submitted.numberingIssuanceId })
    expect((await query.list({ keyword: submitted.collectionNo! })).items.map(item => item.id)).toContain(submitted.id)
    await expect(service.submit(context(f.userId), f.salesOrderId, { ...f.input, amount: '999' }, key)).rejects.toMatchObject({ code: 'SALES_RECEIPT_IDEMPOTENCY_CONFLICT' })
    await advanceToPosting(submitted.id, reviewer)
    expect((await query.getById(submitted.id)).status).toBe('PENDING_POSTING')
    const preview = await service.approvalContext(context(reviewer), submitted.id)
    expect(preview.businessAmount).toBe('208.33')
    const approved = await Promise.all([1, 2].map(() => service.approve(context(reviewer), submitted.id, { expectedVersion: 3, expectedContext: preview.expectedContext })))
    expect(approved[0]?.approvedPayment?.id).toBe(approved[1]?.approvedPayment?.id)
    const payment = approved[0].approvedPayment!
    expect(payment.posting?.entries.map(entry => entry.amount)).toEqual(['62.50', '145.83'])
    await prisma.fundAccount.update({ where: { id: f.account.id }, data: { userShareRate: '90', version: { increment: 1 } } })
    await app.get(FundPostingApplicationService).postManualAdjustment(context(f.userId), { userAccountId: f.account.id, amount: '-62.50', adjustmentMode: 'USER_ONLY', reason: '模拟余额已使用', idempotencyKey: randomUUID() })
    const order = await prisma.salesOrder.findUniqueOrThrow({ where: { id: f.salesOrderId } })
    const voidInput = { reason: '重复确认收款', expectedOrderVersion: order.version }
    await service.voidPayment(context(reviewer), f.salesOrderId, payment.id, voidInput)
    await service.voidPayment(context(reviewer), f.salesOrderId, payment.id, voidInput)
    const result = await query.getById(submitted.id)
    expect(result.status).toBe('APPROVED')
    expect(result.collectionNo).toBe(submitted.collectionNo)
    expect(result.numberingIssuanceId).toBe(submitted.numberingIssuanceId)
    expect(result.approvedPayment?.fundReversalBatchId).toBeTruthy()
    expect(result.approvedPayment?.reversal?.entries.map(entry => entry.amount)).toEqual(['62.50', '145.83'])
    expect((await prisma.fundAccount.findUniqueOrThrow({ where: { id: f.account.id } })).balance.toFixed(2)).toBe('-62.50')
    expect(await prisma.fundPostingBatch.count({ where: { businessId: submitted.id, kind: 'BUSINESS' } })).toBe(1)
    // 同一订单同时保留四类记录，验证关系筛选发生在分页前，且四个视图不重复计数。
    async function newReceiptInput(amount: string): Promise<SalesReceiptRequestCreateDto> {
      const media = await prisma.mediaAsset.create({ data: { createdByUserId: f.userId, mediaType: 'IMAGE', status: 'UPLOADING', width: 1, height: 1, originalFilename: 'receipt.png', objectKey: `assets/${randomUUID()}.png`, mimeType: 'image/png', sizeBytes: 128n, checksumSha256: 'b'.repeat(64), uploadExpiresAt: new Date(Date.now() + 3600000) } })
      await writeFile(join(mediaRoot, media.objectKey!), Buffer.alloc(128), { mode: 0o600 })
      await app.get(MediaContentDeliveryService).stat(media.objectKey!)
      return { ...f.input, amount, voucher: { mediaAssetId: media.id } }
    }
    const active = await service.submit(context(f.userId), f.salesOrderId, await newReceiptInput('300'), randomUUID())
    await advanceToPosting(active.id, reviewer)
    const activeContext = await service.approvalContext(context(reviewer), active.id)
    await service.approve(context(reviewer), active.id, { expectedVersion: 3, expectedContext: activeContext.expectedContext })
    await service.submit(context(f.userId), f.salesOrderId, await newReceiptInput('200'), randomUUID())
    const rejected = await service.submit(context(f.userId), f.salesOrderId, await newReceiptInput('100'), randomUUID())
    await service.reject(context(reviewer), rejected.id, { expectedVersion: 1, reason: '测试驳回记录' })
    const cancelledRequest = await service.submit(context(f.userId), f.salesOrderId, await newReceiptInput('50'), randomUUID())
    await service.cancel(context(f.userId), f.salesOrderId, cancelledRequest.id, { expectedVersion: 1, reason: '列表取消记录' })
    const filters = { accountOwnerUserId: f.userId, keyword: result.salesOrder.orderNo, currencyCode: 'TWD', submittedFrom: '2000-01-01T00:00:00.000Z', submittedTo: '2100-01-01T00:00:00.000Z', pageSize: 1 }
    const expectedCounts = { PENDING_REVIEW: 1, PENDING_CONFIRM: 0, PENDING_POSTING: 0, APPROVED: 1, REJECTED: 1, CANCELLED: 1, VOIDED: 1 }
    const activePage = await query.list({ ...filters, view: SalesReceiptViewDto.APPROVED })
    expect(activePage.total).toBe(1)
    expect(activePage.items.map(item => item.id)).toEqual([active.id])
    expect(activePage.statusCounts).toEqual(expectedCounts)
    const voidedPage = await query.list({ ...filters, view: SalesReceiptViewDto.VOIDED, status: SalesReceiptStatusDto.REJECTED })
    expect(voidedPage.total).toBe(1)
    expect(voidedPage.items.map(item => item.id)).toEqual([submitted.id])
    expect(voidedPage.items[0].status).toBe('APPROVED')
    expect(voidedPage.items[0].approvedPayment?.voidReason).toBe('重复确认收款')
    expect(voidedPage.items[0].approvedPayment?.fundReversalBatchId).toBeTruthy()
    expect(voidedPage.statusCounts).toEqual(expectedCounts)
    const emptyPage = await query.list({ ...filters, view: SalesReceiptViewDto.VOIDED, page: 2 })
    expect(emptyPage.items).toEqual([])
    expect(emptyPage.total).toBe(1)
    expect(emptyPage.statusCounts).toEqual(expectedCounts)
    const legacyPage = await query.list({ ...filters, status: SalesReceiptStatusDto.APPROVED, pageSize: 20 }, f.salesOrderId)
    expect(legacyPage.total).toBe(2)
    expect(legacyPage.items.map(item => item.id)).toEqual(expect.arrayContaining([active.id, submitted.id]))
    const noMatch = await query.list({ ...filters, currencyCode: 'MYR', view: SalesReceiptViewDto.VOIDED })
    expect(noMatch.total).toBe(0)
    expect(noMatch.statusCounts).toEqual({ PENDING_REVIEW: 0, PENDING_CONFIRM: 0, PENDING_POSTING: 0, APPROVED: 0, REJECTED: 0, CANCELLED: 0, VOIDED: 0 })

  })
  it('作废已完成订单的收款后回退待对账，并写状态历史与审计', async () => {
    const f = await fixture()
    const reviewer = (await fixture()).userId
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(submitted.id, reviewer)
    const preview = await service.approvalContext(context(reviewer), submitted.id)
    const approved = await service.approve(context(reviewer), submitted.id, {
      expectedVersion: 3,
      expectedContext: preview.expectedContext,
    })
    const payment = approved.approvedPayment!
    // 夹具订单没有货件：空订单置为已签收不违反签收联动触发器；已完成是派生状态，
    // 这里直接落库，只为验证作废后的回退分支。
    await prisma.salesOrder.update({
      where: { id: f.salesOrderId },
      data: { fulfillmentStatus: 'SIGNED', orderStatus: 'COMPLETED' },
    })
    const before = await prisma.salesOrder.findUniqueOrThrow({
      where: { id: f.salesOrderId },
      select: { version: true, paymentStatus: true },
    })
    expect(before.paymentStatus).toBe('PAID')

    await service.voidPayment(context(reviewer), f.salesOrderId, payment.id, {
      reason: '录错收款金额',
      expectedOrderVersion: before.version,
    })

    const after = await prisma.salesOrder.findUniqueOrThrow({
      where: { id: f.salesOrderId },
      select: { orderStatus: true, paymentStatus: true },
    })
    expect(after).toMatchObject({ orderStatus: 'PENDING_RECONCILIATION', paymentStatus: 'UNPAID' })
    const orderHistory = await prisma.salesOrderStatusHistory.findFirst({
      where: { salesOrderId: f.salesOrderId, dimension: 'ORDER', toStatus: 'PENDING_RECONCILIATION' },
      select: { fromStatus: true, reason: true },
    })
    expect(orderHistory).toMatchObject({
      fromStatus: 'COMPLETED',
      reason: '作废收款后订单不再付清，系统回退待对账',
    })
    const audit = await prisma.auditEvent.findFirst({
      where: { targetId: f.salesOrderId, eventType: 'SALES_ORDER_ORDER_STATUS_CHANGED' },
      orderBy: { occurredAt: 'desc' },
      select: { metadata: true },
    })
    expect(audit?.metadata).toMatchObject({
      automatic: true,
      trigger: 'PAYMENT_VOID',
      fromStatus: 'COMPLETED',
      toStatus: 'PENDING_RECONCILIATION',
    })
  })
  it('reserves pending, rejects with evidence, and resubmits the same voucher as a new request', async () => {
    const f = await fixture()
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await expect(service.submit(context(f.userId), f.salesOrderId, { ...f.input, amount: '1' }, randomUUID())).rejects.toMatchObject({ code: 'SALES_RECEIPT_AMOUNT_EXCEEDS_AVAILABLE' })
    expect((await query.list({}, f.salesOrderId)).pendingAmount).toBe('1000.00')
    await service.reject(context(f.userId), request.id, { expectedVersion: 1, reason: '请重新核对金额' })
    expect((await query.list({}, f.salesOrderId)).pendingAmount).toBe('0.00')
    const resubmitted = await service.submit(context(f.userId), f.salesOrderId, { ...f.input, resubmittedFromId: request.id, amount: '800' }, randomUUID())
    expect(resubmitted.id).not.toBe(request.id)
    expect(resubmitted.collectionNo).not.toBe(request.collectionNo)
    expect(resubmitted.voucher.mediaAssetId).toBe(request.voucher.mediaAssetId)
  })
  it('rolls back payment, balance and review when final audit fails', async () => {
    const f = await fixture()
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    const audit = app.get(AuditService)
    const real = audit.record.bind(audit)
    const failure = jest.spyOn(audit, 'record').mockImplementation((tx, input) => {
      if (input.eventType === 'SALES_RECEIPT_APPROVED') return Promise.reject(new Error('injected receipt audit failure'))
      return real(tx, input)
    })
    try { await expect(service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext })).rejects.toThrow('injected receipt audit failure') }
    finally { failure.mockRestore() }
    expect((await query.getById(request.id)).status).toBe('PENDING_POSTING')
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect((await prisma.fundAccount.findUniqueOrThrow({ where: { id: f.account.id } })).balance.toFixed(2)).toBe('0.00')
    expect(await prisma.fundPostingBatch.count({ where: { businessId: request.id } })).toBe(0)
  })
  it('rejects a document voucher for a new receipt request', async () => {
    const f = await fixture()
    const documentVoucher = await prisma.mediaAsset.create({ data: { createdByUserId: f.userId, mediaType: 'DOCUMENT', status: 'UPLOADING', originalFilename: 'legacy.pdf', objectKey: `assets/${randomUUID()}.pdf`, mimeType: 'application/pdf', sizeBytes: 128n, checksumSha256: 'd'.repeat(64), uploadExpiresAt: new Date(Date.now() + 3600000) } })
    await expect(service.submit(context(f.userId), f.salesOrderId, {
      ...f.input,
      voucher: { mediaAssetId: documentVoucher.id },
    }, randomUUID())).rejects.toMatchObject({ code: 'SALES_ORDER_DOCUMENT_UNAVAILABLE' })
    expect(await prisma.salesReceiptRequest.count({ where: { voucherMediaAssetId: documentVoucher.id } })).toBe(0)
  })
  it('rejects stale rate preview and legacy direct endpoint service', async () => {
    const f = await fixture()
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    await prisma.exchangeRate.update({ where: { id: preview.expectedContext.exchangeRateId }, data: { version: { increment: 1 } } })
    await expect(service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext })).rejects.toMatchObject({ code: 'SALES_RECEIPT_CONTEXT_CHANGED' })
    await expect(app.get(SalesOrderMutationService).recordPayment(context(f.userId), f.salesOrderId, f.input)).rejects.toMatchObject({ code: 'SALES_ORDER_RECEIPT_REVIEW_REQUIRED' })
  })
  it('serializes competing submissions and approve versus reject without duplicate postings', async () => {
    const f = await fixture()
    const secondVoucher = await prisma.mediaAsset.create({ data: { createdByUserId: f.userId, mediaType: 'IMAGE', status: 'UPLOADING', width: 1, height: 1, originalFilename: 'second.png', objectKey: `assets/${randomUUID()}.png`, mimeType: 'image/png', sizeBytes: 128n, checksumSha256: 'c'.repeat(64), uploadExpiresAt: new Date(Date.now() + 3600000) } })
    await writeFile(join(mediaRoot, secondVoucher.objectKey!), Buffer.alloc(128), { mode: 0o600 })
    const inputs = [{ ...f.input, amount: '600' }, { ...f.input, amount: '600', voucher: { mediaAssetId: secondVoucher.id } }]
    const outcomes = await Promise.allSettled(inputs.map(input => service.submit(context(f.userId), f.salesOrderId, input, randomUUID())))
    expect(outcomes.filter(item => item.status === 'fulfilled')).toHaveLength(1)
    const request = (await query.list({}, f.salesOrderId)).items[0]
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    const decisions = await Promise.allSettled([
      service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext }),
      service.reject(context(f.userId), request.id, { expectedVersion: 3, reason: '并发驳回' }),
    ])
    expect(decisions.filter(item => item.status === 'fulfilled')).toHaveLength(1)
    const final = await query.getById(request.id)
    expect(['APPROVED', 'REJECTED']).toContain(final.status)
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(final.status === SalesReceiptStatusDto.APPROVED ? 1 : 0)
  })
  it('blocks cancellation, price reduction, and approval with a physically missing voucher', async () => {
    const f = await fixture()
    await app.get(SalesOrderMutationService).updateOrderStatus(context(f.userId), f.salesOrderId, { toStatus: 'CONFIRMED' })
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await expect(app.get(SalesOrderMutationService).updateOrderStatus(context(f.userId), f.salesOrderId, { toStatus: 'CANCELLED', reason: '取消订单' })).rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    const line = await prisma.salesOrderLine.findFirstOrThrow({ where: { salesOrderId: f.salesOrderId } })
    const order = await prisma.salesOrder.findUniqueOrThrow({ where: { id: f.salesOrderId } })
    await expect(app.get(SalesOrderProductEditService).updateProducts(context(f.userId), f.salesOrderId, { expectedVersion: order.version, reason: '调低应收', confirmDepositReduction: false, existingLines: [{ lineId: line.id, name: line.productNameSnapshot, description: null, actualUnitPriceAmount: '450', desiredQuantity: 2 }], newLines: [] })).rejects.toMatchObject({ code: 'SALES_RECEIPT_AMOUNT_EXCEEDS_AVAILABLE' })
    await advanceToPosting(request.id, f.userId)
    // 进入待入账后仍占用订单：钱已经确认到账，取消订单必须继续被拦截。
    await expect(app.get(SalesOrderMutationService).updateOrderStatus(context(f.userId), f.salesOrderId, { toStatus: 'CANCELLED', reason: '取消订单' })).rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    const preview = await service.approvalContext(context(f.userId), request.id)
    const media = await prisma.mediaAsset.findUniqueOrThrow({ where: { id: request.voucher.mediaAssetId } })
    const path = join(mediaRoot, media.objectKey!)
    await rename(path, `${path}.temporarily-missing`)
    try { await expect(service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext })).rejects.toMatchObject({ code: 'SALES_ORDER_DOCUMENT_UNAVAILABLE' }) }
    finally { await rename(`${path}.temporarily-missing`, path) }
    expect((await query.getById(request.id)).status).toBe('PENDING_POSTING')
  })
  it.each(['0', '100'])('reverses only actual nonzero entries at %s percent', async share => {
    const f = await fixture(share)
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    const approved = await service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext })
    expect(approved.approvedPayment?.posting?.entries).toHaveLength(1)
    await service.voidPayment(context(f.userId), f.salesOrderId, approved.approvedPayment!.id, { expectedOrderVersion: approved.salesOrder.version, reason: '测试完整冲正' })
    expect((await query.getById(request.id)).approvedPayment?.reversal?.entries).toHaveLength(1)
  })

  it.each(['sales_order_documents', 'sales_order_payments', 'fund_ledger_entries', 'sales_orders'] as const)('rolls back the full approval when %s write fails', async table => {
    const f = await fixture()
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    await client.query(`CREATE FUNCTION receipt_test_fail_write() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'injected receipt write failure'; END $$`)
    await client.query(`CREATE TRIGGER receipt_test_fail_write BEFORE ${table === 'sales_orders' ? 'UPDATE' : 'INSERT'} ON "${table}" FOR EACH ROW EXECUTE FUNCTION receipt_test_fail_write()`)
    try { await expect(service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext })).rejects.toThrow() }
    finally {
      await client.query(`DROP TRIGGER receipt_test_fail_write ON "${table}"`)
      await client.query('DROP FUNCTION receipt_test_fail_write()')
    }
    expect((await query.getById(request.id)).status).toBe('PENDING_POSTING')
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect(await prisma.fundPostingBatch.count({ where: { businessId: request.id } })).toBe(0)
    expect((await prisma.fundAccount.findUniqueOrThrow({ where: { id: f.account.id } })).balance.toFixed(2)).toBe('0.00')
  })

  it('serializes approval and a currency-first rate update without deadlock or partial posting', async () => {
    const f = await fixture()
    const request = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await advanceToPosting(request.id, f.userId)
    const preview = await service.approvalContext(context(f.userId), request.id)
    const [approval, update] = await Promise.allSettled([
      service.approve(context(f.userId), request.id, { expectedVersion: 3, expectedContext: preview.expectedContext }),
      prisma.$transaction(async tx => {
        const currencies = await tx.$queryRaw<Array<{ id: string }>>(Prisma.sql`SELECT id FROM currencies WHERE code = 'TWD' FOR UPDATE`)
        await tx.$queryRaw(Prisma.sql`SELECT id FROM exchange_rates WHERE currency_id = ${currencies[0].id}::uuid FOR UPDATE`)
        await tx.exchangeRate.update({ where: { currencyId: currencies[0].id }, data: { foreignUnitsPerCny: '4.9', version: { increment: 1 } } })
      }),
    ])
    expect(update.status).toBe('fulfilled')
    const final = await query.getById(request.id)
    if (approval.status === 'fulfilled') {
      expect(final.status).toBe('APPROVED')
      expect(final.approvedPayment?.foreignUnitsPerCnySnapshot).toBe(preview.foreignUnitsPerCny)
      expect(final.approvedPayment?.posting?.businessAmount).toBe(preview.businessAmount)
      expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(1)
      expect(await prisma.fundPostingBatch.count({ where: { businessId: request.id } })).toBe(1)
    } else {
      expect(approval.reason).toMatchObject({ code: 'SALES_RECEIPT_CONTEXT_CHANGED' })
      expect(final.status).toBe('PENDING_POSTING')
      expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
      expect(await prisma.fundPostingBatch.count({ where: { businessId: request.id } })).toBe(0)
      expect((await prisma.fundAccount.findUniqueOrThrow({ where: { id: f.account.id } })).balance.toFixed(2)).toBe('0.00')
    }
  })

  it('does not consume an issuance or sequence when submission audit fails', async () => {
    const f = await fixture()
    const rule = await prisma.numberingRule.findUniqueOrThrow({ where: { ruleCode: 'SALES_COLLECTION' } })
    const before = await prisma.numberingPeriodState.findMany({ where: { ruleId: rule.id } })
    const count = await prisma.numberingIssuance.count({ where: { ruleId: rule.id } })
    const audit = app.get(AuditService)
    const real = audit.record.bind(audit)
    const failure = jest.spyOn(audit, 'record').mockImplementation((tx, input) => input.eventType === 'SALES_RECEIPT_SUBMITTED' ? Promise.reject(new Error('injected submit audit failure')) : real(tx, input))
    const key = randomUUID()
    try { await expect(service.submit(context(f.userId), f.salesOrderId, f.input, key)).rejects.toThrow('injected submit audit failure') }
    finally { failure.mockRestore() }
    expect(await prisma.salesReceiptRequest.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect(await prisma.numberingIssuance.count({ where: { ruleId: rule.id } })).toBe(count)
    expect(await prisma.numberingPeriodState.findMany({ where: { ruleId: rule.id } })).toEqual(before)
    expect((await prisma.mediaAsset.findUniqueOrThrow({ where: { id: f.input.voucher.mediaAssetId } })).status).toBe('UPLOADING')
    const accepted = await service.submit(context(f.userId), f.salesOrderId, f.input, key)
    expect(accepted.collectionNo).toBeTruthy()
    expect(await prisma.numberingIssuance.count({ where: { ruleId: rule.id } })).toBe(count + 1)
  })
  it('namespaces the same client key by submitter', async () => {
    const first = await fixture()
    const second = await fixture()
    const key = randomUUID()
    const receipts = await Promise.all([
      service.submit(context(first.userId), first.salesOrderId, first.input, key),
      service.submit(context(second.userId), second.salesOrderId, second.input, key),
    ])
    expect(receipts[0].collectionNo).not.toBe(receipts[1].collectionNo)
    expect(receipts[0].numberingIssuanceId).not.toBe(receipts[1].numberingIssuanceId)
  })
  it('returns a safe configuration error without activating evidence when the numbering rule is disabled', async () => {
    const f = await fixture()
    const rule = await prisma.numberingRule.findUniqueOrThrow({ where: { ruleCode: 'SALES_COLLECTION' } })
    const command = app.get(NumberingCommandService)
    const disabled = await command.disable(context(f.userId), rule.id, { expectedVersion: rule.version })
    const count = await prisma.numberingIssuance.count({ where: { ruleId: rule.id } })
    try {
      await expect(service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())).rejects.toMatchObject({ code: 'SALES_RECEIPT_NUMBERING_UNAVAILABLE', status: 409 })
      expect(await prisma.salesReceiptRequest.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
      expect(await prisma.numberingIssuance.count({ where: { ruleId: rule.id } })).toBe(count)
      expect((await prisma.mediaAsset.findUniqueOrThrow({ where: { id: f.input.voucher.mediaAssetId } })).status).toBe('UPLOADING')
    } finally { await command.enable(context(f.userId), rule.id, { expectedVersion: disabled.version }) }
  })

  it('sends the voucher image to the configured group exactly once and posts only after confirmation', async () => {
    const f = await fixture()
    const reviewer = f.userId
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    const sent = await service.sendVoucher(context(reviewer), submitted.id, { expectedVersion: 1 })
    expect(sent.status).toBe('PENDING_CONFIRM')
    expect(sent.voucherSentBy?.id).toBe(reviewer)
    expect(sent.voucherSentAt).toEqual(expect.any(String))
    expect(sent.confirmedAt).toBeNull()
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)

    const notification = await prisma.notification.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } })
    expect(notification.status).toBe('PENDING')
    expect(notification.variables).toMatchObject({
      amount: '1000.00',
      currencyCode: 'TWD',
    })
    expect(typeof (notification.variables as Record<string, unknown>).submitterName).toBe('string')
    const media = await prisma.notificationMedia.findMany({ where: { notificationId: notification.id } })
    expect(media).toEqual([expect.objectContaining({ mediaAssetId: submitted.voucher.mediaAssetId, blockedReason: null })])
    const delivery = await prisma.wecomDelivery.findFirstOrThrow({ where: { notificationId: notification.id } })
    expect(delivery).toMatchObject({ status: 'PENDING', recipientUserId: null, transport: 'ROBOT' })
    expect(delivery.targetId).toBeTruthy()
    expect(await prisma.wecomDeliveryMedia.findMany({ where: { deliveryId: delivery.id } })).toEqual([
      expect.objectContaining({ mediaAssetId: submitted.voucher.mediaAssetId, status: 'PENDING' }),
    ])

    // 同一操作者重放不会重复播报或再占用一条通知编号。
    const replay = await service.sendVoucher(context(reviewer), submitted.id, { expectedVersion: 1 })
    expect(replay.status).toBe('PENDING_CONFIRM')
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } })).toBe(1)

    const confirmed = await service.confirm(context(reviewer), submitted.id, { expectedVersion: 2 })
    expect(confirmed.status).toBe('PENDING_POSTING')
    expect(confirmed.confirmedBy?.id).toBe(reviewer)
    expect(confirmed.confirmedAt).toEqual(expect.any(String))
    // 确认收到仍然不产生正式收款与资金分录，付款状态只在入账时变化。
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect((await prisma.salesOrder.findUniqueOrThrow({ where: { id: f.salesOrderId } })).paymentStatus).toBe('UNPAID')
    expect(await prisma.fundPostingBatch.count({ where: { businessId: submitted.id } })).toBe(0)
    expect((await service.confirm(context(reviewer), submitted.id, { expectedVersion: 2 })).status).toBe('PENDING_POSTING')

    const preview = await service.approvalContext(context(reviewer), submitted.id)
    const approved = await service.approve(context(reviewer), submitted.id, { expectedVersion: 3, expectedContext: preview.expectedContext })
    expect(approved.status).toBe('APPROVED')
    expect(approved.approvedPayment?.id).toBeTruthy()
    expect((await prisma.salesOrder.findUniqueOrThrow({ where: { id: f.salesOrderId } })).paymentStatus).toBe('PAID')
  })
  it('skips the group send and advances to pending confirmation without any outbound notification', async () => {
    const f = await fixture()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    const skipped = await service.skipVoucher(context(f.userId), submitted.id, { expectedVersion: 1 })
    expect(skipped.status).toBe('PENDING_CONFIRM')
    expect(skipped.voucherSendSkipped).toBe(true)
    expect(skipped.voucherSentBy?.id).toBe(f.userId)
    expect(skipped.voucherSentAt).toEqual(expect.any(String))
    expect(skipped.confirmedAt).toBeNull()
    // 过流程仍然只是表外收款申请，不生成正式收款或资金分录。
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    // 不发布任何群通知：通知行、企业微信投递与附件队列都没有新增。
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } })).toBe(0)
    expect(await prisma.wecomDelivery.count({ where: { notification: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } } })).toBe(0)
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SKIPPED', targetId: submitted.id } })).toBe(1)

    // 同一操作者重放返回当前状态，不重复推进或重复写审计。
    const replay = await service.skipVoucher(context(f.userId), submitted.id, { expectedVersion: 1 })
    expect(replay.status).toBe('PENDING_CONFIRM')
    expect(replay.version).toBe(2)
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SKIPPED', targetId: submitted.id } })).toBe(1)

    // 过流程之后仍按正常第二步确认到账，再进入待入账。
    const confirmed = await service.confirm(context(f.userId), submitted.id, { expectedVersion: 2 })
    expect(confirmed.status).toBe('PENDING_POSTING')
    expect(confirmed.voucherSendSkipped).toBe(true)
  })
  it('keeps send and skip mutually exclusive on the same transition', async () => {
    const sentFixture = await fixture()
    const sentRequest = await service.submit(context(sentFixture.userId), sentFixture.salesOrderId, sentFixture.input, randomUUID())
    await service.sendVoucher(context(sentFixture.userId), sentRequest.id, { expectedVersion: 1 })
    await expect(service.skipVoucher(context(sentFixture.userId), sentRequest.id, { expectedVersion: 1 }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })

    const skippedFixture = await fixture()
    const skippedRequest = await service.submit(context(skippedFixture.userId), skippedFixture.salesOrderId, skippedFixture.input, randomUUID())
    await service.skipVoucher(context(skippedFixture.userId), skippedRequest.id, { expectedVersion: 1 })
    // 过流程记录不能再走发群：否则会绕过 voucher_send_skipped 标记把未发群伪装成已发群。
    await expect(service.sendVoucher(context(skippedFixture.userId), skippedRequest.id, { expectedVersion: 1 }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: skippedRequest.id } })).toBe(0)
  })
  it('reopens a pending confirmation back to pending send and clears the voucher evidence', async () => {
    const f = await fixture()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await service.skipVoucher(context(f.userId), submitted.id, { expectedVersion: 1 })
    const reopened = await service.reopenVoucher(context(f.userId), submitted.id, { expectedVersion: 2 })
    expect(reopened.status).toBe('PENDING_REVIEW')
    expect(reopened.version).toBe(3)
    expect(reopened.voucherSendSkipped).toBe(false)
    expect(reopened.voucherSentBy).toBeNull()
    expect(reopened.voucherSentAt).toBeNull()
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_REOPENED', targetId: submitted.id } })).toBe(1)
    // 审计保留退回前的处理方式，便于追溯是发群还是过流程被退回。
    const audit = await prisma.auditEvent.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_VOUCHER_REOPENED', targetId: submitted.id } })
    expect(audit.metadata).toMatchObject({ fromStatus: 'PENDING_CONFIRM', skipped: true })

    // 网络重放返回当前状态，不重复推进或重复写审计。
    const replay = await service.reopenVoucher(context(f.userId), submitted.id, { expectedVersion: 2 })
    expect(replay.status).toBe('PENDING_REVIEW')
    expect(replay.version).toBe(3)
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_REOPENED', targetId: submitted.id } })).toBe(1)

    // 退回后可以重新发群，版本继续递增；确认与入账仍走原链路。
    const resent = await service.sendVoucher(context(f.userId), submitted.id, { expectedVersion: 3 })
    expect(resent.status).toBe('PENDING_CONFIRM')
    expect(resent.version).toBe(4)
    const confirmed = await service.confirm(context(f.userId), submitted.id, { expectedVersion: 4 })
    expect(confirmed.status).toBe('PENDING_POSTING')
    // 已进入待入账后不能再退回待发群。
    await expect(service.reopenVoucher(context(f.userId), submitted.id, { expectedVersion: 5 }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    const preview = await service.approvalContext(context(f.userId), submitted.id)
    const approved = await service.approve(context(f.userId), submitted.id, { expectedVersion: 5, expectedContext: preview.expectedContext })
    expect(approved.status).toBe('APPROVED')
  })
  it('reopens a real group send without publishing another notification', async () => {
    const f = await fixture()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    await expect(service.reopenVoucher(context(f.userId), submitted.id, { expectedVersion: 1 }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    await service.sendVoucher(context(f.userId), submitted.id, { expectedVersion: 1 })
    const reopened = await service.reopenVoucher(context(f.userId), submitted.id, { expectedVersion: 2 })
    expect(reopened.status).toBe('PENDING_REVIEW')
    expect(reopened.voucherSentBy).toBeNull()
    expect(reopened.voucherSentAt).toBeNull()
    // 退回只清证据，不会重发或撤销已投递的群消息。
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } })).toBe(1)
    await expect(service.confirm(context(f.userId), submitted.id, { expectedVersion: 3 }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
  })
  it('fails closed when the group notification is not configured and leaves the request in pending-send', async () => {
    const f = await fixture()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    const channel = await prisma.notificationEventChannel.findUniqueOrThrow({ where: { eventType_channel: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', channel: 'WECOM' } } })
    await prisma.notificationEventChannel.update({ where: { id: channel.id }, data: { enabled: false } })
    try {
      await expect(service.sendVoucher(context(f.userId), submitted.id, { expectedVersion: 1 })).rejects.toMatchObject({ code: 'SALES_RECEIPT_VOUCHER_SEND_UNAVAILABLE' })
      const current = await query.getById(submitted.id)
      expect(current.status).toBe('PENDING_REVIEW')
      expect(current.version).toBe(1)
      expect(current.voucherSentAt).toBeNull()
      // 通知行与通知编号随事务一起回滚，不留下半条记录。
      expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: submitted.id } })).toBe(0)
    } finally {
      await prisma.notificationEventChannel.update({ where: { id: channel.id }, data: { enabled: true } })
    }
  })
  it('refuses to send a legacy document voucher and keeps the request in pending-send', async () => {
    const f = await fixture()
    // READY 资产必须在同一事务内被申请引用，否则媒体引用触发器会拒绝孤立资产。
    const documentAssetId = randomUUID()
    let requestId: string
    await client.query('BEGIN')
    try {
      await client.query(`INSERT INTO media_assets (id, media_type, status, object_key, original_filename,
        mime_type, size_bytes, checksum_sha256, created_by_user_id)
        VALUES ($1, 'DOCUMENT', 'READY', $2, 'legacy.pdf', 'application/pdf', 128, $3, $4)`,
      [documentAssetId, `assets/${documentAssetId}.pdf`, 'd'.repeat(64), f.userId])
      requestId = await insertRequest(client, f, '100', documentAssetId)
      await client.query('COMMIT')
    } catch (error) { await client.query('ROLLBACK'); throw error }
    await writeFile(join(mediaRoot, `assets/${documentAssetId}.pdf`), Buffer.alloc(128), { mode: 0o600 })
    await expect(service.sendVoucher(context(f.userId), requestId, { expectedVersion: 1 })).rejects.toMatchObject({ code: 'SALES_RECEIPT_VOUCHER_NOT_IMAGE' })
    const current = await query.getById(requestId)
    expect(current.status).toBe('PENDING_REVIEW')
    expect(current.voucher.mediaType).toBe('DOCUMENT')
    // 过流程不发送图片，因此 PDF 凭证可以跳过发群直接进入待确认。
    const skipped = await service.skipVoucher(context(f.userId), requestId, { expectedVersion: 1 })
    expect(skipped.status).toBe('PENDING_CONFIRM')
    expect(skipped.voucherSendSkipped).toBe(true)
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_VOUCHER_SENT', sourceId: requestId } })).toBe(0)
  })
  it('cancels pending-send and pending-confirm, releases reservation, notifies the finance group, and allows resubmission', async () => {
    const f = await fixture()
    const submitted = await service.submit(context(f.userId), f.salesOrderId, f.input, randomUUID())
    const cancelled = await service.cancel(context(f.userId), f.salesOrderId, submitted.id, { expectedVersion: 1, reason: '金额填错' })
    expect(cancelled).toMatchObject({ status: 'CANCELLED', version: 2, cancelReason: '金额填错', voucherSendSkipped: false, approvedPayment: null })
    expect(cancelled.cancelledBy?.id).toBe(f.userId)
    expect(cancelled.cancelledAt).toEqual(expect.any(String))
    expect(await prisma.salesOrderPayment.count({ where: { salesOrderId: f.salesOrderId } })).toBe(0)
    expect((await prisma.salesOrder.findUniqueOrThrow({ where: { id: f.salesOrderId } })).paymentStatus).toBe('UNPAID')
    expect(await prisma.fundPostingBatch.count({ where: { businessId: submitted.id } })).toBe(0)
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_CANCELLED', targetId: submitted.id } })).toBe(1)
    const audit = await prisma.auditEvent.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_CANCELLED', targetId: submitted.id } })
    expect(audit.metadata).toMatchObject({ fromStatus: 'PENDING_REVIEW', voucherSendSkipped: false })
    const notification = await prisma.notification.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_CANCELLED', sourceId: submitted.id } })
    expect(notification.status).toBe('PENDING')
    const cancelVariables = notification.variables as Record<string, unknown>
    expect(cancelVariables).toMatchObject({
      amount: '1000.00',
      currencyCode: 'TWD',
      collectionNo: submitted.collectionNo,
      reason: '金额填错',
      fromStatus: '待发群',
    })
    expect(typeof cancelVariables.submitterName).toBe('string')
    expect(typeof cancelVariables.cancelledByName).toBe('string')
    expect(await prisma.notificationMedia.count({ where: { notificationId: notification.id } })).toBe(0)
    const delivery = await prisma.wecomDelivery.findFirstOrThrow({ where: { notificationId: notification.id } })
    expect(delivery).toMatchObject({ status: 'PENDING', recipientUserId: null, transport: 'ROBOT' })

    // 同一操作者按原原因重放视为成功，不重复写审计或通知；换原因重放冲突。
    const replay = await service.cancel(context(f.userId), f.salesOrderId, submitted.id, { expectedVersion: 1, reason: '金额填错' })
    expect(replay.status).toBe('CANCELLED')
    expect(await prisma.auditEvent.count({ where: { eventType: 'SALES_RECEIPT_CANCELLED', targetId: submitted.id } })).toBe(1)
    expect(await prisma.notification.count({ where: { eventType: 'SALES_RECEIPT_CANCELLED', sourceId: submitted.id } })).toBe(1)
    await expect(service.cancel(context(f.userId), f.salesOrderId, submitted.id, { expectedVersion: 1, reason: '另一个原因' }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })

    // 取消原因必填，路径订单必须与申请归属一致。
    const reasonFixture = await fixture()
    const reasonRequest = await service.submit(context(reasonFixture.userId), reasonFixture.salesOrderId, reasonFixture.input, randomUUID())
    await expect(service.cancel(context(reasonFixture.userId), reasonFixture.salesOrderId, reasonRequest.id, { expectedVersion: 1, reason: '   ' }))
      .rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    await expect(service.cancel(context(reasonFixture.userId), randomUUID(), reasonRequest.id, { expectedVersion: 1, reason: '错误订单' }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_NOT_FOUND' })

    // 取消释放待审核金额，可复用原凭证从已取消申请重新提交。
    expect((await query.list({}, f.salesOrderId)).pendingAmount).toBe('0.00')
    const resubmitted = await service.submit(context(f.userId), f.salesOrderId, { ...f.input, resubmittedFromId: submitted.id }, randomUUID())
    expect(resubmitted.status).toBe('PENDING_REVIEW')
    expect(resubmitted.resubmittedFromId).toBe(submitted.id)
    expect(resubmitted.voucher.mediaAssetId).toBe(f.input.voucher.mediaAssetId)

    // 待确认取消保留发群/过流程证据，并区分通知里的取消前状态。
    const confirmFixture = await fixture()
    const confirmRequest = await service.submit(context(confirmFixture.userId), confirmFixture.salesOrderId, confirmFixture.input, randomUUID())
    await service.skipVoucher(context(confirmFixture.userId), confirmRequest.id, { expectedVersion: 1 })
    const cancelledConfirm = await service.cancel(context(confirmFixture.userId), confirmFixture.salesOrderId, confirmRequest.id, { expectedVersion: 2, reason: '客户撤回' })
    expect(cancelledConfirm).toMatchObject({ status: 'CANCELLED', version: 3, voucherSendSkipped: true, cancelReason: '客户撤回' })
    expect(cancelledConfirm.voucherSentBy?.id).toBe(confirmFixture.userId)
    expect(cancelledConfirm.voucherSentAt).toEqual(expect.any(String))
    const confirmNotification = await prisma.notification.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_CANCELLED', sourceId: confirmRequest.id } })
    expect(confirmNotification.variables).toMatchObject({ fromStatus: '待确认', reason: '客户撤回' })
    const confirmAudit = await prisma.auditEvent.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_CANCELLED', targetId: confirmRequest.id } })
    expect(confirmAudit.metadata).toMatchObject({ fromStatus: 'PENDING_CONFIRM', voucherSendSkipped: true })

    // 待入账已确认到账，不能在订单侧取消。
    const postingFixture = await fixture()
    const postingRequest = await service.submit(context(postingFixture.userId), postingFixture.salesOrderId, postingFixture.input, randomUUID())
    await advanceToPosting(postingRequest.id, postingFixture.userId)
    await expect(service.cancel(context(postingFixture.userId), postingFixture.salesOrderId, postingRequest.id, { expectedVersion: 3, reason: '待入账取消' }))
      .rejects.toMatchObject({ code: 'SALES_RECEIPT_STATE_CHANGED' })
    expect((await query.getById(postingRequest.id)).status).toBe('PENDING_POSTING')

    // 通知渠道停用只让通知落 FAILED，不阻断取消。
    const channel = await prisma.notificationEventChannel.findUniqueOrThrow({ where: { eventType_channel: { eventType: 'SALES_RECEIPT_CANCELLED', channel: 'WECOM' } } })
    await prisma.notificationEventChannel.update({ where: { id: channel.id }, data: { enabled: false } })
    try {
      const disabledFixture = await fixture()
      const disabledRequest = await service.submit(context(disabledFixture.userId), disabledFixture.salesOrderId, disabledFixture.input, randomUUID())
      const cancelledWithoutChannel = await service.cancel(context(disabledFixture.userId), disabledFixture.salesOrderId, disabledRequest.id, { expectedVersion: 1, reason: '停用渠道取消' })
      expect(cancelledWithoutChannel.status).toBe('CANCELLED')
      const failedNotification = await prisma.notification.findFirstOrThrow({ where: { eventType: 'SALES_RECEIPT_CANCELLED', sourceId: disabledRequest.id } })
      expect(failedNotification.status).toBe('FAILED')
    } finally {
      await prisma.notificationEventChannel.update({ where: { id: channel.id }, data: { enabled: true } })
    }
  })
  it('rejects from every in-flight stage and releases the reserved amount', async () => {
    const entry = await fixture()
    const entryRequest = await service.submit(context(entry.userId), entry.salesOrderId, entry.input, randomUUID())
    await service.reject(context(entry.userId), entryRequest.id, { expectedVersion: 1, reason: '待发群驳回' })

    const confirming = await fixture()
    const confirmRequest = await service.submit(context(confirming.userId), confirming.salesOrderId, confirming.input, randomUUID())
    await service.sendVoucher(context(confirming.userId), confirmRequest.id, { expectedVersion: 1 })
    await service.reject(context(confirming.userId), confirmRequest.id, { expectedVersion: 2, reason: '待确认驳回' })

    const posting = await fixture()
    const postingRequest = await service.submit(context(posting.userId), posting.salesOrderId, posting.input, randomUUID())
    await advanceToPosting(postingRequest.id, posting.userId)
    await service.reject(context(posting.userId), postingRequest.id, { expectedVersion: 3, reason: '待入账驳回' })

    expect((await query.getById(entryRequest.id)).status).toBe('REJECTED')
    expect((await query.getById(confirmRequest.id)).version).toBe(3)
    const rejected = await query.getById(postingRequest.id)
    expect(rejected.status).toBe('REJECTED')
    expect(rejected.version).toBe(4)
    for (const [orderId, id] of [[entry.salesOrderId, entryRequest.id], [confirming.salesOrderId, confirmRequest.id], [posting.salesOrderId, postingRequest.id]] as const) {
      expect((await query.list({}, orderId)).pendingAmount).toBe('0.00')
      expect((await query.getById(id)).status).toBe('REJECTED')
    }
  })

})
