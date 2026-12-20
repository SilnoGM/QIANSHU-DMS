import { randomUUID, createHash } from 'node:crypto'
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
import { ProxyNodeRenewalQueryService } from '../src/modules/proxy-node-renewals/proxy-node-renewal-query.service'
import { ProxyNodeRenewalService } from '../src/modules/proxy-node-renewals/proxy-node-renewal.service'
import {
  PROXY_NODE_RENEWAL_PROOF_POOL,
  PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE,
  PROXY_NODE_RENEWAL_QR_POOL,
  PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE,
} from '../src/modules/proxy-node-renewals/proxy-node-renewal.contract'

jest.setTimeout(90_000)

const USER_PREFIX = 'fund_renewal_'
const NODE_PREFIX = 'fund_renewal_node_'
const HOST_PREFIX = '198.51.100.'

describe('proxy node renewal against isolated PostgreSQL', () => {
  let application: INestApplication
  let prisma: PrismaService
  let accounts: FundAccountCommandService
  let renewals: ProxyNodeRenewalService
  let queries: ProxyNodeRenewalQueryService
  let media: MediaAssetService
  let png: Buffer
  let financeId: string
  let applicantId: string
  let otherApplicantId: string
  let applicantAccountId: string
  let mediaRoot: string
  let hostCounter = 10

  beforeAll(async () => {
    mediaRoot = await mkdtemp(join(homedir(), '.qianshu-proxy-node-renewal-media-'))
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
    renewals = application.get(ProxyNodeRenewalService)
    queries = application.get(ProxyNodeRenewalQueryService)
    media = application.get(MediaAssetService)

    financeId = await createUser('finance', '续费财务')
    applicantId = await createUser('applicant', '续费运营')
    otherApplicantId = await createUser('other', '其他运营')
    applicantAccountId = (await accounts.createUserAccount(commandContext('account'), {
      userId: applicantId,
      userShareRate: '30',
    })).id
    await accounts.createUserAccount(commandContext('account2'), {
      userId: otherApplicantId,
      userShareRate: '50',
    })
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
      requestId: `fund_renewal_${prefix.slice(0, 10)}_${randomUUID()}`,
    }
  }

  function applicantContext(prefix: string, userId = applicantId) {
    return {
      actorUserId: userId,
      requestId: `fund_renewal_${prefix.slice(0, 10)}_${randomUUID()}`,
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

  async function createNode(input: {
    source: 'IPFOXY' | 'MANUAL'
    assignedUserId?: string
    expiresAt?: Date
    vendorMissing?: boolean
  }) {
    const id = randomUUID()
    const port = 20000 + (hostCounter - 10)
    const host = `${HOST_PREFIX}${hostCounter}`
    const expiresAt = input.expiresAt ?? new Date(Date.now() + 30 * 86_400_000)
    hostCounter += 1
    return prisma.proxyNode.create({
      data: {
        providerProxyId: input.source === 'MANUAL' ? `manual:${host}:${port}` : `${NODE_PREFIX}${id}`,
        source: input.source,
        host,
        port,
        protocol: 'SOCKS5',
        countryCode: 'TW',
        vendorCountry: '中国台湾',
        ipType: input.source === 'MANUAL' ? 'MANUAL' : 'STATIC_DATACENTER',
        ipVersion: 'IPv4',
        expiresAt,
        username: 'e2e-user',
        passwordCiphertext: 'e2e-ciphertext',
        assignedUserId: input.assignedUserId ?? applicantId,
        assignedAt: new Date(),
        assignedByUserId: financeId,
        vendorMissing: input.source === 'MANUAL' ? false : (input.vendorMissing ?? false),
        lastSyncedAt: new Date(),
      },
      select: { id: true, host: true, port: true, expiresAt: true },
    })
  }

  async function imageAsset(input: { actorUserId: string, purpose: string, pool: 'voucher' | 'payment-recipient', fileName: string }): Promise<string> {
    const asset = await media.prepare({
      actorUserId: input.actorUserId,
      allowedTypes: ['IMAGE'],
      requestedType: 'IMAGE',
      declaredMimeType: 'image/png',
      originalFilename: input.fileName,
      pool: input.pool,
      stream: Readable.from(png),
    })
    await prisma.mediaAsset.update({
      where: { id: asset.id },
      data: { uploadPurpose: input.purpose },
    })
    return asset.id
  }

  function qrAsset(): Promise<string> {
    return imageAsset({
      actorUserId: financeId,
      purpose: PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE,
      pool: PROXY_NODE_RENEWAL_QR_POOL,
      fileName: '续费财务-静态节点续费收款码.png',
    })
  }

  function proofAsset(): Promise<string> {
    return imageAsset({
      actorUserId: financeId,
      purpose: PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE,
      pool: PROXY_NODE_RENEWAL_PROOF_POOL,
      fileName: '续费运营-静态节点续费.png',
    })
  }

  async function submitNode(nodeId: string, userId = applicantId) {
    return renewals.submit(applicantContext('submit', userId), { proxyNodeId: nodeId }, randomUUID())
  }

  async function balances() {
    const company = await prisma.fundAccount.findFirstOrThrow({ where: { ownerType: 'COMPANY' }, select: { id: true, balance: true } })
    const user = await prisma.fundAccount.findUniqueOrThrow({ where: { id: applicantAccountId }, select: { balance: true } })
    return { companyId: company.id, company: company.balance.toFixed(2), user: user.balance.toFixed(2) }
  }

  it('submits a manual node directly to pending payment with snapshot and no fund movement', async () => {
    const node = await createNode({ source: 'MANUAL' })
    const before = await balances()
    const created = await submitNode(node.id)

    expect(created).toMatchObject({
      status: 'PENDING',
      node: {
        id: node.id,
        source: 'MANUAL',
        host: node.host,
        port: node.port,
        expiresAt: node.expiresAt.toISOString(),
      },
      applicant: { id: applicantId, name: '续费运营' },
      paymentQr: null,
      payment: null,
      reject: null,
      void: null,
    })
    expect(created.renewalNo).toMatch(/^SP\/\d{8}-\d{4}$/u)
    expect(await balances()).toEqual(before)
    expect(await prisma.fundPostingBatch.count({ where: { businessSourceCodeSnapshot: 'PROXY_NODE_RENEWAL' } })).toBe(0)

    const notification = await prisma.notification.findFirstOrThrow({
      where: { eventType: 'PROXY_NODE_RENEWAL_PENDING', sourceId: created.id },
      select: { sourceType: true, variables: true },
    })
    expect(notification.sourceType).toBe('PROXY_NODE_RENEWAL_REQUEST')
    const variables = notification.variables as Record<string, unknown>
    expect(variables.renewalNo).toBe(created.renewalNo)
    expect(String(variables.renewalUrl)).toContain(`/#/qs-finance/realtime-payments/proxy-node-renewals/${created.id}`)
  })

  it('requires an admin payment QR for IPFoxy nodes before finance can pay', async () => {
    const node = await createNode({ source: 'IPFOXY' })
    const created = await submitNode(node.id)

    expect(created.status).toBe('PENDING_PAYMENT_CODE')
    expect(created.node.source).toBe('IPFOXY')
    expect(created.paymentQr).toBeNull()
    const paymentCodeNotification = await prisma.notification.findFirstOrThrow({
      where: { eventType: 'PROXY_NODE_RENEWAL_PAYMENT_CODE_REQUIRED', sourceId: created.id },
      select: { id: true, variables: true },
    })
    expect((paymentCodeNotification.variables as Record<string, unknown>).renewalNo).toBe(created.renewalNo)

    await expect(renewals.pay(commandContext('early'), created.id, {
      expectedVersion: created.version,
      renewalCostCny: '100.00',
      paymentProofMediaAssetId: await proofAsset(),
    })).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED' })
    await expect(renewals.reject(commandContext('earlyreject'), created.id, {
      expectedVersion: created.version,
      reason: '还没补码',
    })).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED' })

    const qr = await qrAsset()
    const supplemented = await renewals.supplementPaymentCode(commandContext('qr'), created.id, {
      expectedVersion: created.version,
      paymentQrMediaAssetId: qr,
    })
    expect(supplemented.status).toBe('PENDING')
    expect(supplemented.paymentQr).toMatchObject({ mediaAssetId: qr })

    const pendingNotification = await prisma.notification.findFirstOrThrow({
      where: { eventType: 'PROXY_NODE_RENEWAL_PENDING', sourceId: created.id },
      select: { id: true },
    })
    expect(pendingNotification.id).toBeTruthy()
    await expect(renewals.supplementPaymentCode(commandContext('qr2'), created.id, {
      expectedVersion: supplemented.version,
      paymentQrMediaAssetId: await qrAsset(),
    })).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED' })
  })

  it('pays with the backfilled cost, splits by the applicant share rate and voids with a full reversal', async () => {
    const node = await createNode({ source: 'MANUAL' })
    const created = await submitNode(node.id)
    const before = await balances()
    const proof = await proofAsset()

    const paid = await renewals.pay(commandContext('pay'), created.id, {
      expectedVersion: created.version,
      renewalCostCny: '100.00',
      paymentProofMediaAssetId: proof,
    })
    expect(paid.status).toBe('COMPLETED')
    expect(paid.payment).toMatchObject({
      renewalCostCny: '100.00',
      proof: { mediaAssetId: proof },
      paidBy: { id: financeId },
    })
    expect(paid.payment?.fundPostingBatchNo).toMatch(/^FUND\/\d{8}-\d{5}$/u)

    const batch = await prisma.fundPostingBatch.findFirstOrThrow({
      where: { businessId: created.id, businessSourceCodeSnapshot: 'PROXY_NODE_RENEWAL' },
      include: { entries: { orderBy: { lineNo: 'asc' } } },
    })
    expect(batch).toMatchObject({
      kind: 'BUSINESS',
      consumerCode: 'PROXY_NODE_RENEWAL.PAY',
      postingTypeCodeSnapshot: 'NETWORK_IP_VPN_FEE',
      businessCategorySnapshot: 'COST',
      userId: applicantId,
      businessNo: created.renewalNo,
      summary: '静态节点续费',
    })
    expect(batch.businessAmount.toFixed(2)).toBe('100.00')
    expect(batch.userShareRateSnapshot?.toFixed(2)).toBe('30.00')
    expect(batch.companyShareRateSnapshot?.toFixed(2)).toBe('70.00')
    expect(batch.entries).toHaveLength(2)
    expect(batch.entries[0]).toMatchObject({ accountTarget: 'USER', direction: 'DEBIT', accountId: applicantAccountId })
    expect(batch.entries[0]?.amount.toFixed(2)).toBe('30.00')
    expect(batch.entries[1]).toMatchObject({ accountTarget: 'COMPANY', direction: 'DEBIT' })
    expect(batch.entries[1]?.amount.toFixed(2)).toBe('70.00')

    const afterPay = await balances()
    expect(afterPay.user).toBe((Number(before.user) - 30).toFixed(2))
    expect(afterPay.company).toBe((Number(before.company) - 70).toFixed(2))

    const completionNotification = await prisma.notification.findFirstOrThrow({
      where: { eventType: 'PROXY_NODE_RENEWAL_COMPLETED', sourceId: created.id },
      select: { variables: true },
    })
    expect((completionNotification.variables as Record<string, unknown>).renewalCostCny).toBe('100.00')

    const voided = await renewals.void(commandContext('void'), created.id, {
      expectedVersion: paid.version,
      reason: '金额填错',
    })
    expect(voided.status).toBe('VOIDED')
    expect(voided.void).toMatchObject({ reason: '金额填错', voidedBy: { id: financeId } })
    expect(voided.payment).toMatchObject({ renewalCostCny: '100.00', proof: { mediaAssetId: proof } })

    const reversal = await prisma.fundPostingBatch.findFirstOrThrow({
      where: { businessId: created.id, kind: 'REVERSAL' },
      include: { entries: { orderBy: { lineNo: 'asc' } } },
    })
    expect(reversal).toMatchObject({
      consumerCode: 'PROXY_NODE_RENEWAL.VOID',
      postingTypeCodeSnapshot: 'NETWORK_IP_VPN_FEE',
    })
    expect(reversal.businessAmount.toFixed(2)).toBe('-100.00')
    expect(reversal.entries).toHaveLength(2)
    expect(reversal.entries[0]).toMatchObject({ accountTarget: 'USER', direction: 'CREDIT' })
    expect(reversal.entries[0]?.amount.toFixed(2)).toBe('30.00')
    expect(reversal.entries[1]).toMatchObject({ accountTarget: 'COMPANY', direction: 'CREDIT' })
    expect(reversal.entries[1]?.amount.toFixed(2)).toBe('70.00')
    expect(await balances()).toEqual(before)
  })

  it('enforces node ownership, expiry, vendor visibility, single active request and idempotency', async () => {
    const node = await createNode({ source: 'MANUAL' })
    const key = randomUUID()
    const first = await renewals.submit(applicantContext('idem'), { proxyNodeId: node.id }, key)
    const replay = await renewals.submit(applicantContext('idem2'), { proxyNodeId: node.id }, key)
    expect(replay.id).toBe(first.id)

    const otherNode = await createNode({ source: 'MANUAL' })
    await expect(renewals.submit(applicantContext('idem3'), { proxyNodeId: otherNode.id }, key))
      .rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_IDEMPOTENCY_CONFLICT' })
    await expect(renewals.submit(applicantContext('dup'), { proxyNodeId: node.id }, randomUUID()))
      .rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_ALREADY_ACTIVE' })

    const othersNode = await createNode({ source: 'MANUAL', assignedUserId: otherApplicantId })
    await expect(submitNode(othersNode.id)).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_NODE_UNAVAILABLE' })

    const expired = await createNode({ source: 'MANUAL', expiresAt: new Date(Date.now() - 60_000) })
    await expect(submitNode(expired.id)).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_NODE_UNAVAILABLE' })

    const missing = await createNode({ source: 'IPFOXY', vendorMissing: true })
    await expect(submitNode(missing.id)).rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_NODE_UNAVAILABLE' })

    const mine = await queries.listOwn(applicantId, { page: 1, pageSize: 100 })
    expect(mine.items.some(item => item.id === first.id)).toBe(true)
    const review = await queries.list({ page: 1, pageSize: 100 })
    expect(review.items.some(item => item.id === first.id)).toBe(true)
    expect(review.statusCounts.length).toBeGreaterThan(0)

    const withdrawn = await renewals.withdraw(applicantContext('wd'), first.id, first.version)
    expect(withdrawn.status).toBe('WITHDRAWN')
    await expect(renewals.withdraw(applicantContext('wd2'), first.id, withdrawn.version))
      .rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_STATUS_NOT_ALLOWED' })

    const rejectedSource = await submitNode(node.id)
    const rejected = await renewals.reject(commandContext('rej'), rejectedSource.id, {
      expectedVersion: rejectedSource.version,
      reason: '节点信息有误',
    })
    expect(rejected.status).toBe('REJECTED')
    expect(rejected.reject).toMatchObject({ reason: '节点信息有误', reviewedBy: { id: financeId } })
  })

  it('refuses submission when the applicant has no usable fund account', async () => {
    const noAccountId = await createUser('noaccount', '无账户运营')
    const node = await createNode({ source: 'MANUAL', assignedUserId: noAccountId })
    await expect(submitNode(node.id, noAccountId))
      .rejects.toMatchObject({ code: 'PROXY_NODE_RENEWAL_ACCOUNT_UNAVAILABLE' })
  })

  async function cleanup(): Promise<void> {
    const users = await prisma.user.findMany({
      where: { usernameNormalized: { startsWith: USER_PREFIX } },
      select: { id: true },
    })
    const userIds = users.map(user => user.id)
    if (userIds.length === 0) return
    const requests = await prisma.proxyNodeRenewalRequest.findMany({
      where: { applicantUserId: { in: userIds } },
      select: { id: true, numberingIssuanceId: true },
    })
    const requestIds = requests.map(request => request.id)
    const accounts = await prisma.fundAccount.findMany({
      where: { userId: { in: userIds } },
      select: { id: true },
    })
    const accountIds = accounts.map(account => account.id)
    const batches = await prisma.fundPostingBatch.findMany({
      where: { OR: [{ userId: { in: userIds } }, { actorUserId: { in: userIds } }] },
      select: { id: true, numberingIssuanceId: true },
    })
    const batchIds = batches.map(batch => batch.id)
    const mediaAssets = await prisma.mediaAsset.findMany({
      where: { createdByUserId: { in: userIds } },
      select: { id: true },
    })
    const notifications = await prisma.notification.findMany({
      where: { requestedByUserId: { in: userIds } },
      select: { id: true, numberingIssuanceId: true },
    })
    const notificationIds = notifications.map(notification => notification.id)
    const issuanceIds = [...new Set([
      ...requests.map(request => request.numberingIssuanceId),
      ...batches.flatMap(batch => batch.numberingIssuanceId === null ? [] : [batch.numberingIssuanceId]),
      ...notifications.flatMap(notification => notification.numberingIssuanceId === null ? [] : [notification.numberingIssuanceId]),
    ])]
    const nodes = await prisma.proxyNode.findMany({
      where: {
        OR: [
          { providerProxyId: { startsWith: NODE_PREFIX } },
          { assignedUserId: { in: userIds } },
          { assignedByUserId: { in: userIds } },
        ],
      },
      select: { id: true },
    })
    const nodeIds = nodes.map(node => node.id)
    const triggerTables = [
      'proxy_node_renewal_requests',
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
            ...(requestIds.length === 0 ? [] : [{ targetType: 'PROXY_NODE_RENEWAL_REQUEST', targetId: { in: requestIds } }]),
          ],
        },
      })
      if (requestIds.length > 0) {
        await transaction.proxyNodeRenewalRequest.deleteMany({ where: { id: { in: requestIds } } })
      }
      if (nodeIds.length > 0) {
        await transaction.proxyNode.deleteMany({ where: { id: { in: nodeIds } } })
      }
      if (batchIds.length > 0) {
        await transaction.fundLedgerEntry.deleteMany({ where: { batchId: { in: batchIds } } })
        await transaction.fundPostingBatchSource.deleteMany({ where: { batchId: { in: batchIds } } })
        await transaction.fundPostingBatch.deleteMany({ where: { id: { in: batchIds } } })
      }
      await transaction.wecomDelivery.deleteMany({ where: { recipientUserId: { in: userIds } } })
      if (notificationIds.length > 0) {
        await transaction.notification.deleteMany({ where: { id: { in: notificationIds } } })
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
