import { randomBytes } from 'node:crypto'

import { DictionaryLookupService } from '../src/modules/dictionaries/dictionary-lookup.service'
import { PurchaseOrderFactoryShipmentService } from '../src/modules/purchase-orders/factory-shipments/purchase-order-factory-shipment.service'
import { PurchaseOrderQueryService } from '../src/modules/purchase-orders/purchase-order-query.service'
import { PurchaseOrderWarehouseReceiptService } from '../src/modules/purchase-orders/warehouse-receipts/purchase-order-warehouse-receipt.service'
import { ShipmentOwnershipService } from '../src/modules/shipment-ownership/shipment-ownership.service'
import { withDatabaseBusinessClock } from './fixtures/database-business-clock.fixture'
import { createPaymentRecipientFixture } from './fixtures/payment-recipient.fixture'
import { destinationWarehouses } from './purchase-destination-warehouse.fixture'
import { prepareImageReview } from './purchase-shipping-mark-atomicity.fixture'
import {
  createAtomicityFixture,
  createCommands,
  createReviewMutations,
  prepareSalesSource,
  type AtomicityFixture,
} from './purchase-shipping-mark-atomicity.fixture'

type SalesSource = Awaited<ReturnType<typeof prepareSalesSource>>

/**
 * 同一夹具只能创建一套地区；第二个订单复用第一单的客户快照，只换订单号与行主键。
 * 采购创建输入整体复用，避免再生成一套产品与客户夹具。
 */
async function cloneSalesSource(
  fixture: AtomicityFixture,
  template: SalesSource,
  orderNo: string,
): Promise<SalesSource> {
  const source = await fixture.prisma.salesOrder.create({
    data: {
      orderNo,
      createIdempotencyKeyHash: randomBytes(32),
      createRequestFingerprintHash: randomBytes(32),
      orderDate: template.source.orderDate,
      issuerUserId: template.source.issuerUserId,
      currencyCode: template.source.currencyCode,
      customerName: template.source.customerName,
      customerPhone: template.source.customerPhone,
      customerCountryRegionId: template.source.customerCountryRegionId,
      customerProvinceStateId: template.source.customerProvinceStateId,
      customerCityId: template.source.customerCityId,
      customerCountryRegionCodeSnapshot: template.source.customerCountryRegionCodeSnapshot,
      customerProvinceStateCodeSnapshot: template.source.customerProvinceStateCodeSnapshot,
      customerCityCodeSnapshot: template.source.customerCityCodeSnapshot,
      customerCountryRegionNameSnapshot: template.source.customerCountryRegionNameSnapshot,
      customerProvinceStateNameSnapshot: template.source.customerProvinceStateNameSnapshot,
      customerCityNameSnapshot: template.source.customerCityNameSnapshot,
      customerAddressDetail: template.source.customerAddressDetail,
      customerFullAddressSnapshot: template.source.customerFullAddressSnapshot,
      lineSubtotalAmount: template.source.lineSubtotalAmount,
      agreedTotalAmount: template.source.agreedTotalAmount,
      depositDueAmount: template.source.depositDueAmount,
      balanceDueAmount: template.source.balanceDueAmount,
      orderStatus: template.source.orderStatus,
      fulfillmentStatus: template.source.fulfillmentStatus,
      paymentStatus: template.source.paymentStatus,
      lines: {
        create: {
          lineNumber: 1,
          lineType: 'CUSTOM',
          productNameSnapshot: 'Custom item',
          actualUnitPriceAmount: '10',
          quantity: 1,
          lineTotalAmount: '10',
        },
      },
    },
    include: { lines: true },
  })
  return {
    source,
    input: {
      ...template.input,
      salesOrderId: source.id,
      lines: [{ ...template.input.lines[0], sourceSalesOrderLineId: source.lines[0].id }],
    },
  }
}

async function prepareLoadedShipment(fixture: AtomicityFixture, source: SalesSource) {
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
    destinationWarehouses: destinationWarehouses(purchase.parts.map(part => part.id)),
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

  const now = new Date()
  await fixture.prisma.purchaseOrderPart.updateMany({
    where: { purchaseOrderId },
    data: { loadedAt: now, loadedById: fixture.actor.id, loadedRecordedAt: now },
  })
  await fixture.prisma.salesOrder.update({
    where: { id: source.source.id },
    data: { fulfillmentStatus: 'SEA_TRANSIT', version: { increment: 1 } },
  })
  return {
    salesOrderId: source.source.id,
    purchaseOrderId,
    partId: (await fixture.prisma.purchaseOrderPart.findFirstOrThrow({ where: { purchaseOrderId } })).id,
  }
}

describe('sales order sign after shipment ownership swap', () => {
  jest.setTimeout(120_000)
  let fixture: AtomicityFixture
  beforeAll(async () => { fixture = await createAtomicityFixture() })
  afterAll(async () => { await fixture?.dispose() })

  it('signs an order after its shipment was swapped with another order', async () => {
    const firstSource = await prepareSalesSource(fixture)
    const secondSource = await cloneSalesSource(fixture, firstSource, 'ATOMIC_SALES_2')
    const first = await prepareLoadedShipment(fixture, firstSource)
    const second = await prepareLoadedShipment(fixture, secondSource)

    // 两张订单的货件互换归属：采购单归属保持不变，与生产 2026-11-15 的转移一致。
    await fixture.prisma.$transaction(async (transaction) => {
      const ownership = new ShipmentOwnershipService()
      await ownership.recordMany(transaction, [
        {
          shipmentId: first.partId,
          ownerType: 'SALES_ORDER',
          ownerSalesOrderId: second.salesOrderId,
          reason: 'OTHER',
          actorUserId: fixture.actor.id,
        },
        {
          shipmentId: second.partId,
          ownerType: 'SALES_ORDER',
          ownerSalesOrderId: first.salesOrderId,
          reason: 'OTHER',
          actorUserId: fixture.actor.id,
        },
      ])
    })

    // 签收事务与销售订单凭证服务一致：签收当前归属货件，再推进订单为已签收。
    const [{ now }] = await fixture.prisma.$queryRaw<Array<{ now: Date }>>`SELECT clock_timestamp() AS now`
    await expect(fixture.prisma.$transaction(async (transaction) => {
      await transaction.purchaseOrderPart.updateMany({
        where: { id: second.partId },
        data: {
          deliveredAt: now,
          deliveredById: fixture.actor.id,
          deliveredRecordedAt: now,
        },
      })
      await transaction.salesOrder.update({
        where: { id: first.salesOrderId },
        data: { fulfillmentStatus: 'SIGNED', version: { increment: 1 } },
      })
    })).resolves.toBeUndefined()

    const signed = await fixture.prisma.salesOrder.findUniqueOrThrow({ where: { id: first.salesOrderId } })
    expect(signed.fulfillmentStatus).toBe('SIGNED')
    const delivered = await fixture.prisma.purchaseOrderPart.findUniqueOrThrow({ where: { id: second.partId } })
    expect(delivered.deliveredAt).not.toBeNull()

    // 按采购单归属写在另一张订单名下的货件仍未签收，不能被本次事务连带推进。
    const untouched = await fixture.prisma.purchaseOrderPart.findUniqueOrThrow({ where: { id: first.partId } })
    expect(untouched.deliveredAt).toBeNull()
  })
})
