import { randomUUID } from 'node:crypto'

import { DictionaryLookupService } from '../src/modules/dictionaries/dictionary-lookup.service'
import { DataScopeService } from '../src/modules/access-control/data-scope.service'
import { withDatabaseBusinessClock } from './fixtures/database-business-clock.fixture'
import { PurchaseOrderFactoryShipmentService } from '../src/modules/purchase-orders/factory-shipments/purchase-order-factory-shipment.service'
import { PurchaseOrderQueryService } from '../src/modules/purchase-orders/purchase-order-query.service'
import { PurchaseShipmentDeliveryService } from '../src/modules/purchase-orders/shipments/purchase-shipment-delivery.service'
import { PurchaseShipmentQueryService } from '../src/modules/purchase-orders/shipments/purchase-shipment-query.service'
import { PurchaseOrderWarehouseReceiptService } from '../src/modules/purchase-orders/warehouse-receipts/purchase-order-warehouse-receipt.service'
import { SalesOrderAutomaticStateService } from '../src/modules/sales-orders/sales-order-automatic-state.service'
import { SEA_EXPRESS_WAREHOUSES } from '../src/modules/sea-express/sea-express.contract'
import { SeaExpressDispatchService } from '../src/modules/sea-express/sea-express-dispatch.service'
import { createPaymentRecipientFixture } from './fixtures/payment-recipient.fixture'
import { destinationWarehouses } from './purchase-destination-warehouse.fixture'
import { prepareImageReview } from './purchase-shipping-mark-atomicity.fixture'
import { createAtomicityFixture, createCommands, createReviewMutations, prepareSalesSource, type AtomicityFixture } from './purchase-shipping-mark-atomicity.fixture'

const SEA_EXPRESS_WAREHOUSE = Object.keys(SEA_EXPRESS_WAREHOUSES)
  .find(value => SEA_EXPRESS_WAREHOUSES[value] === 'SLH')!

function services(fixture: AtomicityFixture) {
  const lookup = new DictionaryLookupService(fixture.prisma)
  const automaticState = new SalesOrderAutomaticStateService(fixture.audit)
  const query = new PurchaseShipmentQueryService(fixture.prisma, lookup, new DataScopeService(fixture.prisma))
  return {
    automaticState,
    query,
    deliveries: new PurchaseShipmentDeliveryService(
      fixture.prisma,
      fixture.audit,
      query,
      automaticState,
      new DataScopeService(fixture.prisma),
    ),
  }
}

/** 海快仓库必须先在字典中生效，采购发货才能选中；标签只用于海快行展示。 */
async function ensureSeaExpressWarehouse(fixture: AtomicityFixture) {
  const type = await fixture.prisma.dictionaryType.findUniqueOrThrow({ where: { code: 'mainland.warehouse' } })
  await fixture.prisma.dictionaryItem.upsert({
    where: { dictionaryTypeId_value: { dictionaryTypeId: type.id, value: SEA_EXPRESS_WAREHOUSE } },
    create: { dictionaryTypeId: type.id, value: SEA_EXPRESS_WAREHOUSE, label: '顺联航 B5 测试仓', enabled: true },
    update: { label: '顺联航 B5 测试仓', enabled: true },
  })
}

/**
 * 海快货件只有出货事实、没有装柜事实，签收必须按 sea_express_dispatched_at 放行。
 * 这里走真实发海快服务，同时覆盖出货事实写入触发器与订单自动推进到待签收。
 */
async function prepareSeaExpressShipment(fixture: AtomicityFixture) {
  await ensureSeaExpressWarehouse(fixture)
  const source = await prepareSalesSource(fixture)
  const purchaseOrderId = await createCommands(fixture).create(fixture.context(), source.input)
  await createReviewMutations(fixture).review(fixture.context(), purchaseOrderId, await prepareImageReview(fixture, purchaseOrderId))
  let purchase = await fixture.prisma.purchaseOrder.findUniqueOrThrow({ where: { id: purchaseOrderId }, include: { parts: true } })
  await withDatabaseBusinessClock(fixture.prisma, () => new PurchaseOrderFactoryShipmentService(
    fixture.prisma,
    fixture.audit,
    fixture.salesProgress,
    new DictionaryLookupService(fixture.prisma),
  ).shipPurchaseOrder(fixture.context(), purchaseOrderId, {
    expectedVersion: purchase.version,
    partIds: purchase.parts.map(part => part.id),
    destinationWarehouses: destinationWarehouses(purchase.parts.map(part => part.id), SEA_EXPRESS_WAREHOUSE),
  }))
  purchase = await fixture.prisma.purchaseOrder.findUniqueOrThrow({ where: { id: purchaseOrderId }, include: { parts: true } })
  await withDatabaseBusinessClock(fixture.prisma, () => new PurchaseOrderWarehouseReceiptService(
    fixture.prisma,
    fixture.audit,
    new PurchaseOrderQueryService(fixture.prisma, new DictionaryLookupService(fixture.prisma), createPaymentRecipientFixture(fixture.prisma)),
  ).receive(fixture.context(), purchaseOrderId, {
    expectedVersion: purchase.version,
    partIds: purchase.parts.map(part => part.id),
    remark: null,
  }))

  const partId = (await fixture.prisma.purchaseOrderPart.findFirstOrThrow({ where: { purchaseOrderId } })).id
  await withDatabaseBusinessClock(fixture.prisma, () => new SeaExpressDispatchService(
    fixture.prisma,
    fixture.audit,
  ).dispatch(
    { actorUserId: fixture.actor.id, requestId: randomUUID() },
    { shipmentId: partId },
  ))
  return { salesOrderId: source.source.id, purchaseOrderId, partId }
}

async function attachReceipt(fixture: AtomicityFixture, salesOrderId: string) {
  await fixture.prisma.$transaction(async (transaction) => {
    const asset = await transaction.mediaAsset.create({ data: {
      mediaType: 'DOCUMENT',
      status: 'READY',
      originalFilename: 'delivery-receipt.pdf',
      objectKey: `assets/test/${randomUUID()}.pdf`,
      mimeType: 'application/pdf',
      sizeBytes: 3n,
      checksumSha256: 'a'.repeat(64),
      createdByUserId: fixture.actor.id,
    } })
    await transaction.salesOrderDocument.create({ data: {
      salesOrderId,
      mediaAssetId: asset.id,
      documentType: 'DELIVERY_RECEIPT',
      createdByUserId: fixture.actor.id,
    } })
  })
}

describe('sea express shipment signing over isolated PostgreSQL', () => {
  jest.setTimeout(120_000)
  let fixture: AtomicityFixture
  beforeAll(async () => { fixture = await createAtomicityFixture() })
  afterAll(async () => { await fixture?.dispose() })

  it('signs a sea express shipment that has no loaded_at fact', async () => {
    const prepared = await prepareSeaExpressShipment(fixture)
    const { deliveries } = services(fixture)

    const dispatched = await fixture.prisma.purchaseOrderPart.findUniqueOrThrow({ where: { id: prepared.partId } })
    expect(dispatched.loadedAt).toBeNull()
    expect(dispatched.seaExpressDispatchedAt).not.toBeNull()
    expect((await fixture.prisma.salesOrder.findUniqueOrThrow({ where: { id: prepared.salesOrderId } })).fulfillmentStatus)
      .toBe('SEA_TRANSIT')

    // 签收单未到：货件可以先签收，订单留在待签收等待补传。
    const first = await deliveries.deliver(
      { actorUserId: fixture.actor.id, requestId: randomUUID() },
      prepared.partId,
      { remark: '海快客户已收' },
    )
    expect(first).toMatchObject({ salesOrderSigned: false, salesOrderReceiptRequired: true, remainingShipmentCount: 0 })
    expect(first.shipment).toMatchObject({ viewStatus: 'DELIVERED', deliveredAt: expect.any(String) as unknown })

    await attachReceipt(fixture, prepared.salesOrderId)
    const retried = await deliveries.deliver(
      { actorUserId: fixture.actor.id, requestId: randomUUID() },
      prepared.partId,
      {},
    )
    expect(retried).toMatchObject({ salesOrderSigned: true, salesOrderReceiptRequired: false, remainingShipmentCount: 0 })

    const signed = await fixture.prisma.salesOrder.findUniqueOrThrow({ where: { id: prepared.salesOrderId } })
    expect(signed.fulfillmentStatus).toBe('SIGNED')
    const delivered = await fixture.prisma.purchaseOrderPart.findUniqueOrThrow({ where: { id: prepared.partId } })
    expect(delivered.deliveredAt).not.toBeNull()
    expect(delivered.deliveredById).toBe(fixture.actor.id)
  })
})
