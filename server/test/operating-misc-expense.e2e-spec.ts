import { createHash, randomUUID } from 'node:crypto'
import { mkdtemp, readFile, rm } from 'node:fs/promises'
import { homedir } from 'node:os'
import { join } from 'node:path'
import { Readable } from 'node:stream'

import type { INestApplication } from '@nestjs/common'
import { Test } from '@nestjs/testing'
import sharp from 'sharp'

import { AppModule } from '../src/app.module'
import mediaConfig, { createMediaConfiguration } from '../src/config/media.config'
import { PrismaService } from '../src/infrastructure/database/prisma.service'
import { FundAccountCommandService } from '../src/modules/fund-accounts/application/fund-account-command.service'
import { MediaAssetService } from '../src/modules/media/media-asset.service'
import { MediaContentValidator } from '../src/modules/media/media-content-validator'
import {
  OPERATING_MISC_EXPENSE_PROOF_POOL,
  OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE,
} from '../src/modules/operating-misc-expenses/operating-misc-expense.contract'
import type { CreateOperatingMiscExpenseDto } from '../src/modules/operating-misc-expenses/operating-misc-expense.dto'
import { OperatingMiscExpenseQueryService } from '../src/modules/operating-misc-expenses/operating-misc-expense-query.service'
import { OperatingMiscExpenseService } from '../src/modules/operating-misc-expenses/operating-misc-expense.service'

jest.setTimeout(90_000)

const USER_PREFIX = 'fund_misc_'

interface ExpenseInput extends Omit<CreateOperatingMiscExpenseDto, 'category'> {
  category: string
}

describe('operating misc expenses against isolated PostgreSQL', () => {
  let application: INestApplication
  let prisma: PrismaService
  let accounts: FundAccountCommandService
  let expenses: OperatingMiscExpenseService
  let queries: OperatingMiscExpenseQueryService
  let media: MediaAssetService
  let png: Buffer
  let financeId: string
  let aliceId: string
  let bobId: string
  let noAccountId: string
  let aliceAccountId: string
  let bobAccountId: string
  let mediaRoot: string

  beforeAll(async () => {
    mediaRoot = await mkdtemp(join(homedir(), '.qianshu-operating-misc-expense-media-'))
    png = await sharp({
      create: { width: 2, height: 2, channels: 3, background: '#ffffff' },
    }).png().toBuffer()
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(mediaConfig.KEY)
      .useValue(createMediaConfiguration({ MEDIA_STORAGE_ROOT: mediaRoot }))
      .overrideProvider(MediaContentValidator)
      .useValue({
        validate: async (input: { declaredMimeType: string, sourcePath: string }) => {
          const bytes = await readFile(input.sourcePath)
          return {
            canonicalExtension: '.png',
            checksumSha256: createHash('sha256').update(bytes).digest('hex'),
            height: 2,
            mediaType: 'IMAGE',
            mimeType: input.declaredMimeType,
            sizeBytes: BigInt(bytes.length),
            width: 2,
          }
        },
      })
      .compile()
    application = moduleRef.createNestApplication()
    await application.init()
    prisma = application.get(PrismaService)
    accounts = application.get(FundAccountCommandService)
    expenses = application.get(OperatingMiscExpenseService)
    queries = application.get(OperatingMiscExpenseQueryService)
    media = application.get(MediaAssetService)

    financeId = await createUser('finance', '杂费财务')
    aliceId = await createUser('alice', '杂费运营甲')
    bobId = await createUser('bob', '杂费运营乙')
    noAccountId = await createUser('noaccount', '未开户运营')
    aliceAccountId = (await accounts.createUserAccount(commandContext('account-a'), {
      userId: aliceId,
      userShareRate: '30',
    })).id
    bobAccountId = (await accounts.createUserAccount(commandContext('account-b'), {
      userId: bobId,
      userShareRate: '50',
    })).id
  })

  afterAll(async () => {
    try {
      await cleanup()
    }
    finally {
      await application?.close()
      await rm(mediaRoot, { recursive: true, force: true })
    }
  })

  function commandContext(prefix: string) {
    return {
      actorUserId: financeId,
      requestId: `fund_misc_${prefix.slice(0, 10)}_${randomUUID()}`,
    }
  }

  async function createUser(label: string, displayName: string): Promise<string> {
    const suffix = randomUUID().replaceAll('-', '')
    const username = `${USER_PREFIX}${label}_${suffix}`
    const user = await prisma.user.create({
      data: {
        username,
        usernameNormalized: username,
        displayName,
        passwordHash: 'hash',
        passwordChangedAt: new Date(),
        profile: { create: {} },
      },
      select: { id: true },
    })
    return user.id
  }

  async function imageAsset(input: { purpose: string } = { purpose: OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE }): Promise<string> {
    const asset = await media.prepare({
      actorUserId: financeId,
      allowedTypes: ['IMAGE'],
      requestedType: 'IMAGE',
      declaredMimeType: 'image/png',
      originalFilename: '杂费财务-运营杂费付款截图.png',
      pool: OPERATING_MISC_EXPENSE_PROOF_POOL,
      stream: Readable.from(png),
    })
    await prisma.mediaAsset.update({
      where: { id: asset.id },
      data: { uploadPurpose: input.purpose },
    })
    return asset.id
  }

  async function proofAsset(): Promise<string> {
    return imageAsset()
  }

  async function createExpense(input: ExpenseInput, key = randomUUID()) {
    return expenses.create(
      commandContext('create'),
      input as CreateOperatingMiscExpenseDto,
      key,
    )
  }

  async function balances() {
    const company = await prisma.fundAccount.findFirstOrThrow({
      where: { ownerType: 'COMPANY' },
      select: { id: true, balance: true },
    })
    const alice = await prisma.fundAccount.findUniqueOrThrow({ where: { id: aliceAccountId }, select: { balance: true } })
    const bob = await prisma.fundAccount.findUniqueOrThrow({ where: { id: bobAccountId }, select: { balance: true } })
    return {
      company: company.balance.toFixed(2),
      alice: alice.balance.toFixed(2),
      bob: bob.balance.toFixed(2),
    }
  }

  it('returns categories, mode mapping and selectable user candidates', async () => {
    const options = await queries.options()
    expect(options.categories).toHaveLength(12)
    expect(options.categories.find(item => item.value === 'RENT_PROPERTY')).toEqual({
      value: 'RENT_PROPERTY',
      settlementMode: 'COMPANY_FULL',
    })
    expect(options.categories.find(item => item.value === 'REPAIR')).toEqual({
      value: 'REPAIR',
      settlementMode: 'USER_COMPANY_SHARE',
    })
    expect(options.categories.find(item => item.value === 'DMS_DEVELOPMENT_MAINTENANCE')).toEqual({
      value: 'DMS_DEVELOPMENT_MAINTENANCE',
      settlementMode: 'COMPANY_FULL',
    })
    expect(options.categories.find(item => item.value === 'OTHER')).toEqual({
      value: 'OTHER',
      settlementMode: null,
    })
    expect(options.otherSettlementModes).toEqual(['USER_COMPANY_SHARE', 'COMPANY_FULL', 'USER_FULL'])
    expect(options.userCandidates.find(user => user.id === aliceId)).toMatchObject({
      displayName: '杂费运营甲',
      userShareRate: '30.00',
      selectable: true,
      unavailableReason: null,
    })
    expect(options.userCandidates.find(user => user.id === noAccountId)).toMatchObject({
      userShareRate: null,
      selectable: false,
      unavailableReason: 'FUND_ACCOUNT_MISSING',
    })
  })

  it('creates a split expense, posts one batch per user and replays idempotently', async () => {
    const before = await balances()
    const proof = await proofAsset()
    const key = randomUUID()
    const input: ExpenseInput = {
      category: 'REPAIR',
      totalAmountCny: '100',
      remark: '  更换零件  ',
      paymentProofMediaAssetId: proof,
      items: [
        { userId: aliceId, amount: '60' },
        { userId: bobId, amount: '40' },
      ],
    }
    const created = await createExpense(input, key)
    expect(created.expenseNo).toMatch(/^MISC\/\d{8}-\d{4}$/u)
    expect(created.status).toBe('POSTED')
    expect(created.category).toBe('REPAIR')
    expect(created.settlementMode).toBe('USER_COMPANY_SHARE')
    expect(created.totalAmountCny).toBe('100.00')
    expect(created.remark).toBe('更换零件')
    expect(created.paymentProof).toMatchObject({ mediaAssetId: proof })
    expect(created.submittedBy).toMatchObject({ id: financeId, name: '杂费财务' })
    expect(created.allocations).toHaveLength(2)
    expect(created.allocations.map(item => [item.user.id, item.amount]).sort()).toEqual([
      [aliceId, '60.00'],
      [bobId, '40.00'],
    ].sort())
    expect(created.allocations.every(item => item.fundPostingBatchNo.startsWith('FUND/'))).toBe(true)
    expect(created.companyPosting).toBeNull()
    expect(created.void).toBeNull()

    const after = await balances()
    // 甲 30%：个人 18，公司 42；乙 50%：个人 20，公司 20
    expect(after.alice).toBe((Number(before.alice) - 18).toFixed(2))
    expect(after.bob).toBe((Number(before.bob) - 20).toFixed(2))
    expect(after.company).toBe((Number(before.company) - 62).toFixed(2))

    const batches = await prisma.fundPostingBatch.findMany({
      where: { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: created.id },
      include: { entries: { orderBy: { lineNo: 'asc' } } },
      orderBy: { userId: 'asc' },
    })
    expect(batches).toHaveLength(2)
    for (const batch of batches) {
      expect(batch.kind).toBe('BUSINESS')
      expect(batch.postingTypeCodeSnapshot).toBe('OPERATING_MISC_SHARE')
      expect(batch.consumerCode).toBe('OPERATING_MISC_EXPENSE.PAY_SHARE')
      expect(batch.businessNo).toBe(created.expenseNo)
      expect(batch.actorUserId).toBe(financeId)
      expect(batch.entries).toHaveLength(2)
      expect(batch.entries[0]).toMatchObject({ accountTarget: 'USER', direction: 'DEBIT' })
      expect(batch.entries[1]).toMatchObject({ accountTarget: 'COMPANY', direction: 'DEBIT' })
    }
    expect(batches.find(batch => batch.userId === aliceId)?.businessAmount.toFixed(2)).toBe('60.00')
    expect(batches.find(batch => batch.userId === aliceId)?.userShareRateSnapshot?.toFixed(2)).toBe('30.00')
    expect(batches.find(batch => batch.userId === bobId)?.businessAmount.toFixed(2)).toBe('40.00')

    const postedNotifications = await prisma.notification.findMany({
      where: { eventType: 'OPERATING_MISC_EXPENSE_POSTED', sourceId: created.id },
      select: { variables: true },
    })
    expect(postedNotifications).toHaveLength(2)
    expect(postedNotifications.map(item => (item.variables as Record<string, unknown>).amount).sort()).toEqual(['40.00', '60.00'])
    const variables = postedNotifications[0].variables as Record<string, unknown>
    expect(variables.expenseNo).toBe(created.expenseNo)
    expect(variables.categoryName).toBe('维修费')
    expect(variables.settlementModeName).toBe('用户与公司按比例')
    expect(variables.totalAmountCny).toBe('100.00')
    expect(String(variables.detailUrl)).toContain(`/#/qs-finance/realtime-payments/operating-misc-expenses/${created.id}`)

    const audit = await prisma.auditEvent.findFirst({
      where: { eventType: 'OPERATING_MISC_EXPENSE_POSTED', targetId: created.id },
      select: { id: true },
    })
    expect(audit?.id).toBeTruthy()

    const replay = await createExpense(input, key)
    expect(replay.id).toBe(created.id)
    expect(await prisma.fundPostingBatch.count({
      where: { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: created.id },
    })).toBe(2)
    await expect(createExpense({ ...input, remark: '换了内容' }, key))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_IDEMPOTENCY_CONFLICT' })

    const list = await queries.list({ page: 1, pageSize: 50, category: 'REPAIR' })
    expect(list.items.some(item => item.id === created.id)).toBe(true)
    expect(list.statusCounts.find(item => item.status === 'POSTED')?.count).toBeGreaterThanOrEqual(1)
    const byKeyword = await queries.list({ page: 1, pageSize: 50, keyword: created.expenseNo })
    expect(byKeyword.items.map(item => item.id)).toContain(created.id)
    expect((await queries.get(created.id)).id).toBe(created.id)
  })

  it('creates company-full expenses with one company batch and no user notification', async () => {
    const before = await balances()
    const created = await createExpense({
      category: 'RENT_PROPERTY',
      totalAmountCny: '250.50',
      paymentProofMediaAssetId: await proofAsset(),
    })
    expect(created.settlementMode).toBe('COMPANY_FULL')
    expect(created.allocations).toEqual([])
    expect(created.companyPosting).toMatchObject({ amount: '250.50', fundReversalBatchNo: null })
    expect(created.companyPosting?.fundPostingBatchNo).toMatch(/^FUND\//u)

    const after = await balances()
    expect(after.company).toBe((Number(before.company) - 250.5).toFixed(2))
    expect(after.alice).toBe(before.alice)
    expect(after.bob).toBe(before.bob)

    const batch = await prisma.fundPostingBatch.findFirstOrThrow({
      where: { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: created.id },
      include: { entries: true },
    })
    expect(batch).toMatchObject({
      kind: 'BUSINESS',
      postingTypeCodeSnapshot: 'OPERATING_MISC_COMPANY_FULL',
      consumerCode: 'OPERATING_MISC_EXPENSE.PAY_COMPANY_FULL',
      userId: null,
    })
    expect(batch.businessAmount.toFixed(2)).toBe('250.50')
    expect(batch.entries).toHaveLength(1)
    expect(batch.entries[0]).toMatchObject({ accountTarget: 'COMPANY', direction: 'DEBIT' })
    expect(await prisma.notification.count({
      where: { eventType: 'OPERATING_MISC_EXPENSE_POSTED', sourceId: created.id },
    })).toBe(0)
  })

  it('supports OTHER with user-full settlement mode', async () => {
    const before = await balances()
    const created = await createExpense({
      category: 'OTHER',
      settlementMode: 'USER_FULL',
      totalAmountCny: '50',
      paymentProofMediaAssetId: await proofAsset(),
      items: [{ userId: aliceId, amount: '50.00' }],
    })
    expect(created.settlementMode).toBe('USER_FULL')
    expect(created.allocations).toHaveLength(1)
    expect(created.allocations[0]).toMatchObject({ user: { id: aliceId }, amount: '50.00' })
    const after = await balances()
    expect(after.alice).toBe((Number(before.alice) - 50).toFixed(2))
    expect(after.company).toBe(before.company)
    expect(after.bob).toBe(before.bob)

    const batch = await prisma.fundPostingBatch.findFirstOrThrow({
      where: { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: created.id },
      include: { entries: true },
    })
    expect(batch.postingTypeCodeSnapshot).toBe('OPERATING_MISC_USER_FULL')
    expect(batch.consumerCode).toBe('OPERATING_MISC_EXPENSE.PAY_USER_FULL')
    expect(batch.userId).toBe(aliceId)
    expect(batch.entries).toHaveLength(1)
    expect(batch.entries[0]).toMatchObject({ accountTarget: 'USER', direction: 'DEBIT' })
    expect(batch.entries[0]?.amount.toFixed(2)).toBe('50.00')
    expect(await prisma.notification.count({
      where: { eventType: 'OPERATING_MISC_EXPENSE_POSTED', sourceId: created.id },
    })).toBe(1)
  })

  it('rejects invalid category/mode/item combinations and unavailable accounts or proofs', async () => {
    const proof = await proofAsset()
    const base = {
      totalAmountCny: '100.00',
      paymentProofMediaAssetId: proof,
    }
    await expect(createExpense({ ...base, category: 'OTHER', items: [{ userId: aliceId, amount: '100.00' }] }))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({ ...base, category: 'REPAIR', settlementMode: 'USER_COMPANY_SHARE', items: [{ userId: aliceId, amount: '100.00' }] }))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({ ...base, category: 'RENT_PROPERTY', items: [{ userId: aliceId, amount: '100.00' }] }))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({ ...base, category: 'REPAIR' }))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({ ...base, category: 'REPAIR', items: [{ userId: aliceId, amount: '90.00' }] }))
      .rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({
      ...base,
      category: 'REPAIR',
      items: [{ userId: aliceId, amount: '50.00' }, { userId: aliceId, amount: '50.00' }],
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
    await expect(createExpense({
      ...base,
      category: 'REPAIR',
      items: [{ userId: noAccountId, amount: '100.00' }],
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_ACCOUNT_UNAVAILABLE' })
    await expect(createExpense({
      ...base,
      paymentProofMediaAssetId: await imageAsset({ purpose: 'ADVERTISING_RECHARGE_PAYMENT_PROOF' }),
      category: 'RENT_PROPERTY',
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_PROOF_UNAVAILABLE' })

    const disabledId = await createUser('disabled', '停用运营')
    await prisma.user.update({
      where: { id: disabledId },
      data: { status: 'DISABLED', disabledAt: new Date(), disabledByUserId: financeId },
    })
    await expect(createExpense({
      ...base,
      category: 'REPAIR',
      items: [{ userId: disabledId, amount: '100.00' }],
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_VALIDATION_FAILED' })
  })

  it('voids by reversing every batch, restores balances and notifies users and submitter', async () => {
    const beforeCreate = await balances()
    const created = await createExpense({
      category: 'PUBLIC_VPN',
      totalAmountCny: '100',
      paymentProofMediaAssetId: await proofAsset(),
      items: [
        { userId: aliceId, amount: '60' },
        { userId: bobId, amount: '40' },
      ],
    })
    const beforeVoid = await balances()
    await expect(expenses.void(commandContext('stale'), created.id, {
      expectedVersion: created.version - 1,
      reason: '版本错误',
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_STATE_CHANGED' })

    const voided = await expenses.void(commandContext('void'), created.id, {
      expectedVersion: created.version,
      reason: '金额录错',
    })
    expect(voided.status).toBe('VOIDED')
    expect(voided.version).toBe(created.version + 1)
    expect(voided.void).toMatchObject({
      reason: '金额录错',
      voidedBy: { id: financeId },
    })
    expect(voided.void?.reversalBatchNos).toHaveLength(2)
    expect(voided.allocations.every(item => item.fundReversalBatchNo !== null)).toBe(true)
    expect(await balances()).toEqual(beforeCreate)

    const reversals = await prisma.fundPostingBatch.findMany({
      where: { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: created.id, kind: 'REVERSAL' },
      include: { entries: true },
    })
    expect(reversals).toHaveLength(2)
    for (const reversal of reversals) {
      expect(reversal.postingTypeCodeSnapshot).toBe('OPERATING_MISC_SHARE')
      expect(reversal.consumerCode).toBe('OPERATING_MISC_EXPENSE.VOID_SHARE')
      expect(reversal.businessAmount.lt(0)).toBe(true)
      expect(reversal.entries.every(entry => entry.direction === 'CREDIT')).toBe(true)
    }
    expect(await balances()).toEqual(beforeCreate)
    expect(beforeVoid).not.toEqual(beforeCreate)

    const voidNotifications = await prisma.notification.findMany({
      where: { eventType: 'OPERATING_MISC_EXPENSE_VOIDED', sourceId: created.id },
      select: { variables: true },
    })
    expect(voidNotifications).toHaveLength(3)
    expect(voidNotifications.map(item => (item.variables as Record<string, unknown>).amount).sort()).toEqual(['100.00', '40.00', '60.00'])
    for (const notification of voidNotifications) {
      expect((notification.variables as Record<string, unknown>).reason).toBe('金额录错')
      expect((notification.variables as Record<string, unknown>).expenseNo).toBe(created.expenseNo)
    }

    const audit = await prisma.auditEvent.findFirst({
      where: { eventType: 'OPERATING_MISC_EXPENSE_VOIDED', targetId: created.id },
      select: { id: true },
    })
    expect(audit?.id).toBeTruthy()

    await expect(expenses.void(commandContext('void2'), created.id, {
      expectedVersion: voided.version,
      reason: '再次作废',
    })).rejects.toMatchObject({ code: 'OPERATING_MISC_EXPENSE_STATUS_NOT_ALLOWED' })
  })

  it('keeps expense facts immutable at the database boundary', async () => {
    const created = await createExpense({
      category: 'RENT_PROPERTY',
      totalAmountCny: '12.00',
      paymentProofMediaAssetId: await proofAsset(),
    })
    await expect(prisma.operatingMiscExpense.update({
      where: { id: created.id },
      data: { totalAmountCny: '1.00' },
    })).rejects.toThrow()
    await expect(prisma.operatingMiscExpense.delete({ where: { id: created.id } })).rejects.toThrow()
    await expect(prisma.operatingMiscExpensePosting.deleteMany({ where: { expenseId: created.id } })).rejects.toThrow()
  })

  async function cleanup(): Promise<void> {
    const users = await prisma.user.findMany({
      where: { usernameNormalized: { startsWith: USER_PREFIX } },
      select: { id: true },
    })
    const userIds = users.map(user => user.id)
    if (userIds.length === 0) return
    const expenseRows = await prisma.operatingMiscExpense.findMany({
      where: {
        OR: [
          { submittedByUserId: { in: userIds } },
          { postings: { some: { userId: { in: userIds } } } },
        ],
      },
      select: { id: true, numberingIssuanceId: true },
    })
    const expenseIds = expenseRows.map(row => row.id)
    const accounts = await prisma.fundAccount.findMany({
      where: { userId: { in: userIds } },
      select: { id: true },
    })
    const accountIds = accounts.map(account => account.id)
    const batches = await prisma.fundPostingBatch.findMany({
      where: {
        OR: [
          { userId: { in: userIds } },
          { actorUserId: { in: userIds } },
          { businessSourceCodeSnapshot: 'OPERATING_MISC_EXPENSE', businessId: { in: expenseIds } },
        ],
      },
      select: { id: true, numberingIssuanceId: true },
    })
    const batchIds = batches.map(batch => batch.id)
    const mediaAssets = await prisma.mediaAsset.findMany({
      where: { createdByUserId: { in: userIds } },
      select: { id: true },
    })
    const notifications = await prisma.notification.findMany({
      where: {
        OR: [
          { requestedByUserId: { in: userIds } },
          { sourceType: 'OPERATING_MISC_EXPENSE', sourceId: { in: expenseIds } },
        ],
      },
      select: { id: true, numberingIssuanceId: true },
    })
    const notificationIds = notifications.map(notification => notification.id)
    const issuanceIds = [...new Set([
      ...expenseRows.map(row => row.numberingIssuanceId),
      ...batches.flatMap(batch => batch.numberingIssuanceId === null ? [] : [batch.numberingIssuanceId]),
      ...notifications.flatMap(notification => notification.numberingIssuanceId === null ? [] : [notification.numberingIssuanceId]),
    ])]
    const triggerTables = [
      'operating_misc_expenses',
      'operating_misc_expense_postings',
      'fund_posting_batches',
      'fund_ledger_entries',
      'fund_accounts',
      'numbering_issuances',
      'media_assets',
    ]

    await prisma.$transaction(async (transaction) => {
      for (const table of triggerTables) {
        await transaction.$executeRawUnsafe(`ALTER TABLE "${table}" DISABLE TRIGGER USER`)
      }
      await transaction.auditEvent.deleteMany({
        where: {
          OR: [
            { actorUserId: { in: userIds } },
            ...(expenseIds.length === 0 ? [] : [{ targetType: 'OperatingMiscExpense', targetId: { in: expenseIds } }]),
          ],
        },
      })
      await transaction.notificationInboxItem.deleteMany({ where: { userId: { in: userIds } } })
      await transaction.wecomDelivery.deleteMany({ where: { recipientUserId: { in: userIds } } })
      if (notificationIds.length > 0) {
        await transaction.notification.deleteMany({ where: { id: { in: notificationIds } } })
      }
      if (expenseIds.length > 0) {
        await transaction.operatingMiscExpensePosting.deleteMany({ where: { expenseId: { in: expenseIds } } })
        await transaction.operatingMiscExpense.deleteMany({ where: { id: { in: expenseIds } } })
      }
      if (batchIds.length > 0) {
        await transaction.fundLedgerEntry.deleteMany({ where: { batchId: { in: batchIds } } })
        await transaction.fundPostingBatchSource.deleteMany({ where: { batchId: { in: batchIds } } })
        await transaction.fundPostingBatch.deleteMany({ where: { id: { in: batchIds } } })
      }
      if (issuanceIds.length > 0) {
        await transaction.numberingIssuance.deleteMany({ where: { id: { in: issuanceIds } } })
      }
      if (accountIds.length > 0) {
        await transaction.fundAccount.deleteMany({ where: { id: { in: accountIds } } })
      }
      if (mediaAssets.length > 0) {
        await transaction.mediaAsset.deleteMany({ where: { id: { in: mediaAssets.map(asset => asset.id) } } })
      }
      await transaction.authSession.deleteMany({ where: { userId: { in: userIds } } })
      await transaction.userRole.deleteMany({ where: { userId: { in: userIds } } })
      await transaction.user.updateMany({
        where: { id: { in: userIds } },
        data: { status: 'ACTIVE', createdByUserId: null, disabledAt: null, disabledByUserId: null },
      })
      await transaction.user.deleteMany({ where: { id: { in: userIds } } })
      for (const table of triggerTables) {
        await transaction.$executeRawUnsafe(`ALTER TABLE "${table}" ENABLE TRIGGER USER`)
      }
    })
  }
})
