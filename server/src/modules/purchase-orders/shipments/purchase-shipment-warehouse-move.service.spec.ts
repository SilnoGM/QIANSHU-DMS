import { createHash } from 'node:crypto'

import type { PrismaService } from '../../../infrastructure/database/prisma.service'
import type { DataScopeService } from '../../access-control/data-scope.service'
import { DictionaryValueUnavailableError, type DictionaryLookupService, type DictionaryValueUnavailableReason } from '../../dictionaries/dictionary-lookup.service'
import type { PurchaseShipmentQueryService } from './purchase-shipment-query.service'
import { PurchaseShipmentWarehouseMoveService } from './purchase-shipment-warehouse-move.service'

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const PART_ID = '11111111-1111-4111-8111-111111111111'
const FROM = 'SLH.SZ.BA.SJJD.HSNP.B5'
const TO = 'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2'
const REQUEST_KEY = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc'
const SHIPPED_AT = new Date('2026-12-01T08:00:00.000Z')
const context = { actorUserId: ACTOR_ID, requestId: 'request-1' }
const input = {
  warehouseValue: TO,
  expectedWarehouseValue: FROM,
  reason: '客户改仓',
  requestKey: REQUEST_KEY,
}

function requestHash(): Uint8Array<ArrayBuffer> {
  const digest = createHash('sha256').update(JSON.stringify({
    format: 'shipment-warehouse-move.v1',
    partId: PART_ID,
    expectedWarehouseValue: FROM,
    targetWarehouseValue: TO,
    reason: input.reason,
  }), 'utf8').digest()
  const result = new Uint8Array(new ArrayBuffer(digest.byteLength))
  result.set(digest)
  return result
}

function part(overrides: Record<string, unknown> = {}) {
  return {
    id: PART_ID,
    purchaseOrderId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
    status: 'ACTIVE',
    shippedAt: SHIPPED_AT,
    destinationWarehouseValue: FROM,
    warehouseReceivedAt: null,
    loadedAt: null,
    seaExpressDispatchedAt: null,
    deliveredAt: null,
    purchaseOrder: { id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', orderStatus: 'CONFIRMED' },
    containerLoadingItems: [],
    loadGroupMemberships: [],
    storageRecords: [],
    slhSeaExpressRows: [],
    youjiSeaExpressRows: [],
    ...overrides,
  }
}

function fixture(options: {
  readonly partRow?: Record<string, unknown>
  readonly existing?: { readonly payloadHash: Uint8Array<ArrayBuffer> } | null
  readonly dictionaryError?: DictionaryValueUnavailableReason
  readonly updateCount?: number
} = {}) {
  const transaction = {
    $queryRaw: jest.fn().mockResolvedValue([{ id: PART_ID }]),
    purchaseOrderPart: {
      findFirst: jest.fn().mockResolvedValue({ id: PART_ID }),
      findUnique: jest.fn().mockResolvedValue(part(options.partRow)),
      updateMany: jest.fn().mockResolvedValue({ count: options.updateCount ?? 1 }),
    },
    shipmentWarehouseMove: {
      findFirst: jest.fn().mockResolvedValue(options.existing ?? null),
      aggregate: jest.fn().mockResolvedValue({ _max: { sequence: null } }),
      create: jest.fn().mockResolvedValue({}),
    },
  }
  const prisma = {
    $transaction: jest.fn<Promise<unknown>, [(tx: typeof transaction) => Promise<unknown>]>(callback => callback(transaction)),
  }
  const dictionaries = {
    requireEffectiveValue: jest.fn().mockImplementation(() => {
      if (options.dictionaryError !== undefined) {
        return Promise.reject(new DictionaryValueUnavailableError(options.dictionaryError))
      }
      return Promise.resolve({ value: TO, label: '优集-深圳宝安瑞达跨境2号仓' })
    }),
    resolveStoredValuesInTransaction: jest.fn().mockResolvedValue([
      { known: true, label: '顺联航-深圳南浦科技园B5仓', effectiveEnabled: true },
    ]),
  }
  const audit = { record: jest.fn().mockResolvedValue({}) }
  const queries = { getById: jest.fn().mockResolvedValue({ id: PART_ID }) }
  const dataScope = { resolveInTransaction: jest.fn().mockResolvedValue('ALL') }
  const service = new PurchaseShipmentWarehouseMoveService(
    prisma as unknown as PrismaService,
    audit,
    dictionaries as unknown as DictionaryLookupService,
    queries as unknown as PurchaseShipmentQueryService,
    dataScope as unknown as DataScopeService,
  )
  return { service, transaction, prisma, dictionaries, audit, queries }
}

describe('PurchaseShipmentWarehouseMoveService', () => {
  it('moves a shipped shipment and records the append-only fact and audit in one transaction', async () => {
    const fixtureValue = fixture()
    await expect(fixtureValue.service.move(context, PART_ID, input)).resolves.toEqual({ id: PART_ID })
    expect(fixtureValue.transaction.shipmentWarehouseMove.create).toHaveBeenCalledWith({
      data: expect.objectContaining({
        shipmentId: PART_ID,
        sequence: 1,
        fromWarehouseValue: FROM,
        fromWarehouseLabelSnapshot: '顺联航-深圳南浦科技园B5仓',
        toWarehouseValue: TO,
        toWarehouseLabelSnapshot: '优集-深圳宝安瑞达跨境2号仓',
        reason: '客户改仓',
        actorUserId: ACTOR_ID,
        requestKey: REQUEST_KEY,
      }) as unknown,
    })
    expect(fixtureValue.transaction.purchaseOrderPart.updateMany).toHaveBeenCalledWith(expect.objectContaining({
      where: expect.objectContaining({ id: PART_ID, destinationWarehouseValue: FROM, loadedAt: null, deliveredAt: null }) as unknown,
      data: { destinationWarehouseValue: TO },
    }))
    expect(fixtureValue.audit.record).toHaveBeenCalledWith(fixtureValue.transaction, expect.objectContaining({
      eventType: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVED',
      targetType: 'PURCHASE_ORDER_PART',
      targetId: PART_ID,
      metadata: expect.objectContaining({ fromWarehouseValue: FROM, toWarehouseValue: TO, reason: '客户改仓' }) as unknown,
    }))
    expect(fixtureValue.queries.getById).toHaveBeenCalledWith(PART_ID, ACTOR_ID)
  })

  it('also moves a warehouse-received shipment before any downstream fact exists', async () => {
    const fixtureValue = fixture({ partRow: { warehouseReceivedAt: new Date('2026-12-02T08:00:00.000Z') } })
    await expect(fixtureValue.service.move(context, PART_ID, input)).resolves.toEqual({ id: PART_ID })
    expect(fixtureValue.transaction.purchaseOrderPart.updateMany).toHaveBeenCalled()
  })

  it.each([
    ['已签收', { deliveredAt: new Date('2026-12-02T08:00:00.000Z') }],
    ['已装柜', { loadedAt: new Date('2026-12-02T08:00:00.000Z') }],
    ['有装柜明细', { containerLoadingItems: [{ id: 'item' }] }],
    ['已发海快', { seaExpressDispatchedAt: new Date('2026-12-02T08:00:00.000Z') }],
    ['有海快行', { slhSeaExpressRows: [{ id: 'row' }] }],
    ['在寄仓中', { storageRecords: [{ id: 'storage' }] }],
    ['在合并组中', { loadGroupMemberships: [{ groupId: 'group' }] }],
    ['未发货', { shippedAt: null }],
    ['已取消', { status: 'CANCELLED' }],
    ['采购单取消', { purchaseOrder: { id: 'po', orderStatus: 'CANCELLED' } }],
  ])('rejects %s shipments', async (_label, overrides) => {
    const fixtureValue = fixture({ partRow: overrides })
    await expect(fixtureValue.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_NOT_ALLOWED',
    })
    expect(fixtureValue.transaction.shipmentWarehouseMove.create).not.toHaveBeenCalled()
  })

  it('rejects a stale expected warehouse with a conflict', async () => {
    const fixtureValue = fixture({ partRow: { destinationWarehouseValue: TO } })
    await expect(fixtureValue.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_STATE_CHANGED',
    })
  })

  it('treats an identical request key and payload as an idempotent replay', async () => {
    const fixtureValue = fixture({ existing: { payloadHash: requestHash() } })
    await expect(fixtureValue.service.move(context, PART_ID, input)).resolves.toEqual({ id: PART_ID })
    expect(fixtureValue.transaction.shipmentWarehouseMove.create).not.toHaveBeenCalled()
    expect(fixtureValue.transaction.purchaseOrderPart.updateMany).not.toHaveBeenCalled()
  })

  it('rejects a reused request key with different content', async () => {
    const fixtureValue = fixture({ existing: { payloadHash: new Uint8Array([1, 2, 3]) } })
    await expect(fixtureValue.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_IDEMPOTENCY_CONFLICT',
    })
  })

  it('rejects the same target warehouse and unavailable dictionary values', async () => {
    const same = fixture()
    await expect(same.service.move(context, PART_ID, { ...input, warehouseValue: FROM })).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
    })

    const unavailable = fixture({ dictionaryError: 'DICTIONARY_ITEM_DISABLED' })
    await expect(unavailable.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
    })
  })

  it('returns not found when the shipment is outside the data scope', async () => {
    const fixtureValue = fixture()
    fixtureValue.transaction.purchaseOrderPart.findFirst.mockResolvedValue(null)
    await expect(fixtureValue.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'PURCHASE_ORDER_PART_NOT_FOUND',
    })
  })

  it('returns a conflict when the conditional projection update loses the race', async () => {
    const fixtureValue = fixture({ updateCount: 0 })
    await expect(fixtureValue.service.move(context, PART_ID, input)).rejects.toMatchObject({
      code: 'PURCHASE_SHIPMENT_WAREHOUSE_MOVE_STATE_CHANGED',
    })
  })
})
