import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 收款约定逻辑使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildSalesOrderPaymentTermsRequest,
  salesOrderPaymentTermsAdjustment,
  salesOrderPaymentTermsBalance,
  salesOrderPaymentTermsDraftChanged,
} from '../../src/views/operations/sales-orders/sales-order-payment-terms.logic'

test('按应收总额重算尾款并提交三项自洽金额', () => {
  const built = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: '1000',
      depositDueAmount: '250',
      reason: '  客户协商下调定金 ',
    },
  })
  assert.equal(built.valid, true)
  if (!built.valid) {
    return
  }
  assert.deepEqual(built.request, {
    agreedTotalAmount: '1000.00',
    depositDueAmount: '250.00',
    balanceDueAmount: '750.00',
    reason: '客户协商下调定金',
  })
})

test('应收总额可以高于或低于产品小计，差额按加收/折让展示', () => {
  assert.deepEqual(salesOrderPaymentTermsAdjustment('1000.00', '1200'), {
    kind: 'SURCHARGE',
    amount: '200.00',
  })
  assert.deepEqual(salesOrderPaymentTermsAdjustment('1000.00', '800'), {
    kind: 'DISCOUNT',
    amount: '200.00',
  })
  assert.deepEqual(salesOrderPaymentTermsAdjustment('1000.00', '1000.00'), {
    kind: 'NONE',
    amount: '0.00',
  })
  assert.equal(salesOrderPaymentTermsAdjustment('1000.00', null), null)
  assert.equal(salesOrderPaymentTermsAdjustment('1000.00', 'abc'), null)
})

test('应收总额不能低于已收款与待审核收款合计', () => {
  const belowFloor = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '500.00',
    pendingReceiptAmount: '100.00',
    draft: {
      agreedTotalAmount: '599.99',
      depositDueAmount: '200',
      reason: '发货后折让',
    },
  })
  assert.equal(belowFloor.valid, false)
  if (!belowFloor.valid) {
    assert.equal(
      belowFloor.fieldErrors.agreedTotalAmount,
      '应收总额不能低于已收款与待审核收款合计',
    )
  }

  const atFloor = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '500.00',
    pendingReceiptAmount: '100.00',
    draft: {
      agreedTotalAmount: '600',
      depositDueAmount: '200',
      reason: '发货后折让',
    },
  })
  assert.equal(atFloor.valid, true)
})

test('定金不能超过应收总额，且金额必须合法', () => {
  const overAgreed = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: '1000.00',
      depositDueAmount: '1000.01',
      reason: '上调定金',
    },
  })
  assert.equal(overAgreed.valid, false)
  if (!overAgreed.valid) {
    assert.ok(overAgreed.fieldErrors.depositDueAmount)
  }

  const invalidAmount = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: '1000.00',
      depositDueAmount: '1.234',
      reason: '上调定金',
    },
  })
  assert.equal(invalidAmount.valid, false)
  if (!invalidAmount.valid) {
    assert.ok(invalidAmount.fieldErrors.depositDueAmount)
  }

  const emptyTotal = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: null,
      depositDueAmount: '30',
      reason: '上调定金',
    },
  })
  assert.equal(emptyTotal.valid, false)
  if (!emptyTotal.valid) {
    assert.equal(emptyTotal.fieldErrors.agreedTotalAmount, '请填写约定总价')
  }

  const empty = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: '1000',
      depositDueAmount: null,
      reason: '上调定金',
    },
  })
  assert.equal(empty.valid, false)
  if (!empty.valid) {
    assert.equal(empty.fieldErrors.depositDueAmount, '请填写约定定金')
  }
})

test('修改原因必填', () => {
  const built = buildSalesOrderPaymentTermsRequest({
    receivedAmount: '0.00',
    pendingReceiptAmount: '0.00',
    draft: {
      agreedTotalAmount: '1000',
      depositDueAmount: '400',
      reason: '   ',
    },
  })
  assert.equal(built.valid, false)
  if (!built.valid) {
    assert.equal(built.fieldErrors.reason, '请填写本次修改原因')
  }
})

test('尾款回显按应收总额减定金计算，输入不合法时为空', () => {
  assert.equal(salesOrderPaymentTermsBalance('1000.00', '300'), '700.00')
  assert.equal(salesOrderPaymentTermsBalance('1000.00', null), null)
  assert.equal(salesOrderPaymentTermsBalance('1000.00', '1000.01'), null)
  assert.equal(salesOrderPaymentTermsBalance('1000.00', 'abc'), null)
})

test('变更检测同时比较应收总额与定金', () => {
  assert.equal(
    salesOrderPaymentTermsDraftChanged('1000.00', '300.00', {
      agreedTotalAmount: '1000',
      depositDueAmount: '300',
      reason: '只写原因',
    }),
    false,
  )
  assert.equal(
    salesOrderPaymentTermsDraftChanged('1000.00', '300.00', {
      agreedTotalAmount: '1001',
      depositDueAmount: '300',
      reason: '',
    }),
    true,
  )
  assert.equal(
    salesOrderPaymentTermsDraftChanged('1000.00', '300.00', {
      agreedTotalAmount: '1000',
      depositDueAmount: '301.00',
      reason: '',
    }),
    true,
  )
  assert.equal(
    salesOrderPaymentTermsDraftChanged('1000.00', '300.00', {
      agreedTotalAmount: null,
      depositDueAmount: null,
      reason: '',
    }),
    false,
  )
})
