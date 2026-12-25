import { InvoiceRequestService } from './invoice-request.service'

const OWNER_ID = '11111111-1111-4111-8111-111111111111'
const FINANCE_ID = '22222222-2222-4222-8222-222222222222'
const REQUEST_ID = '33333333-3333-4333-8333-333333333333'
const ORDER_ID = '44444444-4444-4444-8444-444444444444'
const OTHER_ORDER_ID = '55555555-5555-4555-8555-555555555555'

interface RowOverrides {
  readonly createdById?: string
  readonly salesOrderId?: string | null
  readonly status?: string
  readonly version?: number
}

function readRecordedMetadata(record: jest.Mock): Record<string, unknown> {
  const call = (record.mock.calls[0] as unknown) as readonly [unknown, { readonly metadata: Record<string, unknown> } | undefined] | undefined
  return call?.[1]?.metadata ?? {}
}

function readWriteData(mock: jest.Mock): Record<string, unknown> {
  const call = (mock.mock.calls[0] as unknown) as readonly [{ readonly data?: Record<string, unknown> }] | undefined
  return call?.[0]?.data ?? {}
}

function createFixture(options: {
  readonly actorUserId?: string
  readonly manager?: boolean
  readonly orderExists?: boolean
  readonly row?: RowOverrides
} = {}) {
  const row = {
    id: REQUEST_ID,
    invoiceNo: 'INV/20261225-0001',
    status: 'PENDING_REVIEW',
    version: 1,
    buyerName: '测试公司',
    createdById: OWNER_ID,
    salesOrderId: null as string | null,
    ...options.row,
  }
  const tx = {
    $queryRaw: jest.fn().mockResolvedValue([{ id: REQUEST_ID }]),
    invoiceRequest: {
      findUnique: jest.fn().mockResolvedValue(row),
      update: jest.fn().mockResolvedValue({}),
    },
    userRole: {
      findFirst: jest.fn().mockResolvedValue(options.manager === true ? { userId: options.actorUserId } : null),
    },
    salesOrder: {
      findFirst: jest.fn().mockResolvedValue(options.orderExists === false ? null : { id: ORDER_ID }),
    },
  }
  const prisma = {
    $transaction: jest.fn(async (callback: (client: typeof tx) => Promise<unknown>) => callback(tx)),
  }
  const queries = { get: jest.fn().mockResolvedValue({ id: REQUEST_ID }) }
  const audit = { record: jest.fn().mockResolvedValue(undefined) }
  const service = new InvoiceRequestService(
    prisma as never,
    queries as never,
    {} as never,
    {} as never,
    {} as never,
    audit,
    { getOrThrow: jest.fn() } as never,
  )
  return { service, tx, queries, audit }
}

describe('InvoiceRequestService.linkSalesOrder', () => {
  it('本人可关联自己出单的销售单并记录审计', async () => {
    const { service, tx, audit, queries } = createFixture()
    const context = { actorUserId: OWNER_ID, requestId: 'request-1' }

    await expect(service.linkSalesOrder(context, REQUEST_ID, {
      salesOrderId: ORDER_ID,
      expectedVersion: 1,
    })).resolves.toEqual({ id: REQUEST_ID })

    expect(tx.salesOrder.findFirst).toHaveBeenCalledWith({
      where: { id: ORDER_ID, issuerUserId: OWNER_ID },
      select: { id: true },
    })
    expect(tx.invoiceRequest.update).toHaveBeenCalledWith({
      where: { id: REQUEST_ID },
      data: { salesOrderId: ORDER_ID, version: { increment: 1 } },
    })
    expect(audit.record).toHaveBeenCalledWith(tx, expect.objectContaining({
      eventType: 'INVOICE_REQUEST_SALES_ORDER_UPDATED',
      targetId: REQUEST_ID,
    }))
    expect(readRecordedMetadata(audit.record)).toMatchObject({
      invoiceNo: 'INV/20261225-0001',
      action: 'LINK',
      previousSalesOrderId: null,
      salesOrderId: ORDER_ID,
    })
    expect(queries.get).toHaveBeenCalledWith(OWNER_ID, REQUEST_ID)
  })

  it('只能关联开票申请人本人出单的销售单，不校验金额', async () => {
    const { service, tx, audit } = createFixture({ orderExists: false })
    await expect(service.linkSalesOrder(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: OTHER_ORDER_ID, expectedVersion: 1 },
    )).rejects.toMatchObject({
      code: 'INVOICE_REQUEST_SALES_ORDER_INVALID',
      status: 422,
    })
    expect(tx.invoiceRequest.update).not.toHaveBeenCalled()
    expect(audit.record).not.toHaveBeenCalled()
  })

  it('财务保留跨提交人补关联能力，但仍只能选发票申请人的销售单', async () => {
    const { service, tx } = createFixture({ actorUserId: FINANCE_ID, manager: true })
    await expect(service.linkSalesOrder(
      { actorUserId: FINANCE_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: ORDER_ID, expectedVersion: 1 },
    )).resolves.toEqual({ id: REQUEST_ID })
    // 行级归属是 createdById，而不是财务操作人。
    expect(tx.salesOrder.findFirst).toHaveBeenCalledWith({
      where: { id: ORDER_ID, issuerUserId: OWNER_ID },
      select: { id: true },
    })
  })

  it('清空关联时无需校验销售单，并记录 UNLINK 审计', async () => {
    const { service, tx, audit } = createFixture({
      row: { salesOrderId: ORDER_ID, status: 'SETTLED' },
    })
    await service.linkSalesOrder(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: null, expectedVersion: 1 },
    )
    expect(tx.salesOrder.findFirst).not.toHaveBeenCalled()
    expect(tx.invoiceRequest.update).toHaveBeenCalledWith({
      where: { id: REQUEST_ID },
      data: { salesOrderId: null, version: { increment: 1 } },
    })
    expect(readRecordedMetadata(audit.record)).toMatchObject({
      action: 'UNLINK',
      previousSalesOrderId: ORDER_ID,
      salesOrderId: null,
    })
  })

  it('已取消的申请单不可再关联或清空', async () => {
    const { service, tx } = createFixture({ row: { status: 'CANCELLED', salesOrderId: ORDER_ID } })
    await expect(service.linkSalesOrder(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: null, expectedVersion: 1 },
    )).rejects.toMatchObject({ code: 'INVOICE_REQUEST_STATUS_NOT_ALLOWED', status: 409 })
    expect(tx.invoiceRequest.update).not.toHaveBeenCalled()
  })

  it('相同关联与版本号是幂等的，不重复写库或审计', async () => {
    const { service, tx, audit } = createFixture({ row: { salesOrderId: ORDER_ID } })
    await expect(service.linkSalesOrder(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: ORDER_ID, expectedVersion: 1 },
    )).resolves.toEqual({ id: REQUEST_ID })
    expect(tx.salesOrder.findFirst).not.toHaveBeenCalled()
    expect(tx.invoiceRequest.update).not.toHaveBeenCalled()
    expect(audit.record).not.toHaveBeenCalled()
  })

  it('版本号不匹配时返回 STATE_CHANGED', async () => {
    const { service, tx } = createFixture({ row: { version: 2 } })
    await expect(service.linkSalesOrder(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { salesOrderId: ORDER_ID, expectedVersion: 1 },
    )).rejects.toMatchObject({ code: 'INVOICE_REQUEST_STATE_CHANGED', status: 409 })
    expect(tx.invoiceRequest.update).not.toHaveBeenCalled()
  })
})

describe('InvoiceRequestService sales order link on submit and resubmit', () => {
  const validInput = {
    buyerName: '测试公司',
    buyerTaxId: '12345678',
    invoiceRemark: null,
    internalRemark: null,
    recipientName: '收件人',
    recipientPhone: '0912345678',
    recipientAddress: '测试地址',
    lines: [{ productName: '产品', quantity: 1, unitPrice: '100' }],
    totalAmount: '105',
    duplicateAcknowledged: true,
    salesOrderId: ORDER_ID,
  }

  function createWriteService(row: Record<string, unknown> | null = null, orderExists = true) {
    const tx = {
      $queryRaw: jest.fn().mockResolvedValue([{ id: REQUEST_ID }]),
      invoiceRequest: {
        findUnique: jest.fn().mockResolvedValue(row),
        findMany: jest.fn().mockResolvedValue([]),
        create: jest.fn().mockResolvedValue({ id: REQUEST_ID, invoiceNo: 'INV/20261225-0001', version: 1 }),
        update: jest.fn().mockResolvedValue({}),
      },
      invoiceRequestLine: {
        deleteMany: jest.fn().mockResolvedValue({ count: 0 }),
        createMany: jest.fn().mockResolvedValue({ count: 1 }),
      },
      invoiceRequestStatusHistory: { create: jest.fn().mockResolvedValue({}) },
      salesOrder: {
        findFirst: jest.fn().mockResolvedValue(orderExists ? { id: ORDER_ID } : null),
      },
      userRole: { findFirst: jest.fn().mockResolvedValue(null) },
    }
    const prisma = {
      $transaction: jest.fn(async (callback: (client: typeof tx) => Promise<unknown>) => callback(tx)),
    }
    const queries = { get: jest.fn().mockResolvedValue({ id: REQUEST_ID }) }
    const audit = { record: jest.fn().mockResolvedValue(undefined) }
    const numbering = {
      generateScopedInTransaction: jest.fn().mockResolvedValue({
        number: 'INV/20261225-0001',
        issuanceId: '66666666-6666-4666-8666-666666666666',
      }),
    }
    const config = { getOrThrow: jest.fn().mockReturnValue({ appOrigin: 'https://example.test' }) }
    const service = new InvoiceRequestService(
      prisma as never,
      queries as never,
      {} as never,
      {} as never,
      numbering as never,
      audit,
      config as never,
    )
    return { service, tx, audit, queries, numbering }
  }

  it('提交时校验销售单归属并持久化 salesOrderId', async () => {
    const { service, tx, audit } = createWriteService()
    await expect(service.submit(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      validInput,
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    )).resolves.toEqual({ id: REQUEST_ID })

    expect(tx.salesOrder.findFirst).toHaveBeenCalledWith({
      where: { id: ORDER_ID, issuerUserId: OWNER_ID },
      select: { id: true },
    })
    expect(tx.invoiceRequest.create).toHaveBeenCalled()
    expect(readWriteData(tx.invoiceRequest.create)).toMatchObject({
      salesOrderId: ORDER_ID,
      createdById: OWNER_ID,
    })
    expect(readRecordedMetadata(audit.record)).toMatchObject({ salesOrderId: ORDER_ID })
  })

  it('提交关联他人销售单时拒绝，且不派发单号或落库', async () => {
    const { service, tx, numbering } = createWriteService(null, false)
    await expect(service.submit(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      validInput,
      'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
    )).rejects.toMatchObject({ code: 'INVOICE_REQUEST_SALES_ORDER_INVALID', status: 422 })
    expect(tx.invoiceRequest.create).not.toHaveBeenCalled()
    expect(numbering.generateScopedInTransaction).not.toHaveBeenCalled()
  })

  it('重新提交允许修改关联销售单且仍校验申请人归属', async () => {
    const row = {
      id: REQUEST_ID,
      invoiceNo: 'INV/20261225-0001',
      status: 'RETURNED',
      version: 1,
      createdById: OWNER_ID,
      salesOrderId: null,
      buyerName: '旧抬头',
      taxAmount: '0',
      totalAmount: '0',
      invoiceRemark: null,
      documentMediaAssetId: null,
      documentUploadedAt: null,
      submittedOnBehalfByUserId: null,
    }
    const { service, tx, audit } = createWriteService(row)
    await expect(service.resubmit(
      { actorUserId: OWNER_ID, requestId: 'request-1' },
      REQUEST_ID,
      { ...validInput, expectedVersion: 1 },
    )).resolves.toEqual({ id: REQUEST_ID })

    expect(tx.salesOrder.findFirst).toHaveBeenCalledWith({
      where: { id: ORDER_ID, issuerUserId: OWNER_ID },
      select: { id: true },
    })
    expect(tx.invoiceRequest.update).toHaveBeenCalled()
    expect(readWriteData(tx.invoiceRequest.update)).toMatchObject({
      salesOrderId: ORDER_ID,
      status: 'PENDING_REVIEW',
    })
    expect(readRecordedMetadata(audit.record)).toMatchObject({ salesOrderId: ORDER_ID })
  })
})
