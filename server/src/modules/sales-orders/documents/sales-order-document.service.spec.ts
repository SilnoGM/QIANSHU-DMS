import { Readable } from 'node:stream'

import type { PrismaService } from '../../../infrastructure/database/prisma.service'
import type { AuditService } from '../../audit/audit.service'
import type { MediaAssetService } from '../../media/media-asset.service'
import type { MediaContentDeliveryService } from '../../media/media-content-delivery.service'
import type { SalesOrderQueryService } from '../sales-order-query.service'
import type { SalesOrderAutomaticStateService } from '../sales-order-automatic-state.service'
import type { SalesOrderDocumentMultipartParser } from './sales-order-document-multipart.parser'
import { SalesOrderDocumentService } from './sales-order-document.service'

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const ORDER_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
const DOCUMENT_ID = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
const MEDIA_ASSET_ID = 'dddddddd-dddd-4ddd-8ddd-dddddddddddd'

function setup(
  documentType = 'DELIVERY_RECEIPT',
  fulfillmentStatus = 'SEA_TRANSIT',
  orderStatus = 'CONFIRMED',
  parser: SalesOrderDocumentMultipartParser = {} as SalesOrderDocumentMultipartParser,
) {
  const transaction = {
    $queryRaw: jest.fn<Promise<unknown[]>, [unknown]>()
      .mockResolvedValue([{ id: ORDER_ID, fulfillmentStatus }]),
    salesOrder: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>()
        .mockResolvedValue({
          id: ORDER_ID,
          customerName: '王小明',
          fulfillmentStatus,
          orderStatus,
        }),
      findFirst: jest.fn<Promise<unknown>, [unknown]>()
        .mockResolvedValue({
          id: ORDER_ID,
          customerName: '王小明',
          fulfillmentStatus,
          orderStatus,
        }),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    mediaAsset: {
      findFirst: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({
        id: MEDIA_ASSET_ID,
        createdAt: new Date('2026-08-20T01:02:03.004Z'),
      }),
    },
    salesOrderDocument: {
      create: jest.fn<Promise<unknown>, [unknown]>()
        .mockResolvedValue({ id: DOCUMENT_ID }),
      findFirst: jest.fn<Promise<unknown>, [unknown]>()
        .mockResolvedValue({ id: DOCUMENT_ID, documentType }),
      count: jest.fn<Promise<number>, [unknown]>().mockResolvedValue(2),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    salesOrderStatusHistory: {
      create: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    purchaseOrderPart: {
      findMany: jest.fn<Promise<unknown[]>, [unknown]>().mockResolvedValue([{
        id: 'part-1',
        purchaseOrderId: 'po-1',
        shipmentNo: 'PKG/20261021-00001',
        partNumber: 1,
        status: 'ACTIVE',
        loadedAt: new Date('2026-08-20T00:30:00.000Z'),
        deliveredAt: null,
      }]),
      updateMany: jest.fn<Promise<{ count: number }>, [unknown]>()
        .mockResolvedValue({ count: 1 }),
    },
  }
  const prisma = {
    $transaction: jest.fn<
      Promise<unknown>,
      [(tx: typeof transaction) => Promise<unknown>]
    >(callback => callback(transaction)),
    salesOrderDocument: { findFirst: jest.fn() },
  }
  const media = {
    activate: jest.fn<Promise<void>, [unknown, string]>()
      .mockResolvedValue(undefined),
  }
  const audit = {
    record: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }
  const detail = { id: ORDER_ID }
  const query = {
    getById: jest.fn<Promise<typeof detail>, [string]>().mockResolvedValue(detail),
  }
  const automaticState = {
    advanceWhenEligible:
      jest.fn<Promise<'NONE'>, [unknown, unknown, string, string]>()
        .mockResolvedValue('NONE'),
  }
  const service = new SalesOrderDocumentService(
    prisma as unknown as PrismaService,
    media as unknown as MediaAssetService,
    {} as MediaContentDeliveryService,
    audit as unknown as AuditService,
    query as unknown as SalesOrderQueryService,
    parser,
    automaticState as unknown as SalesOrderAutomaticStateService,
  )
  return { audit, automaticState, detail, media, query, service, transaction }
}

const context = { actorUserId: ACTOR_ID, requestId: 'request-1' }

describe('SalesOrderDocumentService', () => {
  it.each([
    [null, 'sales', ['IMAGE']],
    ['PAYMENT_VOUCHER', 'voucher', ['IMAGE']],
    ['DELIVERY_RECEIPT', 'sales', ['IMAGE']],
  ] as const)(
    'lands a temporary upload with purpose %s in the %s pool',
    async (purpose, expectedPool, expectedAllowedTypes) => {
      const prepare = jest.fn().mockResolvedValue({
        id: MEDIA_ASSET_ID,
        mediaType: 'IMAGE',
        objectKey: `assets/dev/${expectedPool}/2026/10/${MEDIA_ASSET_ID}.png`,
        trustedMetadata: {
          canonicalExtension: '.png',
          checksumSha256: 'a'.repeat(64),
          mediaType: 'IMAGE',
          mimeType: 'image/png',
          sizeBytes: 3n,
        },
      })
      const parser = {
        parse: async (
          _request: unknown,
          handler: (input: unknown) => Promise<unknown>,
        ) => handler({
          declaredMimeType: 'image/png',
          mediaType: 'IMAGE',
          originalFilename: 'voucher.png',
          purpose,
          stream: Readable.from([Buffer.from('abc')]),
        }),
      } as unknown as SalesOrderDocumentMultipartParser
      const fixture = setup('DELIVERY_RECEIPT', 'SEA_TRANSIT', 'CONFIRMED', parser)
      Object.assign(fixture.media, { prepare })

      // 请求替身用真实 Readable：多字段解析器只读 headers，其它成员由流本体补齐。
      await fixture.service.uploadTemporary(
        context,
        Object.assign(Readable.from([Buffer.from('')]), { headers: {} }),
      )

      // 用途只决定对象键布局；出单凭证、收款凭证与签收单都只允许图片。
      expect(prepare).toHaveBeenCalledWith(expect.objectContaining({
        allowedTypes: expectedAllowedTypes,
        pool: expectedPool,
      }))
    },
  )

  it.each([null, 'PAYMENT_VOUCHER', 'DELIVERY_RECEIPT'] as const)(
    'rejects document uploads for purpose %s before preparing media',
    async purpose => {
      const prepare = jest.fn()
      const parser = {
        parse: async (
          _request: unknown,
          handler: (input: unknown) => Promise<unknown>,
        ) => handler({
          declaredMimeType: 'application/pdf',
          mediaType: 'DOCUMENT',
          originalFilename: 'voucher.pdf',
          purpose,
          stream: Readable.from([Buffer.from('abc')]),
        }),
      } as unknown as SalesOrderDocumentMultipartParser
      const fixture = setup('DELIVERY_RECEIPT', 'SEA_TRANSIT', 'CONFIRMED', parser)
      Object.assign(fixture.media, { prepare })

      await expect(fixture.service.uploadTemporary(
        context,
        Object.assign(Readable.from([Buffer.from('')]), { headers: {} }),
      )).rejects.toMatchObject({
        code: 'SALES_ORDER_DOCUMENT_CONTENT_UNSUPPORTED',
      })
      expect(prepare).not.toHaveBeenCalled()
    },
  )

  it('atomically creates one delivery receipt and advances sea transit to signed', async () => {
    const fixture = setup()

    await expect(fixture.service.submitDeliveryReceipt(
      context,
      ORDER_ID,
      { mediaAssetId: MEDIA_ASSET_ID, remark: '  外箱完好，数量已核对  ' },
    )).resolves.toEqual(fixture.detail)

    expect(fixture.transaction.mediaAsset.findFirst).toHaveBeenCalledWith({
      where: {
        id: MEDIA_ASSET_ID,
        createdByUserId: ACTOR_ID,
        status: 'UPLOADING',
        mediaType: 'IMAGE',
        deletedAt: null,
        objectKey: { not: null },
      },
      select: { id: true, createdAt: true },
    })
    expect(fixture.media.activate).toHaveBeenCalledWith(
      fixture.transaction,
      MEDIA_ASSET_ID,
    )
    expect(fixture.transaction.salesOrderDocument.create).toHaveBeenCalledWith({
      data: {
        salesOrderId: ORDER_ID,
        mediaAssetId: MEDIA_ASSET_ID,
        paymentId: null,
        documentType: 'DELIVERY_RECEIPT',
        title: '王小明-签收单-20260820090203004',
        remark: '外箱完好,数量已核对',
        createdByUserId: ACTOR_ID,
      },
      select: { id: true },
    })
    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: ORDER_ID },
      data: {
        fulfillmentStatus: 'SIGNED',
        version: { increment: 1 },
      },
    })
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledWith({
      data: {
        salesOrderId: ORDER_ID,
        dimension: 'FULFILLMENT',
        fromStatus: 'SEA_TRANSIT',
        toStatus: 'SIGNED',
        reason: '业务人员上传签收单后自动确认签收，并同步签收全部货件',
        changedByUserId: ACTOR_ID,
      },
    })
    expect(fixture.transaction.purchaseOrderPart.updateMany).toHaveBeenCalledWith({
      where: {
        id: { in: ['part-1'] },
        status: 'ACTIVE',
        OR: [{ loadedAt: { not: null } }, { seaExpressDispatchedAt: { not: null } }],
        deliveredAt: null,
      },
      data: {
        deliveredAt: expect.any(Date) as unknown,
        deliveredById: ACTOR_ID,
        deliveredRecordedAt: expect.any(Date) as unknown,
      },
    })
    expect(fixture.audit.record).toHaveBeenNthCalledWith(1, fixture.transaction, {
      eventType: 'PURCHASE_SHIPMENT_DELIVERED',
      outcome: 'SUCCESS',
      actorType: 'USER',
      actorUserId: ACTOR_ID,
      requestId: 'request-1',
      targetType: 'PURCHASE_ORDER',
      targetId: 'po-1',
      metadata: {
        salesOrderId: ORDER_ID,
        partIds: ['part-1'],
        deliveredAt: expect.any(String) as unknown,
        recordedAt: expect.any(String) as unknown,
        source: 'SALES_ORDER_SIGN',
      },
    })
    expect(fixture.audit.record).toHaveBeenNthCalledWith(3, fixture.transaction, {
      eventType: 'SALES_ORDER_FULFILLMENT_STATUS_CHANGED',
      outcome: 'SUCCESS',
      actorType: 'USER',
      actorUserId: ACTOR_ID,
      targetType: 'SALES_ORDER',
      targetId: ORDER_ID,
      requestId: 'request-1',
      metadata: { fromStatus: 'SEA_TRANSIT', toStatus: 'SIGNED', deliveredPartCount: 1 },
    })
    expect(fixture.automaticState.advanceWhenEligible)
      .toHaveBeenCalledWith(
        fixture.transaction,
        context,
        ORDER_ID,
        'DELIVERY_RECEIPT',
      )
  })

  it('rejects a document media asset as delivery receipt before activation', async () => {
    const fixture = setup()
    fixture.transaction.mediaAsset.findFirst.mockResolvedValue(null)

    await expect(fixture.service.submitDeliveryReceipt(
      context,
      ORDER_ID,
      { mediaAssetId: MEDIA_ASSET_ID, remark: null },
    )).rejects.toMatchObject({ code: 'SALES_ORDER_DOCUMENT_UNAVAILABLE' })

    expect(fixture.media.activate).not.toHaveBeenCalled()
    expect(fixture.transaction.salesOrderDocument.create).not.toHaveBeenCalled()
  })

  it('does not return a successful detail when receipt-derived state fails', async () => {
    const fixture = setup()
    fixture.automaticState.advanceWhenEligible
      .mockRejectedValue(new Error('automatic-state-failed'))

    await expect(fixture.service.submitDeliveryReceipt(
      context,
      ORDER_ID,
      { mediaAssetId: MEDIA_ASSET_ID, remark: null },
    )).rejects.toThrow('automatic-state-failed')
    expect(fixture.query.getById).not.toHaveBeenCalled()
  })

  it.each([
    ['WAREHOUSE_ARRIVED', 'CONFIRMED', 'SALES_ORDER_FULFILLMENT_TRANSITION_INVALID'],
    ['SEA_TRANSIT', 'CANCELLED', 'SALES_ORDER_CANCELLED'],
    ['SEA_TRANSIT', 'COMPLETED', 'SALES_ORDER_COMPLETED'],
  ])(
    'rejects receipt submission before media activation when fulfillment=%s order=%s',
    async (fulfillmentStatus, orderStatus, code) => {
      const fixture = setup('DELIVERY_RECEIPT', fulfillmentStatus, orderStatus)

      await expect(fixture.service.submitDeliveryReceipt(
        context,
        ORDER_ID,
        { mediaAssetId: MEDIA_ASSET_ID, remark: null },
      )).rejects.toMatchObject({ code })

      expect(fixture.media.activate).not.toHaveBeenCalled()
      expect(fixture.transaction.salesOrderDocument.create).not.toHaveBeenCalled()
      expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
      expect(fixture.transaction.salesOrderStatusHistory.create).not.toHaveBeenCalled()
      expect(fixture.audit.record).not.toHaveBeenCalled()
    },
  )

  it('rejects extra receipt fields and protects issuance/payment vouchers from detachment', async () => {
    const invalid = setup()
    await expect(invalid.service.submitDeliveryReceipt(context, ORDER_ID, {
      mediaAssetId: MEDIA_ASSET_ID,
      signedAt: '2026-08-20T00:00:00.000Z',
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })

    await expect(invalid.service.submitDeliveryReceipt(context, ORDER_ID, {
      mediaAssetId: MEDIA_ASSET_ID,
      remark: '签'.repeat(501),
    })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })

    for (const documentType of ['ORDER_ISSUANCE_VOUCHER', 'PAYMENT_VOUCHER']) {
      const protectedDocument = setup(documentType)
      await expect(protectedDocument.service.detach(
        context,
        ORDER_ID,
        DOCUMENT_ID,
      )).rejects.toMatchObject({ code: 'SALES_ORDER_DOCUMENT_REQUIRED' })
      expect(protectedDocument.transaction.salesOrderDocument.update)
        .not.toHaveBeenCalled()
    }
  })
})
