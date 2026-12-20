import type { PrismaService } from '../../infrastructure/database/prisma.service'
import { Prisma } from '../../generated/prisma/client'
import { buildKeywordSearch } from '../../infrastructure/search/keyword-search'
import type { DataScopeService } from '../access-control/data-scope.service'
import { SalesOrderQueryService } from './sales-order-query.service'

const PRODUCT_ID = '11111111-1111-4111-8111-111111111111'
const PRODUCT_MEDIA_ID = '22222222-2222-4222-8222-222222222222'
const SALES_ORDER_ID = '33333333-3333-4333-8333-333333333333'
const SALES_ORDER_LINE_ID = '44444444-4444-4444-8444-444444444444'
const CUSTOM_LINE_ID = '55555555-5555-4555-8555-555555555555'
const DOCUMENT_ID = '66666666-6666-4666-8666-666666666666'
const MEDIA_ASSET_ID = '77777777-7777-4777-8777-777777777777'
const ISSUER_ID = '88888888-8888-4888-8888-888888888888'

function decimal(value: string) {
  return { toFixed: jest.fn().mockReturnValue(value) }
}

function createFixture(
  media = [{ id: PRODUCT_MEDIA_ID }],
  twdSalePriceAmount: ReturnType<typeof decimal> | null = decimal('1234.50'),
  myrSalePriceAmount: ReturnType<typeof decimal> | null = decimal('168.00'),
) {
  const product = {
    count: jest.fn().mockImplementation((args: { where?: { categoryId?: unknown } }) => (
      Promise.resolve(args.where?.categoryId === null ? 1 : 5)
    )),
    groupBy: jest.fn().mockResolvedValue([
      { categoryName: '收纳包', productHeadName: '城市旅行', _count: { _all: 4 } },
      { categoryName: null, productHeadName: null, _count: { _all: 1 } },
    ]),
    findMany: jest.fn().mockResolvedValue([{
      id: PRODUCT_ID,
      productNo: 'SKU-TW-001',
      name: '城市旅行收纳包',
      category: { name: '收纳包' },
      productHead: { name: '城市旅行' },
      supplierValue: 'SUPPLIER_TW_01',
      attributes: [{ key: 'color', value: 'green' }],
      twdSalePriceAmount,
      myrSalePriceAmount,
      media,
    }]),
  }
  const productCategory = {
    findMany: jest.fn().mockResolvedValue([{
      name: '收纳包',
      _count: { products: 4 },
      productHeads: [{
        name: '城市旅行',
        _count: { products: 4 },
      }],
    }, {
      name: '空分类',
      _count: { products: 0 },
      productHeads: [],
    }]),
  }
  const service = new SalesOrderQueryService({ product, productCategory } as unknown as PrismaService)
  return { prisma: { product, productCategory }, product, productCategory, service }
}

function createListFixture() {
  const listRow = {
    id: SALES_ORDER_ID,
    orderNo: 'SO-20260823-0001',
    orderDate: new Date('2026-08-22T00:00:00.000Z'),
    issuer: { id: ISSUER_ID, displayName: 'SilnoGM', profile: null },
    currencyCode: 'TWD',
    customerName: '林测试',
    customerPhone: '0912345678',
    customerProvinceStateNameSnapshot: '台湾',
    customerCityNameSnapshot: '新北市',
    customerFullAddressSnapshot: '中国台湾台湾新北市板桥区测试路1号',
    lineSubtotalAmount: decimal('1200.00'),
    agreedTotalAmount: decimal('1200.00'),
    depositDueAmount: decimal('200.00'),
    balanceDueAmount: decimal('1000.00'),
    remark: '客户要求周末送达',
    orderStatus: 'CONFIRMED',
    fulfillmentStatus: 'PREPARING',
    paymentStatus: 'PARTIALLY_PAID',
    _count: {
      payments: 2,
      receiptRequests: 1,
      statusHistory: 3,
      amountRevisions: 1,
      purchaseOrders: 1,
    },
    version: 3,
    createdAt: new Date('2026-08-22T09:00:00.000Z'),
    updatedAt: new Date('2026-08-23T10:30:00.000Z'),
    payments: [{ amount: decimal('200.00') }],
    lines: [{
      id: SALES_ORDER_LINE_ID,
      lineType: 'CATALOG',
      productId: PRODUCT_ID,
      productNameSnapshot: '城市旅行收纳包',
      standardUnitPriceAmount: decimal('600.00'),
      quantity: 2,
      product: {
        media: [{ id: PRODUCT_MEDIA_ID }],
      },
    }, {
      id: CUSTOM_LINE_ID,
      lineType: 'CUSTOM',
      productId: null,
      productNameSnapshot: '本单临时包装服务',
      standardUnitPriceAmount: null,
      quantity: 1,
      product: null,
    }],
    documents: [{
      id: DOCUMENT_ID,
      mediaAssetId: MEDIA_ASSET_ID,
      documentType: 'ORDER_ISSUANCE_VOUCHER',
      title: '林测试-出单凭证-20260822090000',
      mediaAsset: { mediaType: 'IMAGE' },
    }],
  }
  const salesOrder = {
    count: jest.fn<Promise<number>, [{ where: unknown }]>().mockResolvedValue(1),
    findMany: jest.fn().mockResolvedValue([listRow]),
    aggregate: jest.fn()
      .mockResolvedValueOnce({
        _count: { _all: 1 },
        _sum: {
          agreedTotalAmount: decimal('1200.00'),
          depositDueAmount: decimal('200.00'),
          balanceDueAmount: decimal('1000.00'),
        },
      })
      .mockResolvedValueOnce({
        _count: { _all: 1 },
        _sum: {
          agreedTotalAmount: decimal('800.00'),
          depositDueAmount: decimal('300.00'),
          balanceDueAmount: decimal('500.00'),
        },
      }),
  }
  const salesOrderLine = {
    findMany: jest.fn()
      .mockResolvedValueOnce([{
        standardUnitPriceAmount: decimal('600.00'),
        quantity: 2,
      }])
      .mockResolvedValueOnce([{
        standardUnitPriceAmount: decimal('400.00'),
        quantity: 2,
      }]),
  }
  const salesOrderPayment = {
    aggregate: jest.fn()
      .mockResolvedValueOnce({ _sum: { amount: decimal('200.00') } })
      .mockResolvedValueOnce({ _sum: { amount: decimal('300.00') } }),
  }
  const transaction = jest.fn(async (operations: readonly Promise<unknown>[]) => (
    Promise.all(operations)
  ))
  const slhReconciliationBatchLine = {
    findMany: jest.fn().mockResolvedValue([]),
  }
  let awaitingReviewRows: unknown[] = []
  let summaryQueryCount = 0
  // 同一个 $queryRaw 同时服务「审核中覆盖」与「标准价小计」，按 SQL 形状分流。
  const queryRaw = jest.fn().mockImplementation((query: { strings?: readonly string[] }) => {
    const sql = query?.strings?.join(' ') ?? ''
    if (sql.includes('standard_unit_price_amount')) {
      summaryQueryCount += 1
      return Promise.resolve([{
        total: decimal(summaryQueryCount % 2 === 1 ? '1200.00' : '800.00'),
      }])
    }
    return Promise.resolve(awaitingReviewRows)
  })
  const service = new SalesOrderQueryService({
    salesOrder,
    salesOrderLine,
    salesOrderPayment,
    slhReconciliationBatchLine,
    $queryRaw: queryRaw,
    $transaction: transaction,
  } as unknown as PrismaService)
  return {
    listRow,
    salesOrder,
    salesOrderLine,
    salesOrderPayment,
    service,
    setAwaitingReviewRows: (rows: unknown[]) => {
      awaitingReviewRows = rows
    },
    slhReconciliationBatchLine,
    queryRaw,
    transaction,
  }
}

describe('SalesOrderQueryService list summaries', () => {
  it('returns bounded row summaries and fixed currency aggregates without per-row queries', async () => {
    const fixture = createListFixture()

    await expect(fixture.service.list({
      issuerUserId: ISSUER_ID,
      page: 1,
      pageSize: 20,
    })).resolves.toEqual({
      items: [{
        id: SALES_ORDER_ID,
        orderNo: 'SO-20260823-0001',
        orderDate: '2026-08-22',
        issuer: { id: '88888888-8888-4888-8888-888888888888', displayName: 'SilnoGM', avatarUrl: null },
        currencyCode: 'TWD',
        customerName: '林测试',
        customerPhone: '0912345678',
        customerProvinceStateName: '台湾',
        customerCityName: '新北市',
        customerFullAddress: '中国台湾台湾新北市板桥区测试路1号',
        standardSubtotalAmount: '1200.00',
        lineSubtotalAmount: '1200.00',
        agreedTotalAmount: '1200.00',
        depositDueAmount: '200.00',
        balanceDueAmount: '1000.00',
        receivedAmount: '200.00',
        outstandingAmount: '1000.00',
        remark: '客户要求周末送达',
        orderStatus: 'CONFIRMED',
        fulfillmentStatus: 'PREPARING',
        paymentStatus: 'PARTIALLY_PAID',
        completionHold: null,
        purchaseHold: null,
        activePurchaseOrderCount: 1,
        paymentRecordCount: 2,
        validPaymentRecordCount: 1,
        pendingReceiptRequestCount: 1,
        statusChangeRecordCount: 3,
        amountChangeRecordCount: 1,
        version: 3,
        lineSummary: {
          lineCount: 2,
          totalQuantity: 3,
          catalogCount: 1,
          customCount: 1,
          previews: [{
            lineId: SALES_ORDER_LINE_ID,
            productName: '城市旅行收纳包',
            mainImage: {
              id: PRODUCT_MEDIA_ID,
              contentUrl: `/api/sales-orders/${SALES_ORDER_ID}/lines/${SALES_ORDER_LINE_ID}/main-image/${PRODUCT_MEDIA_ID}/content`,
            },
          }, {
            lineId: CUSTOM_LINE_ID,
            productName: '本单临时包装服务',
            mainImage: null,
          }],
        },
        documentSummary: {
          count: 1,
          imageCount: 1,
          previews: [{
            id: DOCUMENT_ID,
            documentType: 'ORDER_ISSUANCE_VOUCHER',
            title: '林测试-出单凭证-20260822090000',
            mediaType: 'IMAGE',
            contentUrl: `/api/sales-orders/${SALES_ORDER_ID}/documents/${DOCUMENT_ID}/content`,
          }],
        },
        createdAt: '2026-08-22T09:00:00.000Z',
        updatedAt: '2026-08-23T10:30:00.000Z',
      }],
      summariesByCurrency: [{
        currencyCode: 'TWD',
        orderCount: 1,
        standardSubtotalAmount: '1200.00',
        agreedTotalAmount: '1200.00',
        depositDueAmount: '200.00',
        balanceDueAmount: '1000.00',
        receivedAmount: '200.00',
        outstandingAmount: '1000.00',
      }, {
        currencyCode: 'MYR',
        orderCount: 1,
        standardSubtotalAmount: '800.00',
        agreedTotalAmount: '800.00',
        depositDueAmount: '300.00',
        balanceDueAmount: '500.00',
        receivedAmount: '300.00',
        outstandingAmount: '500.00',
      }],
      page: 1,
      pageSize: 20,
      total: 1,
    })

    expect(fixture.transaction).toHaveBeenCalledTimes(1)
    // 当前页一次，TWD/MYR 标准价汇总各取一次订单 ID。
    expect(fixture.salesOrder.findMany).toHaveBeenCalledTimes(3)
    // 列表默认按业务编号倒序；编号唯一时不需要 ID 兜底。
    expect(fixture.salesOrder.findMany).toHaveBeenCalledWith(expect.objectContaining({
      orderBy: { orderNo: 'desc' },
      take: 20,
    }))
    // 列表「待审」与弹窗「处理中」同口径：待发群、待确认、待入账都算在途。
    const listSelect = (fixture.salesOrder.findMany.mock.calls[0] as [
      { select?: { _count?: { select?: { receiptRequests?: unknown } } } },
    ] | undefined)?.[0]?.select
    expect(listSelect?._count?.select?.receiptRequests).toEqual({
      where: {
        status: {
          in: ['PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING'],
        },
      },
    })
    expect(fixture.salesOrder.aggregate).toHaveBeenCalledTimes(2)
    expect(fixture.salesOrderLine.findMany).not.toHaveBeenCalled()
    expect(fixture.salesOrderPayment.aggregate).toHaveBeenCalledTimes(2)
    expect(fixture.salesOrder.count).toHaveBeenCalledWith({
      where: {
        currencyCode: undefined,
        fulfillmentStatus: undefined,
        issuerUserId: ISSUER_ID,
        orderDate: undefined,
        orderStatus: undefined,
        paymentStatus: undefined,
      },
    })
  })

  it('uses one wrapped OR predicate for the all-orders selection', async () => {
    const fixture = createListFixture()

    await fixture.service.list({
      view: 'all',
      statusSelection: 'ALL',
      page: 1,
      pageSize: 20,
    })

    const countArgs = fixture.salesOrder.count.mock.calls[0]?.[0] as {
      where: { AND?: Array<{ OR?: unknown[] }> }
    }
    expect(countArgs.where.AND?.[0]?.OR).toEqual([
      { orderStatus: 'CONFIRMED' },
      { orderStatus: 'PENDING_RECONCILIATION' },
      { orderStatus: 'CANCELLED' },
      { orderStatus: 'COMPLETED' },
      { orderStatus: 'TERMINATED' },
    ])
    // 单条 OR 谓词同时服务总数、当前页与汇总，不再按状态拆成多次查询。
    expect(fixture.salesOrder.count).toHaveBeenCalledTimes(1)
    const listArgs = (fixture.salesOrder.findMany.mock.calls[0] as [
      { where?: { AND?: unknown[] } },
    ] | undefined)?.[0]
    expect(Array.isArray(listArgs?.where?.AND)).toBe(true)
  })

  it('adds the reconciliation hold for pending orders with one batched reconciliation read', async () => {
    const fixture = createListFixture()
    fixture.listRow.orderStatus = 'PENDING_RECONCILIATION'
    fixture.listRow.fulfillmentStatus = 'SIGNED'
    fixture.listRow.paymentStatus = 'PAID'

    // 未被账单覆盖：等待账单对账。
    const page = await fixture.service.list({ page: 1, pageSize: 20 })
    expect(page.items[0]?.completionHold).toEqual({
      reason: 'AWAITING_RECONCILIATION_COVERAGE',
      pendingBatchCount: 0,
      unreconciledMemberCount: 0,
    })
    // 对账覆盖按当页订单一次性读取，不随行数增长。
    expect(fixture.slhReconciliationBatchLine.findMany).toHaveBeenCalledTimes(1)

    // 已被账单覆盖但尚未全部核对入账：提示对账中，订单仍停在待对账。
    const covered = createListFixture()
    covered.listRow.orderStatus = 'PENDING_RECONCILIATION'
    covered.listRow.fulfillmentStatus = 'SIGNED'
    covered.listRow.paymentStatus = 'PAID'
    covered.slhReconciliationBatchLine.findMany.mockResolvedValue([{
      fundPostedAt: null,
      batch: { completedAt: null },
      settlements: [{ salesOrderId: SALES_ORDER_ID }],
      matchedLoadingItem: { shipment: null },
    }])
    expect((await covered.service.list({ page: 1, pageSize: 20 })).items[0]?.completionHold).toEqual({
      reason: 'RECONCILIATION_IN_PROGRESS',
      pendingBatchCount: 0,
      unreconciledMemberCount: 0,
    })

    // 全部归属行已核对入账：不再显示停留原因，正常会被自动推进到已完成。
    const posted = createListFixture()
    posted.listRow.orderStatus = 'PENDING_RECONCILIATION'
    posted.listRow.fulfillmentStatus = 'SIGNED'
    posted.listRow.paymentStatus = 'PAID'
    posted.slhReconciliationBatchLine.findMany.mockResolvedValue([{
      fundPostedAt: new Date('2026-12-14T00:00:00.000Z'),
      batch: { completedAt: null },
      settlements: [{ salesOrderId: SALES_ORDER_ID }],
      matchedLoadingItem: { shipment: null },
    }])
    expect((await posted.service.list({ page: 1, pageSize: 20 })).items[0]?.completionHold).toBeNull()

    // 非待对账订单不读取对账覆盖。
    const confirmed = createListFixture()
    const confirmedPage = await confirmed.service.list({ page: 1, pageSize: 20 })
    expect(confirmedPage.items[0]?.completionHold).toBeNull()
    expect(confirmed.slhReconciliationBatchLine.findMany).not.toHaveBeenCalled()
  })

  it('moves orders whose quantity is fully preempted by pending review into their own bucket', async () => {
    const awaiting = createListFixture()
    awaiting.listRow.orderStatus = 'CONFIRMED'
    awaiting.listRow.fulfillmentStatus = 'PENDING'
    awaiting.setAwaitingReviewRows([{
      salesOrderId: SALES_ORDER_ID,
      pendingReviewOrderCount: 2,
    }])

    const awaitingPage = await awaiting.service.list({
      page: 1,
      pageSize: 20,
      purchaseHold: 'AWAITING_PURCHASE_REVIEW',
    })

    expect(awaitingPage.items[0]?.purchaseHold).toEqual({
      reason: 'AWAITING_PURCHASE_REVIEW',
      pendingReviewOrderCount: 2,
    })
    const awaitingWhere = awaiting.salesOrder.count.mock.calls[0]?.[0] as {
      where: { id?: { in?: readonly string[] } }
    }
    expect(awaitingWhere.where.id).toEqual({ in: [SALES_ORDER_ID] })
    // 分类只读取一次；另外两次是 TWD/MYR 标准价汇总。
    expect(awaiting.queryRaw).toHaveBeenCalledTimes(3)

    const purchasable = createListFixture()
    purchasable.setAwaitingReviewRows([{
      salesOrderId: SALES_ORDER_ID,
      pendingReviewOrderCount: 1,
    }])

    await purchasable.service.list({
      page: 1,
      pageSize: 20,
      purchaseHold: 'EXCLUDE_AWAITING_PURCHASE_REVIEW',
    })

    // 待采购必须排除审核中订单，两个分类互斥。
    const purchasableWhere = purchasable.salesOrder.count.mock.calls[0]?.[0] as {
      where: { id?: { notIn?: readonly string[] } }
    }
    expect(purchasableWhere.where.id).toEqual({ notIn: [SALES_ORDER_ID] })
  })

  it('omits currencies that have no orders in the filtered result', async () => {
    const fixture = createListFixture()
    fixture.salesOrder.aggregate
      .mockReset()
      .mockResolvedValueOnce({
        _count: { _all: 1 },
        _sum: {
          agreedTotalAmount: decimal('1200.00'),
          depositDueAmount: decimal('200.00'),
          balanceDueAmount: decimal('1000.00'),
        },
      })
      .mockResolvedValueOnce({
        _count: { _all: 0 },
        _sum: {
          agreedTotalAmount: null,
          depositDueAmount: null,
          balanceDueAmount: null,
        },
      })
    fixture.salesOrderPayment.aggregate
      .mockReset()
      .mockResolvedValueOnce({ _sum: { amount: decimal('200.00') } })
      .mockResolvedValueOnce({ _sum: { amount: null } })

    const result = await fixture.service.list({ currencyCode: 'TWD' })

    expect(result.summariesByCurrency).toEqual([{
      currencyCode: 'TWD',
      orderCount: 1,
      standardSubtotalAmount: '1200.00',
      agreedTotalAmount: '1200.00',
      depositDueAmount: '200.00',
      balanceDueAmount: '1000.00',
      receivedAmount: '200.00',
      outstandingAmount: '1000.00',
    }])
  })

  it('returns every product line preview so the client can fold additional images', async () => {
    const fixture = createListFixture()
    const additionalLines = [1, 2, 3].map(index => ({
      id: `99999999-9999-4999-8999-99999999999${index}`,
      lineType: 'CATALOG',
      productId: `aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa${index}`,
      productNameSnapshot: `追加产品 ${index}`,
      standardUnitPriceAmount: decimal(`${index}.00`),
      quantity: index,
      product: {
        media: [{ id: `bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb${index}` }],
      },
    }))
    fixture.salesOrder.findMany.mockResolvedValueOnce([{
      ...fixture.listRow,
      lines: [...fixture.listRow.lines, ...additionalLines],
    }])

    const result = await fixture.service.list({ page: 1, pageSize: 20 })

    expect(result.items[0]?.lineSummary.previews).toHaveLength(5)
    expect(result.items[0]?.lineSummary.previews.filter(
      preview => preview.mainImage !== null,
    )).toHaveLength(4)
    expect(result.items[0]?.lineSummary.previews.at(-1)).toMatchObject({
      lineId: additionalLines[2]?.id,
      productName: '追加产品 3',
    })
  })
})

describe('SalesOrderQueryService issuer options', () => {
  it('reads active and disabled users directly from the user database', async () => {
    const users = [{
      id: ISSUER_ID,
      displayName: 'SilnoGM',
      status: 'ACTIVE',
    }, {
      id: '99999999-9999-4999-8999-999999999999',
      displayName: '历史出单人',
      status: 'DISABLED',
    }]
    const user = { findMany: jest.fn().mockResolvedValue(users) }
    const service = new SalesOrderQueryService({ user } as unknown as PrismaService)

    await expect(service.issuerOptions()).resolves.toEqual({ items: users })
    expect(user.findMany).toHaveBeenCalledWith({
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
  })
})

describe('SalesOrderQueryService status counts', () => {
  function createStatusCountsFixture() {
    const salesOrder = {
      count: jest.fn(),
      groupBy: jest.fn(),
    }
    const queryRaw = jest.fn().mockResolvedValue([])
    const transaction = jest.fn(async (
      operation: (client: { salesOrder: typeof salesOrder, $queryRaw: typeof queryRaw }) => Promise<unknown>,
      options?: { isolationLevel?: string },
    ) => {
      void options
      return operation({ salesOrder, $queryRaw: queryRaw })
    })
    const service = new SalesOrderQueryService({
      salesOrder,
      $queryRaw: queryRaw,
      $transaction: transaction,
    } as unknown as PrismaService)
    return { salesOrder, queryRaw, service, transaction }
  }

  it('counts only formal order statuses for the all view and fills missing groups with zero', async () => {
    const fixture = createStatusCountsFixture()
    fixture.salesOrder.groupBy.mockResolvedValueOnce([{
      orderStatus: 'CONFIRMED',
      _count: { _all: 7 },
    }, {
      orderStatus: 'COMPLETED',
      _count: { _all: 2 },
    }])

    await expect(fixture.service.statusCounts({
      view: 'all',
      keyword: '  客户甲  ',
      currencyCode: 'TWD',
      issuerUserId: ISSUER_ID,
      paymentStatus: 'PAID',
      orderDateFrom: '2026-08-01',
      orderDateTo: '2026-08-31',
    })).resolves.toEqual({
      view: 'all',
      items: [
        { value: 'ALL', count: 9 },
        { value: 'CONFIRMED', count: 7 },
        { value: 'PENDING_RECONCILIATION', count: 0 },
        { value: 'CANCELLED', count: 0 },
        { value: 'COMPLETED', count: 2 },
        { value: 'TERMINATED', count: 0 },
      ],
    })

    expect(fixture.salesOrder.groupBy).toHaveBeenCalledWith({
      by: ['orderStatus'],
      where: {
        AND: [
          expect.objectContaining({
            currencyCode: 'TWD',
            issuerUserId: ISSUER_ID,
            paymentStatus: 'PAID',
            orderDate: {
              gte: new Date('2026-08-01T00:00:00.000Z'),
              lte: new Date('2026-08-31T00:00:00.000Z'),
            },
            OR: buildKeywordSearch('客户甲').variants.flatMap(variant => [
              { orderNo: { contains: variant, mode: 'insensitive' } },
              { customerName: { contains: variant, mode: 'insensitive' } },
              { customerPhone: { contains: variant } },
            ]),
          }),
          {
            orderStatus: {
              in: ['CONFIRMED', 'PENDING_RECONCILIATION', 'CANCELLED', 'COMPLETED', 'TERMINATED'],
            },
          },
        ],
      },
      _count: { _all: true },
    })
  })

  it('counts overlapping pending categories and uses a repeatable-read snapshot for unique ALL', async () => {
    const fixture = createStatusCountsFixture()
    fixture.salesOrder.groupBy
      .mockResolvedValueOnce([
        { fulfillmentStatus: 'PENDING', _count: { _all: 4 } },
        { fulfillmentStatus: 'PREPARING', _count: { _all: 3 } },
        { fulfillmentStatus: 'SEA_TRANSIT', _count: { _all: 2 } },
      ])
      .mockResolvedValueOnce([
        { paymentStatus: 'UNPAID', _count: { _all: 5 } },
        { paymentStatus: 'PARTIALLY_PAID', _count: { _all: 1 } },
      ])
    fixture.salesOrder.count.mockResolvedValueOnce(11)

    await expect(fixture.service.statusCounts({ view: 'pending' })).resolves.toEqual({
      view: 'pending',
      items: [
        { value: 'ALL', count: 11 },
        { value: 'PENDING', count: 4 },
        { value: 'AWAITING_PURCHASE_REVIEW', count: 0 },
        { value: 'PREPARING', count: 3 },
        { value: 'LAND_TRANSIT', count: 0 },
        { value: 'WAREHOUSE_ARRIVED', count: 0 },
        { value: 'SEA_TRANSIT', count: 2 },
        { value: 'WAITING_PAYMENT', count: 6 },
      ],
    })

    const pendingBaseWhere = {
      AND: [
        expect.objectContaining({
          currencyCode: undefined,
          issuerUserId: undefined,
          orderDate: undefined,
          paymentStatus: undefined,
        }),
        { orderStatus: 'CONFIRMED' },
      ],
    }
    expect(fixture.salesOrder.groupBy).toHaveBeenNthCalledWith(1, {
      by: ['fulfillmentStatus'],
      where: pendingBaseWhere,
      _count: { _all: true },
    })
    expect(fixture.salesOrder.groupBy).toHaveBeenNthCalledWith(2, {
      by: ['paymentStatus'],
      where: pendingBaseWhere,
      _count: { _all: true },
    })
    expect(fixture.salesOrder.count).toHaveBeenCalledWith({
      where: {
        AND: [
          pendingBaseWhere,
          { OR: [
            { fulfillmentStatus: { in: [
              'PENDING',
              'PREPARING',
              'LAND_TRANSIT',
              'WAREHOUSE_ARRIVED',
              'SEA_TRANSIT',
            ] } },
            { paymentStatus: { in: ['UNPAID', 'PARTIALLY_PAID'] } },
          ] },
        ],
      },
    })
    expect(fixture.transaction).toHaveBeenCalledWith(
      expect.any(Function),
      { isolationLevel: 'RepeatableRead' },
    )
  })

  it('moves awaiting-review orders out of the pending count into their own bucket', async () => {
    const fixture = createStatusCountsFixture()
    fixture.salesOrder.groupBy
      .mockResolvedValueOnce([
        { fulfillmentStatus: 'PENDING', _count: { _all: 4 } },
        { fulfillmentStatus: 'PREPARING', _count: { _all: 3 } },
      ])
      .mockResolvedValueOnce([{ paymentStatus: 'UNPAID', _count: { _all: 2 } }])
    fixture.queryRaw.mockResolvedValue([{
      salesOrderId: SALES_ORDER_ID,
      pendingReviewOrderCount: 1,
    }])
    fixture.salesOrder.count
      .mockResolvedValueOnce(9)
      .mockResolvedValueOnce(3)

    const counts = await fixture.service.statusCounts({ view: 'pending' })
    const countByValue = new Map(counts.items.map(item => [item.value, item.count]))

    expect(countByValue.get('PENDING')).toBe(1)
    expect(countByValue.get('AWAITING_PURCHASE_REVIEW')).toBe(3)
    // 分类计数必须和列表共用同一份覆盖判定，避免角标与列表条数漂移。
    expect(fixture.salesOrder.count).toHaveBeenNthCalledWith(2, {
      where: {
        AND: [
          expect.any(Object),
          { fulfillmentStatus: 'PENDING', id: { in: [SALES_ORDER_ID] } },
        ],
      },
    })
  })
})

describe('SalesOrderQueryService product options', () => {
  it('filters active products without using order currency as product eligibility', async () => {
    const fixture = createFixture()

    await expect(fixture.service.productOptions({
      currencyCode: 'TWD',
      keyword: ' 旅行 ',
      supplierValue: 'SUPPLIER_TW_01',
      page: 2,
      pageSize: 2,
    })).resolves.toEqual({
      items: [{
        id: PRODUCT_ID,
        productNo: 'SKU-TW-001',
        name: '城市旅行收纳包',
        categoryName: '收纳包',
        productHeadName: '城市旅行',
        supplierValue: 'SUPPLIER_TW_01',
        attributes: [{ key: 'color', value: 'green' }],
        standardUnitPriceAmount: '1234.50',
        currencyCode: 'TWD',
        mainImage: {
          id: PRODUCT_MEDIA_ID,
          contentUrl: `/api/sales-orders/product-options/${PRODUCT_ID}/main-image/${PRODUCT_MEDIA_ID}/content?currencyCode=TWD`,
        },
      }],
      categories: [
        { name: '收纳包', count: 4, productHeads: [{ name: '城市旅行', count: 4 }] },
        { name: '空分类', count: 0, productHeads: [] },
      ],
      unclassifiedCount: 1,
      page: 2,
      pageSize: 2,
      total: 5,
    })

    const expectedWhere = {
      status: 'ACTIVE',
      supplierValue: 'SUPPLIER_TW_01',
      OR: buildKeywordSearch('旅行').variants.flatMap(variant => [
        { productNo: { contains: variant, mode: 'insensitive' } },
        { name: { contains: variant, mode: 'insensitive' } },
      ]),
    }
    expect(fixture.product.count).toHaveBeenCalledWith({ where: expectedWhere })
    expect(fixture.productCategory.findMany).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { supplierValue: 'SUPPLIER_TW_01' },
        orderBy: [
          { sortOrder: 'asc' },
          { name: 'asc' },
          { id: 'asc' },
        ],
      }),
    )
    expect(fixture.product.findMany).toHaveBeenCalledWith({
      where: expectedWhere,
      orderBy: [
        { category: { sortOrder: 'asc' } },
        { category: { name: 'asc' } },
        { productHead: { sortOrder: 'asc' } },
        { productHead: { name: 'asc' } },
        { sortOrder: 'asc' },
        { name: 'asc' },
        { id: 'asc' },
      ],
      skip: 2,
      take: 2,
      select: {
        id: true,
        productNo: true,
        name: true,
        category: { select: { name: true } },
        productHead: { select: { name: true } },
        supplierValue: true,
        attributes: true,
        twdSalePriceAmount: true,
        myrSalePriceAmount: true,
        media: {
          where: {
            kind: 'IMAGE',
            isPrimary: true,
            detachedAt: null,
            mediaAsset: { is: { status: 'READY' } },
          },
          orderBy: [{ sortOrder: 'asc' }, { id: 'asc' }],
          take: 2,
          select: { id: true },
        },
      },
    })
  })

  it('returns an active product when the current order currency has no standard price', async () => {
    const fixture = createFixture([], null)

    await expect(fixture.service.productOptions({
      currencyCode: 'TWD',
      supplierValue: 'SUPPLIER_TW_01',
    })).resolves.toEqual({
      items: [{
        id: PRODUCT_ID,
        productNo: 'SKU-TW-001',
        name: '城市旅行收纳包',
        categoryName: '收纳包',
        productHeadName: '城市旅行',
        supplierValue: 'SUPPLIER_TW_01',
        attributes: [{ key: 'color', value: 'green' }],
        standardUnitPriceAmount: null,
        currencyCode: 'TWD',
        mainImage: null,
      }],
      categories: [
        { name: '收纳包', count: 4, productHeads: [{ name: '城市旅行', count: 4 }] },
        { name: '空分类', count: 0, productHeads: [] },
      ],
      unclassifiedCount: 1,
      page: 1,
      pageSize: 20,
      total: 5,
    })

    expect(fixture.product.count).toHaveBeenCalledWith({
      where: { status: 'ACTIVE', supplierValue: 'SUPPLIER_TW_01' },
    })
  })

  it('fails closed when persisted state exposes more than one qualified main image', async () => {
    const fixture = createFixture([
      { id: PRODUCT_MEDIA_ID },
      { id: '33333333-3333-4333-8333-333333333333' },
    ])

    await expect(fixture.service.productOptions({
      currencyCode: 'MYR',
      supplierValue: 'SUPPLIER_TW_01',
    })).rejects.toMatchObject({
      code: 'SALES_ORDER_STATE_CHANGED',
    })
  })

  it('returns 404 for a SELF-scoped order owned by another issuer', async () => {
    const findFirst = jest.fn().mockResolvedValue(null)
    const service = new SalesOrderQueryService(
      { salesOrder: { findFirst } } as unknown as PrismaService,
      { resolve: jest.fn().mockResolvedValue('SELF') } as never,
    )

    await expect(service.getById(SALES_ORDER_ID, ISSUER_ID)).rejects.toMatchObject({
      code: 'SALES_ORDER_NOT_FOUND',
      status: 404,
    })
    expect(findFirst).toHaveBeenCalledWith(expect.objectContaining({
      where: { id: SALES_ORDER_ID, issuerUserId: ISSUER_ID },
    }))
  })
})

interface CalendarQueryWhere {
  readonly currencyCode: string
  readonly orderStatus: { readonly in: readonly string[] }
  readonly orderDate: { readonly gte: Date, readonly lt: Date }
  readonly issuerUserId?: string
}

interface CalendarGroupQuery {
  readonly where: CalendarQueryWhere
}

interface CalendarAggregateQuery {
  readonly where: CalendarQueryWhere
}

interface CalendarGroupRow {
  readonly orderDate: Date
  readonly _sum: { readonly agreedTotalAmount: Prisma.Decimal | null }
  readonly _count?: { readonly _all: number }
}

interface CalendarFixtureOptions {
  readonly month?: string
  readonly currentGroups?: readonly CalendarGroupRow[]
  readonly previousGroups?: readonly CalendarGroupRow[]
  readonly lastYearAmount?: string
}

function createCalendarFixture(
  scope: 'ALL' | 'SELF' = 'ALL',
  options: CalendarFixtureOptions = {},
) {
  const month = options.month ?? '2026-11'
  const [year, monthNumber] = month.split('-').map(Number)
  const previousStart = new Date(Date.UTC(year, monthNumber - 2, 1))
  const currentGroups = options.currentGroups ?? [
    {
      orderDate: new Date('2026-11-03T00:00:00.000Z'),
      _sum: { agreedTotalAmount: new Prisma.Decimal('6000.00') },
      _count: { _all: 2 },
    },
    {
      orderDate: new Date('2026-11-11T00:00:00.000Z'),
      _sum: { agreedTotalAmount: new Prisma.Decimal('21000.00') },
      _count: { _all: 3 },
    },
  ]
  const previousGroups = options.previousGroups ?? [
    {
      orderDate: new Date('2026-10-05T00:00:00.000Z'),
      _sum: { agreedTotalAmount: new Prisma.Decimal('30000.00') },
    },
  ]
  const groupBy = jest.fn<Promise<readonly CalendarGroupRow[]>, [CalendarGroupQuery]>()
    .mockImplementation(args => (
      Promise.resolve(
        args.where.orderDate.gte.getTime() === previousStart.getTime()
          ? previousGroups
          : currentGroups,
      )
    ))
  const aggregate = jest.fn<Promise<{ _sum: { agreedTotalAmount: Prisma.Decimal | null } }>, [CalendarAggregateQuery]>()
    .mockResolvedValue({
      _sum: { agreedTotalAmount: new Prisma.Decimal(options.lastYearAmount ?? '18000.00') },
    })
  const salesOrder = {
    groupBy,
    aggregate,
    findMany: jest.fn().mockResolvedValue([{
      id: SALES_ORDER_ID,
      orderNo: 'SO-20261129-0001',
      customerName: '张伟民',
      issuer: {
        displayName: '李广达',
        profile: { avatarUrl: 'https://dms.example.com/api/profile/avatars/11111111-1111-4111-8111-111111111111/content' },
      },
      createdAt: new Date('2026-11-29T01:15:00.000Z'),
      agreedTotalAmount: new Prisma.Decimal('5800.00'),
    }]),
  }
  const dataScope = {
    resolve: jest.fn().mockResolvedValue(scope),
  }
  const service = new SalesOrderQueryService(
    { salesOrder } as unknown as PrismaService,
    dataScope as unknown as DataScopeService,
  )
  return { service, salesOrder, dataScope }
}

describe('SalesOrderQueryService calendar', () => {
  const testNow = new Date('2026-12-14T04:00:00.000Z')

  it('aggregates TWD valid orders by Shanghai business date', async () => {
    const { service, salesOrder, dataScope } = createCalendarFixture()

    const result = await service.calendar({ month: '2026-11' }, 'actor-1', testNow)

    expect(result).toMatchObject({
      month: '2026-11',
      currencyCode: 'TWD',
      summary: {
        orderCount: 5,
        salesAmount: '27000.00',
        averageOrderValue: '5400.00',
        salesAmountYearOverYearPercent: '50.00',
        salesAmountMonthOverMonthPercent: '-10.00',
        salesAmountPreviousMonthSamePeriodPercent: '-10.00',
      },
      days: [
        { date: '2026-11-03', orderCount: 2, salesAmount: '6000.00' },
        { date: '2026-11-11', orderCount: 3, salesAmount: '21000.00' },
      ],
      selectedDate: null,
      todayComparison: null,
      orders: [],
    })
    // 已结束月份覆盖整月；基期为 0 的日子不提供比率。
    expect(result.dayComparisons).toHaveLength(30)
    expect(result.dayComparisons[0]).toEqual({
      date: '2026-11-01',
      previousDayDate: '2026-10-31',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-10-01',
      salesAmountPreviousMonthSameDayPercent: null,
    })
    expect(result.dayComparisons[3]).toEqual({
      date: '2026-11-04',
      previousDayDate: '2026-11-03',
      salesAmountDayOverDayPercent: '-100.00',
      previousMonthSameDayDate: '2026-10-04',
      salesAmountPreviousMonthSameDayPercent: null,
    })
    expect(result.dayComparisons[4]).toEqual({
      date: '2026-11-05',
      previousDayDate: '2026-11-04',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-10-05',
      salesAmountPreviousMonthSameDayPercent: '-100.00',
    })
    expect(dataScope.resolve).toHaveBeenCalledWith('actor-1')
    expect(salesOrder.findMany).not.toHaveBeenCalled()
    const groupCall = salesOrder.groupBy.mock.calls[0] as [{
      where: {
        currencyCode: string
        orderStatus: { in: string[] }
        orderDate: { gte: Date, lt: Date }
        issuerUserId?: string
      }
    }]
    const groupWhere = groupCall[0].where
    expect(groupWhere.currencyCode).toBe('TWD')
    expect(groupWhere.orderStatus.in).toEqual([
      'CONFIRMED',
      'PENDING_RECONCILIATION',
      'COMPLETED',
    ])
    expect(groupWhere.orderDate).toEqual({
      gte: new Date('2026-11-01T00:00:00.000Z'),
      lt: new Date('2026-12-01T00:00:00.000Z'),
    })
    expect(groupWhere.issuerUserId).toBeUndefined()
  })

  it('compares the current month against full previous month, last-year month and previous-month same period', async () => {
    const { service, salesOrder } = createCalendarFixture('ALL', {
      month: '2026-12',
      currentGroups: [
        {
          orderDate: new Date('2026-12-01T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('100000.00') },
          _count: { _all: 10 },
        },
        {
          orderDate: new Date('2026-12-14T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('50000.00') },
          _count: { _all: 5 },
        },
      ],
      previousGroups: [
        {
          orderDate: new Date('2026-11-01T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('120000.00') },
        },
        {
          orderDate: new Date('2026-11-14T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('80000.00') },
        },
        {
          orderDate: new Date('2026-11-20T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('100000.00') },
        },
      ],
      lastYearAmount: '120000.00',
    })

    const result = await service.calendar({ month: '2026-12' }, 'actor-1', testNow)

    // 同比对去年同月整月（120000），环比对上月整月（300000），「较上月同期」只算到 14 日（200000）。
    expect(result.summary.salesAmountYearOverYearPercent).toBe('25.00')
    expect(result.summary.salesAmountMonthOverMonthPercent).toBe('-50.00')
    expect(result.summary.salesAmountPreviousMonthSamePeriodPercent).toBe('-25.00')
    expect(result.todayComparison).toEqual({
      date: '2026-12-14',
      previousMonthDate: '2026-11-14',
      salesAmountMonthOverMonthPercent: '-37.50',
    })
    // 当前月只覆盖到业务今天，未来日期不生成对比条目。
    expect(result.dayComparisons).toHaveLength(14)
    expect(result.dayComparisons[0]).toEqual({
      date: '2026-12-01',
      previousDayDate: '2026-11-30',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-11-01',
      salesAmountPreviousMonthSameDayPercent: '-16.67',
    })
    expect(result.dayComparisons[1]).toEqual({
      date: '2026-12-02',
      previousDayDate: '2026-12-01',
      salesAmountDayOverDayPercent: '-100.00',
      previousMonthSameDayDate: '2026-11-02',
      salesAmountPreviousMonthSameDayPercent: null,
    })
    expect(result.dayComparisons[13]).toEqual({
      date: '2026-12-14',
      previousDayDate: '2026-12-13',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-11-14',
      salesAmountPreviousMonthSameDayPercent: '-37.50',
    })

    const groupCalls = salesOrder.groupBy.mock.calls
    expect(groupCalls[0][0].where.orderDate).toEqual({
      gte: new Date('2026-12-01T00:00:00.000Z'),
      lt: new Date('2027-01-01T00:00:00.000Z'),
    })
    // 上月整月读取：环比用整月，较上月同期在求和时按业务今天截断。
    expect(groupCalls[1][0].where.orderDate).toEqual({
      gte: new Date('2026-11-01T00:00:00.000Z'),
      lt: new Date('2026-12-01T00:00:00.000Z'),
    })
    // 同比固定读取去年同月整月，不再按今天截断。
    const aggregateCall = salesOrder.aggregate.mock.calls[0]
    expect(aggregateCall[0].where.orderDate).toEqual({
      gte: new Date('2025-12-01T00:00:00.000Z'),
      lt: new Date('2026-01-01T00:00:00.000Z'),
    })
  })

  it('returns null comparison percentages when the comparison bases are zero', async () => {
    const { service } = createCalendarFixture('ALL', {
      month: '2026-12',
      currentGroups: [{
        orderDate: new Date('2026-12-01T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('10000.00') },
        _count: { _all: 1 },
      }],
      previousGroups: [],
      lastYearAmount: '0.00',
    })

    const result = await service.calendar({ month: '2026-12' }, 'actor-1', testNow)

    expect(result.summary.salesAmountYearOverYearPercent).toBeNull()
    expect(result.summary.salesAmountMonthOverMonthPercent).toBeNull()
    expect(result.summary.salesAmountPreviousMonthSamePeriodPercent).toBeNull()
    expect(result.todayComparison).toEqual({
      date: '2026-12-14',
      previousMonthDate: '2026-11-14',
      salesAmountMonthOverMonthPercent: null,
    })
    // 基期为 0 时两列都不提供比率。
    expect(result.dayComparisons).toHaveLength(14)
    expect(result.dayComparisons[0]).toEqual({
      date: '2026-12-01',
      previousDayDate: '2026-11-30',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-11-01',
      salesAmountPreviousMonthSameDayPercent: null,
    })
  })

  it('skips comparison queries for a future month', async () => {
    const { service, salesOrder } = createCalendarFixture('ALL', {
      month: '2027-01',
      currentGroups: [],
    })

    const result = await service.calendar({ month: '2027-01' }, 'actor-1', testNow)

    expect(result.summary.salesAmountYearOverYearPercent).toBeNull()
    expect(result.summary.salesAmountMonthOverMonthPercent).toBeNull()
    expect(result.summary.salesAmountPreviousMonthSamePeriodPercent).toBeNull()
    expect(result.todayComparison).toBeNull()
    expect(result.dayComparisons).toEqual([])
    expect(salesOrder.groupBy).toHaveBeenCalledTimes(1)
    expect(salesOrder.aggregate).not.toHaveBeenCalled()
  })

  it('returns null today comparison when the previous month lacks the same day', async () => {
    const { service, salesOrder } = createCalendarFixture('ALL', {
      month: '2026-03',
      currentGroups: [{
        orderDate: new Date('2026-03-31T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('5000.00') },
        _count: { _all: 1 },
      }],
      previousGroups: [{
        orderDate: new Date('2026-02-28T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('9000.00') },
      }],
      lastYearAmount: '9000.00',
    })

    const result = await service.calendar(
      { month: '2026-03' },
      'actor-1',
      new Date('2026-03-31T04:00:00.000Z'),
    )

    expect(result.todayComparison).toEqual({
      date: '2026-03-31',
      previousMonthDate: null,
      salesAmountMonthOverMonthPercent: null,
    })
    expect(result.dayComparisons).toHaveLength(31)
    expect(result.dayComparisons[0]).toEqual({
      date: '2026-03-01',
      previousDayDate: '2026-02-28',
      salesAmountDayOverDayPercent: '-100.00',
      previousMonthSameDayDate: '2026-02-01',
      salesAmountPreviousMonthSameDayPercent: null,
    })
    // 上月没有 31 日：只保留前一日对比。
    expect(result.dayComparisons[30]).toEqual({
      date: '2026-03-31',
      previousDayDate: '2026-03-30',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: null,
      salesAmountPreviousMonthSameDayPercent: null,
    })
    const groupCalls = salesOrder.groupBy.mock.calls
    expect(groupCalls[1][0].where.orderDate).toEqual({
      gte: new Date('2026-02-01T00:00:00.000Z'),
      lt: new Date('2026-03-01T00:00:00.000Z'),
    })
  })

  it('uses the last day of the previous month as the previous day for the 1st', async () => {
    const { service } = createCalendarFixture('ALL', {
      month: '2026-11',
      currentGroups: [{
        orderDate: new Date('2026-11-01T00:00:00.000Z'),
        _sum: { agreedTotalAmount: new Prisma.Decimal('10000.00') },
        _count: { _all: 1 },
      }],
      previousGroups: [
        {
          orderDate: new Date('2026-10-31T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('5000.00') },
        },
        {
          orderDate: new Date('2026-10-01T00:00:00.000Z'),
          _sum: { agreedTotalAmount: new Prisma.Decimal('2500.00') },
        },
      ],
    })

    const result = await service.calendar({ month: '2026-11' }, 'actor-1', testNow)

    expect(result.dayComparisons[0]).toEqual({
      date: '2026-11-01',
      previousDayDate: '2026-10-31',
      salesAmountDayOverDayPercent: '100.00',
      previousMonthSameDayDate: '2026-10-01',
      salesAmountPreviousMonthSameDayPercent: '300.00',
    })
  })

  it('resolves comparison ranges across the year boundary', async () => {
    const { service, salesOrder } = createCalendarFixture('ALL', {
      month: '2026-01',
      currentGroups: [],
    })

    await service.calendar({ month: '2026-01' }, 'actor-1', new Date('2026-02-14T04:00:00.000Z'))

    const groupCalls = salesOrder.groupBy.mock.calls
    expect(groupCalls[1][0].where.orderDate).toEqual({
      gte: new Date('2025-12-01T00:00:00.000Z'),
      lt: new Date('2026-01-01T00:00:00.000Z'),
    })
    const aggregateCall = salesOrder.aggregate.mock.calls[0]
    expect(aggregateCall[0].where.orderDate).toEqual({
      gte: new Date('2025-01-01T00:00:00.000Z'),
      lt: new Date('2025-02-01T00:00:00.000Z'),
    })
  })

  it('adds the actor filter to calendar and comparison queries when data scope is SELF', async () => {
    const { service, salesOrder } = createCalendarFixture('SELF')

    await service.calendar({ month: '2026-11' }, 'actor-1', testNow)

    const groupCalls = salesOrder.groupBy.mock.calls as Array<[
      { where: { issuerUserId?: string } },
    ]>
    expect(groupCalls).toHaveLength(2)
    expect(groupCalls.every(([call]) => call.where.issuerUserId === 'actor-1')).toBe(true)
    const aggregateCall = salesOrder.aggregate.mock.calls[0] as [
      { where: { issuerUserId?: string } },
    ]
    expect(aggregateCall[0].where.issuerUserId).toBe('actor-1')
  })

  it('returns selected-day details in descending creation order', async () => {
    const { service, salesOrder } = createCalendarFixture()

    const result = await service.calendar({ month: '2026-11', date: '2026-11-29' }, 'actor-1', testNow)

    expect(result.selectedDate).toBe('2026-11-29')
    expect(result.orders).toEqual([{
      id: SALES_ORDER_ID,
      orderNo: 'SO-20261129-0001',
      issuerName: '李广达',
      issuerAvatarUrl: 'https://dms.example.com/api/profile/avatars/11111111-1111-4111-8111-111111111111/content',
      customerName: '张伟民',
      occurredAt: '2026-11-29T01:15:00.000Z',
      amount: '5800.00',
    }])
    const detailCall = salesOrder.findMany.mock.calls[0] as [{
      where: { orderDate: Date }
      orderBy: Array<{ createdAt?: string, orderNo?: string }>
      select: { issuer: { select: { displayName: boolean, profile: { select: { avatarUrl: boolean } } } } }
    }]
    expect(detailCall[0].where.orderDate).toEqual(new Date('2026-11-29T00:00:00.000Z'))
    expect(detailCall[0].orderBy).toEqual([{ createdAt: 'desc' }, { orderNo: 'desc' }])
    expect(detailCall[0].select.issuer).toEqual({
      select: { displayName: true, profile: { select: { avatarUrl: true } } },
    })
  })

  it('uses the Shanghai business date for the today comparison at the month boundary', async () => {
    const { service, salesOrder } = createCalendarFixture('ALL', {
      month: '2027-01',
      currentGroups: [],
    })

    const result = await service.calendar(
      { month: '2027-01' },
      'actor-1',
      new Date('2026-12-31T16:30:00.000Z'),
    )

    expect(result.todayComparison).toEqual({
      date: '2027-01-01',
      previousMonthDate: '2026-12-01',
      salesAmountMonthOverMonthPercent: null,
    })
    expect(result.dayComparisons).toEqual([{
      date: '2027-01-01',
      previousDayDate: '2026-12-31',
      salesAmountDayOverDayPercent: null,
      previousMonthSameDayDate: '2026-12-01',
      salesAmountPreviousMonthSameDayPercent: null,
    }])
    const groupCalls = salesOrder.groupBy.mock.calls
    expect(groupCalls[1][0].where.orderDate).toEqual({
      gte: new Date('2026-12-01T00:00:00.000Z'),
      lt: new Date('2027-01-01T00:00:00.000Z'),
    })
  })

  it('rejects a date outside the requested month', async () => {
    const { service } = createCalendarFixture()

    await expect(service.calendar({ month: '2026-11', date: '2026-12-01' })).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      status: 422,
    })
  })

  it('rejects an invalid month', async () => {
    const { service } = createCalendarFixture()

    await expect(service.calendar({ month: '2026-13' })).rejects.toMatchObject({
      code: 'VALIDATION_FAILED',
      status: 422,
    })
  })
})
