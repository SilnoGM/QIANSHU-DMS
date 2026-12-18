import type { Prisma } from '../../generated/prisma/client'
import type { AuditService } from '../audit/audit.service'
import type { SystemNotificationService } from '../notifications/system-notification.service'
import {
  SalesOrderAutomaticStateService,
} from './sales-order-automatic-state.service'

const ACTOR_ID = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
const SALES_ORDER_ID = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'

const POSTED_AT = new Date('2026-12-14T00:00:00.000Z')
const BATCH_COMPLETED_AT = new Date('2026-12-14T01:00:00.000Z')

/**
 * 对账成员行的读取替身：完成判定依赖「有效结算归属 / 当前货件归属」与
 * 「提前入账标记 / 批次完成时间」。默认造一条已结算给本订单但尚未入账的成员行。
 */
function memberRow(overrides: {
  readonly settledOrderIds?: readonly string[]
  readonly ownerSalesOrderId?: string | null
  readonly fundPostedAt?: Date | null
  readonly batchCompletedAt?: Date | null
} = {}) {
  const settledOrderIds = overrides.settledOrderIds ?? [SALES_ORDER_ID]
  const ownerSalesOrderId = overrides.ownerSalesOrderId === undefined ? null : overrides.ownerSalesOrderId
  return {
    fundPostedAt: overrides.fundPostedAt ?? null,
    batch: { completedAt: overrides.batchCompletedAt ?? null },
    settlements: settledOrderIds.map(salesOrderId => ({ salesOrderId })),
    matchedLoadingItem: {
      shipment: ownerSalesOrderId === null
        ? null
        : {
            ownershipCurrent: {
              ownerType: 'SALES_ORDER',
              ownerSalesOrderId,
              state: 'ACTIVE',
            },
          },
    },
  }
}

function setup(overrides: {
  readonly fulfillmentStatus?: 'SEA_TRANSIT' | 'SIGNED'
  readonly orderStatus?: 'CONFIRMED' | 'PENDING_RECONCILIATION' | 'COMPLETED' | 'CANCELLED'
  readonly paymentStatus?: 'PARTIALLY_PAID' | 'PAID'
  readonly memberRows?: readonly ReturnType<typeof memberRow>[]
  readonly notifications?: { publish: jest.Mock }
} = {}) {
  const transaction = {
    salesOrder: {
      findUnique: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({
        agreedTotalAmount: { toFixed: () => '1,000.00' },
        currencyCode: 'CNY',
        customerName: '张三',
        customerPhone: '0912345678',
        fulfillmentStatus: overrides.fulfillmentStatus ?? 'SIGNED',
        issuerUserId: ACTOR_ID,
        orderNo: 'SO/20261013-0001',
        orderStatus: overrides.orderStatus ?? 'CONFIRMED',
        paymentStatus: overrides.paymentStatus ?? 'PAID',
      }),
      update: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    salesOrderStatusHistory: {
      create: jest.fn<Promise<unknown>, [unknown]>().mockResolvedValue({}),
    },
    slhReconciliationBatchLine: {
      findMany: jest.fn<Promise<unknown>, [unknown]>()
        .mockResolvedValue(overrides.memberRows ?? []),
    },
  }
  const audit = {
    record: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }
  const notifications = overrides.notifications ?? {
    publish: jest.fn<Promise<unknown>, [unknown, unknown]>().mockResolvedValue({}),
  }
  const service = new SalesOrderAutomaticStateService(
    audit as unknown as AuditService,
    notifications as unknown as SystemNotificationService,
  )
  return {
    audit,
    notifications,
    service,
    transaction,
    transactionClient: transaction as unknown as Prisma.TransactionClient,
  }
}

const context = {
  actorUserId: ACTOR_ID,
  requestId: 'automatic-reconciliation-test',
}

describe('SalesOrderAutomaticStateService', () => {
  it('advances a confirmed signed and paid order to reconciliation but stops there without coverage', async () => {
    const fixture = setup()

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'PAYMENT',
    )).resolves.toBe('PENDING_RECONCILIATION')

    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: SALES_ORDER_ID },
      data: {
        orderStatus: 'PENDING_RECONCILIATION',
        version: { increment: 1 },
      },
    })
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledWith({
      data: {
        salesOrderId: SALES_ORDER_ID,
        dimension: 'ORDER',
        fromStatus: 'CONFIRMED',
        toStatus: 'PENDING_RECONCILIATION',
        reason: '订单已签收且已付清，系统自动进入待对账',
        changedByUserId: ACTOR_ID,
      },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.transactionClient,
      expect.objectContaining({
        eventType: 'SALES_ORDER_ORDER_STATUS_CHANGED',
        actorUserId: ACTOR_ID,
        requestId: 'automatic-reconciliation-test',
        targetId: SALES_ORDER_ID,
        targetType: 'SALES_ORDER',
        metadata: {
          automatic: true,
          fromStatus: 'CONFIRMED',
          toStatus: 'PENDING_RECONCILIATION',
          trigger: 'PAYMENT',
        },
      }),
    )
    // 没有任何对账成员行：未被账单覆盖，不能自动完成。
    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledTimes(1)
  })

  it('keeps a covered order in reconciliation until every attributed line is posted', async () => {
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [memberRow()],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('NONE')

    expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
    expect(fixture.transaction.salesOrderStatusHistory.create).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
    expect(fixture.notifications.publish).not.toHaveBeenCalled()
  })

  it('treats an unreconciled member line with current ownership as coverage but not completion', async () => {
    // 还没核对/结算的成员行：按货件当前归属判定覆盖，但订单只能停在待对账。
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [memberRow({ settledOrderIds: [], ownerSalesOrderId: SALES_ORDER_ID })],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('NONE')

    expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
  })

  it('completes a reconciliation order once its attributed lines are settled and early posted', async () => {
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [memberRow({ fundPostedAt: POSTED_AT })],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('COMPLETED')

    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledTimes(1)
    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: SALES_ORDER_ID },
      data: { orderStatus: 'COMPLETED', version: { increment: 1 } },
    })
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledWith({
      data: {
        salesOrderId: SALES_ORDER_ID,
        dimension: 'ORDER',
        fromStatus: 'PENDING_RECONCILIATION',
        toStatus: 'COMPLETED',
        reason: '订单对账已完成，系统自动完成订单',
        changedByUserId: ACTOR_ID,
      },
    })
    expect(fixture.audit.record).toHaveBeenCalledWith(
      fixture.transactionClient,
      expect.objectContaining({
        eventType: 'SALES_ORDER_ORDER_STATUS_CHANGED',
        metadata: {
          automatic: true,
          fromStatus: 'PENDING_RECONCILIATION',
          toStatus: 'COMPLETED',
          trigger: 'RECONCILIATION',
        },
      }),
    )
    expect(fixture.notifications.publish).toHaveBeenCalledTimes(1)
  })

  it('counts batch completion as posted when fund_posted_at was never written', async () => {
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [memberRow({ batchCompletedAt: BATCH_COMPLETED_AT })],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('COMPLETED')

    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: SALES_ORDER_ID },
      data: { orderStatus: 'COMPLETED', version: { increment: 1 } },
    })
  })

  it('requires every attributed line of a multi-line order to be posted', async () => {
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [
        memberRow({ fundPostedAt: POSTED_AT }),
        memberRow({ fundPostedAt: null, batchCompletedAt: null }),
      ],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('NONE')

    expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
  })

  it('runs both stages in one call when the order is already signed, paid and fully posted', async () => {
    // 订单在已确认态被账单覆盖、随后完成核对入账：同一次调用内先入待对账、再完成。
    const fixture = setup({ memberRows: [memberRow({ fundPostedAt: POSTED_AT })] })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('COMPLETED')

    expect(fixture.transaction.salesOrder.update).toHaveBeenNthCalledWith(1, {
      where: { id: SALES_ORDER_ID },
      data: { orderStatus: 'PENDING_RECONCILIATION', version: { increment: 1 } },
    })
    expect(fixture.transaction.salesOrder.update).toHaveBeenNthCalledWith(2, {
      where: { id: SALES_ORDER_ID },
      data: { orderStatus: 'COMPLETED', version: { increment: 1 } },
    })
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledTimes(2)
  })

  it('stops at reconciliation when a covered order is advanced from confirmed but not posted', async () => {
    const fixture = setup({ memberRows: [memberRow()] })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('PENDING_RECONCILIATION')

    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledTimes(1)
    expect(fixture.transaction.salesOrder.update).toHaveBeenCalledWith({
      where: { id: SALES_ORDER_ID },
      data: { orderStatus: 'PENDING_RECONCILIATION', version: { increment: 1 } },
    })
  })

  it('keeps the order in reconciliation without any coverage', async () => {
    const fixture = setup({ orderStatus: 'PENDING_RECONCILIATION' })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'RECONCILIATION',
    )).resolves.toBe('NONE')

    expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
  })

  it('skips the completion notification when notify is false', async () => {
    const fixture = setup({
      orderStatus: 'PENDING_RECONCILIATION',
      memberRows: [memberRow({ fundPostedAt: POSTED_AT })],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'COMPLETION_BACKFILL',
      { notify: false },
    )).resolves.toBe('COMPLETED')

    expect(fixture.notifications.publish).not.toHaveBeenCalled()
    expect(fixture.transaction.salesOrderStatusHistory.create).toHaveBeenCalledTimes(1)
  })

  it.each([
    { fulfillmentStatus: 'SEA_TRANSIT' as const },
    { paymentStatus: 'PARTIALLY_PAID' as const },
    { orderStatus: 'COMPLETED' as const },
    { orderStatus: 'CANCELLED' as const },
  ])('does not write when the order is ineligible: %s', async (overrides) => {
    const fixture = setup({
      ...overrides,
      memberRows: [memberRow({ fundPostedAt: POSTED_AT })],
    })

    await expect(fixture.service.advanceWhenEligible(
      fixture.transactionClient,
      context,
      SALES_ORDER_ID,
      'FULFILLMENT',
    )).resolves.toBe('NONE')

    expect(fixture.transaction.salesOrder.update).not.toHaveBeenCalled()
    expect(fixture.transaction.salesOrderStatusHistory.create).not.toHaveBeenCalled()
    expect(fixture.audit.record).not.toHaveBeenCalled()
    expect(fixture.notifications.publish).not.toHaveBeenCalled()
  })
})
