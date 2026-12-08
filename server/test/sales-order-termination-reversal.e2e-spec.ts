import { randomUUID } from 'node:crypto'

import request from 'supertest'

import type {
  SalesOrderTerminationReversalContextDto,
  SalesOrderTerminationReversalResultDto,
} from '../src/modules/sales-orders/dto/sales-order-termination-reversal.dto'
import type { PurchaseCorrectionContextDto, PurchaseCorrectionResultDto } from '../src/modules/purchase-orders/corrections/purchase-correction.dto'
import { createPackagingCostHarness, packagingHeaders } from './packaging-cost.fixture'
import { createReviewMutations } from './purchase-shipping-mark-atomicity.fixture'

const permissions = [
  'data-scope:all',
  'sales-orders:read',
  'sales-orders:update',
  'sales-orders:reverse-termination',
  'shipment-storage:release',
  'purchase-orders:read',
  'purchase-orders:payment',
  'purchase-orders:correction',
]

describe('sales order termination reversal over isolated PostgreSQL', () => {
  jest.setTimeout(180_000)
  let h: Awaited<ReturnType<typeof createPackagingCostHarness>>
  let browser: ReturnType<typeof request.agent>
  let actorUserId: string

  const post = (url: string, body: object, key = randomUUID()) => browser
    .post(url)
    .set(packagingHeaders)
    .set('Idempotency-Key', key)
    .send(body)
  const get = async <T>(url: string): Promise<T> => (await browser.get(url).expect(200)).body as T

  beforeAll(async () => {
    h = await createPackagingCostHarness({ nativeImageProbe: true })
    await h.app.listen(0, '127.0.0.1')
    const session = await h.browserWithPermissions(permissions)
    browser = session.browser
    actorUserId = session.user.id
  })

  afterAll(async () => { await h?.dispose() })

  async function payBalance(orderId: string) {
    await h.setupFunds()
    const payable = await h.prisma.purchaseOrderPayable.findFirstOrThrow({
      where: { purchaseOrderId: orderId, paymentType: 'BALANCE' },
    })
    const profile = await h.prisma.paymentRecipientProfile.findUniqueOrThrow({
      where: { purchaseOrderId: orderId },
      include: { accounts: true },
    })
    const account = profile.accounts[0]
    const voucher = await h.prisma.mediaAsset.create({
      data: {
        mediaType: 'IMAGE',
        status: 'UPLOADING',
        uploadPurpose: 'PURCHASE_PAYMENT_VOUCHER',
        purchasePayableUploadId: payable.id,
        objectKey: `assets/${randomUUID()}.png`,
        originalFilename: 'payment.png',
        mimeType: 'image/png',
        sizeBytes: 1n,
        checksumSha256: '0'.repeat(64),
        width: 1,
        height: 1,
        createdByUserId: actorUserId,
        uploadExpiresAt: new Date(Date.now() + 3_600_000),
      },
    })
    await createReviewMutations(h.fixture).payPayable(
      { actorUserId, requestId: randomUUID() },
      payable.id,
      {
        expectedVersion: payable.version,
        paymentMethod: 'BANK_TRANSFER',
        recipientAccountId: account.id,
        recipientProfileVersion: profile.version,
        voucher: { mediaAssetId: voucher.id },
      },
      randomUUID(),
    )
  }

  it('reopens the terminated order, voids storage, then correction and cancellation close the chain', async () => {
    const shipment = await h.shipment({ salesLinked: true })
    const salesOrder = shipment.source!
    const part = shipment.part
    await payBalance(shipment.order.id)

    const terminated = await post(`/api/sales-orders/${salesOrder.id}/termination`, {
      reason: '重复补录',
      shipmentIds: [part.id],
    }).expect(200)
    expect((terminated.body as { orderStatus: string }).orderStatus).toBe('TERMINATED')

    const context = await get<SalesOrderTerminationReversalContextDto>(
      `/api/sales-orders/${salesOrder.id}/termination-reversal-context`,
    )
    expect(context.canApply).toBe(true)
    expect(context.blockers).toEqual([])
    expect(context.storageRecords).toHaveLength(1)
    expect(context.totalCostCny).toBe('10.00')
    const storageRecordId = context.storageRecords[0].id

    const idempotencyKey = randomUUID()
    const reversed = await post(`/api/sales-orders/${salesOrder.id}/termination-reversals`, {
      expectedVersion: context.version,
      confirmOrderNo: context.orderNo,
      reason: '重复补录，作废重复采购链',
      storageRecordIds: [storageRecordId],
    }, idempotencyKey).expect(200)
    const reversal = reversed.body as SalesOrderTerminationReversalResultDto
    expect(reversal.orderStatus).toBe('CONFIRMED')
    expect(reversal.fulfillmentStatus).toBe('PENDING')
    expect(reversal.reversalFundBatchIds).toHaveLength(1)

    // 同一幂等键重放必须返回同一结果，不能重复冲正。
    const replay = await post(`/api/sales-orders/${salesOrder.id}/termination-reversals`, {
      expectedVersion: context.version,
      confirmOrderNo: context.orderNo,
      reason: '重复补录，作废重复采购链',
      storageRecordIds: [storageRecordId],
    }, idempotencyKey).expect(200)
    expect(replay.body).toEqual(reversal)

    const rejected = await post(`/api/sales-orders/${salesOrder.id}/termination-reversals`, {
      expectedVersion: context.version,
      confirmOrderNo: context.orderNo,
      reason: '重复补录，作废重复采购链',
      storageRecordIds: [storageRecordId],
    }, randomUUID()).expect(422)
    expect((rejected.body as { code: string }).code).toBe('SALES_ORDER_REVERSAL_NOT_ALLOWED')

    const afterReversal = await h.prisma.salesOrder.findUniqueOrThrow({ where: { id: salesOrder.id } })
    expect(afterReversal.orderStatus).toBe('CONFIRMED')
    expect(afterReversal.fulfillmentStatus).toBe('PENDING')
    const storage = await h.prisma.shipmentStorageRecord.findUniqueOrThrow({ where: { id: storageRecordId } })
    expect(storage.status).toBe('VOIDED')
    const ownership = await h.prisma.shipmentOwnershipCurrent.findUniqueOrThrow({ where: { shipmentId: part.id } })
    expect(ownership.ownerType).toBe('SALES_ORDER')
    expect(ownership.ownerSalesOrderId).toBe(salesOrder.id)
    expect(ownership.state).toBe('ACTIVE')
    const reversalEvent = await h.prisma.shipmentCostEvent.findFirstOrThrow({
      where: { storageRecordId, direction: 'RELEASE_REVERSAL' },
    })
    expect(reversalEvent.amountCny.toFixed(2)).toBe('10.00')
    const reversalBatch = await h.prisma.fundPostingBatch.findUniqueOrThrow({
      where: { id: String((reversalEvent.fundPostingBatchIds as string[])[0]) },
    })
    expect(reversalBatch.kind).toBe('REVERSAL')
    expect(reversalBatch.consumerCode).toBe('SHIPMENT_STORAGE.RELEASE_VOID')

    const correctionContext = await get<PurchaseCorrectionContextDto>(
      `/api/purchase-order-corrections/context/${salesOrder.id}`,
    )
    expect(correctionContext.canApply).toBe(true)
    expect(correctionContext.blockers).toEqual([])

    const corrected = await post('/api/purchase-order-corrections', {
      salesOrderId: salesOrder.id,
      expectedSalesOrderVersion: correctionContext.version,
      purchaseOrders: correctionContext.purchaseOrders.map(order => ({
        purchaseOrderId: order.id,
        expectedVersion: order.version,
      })),
      reason: '重复补录，作废重复采购链',
      confirmOrderNo: correctionContext.salesOrderNo,
    }).expect(200)
    const correction = corrected.body as PurchaseCorrectionResultDto
    expect(correction.totalReversedAmount).toBe('10.00')

    const purchase = await h.prisma.purchaseOrder.findUniqueOrThrow({ where: { id: shipment.order.id } })
    expect(purchase.orderStatus).toBe('CANCELLED')
    const payment = await h.prisma.purchaseOrderPayment.findFirstOrThrow({
      where: { purchaseOrderId: shipment.order.id },
    })
    expect(payment.voidedAt).not.toBeNull()
    expect(payment.fundReversalBatchId).not.toBeNull()
    const payables = await h.prisma.purchaseOrderPayable.findMany({
      where: { purchaseOrderId: shipment.order.id },
    })
    expect(payables.every(payable => payable.closedAt !== null)).toBe(true)
    const cancelledPart = await h.prisma.purchaseOrderPart.findUniqueOrThrow({ where: { id: part.id } })
    expect(cancelledPart.status).toBe('CANCELLED')
    expect(cancelledPart.shippedAt).toBeNull()
    expect(cancelledPart.warehouseReceivedAt).toBeNull()

    await browser.patch(`/api/sales-orders/${salesOrder.id}/order-status`)
      .set(packagingHeaders)
      .send({ toStatus: 'CANCELLED', reason: '重复补录，作废重复采购链' })
      .expect(200)
    const finalOrder = await h.prisma.salesOrder.findUniqueOrThrow({ where: { id: salesOrder.id } })
    expect(finalOrder.orderStatus).toBe('CANCELLED')

    const audits = await h.prisma.auditEvent.findMany({
      where: {
        eventType: {
          in: [
            'SALES_ORDER_TERMINATION_REVERSED',
            'SHIPMENT_STORAGE_VOIDED',
            'PURCHASE_ORDER_PAYMENT_VOIDED',
            'FUND_POSTING_REVERSED',
          ],
        },
      },
      select: { eventType: true },
    })
    expect(new Set(audits.map(event => event.eventType))).toEqual(new Set([
      'SALES_ORDER_TERMINATION_REVERSED',
      'SHIPMENT_STORAGE_VOIDED',
      'PURCHASE_ORDER_PAYMENT_VOIDED',
      'FUND_POSTING_REVERSED',
    ]))
  })
})
