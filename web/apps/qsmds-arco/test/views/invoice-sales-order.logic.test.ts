import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 开票关联销售单选择器纯函数使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildInvoiceSalesOrderQuery,
  toInvoiceSalesOrderSelection,
} from '../../src/views/workbenches/invoices/invoice-sales-order.logic'

test('销售单选择查询始终按开票申请人过滤，并省略空白关键词', () => {
  assert.deepEqual(
    buildInvoiceSalesOrderQuery({
      keyword: '  SO/20261201  ',
      page: 2,
      pageSize: 10,
      ownerUserId: 'owner-1',
    }),
    {
      page: 2,
      pageSize: 10,
      keyword: 'SO/20261201',
      issuerUserId: 'owner-1',
    },
  )
  assert.deepEqual(
    buildInvoiceSalesOrderQuery({
      keyword: '   ',
      page: 1,
      pageSize: 10,
      ownerUserId: null,
    }),
    { page: 1, pageSize: 10 },
  )
  assert.deepEqual(
    buildInvoiceSalesOrderQuery({
      keyword: '',
      page: 1,
      pageSize: 10,
      ownerUserId: '',
    }),
    { page: 1, pageSize: 10 },
  )
})

test('销售单列表项只回传选择所需的最小字段', () => {
  assert.deepEqual(
    toInvoiceSalesOrderSelection({
      id: 'order-1',
      orderNo: 'SO/20261201-0001',
      orderDate: '2026-12-01',
      issuer: { id: 'u1', displayName: '运营甲', avatarUrl: null },
      currencyCode: 'TWD',
      customerName: '测试客户',
      customerPhone: '0912345678',
      customerProvinceStateName: '台湾',
      customerCityName: '高雄市',
      customerFullAddress: '高雄市',
      standardSubtotalAmount: '1000.00',
      lineSubtotalAmount: '1000.00',
      agreedTotalAmount: '1000.00',
      depositDueAmount: '300.00',
      balanceDueAmount: '700.00',
      receivedAmount: '0.00',
      outstandingAmount: '1000.00',
      remark: null,
      isReplacementParts: false,
      orderStatus: 'COMPLETED',
      fulfillmentStatus: 'SIGNED',
      paymentStatus: 'PAID',
      completionHold: null,
      purchaseHold: null,
      activePurchaseOrderCount: 0,
      paymentRecordCount: 0,
      validPaymentRecordCount: 0,
      pendingReceiptRequestCount: 0,
      statusChangeRecordCount: 0,
      amountChangeRecordCount: 0,
      version: 1,
      lineSummary: { lineCount: 1, totalQuantity: 1, catalogCount: 0, customCount: 1, previews: [] },
      documentSummary: { count: 0, imageCount: 0, previews: [] },
      createdAt: '2026-12-01T00:00:00.000Z',
      updatedAt: '2026-12-01T00:00:00.000Z',
    }),
    {
      id: 'order-1',
      orderNo: 'SO/20261201-0001',
      customerName: '测试客户',
      orderStatus: 'COMPLETED',
    },
  )
})
