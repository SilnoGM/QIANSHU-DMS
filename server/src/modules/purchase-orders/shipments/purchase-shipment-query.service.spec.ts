import type { PrismaService } from '../../../infrastructure/database/prisma.service'
import type { DictionaryLookupService } from '../../dictionaries/dictionary-lookup.service'
import { PurchaseShipmentQueryService } from './purchase-shipment-query.service'
import type { PurchaseShipmentFilterDto, PurchaseShipmentListQueryDto } from './purchase-shipment.dto'

function fixture(scope: 'ALL' | 'SELF' = 'ALL') {
  const part = { findMany: jest.fn().mockResolvedValue([]), count: jest.fn().mockResolvedValue(0), groupBy: jest.fn().mockResolvedValue([]), findUnique: jest.fn() }
  ;(part as Record<string, unknown>).findFirst = part.findUnique
  const order = { findMany: jest.fn().mockResolvedValue([]) }
  const user = { findMany: jest.fn().mockResolvedValue([]) }
  const transaction = { purchaseOrderPart: part, purchaseOrder: order, user }
  const prisma = { ...transaction, $transaction: jest.fn(async (run: (tx: typeof transaction) => Promise<unknown>) => run(transaction)) }
  const lookup = { resolveStoredValues: jest.fn().mockResolvedValue([]) }
  const dataScope = { resolve: jest.fn().mockResolvedValue(scope) }
  return { part, order, user, prisma, lookup, dataScope, service: new PurchaseShipmentQueryService(prisma as unknown as PrismaService, lookup as unknown as DictionaryLookupService, dataScope as never) }
}

function row() {
  return {
    id: 'part-1', shipmentNo: 'PKG/20260914-00001', partNumber: 2, status: 'ACTIVE', shippingMarkText: 'MARK/02', createdAt: new Date('2026-09-14T00:00:00Z'),
    shippedAt: null, shippedBy: null, shipmentRecordedAt: null, shipmentRemark: null, trackingNo: null,
    warehouseReceivedAt: null, warehouseReceivedById: null, warehouseRecordedAt: null, warehouseRemark: null, warehouseReceivedBy: null,
    loadedAt: null, loadedById: null, loadedRecordedAt: null, loadedBy: null,
    seaExpressDispatchedAt: null, seaExpressVendor: null,
    deliveredAt: null, deliveredById: null, deliveredRecordedAt: null, deliveryRemark: null, deliveredBy: null,
    purchaseOrder: {
      id: 'order-1', version: 3, orderNo: 'PO/01', orderDate: new Date('2026-09-14'), purchaseType: 'STOCK', productMode: 'CUSTOM', orderStatus: 'CONFIRMED',
      shippingMarkText: 'MARK', supplierValue: null, customSupplierName: '临时工厂', createdBy: { id: 'buyer-1', displayName: '采购员' }, salesOrder: null,
    },
    items: [{ purchaseOrderLineId: 'line-1', quantity: 2, line: {
      lineNumber: 1, lineType: 'CUSTOM', productId: null, productNoSnapshot: null, productNameSnapshot: '无图产品', productAttributesSnapshot: [], descriptionSnapshot: '临时规格', product: null,
    } }],
    containerLoadingItems: [],
    loadGroupMemberships: [],
    storageRecords: [],
    ownershipCurrent: null,
    warehouseMoves: [],
    packagingCosts: [],
  }
}

describe('PurchaseShipmentQueryService', () => {
  it('fills a load group member container facts from the primary shipment', async () => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([{
      ...row(),
      loadGroupMemberships: [{
        group: {
          id: 'group-1',
          primaryShipmentId: 'part-primary',
          members: [
            { shipmentId: 'part-primary', isPrimary: true, shipment: { shipmentNo: 'PKG/20260914-00001' } },
            { shipmentId: 'part-1', isPrimary: false, shipment: { shipmentNo: 'PKG/20260914-00002' } },
          ],
          primaryShipment: {
            containerLoadingItems: [{
              oceanShippingMarkText: 'MARK-A',
              containerBatch: { id: 'batch-1', containerBatchNo: 'CB-1', containerBatchName: '柜 1' },
            }],
          },
        },
      }],
    }])
    const page = await f.service.list({ view: 'ALL' })
    expect(page.items[0]).toMatchObject({
      containerBatch: { id: 'batch-1', containerBatchNo: 'CB-1' },
      containerLoadingMarks: ['MARK-A'],
      loadGroup: {
        id: 'group-1',
        primaryShipmentId: 'part-primary',
        members: [
          { shipmentId: 'part-primary', shipmentNo: 'PKG/20260914-00001', isPrimary: true },
          { shipmentId: 'part-1', shipmentNo: 'PKG/20260914-00002', isPrimary: false },
        ],
      },
    })
  })

  it('maps the latest active storage record and keeps null without one', async () => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([
      {
        ...row(),
        storageRecords: [{
          id: 'storage-1',
          status: 'CLAIMED',
          locationScope: 'OVERSEAS',
          warehouseValue: 'RF_TZ',
        }],
      },
      { ...row(), id: 'part-2', storageRecords: [] },
    ])

    const page = await f.service.list({ view: 'ALL' })

    expect(page.items[0]?.storage).toEqual({
      id: 'storage-1',
      status: 'CLAIMED',
      locationScope: 'OVERSEAS',
      warehouseValue: 'RF_TZ',
    })
    expect(page.items[1]?.storage).toBeNull()
  })

  it('uses the current owner as sales source and falls back to purchase origin for pool-owned parts', async () => {
    const f = fixture('ALL')
    const origin = {
      id: 'sales-origin',
      issuer: { profile: { issuerPrefix: 'OLD' } },
      customerName: '原客户',
      orderNo: 'SO-ORIGIN',
    }
    const owner = {
      id: 'sales-owner',
      issuer: { profile: { issuerPrefix: 'NEW' } },
      customerName: '新客户',
      orderNo: 'SO-OWNER',
    }
    f.part.findMany.mockResolvedValue([
      {
        ...row(),
        ownershipCurrent: {
          ownerSalesOrder: owner,
          ownerType: 'SALES_ORDER',
          state: 'ACTIVE',
        },
        purchaseOrder: { ...row().purchaseOrder, salesOrder: origin },
      },
      {
        ...row(),
        id: 'part-2',
        ownershipCurrent: {
          ownerSalesOrder: null,
          ownerType: 'STORAGE_POOL',
          state: 'ACTIVE',
        },
        purchaseOrder: { ...row().purchaseOrder, salesOrder: origin },
      },
    ])

    const page = await f.service.list({ view: 'ALL' })

    expect(page.items[0]?.salesSource).toEqual({
      id: 'sales-owner',
      issuerPrefix: 'NEW',
      customerName: '新客户',
      orderNo: 'SO-OWNER',
    })
    expect(page.items[1]?.salesSource).toEqual({
      id: 'sales-origin',
      issuerPrefix: 'OLD',
      customerName: '原客户',
      orderNo: 'SO-ORIGIN',
    })
  })

  it('searches claimed shipments by the current owner order and customer', async () => {
    const f = fixture('ALL')
    await f.service.list({ keyword: '新客户', view: 'ALL' })

    const call = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(call[0].where.AND[0]).toMatchObject({
      OR: expect.arrayContaining([
        { ownershipCurrent: { ownerType: 'SALES_ORDER', state: 'ACTIVE', ownerSalesOrder: { is: { customerName: { contains: '新客户', mode: 'insensitive' } } } } },
      ]) as unknown,
    })
  })

  it('preserves full-width tracking identifiers while normalizing other keyword fields for both rows and counts', async () => {
    const f = fixture(), input = { keyword: '  ＳＦ-123  ' }
    await f.service.list(input)
    await f.service.statusCounts(input)
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(listCall[0].where.AND[0]).toEqual(countCall[0].where.AND[0])
    expect(countCall[0].where.AND[0]).toMatchObject({ OR: expect.arrayContaining([
      { trackingNo: { contains: 'ＳＦ-123', mode: 'insensitive' } },
      { shipmentNo: { contains: 'SF-123', mode: 'insensitive' } },
      { purchaseOrder: { is: { orderNo: { contains: 'SF-123', mode: 'insensitive' } } } },
    ]) as unknown })
  })

  it('shares warehouse and tracking filters between rows and status counts without validating historical availability', async () => {
    const f = fixture()
    const filters = { keyword: '  SF123  ', destinationWarehouseValue: ' retired-a ', destinationWarehouseMissing: false }
    const query = { ...filters, view: 'WAREHOUSE_RECEIVED' as const, sort: 'WAREHOUSE_RECEIVED_DESC' as const }
    await f.service.list(query)
    await f.service.statusCounts(filters)
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(listCall[0].where.AND[0]).toEqual(countCall[0].where.AND[0])
    expect(countCall[0].where.AND[0]).toMatchObject({ destinationWarehouseValue: 'RETIRED-A', OR: expect.arrayContaining([
      { trackingNo: { contains: 'SF123', mode: 'insensitive' } },
    ]) as unknown })
    expect(countCall[0].where.AND[0]).not.toHaveProperty('sort')
    expect(f.lookup.resolveStoredValues).not.toHaveBeenCalled()
  })

  it.each([true, false, undefined])('applies the missing warehouse filter only when explicitly true: %s', async destinationWarehouseMissing => {
    const f = fixture()
    const filters = { keyword: 'shipment', destinationWarehouseMissing }
    await f.service.list(filters)
    await f.service.statusCounts(filters)
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: [{ destinationWarehouseValue?: unknown }] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: [{ destinationWarehouseValue?: unknown }] } }]
    expect(listCall[0].where.AND[0]).toEqual(countCall[0].where.AND[0])
    expect(listCall[0].where.AND[0].destinationWarehouseValue).toBe(destinationWarehouseMissing === true ? null : undefined)
  })

  it.each([
    { destinationWarehouseMissing: true, destinationWarehouseValue: 'CN-A' },
    { destinationWarehouseValue: '' }, { destinationWarehouseValue: 'A'.repeat(65) },
    { destinationWarehouseValue: '仓库' }, { destinationWarehouseValue: null },
    { destinationWarehouseMissing: 'false' }, { destinationWarehouseMissing: null },
  ])('rejects conflicting or invalid direct query inputs before accessing data %#', async input => {
    const f = fixture(), query = input as unknown as PurchaseShipmentFilterDto
    await expect(f.service.list(query)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    await expect(f.service.statusCounts(query)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    expect(f.prisma.$transaction).not.toHaveBeenCalled()
  })

  it.each([
    [undefined, []],
    ['CREATED_DESC', []],
    ['SHIPPED_DESC', [{ shippedAt: { sort: 'desc', nulls: 'last' } }]],
    ['WAREHOUSE_RECEIVED_DESC', [{ warehouseReceivedAt: { sort: 'desc', nulls: 'last' } }]],
  ])('uses stable shipment ordering for %s without changing count filters', async (sort, leadingOrder) => {
    const f = fixture()
    await f.service.list({ view: 'ALL', sort } as PurchaseShipmentListQueryDto)
    expect(f.part.findMany).toHaveBeenCalledWith(expect.objectContaining({ orderBy: [
      ...leadingOrder as unknown[], { createdAt: 'desc' }, { purchaseOrderId: 'desc' }, { partNumber: 'asc' }, { id: 'asc' },
    ] }))
    const first = f.part.findMany.mock.calls[0] as [{ where: unknown }]
    expect(f.part.count).toHaveBeenCalledWith({ where: first[0].where })
  })

  it('rejects unsupported direct sort values before querying', async () => {
    const f = fixture()
    await expect(f.service.list({ sort: 'SHIPPED_ASC' } as unknown as PurchaseShipmentListQueryDto)).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    expect(f.prisma.$transaction).not.toHaveBeenCalled()
  })

  it('resolves historical warehouses once per page and preserves unknown values and null history', async () => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([
      { ...row(), destinationWarehouseValue: 'CN-A' },
      { ...row(), id: 'part-2', destinationWarehouseValue: 'OLD' },
      { ...row(), id: 'part-3', destinationWarehouseValue: 'CN-A' },
      { ...row(), id: 'part-4', destinationWarehouseValue: null },
    ])
    f.lookup.resolveStoredValues.mockResolvedValue([
      { known: true, value: 'CN-A', label: '广州仓', effectiveEnabled: false },
      { known: false, value: 'OLD' },
    ])
    const page = await f.service.list({ view: 'ALL' })
    expect(f.lookup.resolveStoredValues).toHaveBeenCalledTimes(1)
    expect(f.lookup.resolveStoredValues).toHaveBeenCalledWith({ dictionaryCode: 'mainland.warehouse', values: ['CN-A', 'OLD'] })
    expect(page.items[0]).toMatchObject({ destinationWarehouseValue: 'CN-A', destinationWarehouse: { value: 'CN-A', label: '广州仓', known: true, effectiveEnabled: false } })
    expect(page.items[1]).toMatchObject({ destinationWarehouseValue: 'OLD', destinationWarehouse: { value: 'OLD', label: null, known: false, effectiveEnabled: false } })
    expect(page.items[3]).toMatchObject({ destinationWarehouseValue: null, destinationWarehouse: null })
    f.part.findUnique.mockResolvedValue({ ...row(), destinationWarehouseValue: 'CN-A' })
    expect(await f.service.getById('part-1')).toMatchObject({ destinationWarehouseValue: 'CN-A', destinationWarehouse: { label: '广州仓' } })
  })

  it.each(['SF1234567890', null])('returns tracking number %s in shipment list and detail', async trackingNo => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([{ ...row(), trackingNo }])
    expect((await f.service.list({ view: 'ALL' })).items[0]).toHaveProperty('trackingNo', trackingNo)
    f.part.findUnique.mockResolvedValue({ ...row(), trackingNo })
    expect(await f.service.getById('part-1')).toHaveProperty('trackingNo', trackingNo)
    for (const query of [f.part.findMany, f.part.findUnique]) {
      expect(query).toHaveBeenCalledWith(expect.objectContaining({ select: expect.objectContaining({ trackingNo: true }) as unknown }))
    }
  })

  it('returns the stored shipment number in list and detail, preserving unnumbered historical rows', async () => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([row(), { ...row(), id: 'legacy', shipmentNo: null }])
    const page = await f.service.list({ view: 'ALL' })
    expect(page.items[0]).toHaveProperty('shipmentNo', 'PKG/20260914-00001')
    expect(page.items[1]).toHaveProperty('shipmentNo', null)
    f.part.findUnique.mockResolvedValue(row())
    expect(await f.service.getById('part-1')).toHaveProperty('shipmentNo', 'PKG/20260914-00001')
    f.part.findUnique.mockResolvedValue({ ...row(), shipmentNo: null })
    expect(await f.service.getById('part-1')).toHaveProperty('shipmentNo', null)
  })

  it('searches shipment numbers using the same normalized filter for rows and status counts', async () => {
    const f = fixture()
    await f.service.list({ keyword: '  ＰＫＧ/20260914-00001  ', view: 'ALL' })
    await f.service.statusCounts({ keyword: '  ＰＫＧ/20260914-00001  ' })
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(countCall[0].where.AND[0]).toEqual(listCall[0].where.AND[0])
    expect(countCall[0].where.AND[0]).toMatchObject({ OR: expect.arrayContaining([
      { shipmentNo: { contains: 'PKG/20260914-00001', mode: 'insensitive' } },
    ]) as unknown })
  })

  it('defaults to unshipped active parts and paginates parts, not their parent orders', async () => {
    const f = fixture()
    f.part.findMany.mockResolvedValue([row()]); f.part.count.mockResolvedValue(3)
    const page = await f.service.list({ page: 2, pageSize: 1 })
    expect(f.part.findMany).toHaveBeenCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, { status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, shippedAt: null }] }, skip: 1, take: 1 }))
    expect(page).toMatchObject({ page: 2, pageSize: 1, total: 3, items: [{ viewStatus: 'AWAITING_SHIPMENT', supplier: { source: 'CUSTOM_TEXT', label: '临时工厂' }, salesSource: null, lineSummary: { lineCount: 1, totalQuantity: 2, previews: [{ quantity: 2, mainImage: null }] } }] })
    expect(f.prisma.$transaction).toHaveBeenCalledWith(expect.any(Function), { isolationLevel: 'RepeatableRead' })
  })

  it('uses each shipment product quantity and authorized preview URL; resolves dictionary suppliers once', async () => {
    const f = fixture(), value = row()
    const catalog = { ...value, purchaseOrder: { ...value.purchaseOrder, supplierValue: 'OLD', customSupplierName: null }, items: [{ ...value.items[0], line: { ...value.items[0].line, lineType: 'CATALOG', productId: 'product-1', product: { media: [{ id: 'image-1' }] } } }] }
    f.part.findMany.mockResolvedValue([catalog, { ...catalog, id: 'part-2' }])
    f.lookup.resolveStoredValues.mockResolvedValue([{ known: true, label: '历史供应商', tone: 'BLUE', effectiveEnabled: false }])
    const page = await f.service.list({ view: 'ALL' })
    expect(f.lookup.resolveStoredValues).toHaveBeenCalledTimes(1)
    expect(f.lookup.resolveStoredValues).toHaveBeenCalledWith({ dictionaryCode: 'service_provider.supplier', values: ['OLD'] })
    expect(page.items[1].supplier).toMatchObject({ label: '历史供应商', effectiveEnabled: false })
    expect(page.items[0].lineSummary.previews[0]).toMatchObject({ quantity: 2, mainImage: { contentUrl: '/api/purchase-orders/order-1/lines/line-1/main-image/image-1/content' } })
  })

  it('counts every view with its own exclusive predicate, cancellation taking precedence over facts', async () => {
    const f = fixture()
    // 逐视图按仓库分组，合计等于全部货件；互斥语义由谓词本身保证。
    for (const total of [11, 2, 2, 1, 2, 1, 1, 3, 4]) {
      f.part.groupBy.mockResolvedValueOnce([{
        destinationWarehouseValue: null,
        _count: { _all: total },
      }])
    }
    f.user.findMany.mockResolvedValue([{ id: 'buyer-1', displayName: '采购员' }])
    const result = await f.service.statusCounts({ keyword: '厂', supplierSource: 'CUSTOM_TEXT' })
    expect(result).toEqual({ items: [{ value: 'ALL', count: 11 }, { value: 'PENDING_REVIEW', count: 2 }, { value: 'AWAITING_SHIPMENT', count: 2 }, { value: 'SHIPPED', count: 1 }, { value: 'WAREHOUSE_RECEIVED', count: 2 }, { value: 'CONTAINER_LOADED', count: 1 }, { value: 'SEA_EXPRESS_DISPATCHED', count: 1 }, { value: 'DELIVERED', count: 3 }, { value: 'CANCELLED', count: 4 }], buyerOptions: [{ id: 'buyer-1', displayName: '采购员', avatarUrl: null }], warehouseCounts: [] })
    expect(f.part.groupBy.mock.calls.map(call => (call as [{ where: { AND: unknown[] } }])[0].where.AND[1])).toEqual([
      {}, { status: 'PENDING_REVIEW' },
      { status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, shippedAt: null },
      { status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, shippedAt: { not: null }, warehouseReceivedAt: null },
      { status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, warehouseReceivedAt: { not: null } },
      { status: 'ACTIVE', deliveredAt: null, loadedAt: { not: null } },
      { status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: { not: null } },
      { status: 'ACTIVE', deliveredAt: { not: null } },
      { status: 'CANCELLED' },
    ])
    expect(f.user.findMany).toHaveBeenCalledWith({ where: { purchaseOrdersCreated: { some: { parts: { some: {} } } } }, select: { id: true, displayName: true, profile: { select: { avatarUrl: true } } }, orderBy: [{ displayName: 'asc' }, { id: 'asc' }] })
    expect(f.order.findMany).not.toHaveBeenCalled()
  })

  it('applies identical base filters to list/counts and matches only products in that shipment', async () => {
    const f = fixture()
    const filters = { keyword: '  配件  ', orderDateFrom: '2026-09-01', orderDateTo: '2026-09-14', purchaseType: 'STOCK' as const, createdByUserId: 'buyer-1', supplierValue: 'SUPPLIER_A', supplierSource: 'DICTIONARY' as const }
    await f.service.list({ ...filters, view: 'SHIPPED' }); await f.service.statusCounts(filters)
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const listWhere = listCall[0].where.AND[0]
    expect(countCall[0].where.AND[0]).toEqual(listWhere)
    expect(listWhere).toMatchObject({ purchaseOrder: { is: { purchaseType: 'STOCK', createdByUserId: 'buyer-1', supplierValue: 'SUPPLIER_A', orderDate: { gte: new Date('2026-09-01'), lte: new Date('2026-09-14') } } } })
    expect(listWhere).toMatchObject({ OR: expect.arrayContaining([{ items: { some: { line: { is: { productNameSnapshot: { contains: '配件', mode: 'insensitive' } } } } } }]) as unknown })
  })

  it('returns cancelled detail with historical shipment facts and all products intact', async () => {
    const f = fixture(), value = row()
    f.part.findUnique.mockResolvedValue({ ...value, status: 'CANCELLED', shippedAt: new Date('2026-09-13T01:00:00Z'), shipmentRemark: '原发货说明' })
    expect(await f.service.getById('part-1')).toMatchObject({ status: 'CANCELLED', viewStatus: 'CANCELLED', shippedAt: '2026-09-13T01:00:00.000Z', shipmentRemark: '原发货说明', items: [{ purchaseOrderLineId: 'line-1', quantity: 2, productAttributes: [], description: '临时规格' }] })
  })

  it('excludes received shipments from shipped view and retains all receipt facts in detail', async () => {
    const f = fixture()
    await f.service.list({ view: 'SHIPPED' })
    expect(f.part.findMany).toHaveBeenCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, {
      status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, shippedAt: { not: null }, warehouseReceivedAt: null,
    }] } }))
    await f.service.list({ view: 'WAREHOUSE_RECEIVED' })
    expect(f.part.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, {
      status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: null, warehouseReceivedAt: { not: null },
    }] } }))
    await f.service.list({ view: 'SEA_EXPRESS_DISPATCHED' })
    expect(f.part.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, {
      status: 'ACTIVE', deliveredAt: null, loadedAt: null, seaExpressDispatchedAt: { not: null },
    }] } }))
    await f.service.list({ view: 'CONTAINER_LOADED' })
    expect(f.part.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, {
      status: 'ACTIVE', deliveredAt: null, loadedAt: { not: null },
    }] } }))
    await f.service.list({ view: 'DELIVERED' })
    expect(f.part.findMany).toHaveBeenLastCalledWith(expect.objectContaining({ where: { AND: [expect.any(Object) as unknown, {
      status: 'ACTIVE', deliveredAt: { not: null },
    }] } }))
    f.part.findUnique.mockResolvedValue({ ...row(), shippedAt: new Date('2026-09-14T01:00:00Z'),
      warehouseReceivedAt: new Date('2026-09-14T02:00:00Z'), warehouseRecordedAt: new Date('2026-09-14T03:00:00Z'),
      warehouseReceivedById: 'receiver-1', warehouseReceivedBy: { id: 'receiver-1', displayName: '收货员' }, warehouseRemark: '外箱完好',
    })
    expect(await f.service.getById('part-1')).toMatchObject({
      viewStatus: 'WAREHOUSE_RECEIVED', warehouseReceivedAt: '2026-09-14T02:00:00.000Z',
      warehouseRecordedAt: '2026-09-14T03:00:00.000Z', warehouseReceivedById: 'receiver-1',
      warehouseReceivedBy: { id: 'receiver-1', displayName: '收货员' }, warehouseRemark: '外箱完好', purchaseOrder: { version: 3 },
    })
  })

  it('maps delivered facts ahead of loading and keeps the delivered view terminal', async () => {
    const f = fixture()
    f.part.findUnique.mockResolvedValue({
      ...row(),
      loadedAt: new Date('2026-09-14T04:00:00Z'),
      loadedRecordedAt: new Date('2026-09-14T04:00:00Z'),
      loadedBy: { id: 'loader-1', displayName: '装柜员', profile: null },
      deliveredAt: new Date('2026-10-21T09:00:00Z'),
      deliveredRecordedAt: new Date('2026-10-21T09:00:00Z'),
      deliveredBy: { id: 'signer-1', displayName: '签收人', profile: null },
      deliveryRemark: '客户已收',
    })
    expect(await f.service.getById('part-1')).toMatchObject({
      viewStatus: 'DELIVERED',
      deliveredAt: '2026-10-21T09:00:00.000Z',
      deliveredRecordedAt: '2026-10-21T09:00:00.000Z',
      deliveredBy: { id: 'signer-1', displayName: '签收人', avatarUrl: null },
      deliveryRemark: '客户已收',
      loadedAt: '2026-09-14T04:00:00.000Z',
    })
  })

  it('returns explicit 404 and validates impossible/reversed date ranges before querying', async () => {
    const f = fixture(); f.part.findUnique.mockResolvedValue(null)
    await expect(f.service.getById('missing')).rejects.toMatchObject({ code: 'PURCHASE_ORDER_PART_NOT_FOUND' })
    await expect(f.service.list({ orderDateFrom: '2026-02-30' })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    await expect(f.service.statusCounts({ orderDateFrom: '2026-09-14', orderDateTo: '2026-09-01' })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    await expect(f.service.list({ supplierSource: 'CUSTOM_TEXT', supplierValue: 'SUPPLIER_A' })).rejects.toMatchObject({ code: 'VALIDATION_FAILED' })
    expect(f.part.findMany).not.toHaveBeenCalled()
  })

  it('keeps the SELF ownership predicate at the shipment level when list and counts carry order filters', async () => {
    const f = fixture('SELF')
    const filters = { purchaseType: 'SALES_LINKED' as const, keyword: '配件' }
    await f.service.list({ ...filters, view: 'WAREHOUSE_RECEIVED' }, 'actor-id')
    await f.service.statusCounts(filters, 'actor-id')
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const listWhere = listCall[0].where.AND[0]
    expect(countCall[0].where.AND[0]).toEqual(listWhere)
    expect(listWhere).toMatchObject({
      ownershipCurrent: { ownerSalesOrder: { is: { issuerUserId: 'actor-id' } } },
      purchaseOrder: { is: { purchaseType: 'SALES_LINKED' } },
    })
    expect(listWhere).not.toHaveProperty('purchaseOrder.is.salesOrder')
  })

  it('excludes storage-pool shipments only when the caller asks for it', async () => {
    const filtered = fixture('ALL')
    await filtered.service.list({ excludeStoragePool: true, view: 'WAREHOUSE_RECEIVED' }, 'actor-id')
    const filteredCall = filtered.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(filteredCall[0].where.AND[0]).toMatchObject({
      AND: [{ OR: [
        { ownershipCurrent: { is: null } },
        { ownershipCurrent: { ownerType: { not: 'STORAGE_POOL' } } },
      ] }],
    })

    const unfiltered = fixture('ALL')
    await unfiltered.service.list({ view: 'WAREHOUSE_RECEIVED' }, 'actor-id')
    const unfilteredCall = unfiltered.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(unfilteredCall[0].where.AND[0]).not.toHaveProperty('AND')
  })

  it('combines SELF ownership with the storage-pool exclusion for the arrival page', async () => {
    const f = fixture('SELF')
    await f.service.list({ excludeStoragePool: true, view: 'WAREHOUSE_RECEIVED' }, 'actor-id')
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(listCall[0].where.AND[0]).toMatchObject({
      AND: [{ OR: expect.any(Array) as unknown }],
      ownershipCurrent: { ownerSalesOrder: { is: { issuerUserId: 'actor-id' } } },
    })
  })

  it('does not narrow list or counts for an ALL-scoped actor', async () => {
    const f = fixture('ALL')
    await f.service.list({ purchaseType: 'SALES_LINKED' }, 'actor-id')
    await f.service.statusCounts({ purchaseType: 'SALES_LINKED' }, 'actor-id')
    const listCall = f.part.findMany.mock.calls[0] as [{ where: { AND: unknown[] } }]
    const countCall = f.part.groupBy.mock.calls[0] as [{ where: { AND: unknown[] } }]
    expect(countCall[0].where.AND[0]).toEqual(listCall[0].where.AND[0])
    expect(listCall[0].where.AND[0]).toMatchObject({ purchaseOrder: { is: { purchaseType: 'SALES_LINKED' } } })
    expect(listCall[0].where.AND[0]).not.toHaveProperty('purchaseOrder.is.salesOrder')
    expect(listCall[0].where.AND[0]).not.toHaveProperty('ownershipCurrent')
  })

  it('maps warehouse move history and active packaging warning in detail', async () => {
    const f = fixture('ALL')
    f.part.findUnique.mockResolvedValue({
      ...row(),
      warehouseMoves: [{
        id: 'move-1',
        sequence: 1,
        fromWarehouseValue: 'SLH.SZ.BA.SJJD.HSNP.B5',
        fromWarehouseLabelSnapshot: '顺联航-深圳南浦科技园B5仓',
        toWarehouseValue: 'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2',
        toWarehouseLabelSnapshot: '优集-深圳宝安瑞达跨境2号仓',
        reason: '客户改仓',
        occurredAt: new Date('2026-12-03T08:00:00.000Z'),
        actor: { id: 'actor-1', displayName: '采运人员', profile: { avatarUrl: null } },
      }],
      packagingCosts: [{ id: 'cost-1' }],
    })

    const detail = await f.service.getById('part-1', 'actor-1')

    expect(detail.warehouseMoves).toEqual([{
      id: 'move-1',
      sequence: 1,
      fromWarehouseValue: 'SLH.SZ.BA.SJJD.HSNP.B5',
      fromWarehouseLabel: '顺联航-深圳南浦科技园B5仓',
      toWarehouseValue: 'YOUJI.SZ.BA.RUIDA.CB.WH.NO.2',
      toWarehouseLabel: '优集-深圳宝安瑞达跨境2号仓',
      reason: '客户改仓',
      occurredAt: '2026-12-03T08:00:00.000Z',
      actor: { id: 'actor-1', displayName: '采运人员', avatarUrl: null },
    }])
    expect(detail.hasActivePackagingCost).toBe(true)
  })

  it('returns 404 for a SELF-scoped shipment outside the sales owner chain', async () => {
    const findFirst = jest.fn().mockResolvedValue(null)
    const service = new PurchaseShipmentQueryService(
      { purchaseOrderPart: { findFirst } } as unknown as PrismaService,
      {} as DictionaryLookupService,
      { resolve: jest.fn().mockResolvedValue('SELF') } as never,
    )

    await expect(service.getById('part-id', 'actor-id')).rejects.toMatchObject({
      code: 'PURCHASE_ORDER_PART_NOT_FOUND',
      status: 404,
    })
    expect(findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: {
        id: 'part-id',
        ownershipCurrent: {
          ownerSalesOrder: { is: { issuerUserId: 'actor-id' } },
        },
      },
    }))
  })
})
