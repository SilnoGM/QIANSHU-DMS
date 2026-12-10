import type {
  SalesOrderCloseoutPaymentDto,
  SalesOrderCloseoutProfitDto,
  SalesOrderCloseoutSettlementDto,
} from '../../src/api/generated/types.gen'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 结单核算弹窗展示口径使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildCloseoutCostRows,
  buildSettlementAmountRows,
  describePaymentOrigin,
  describeRateNote,
  describeRateSource,
  resolveCloseoutAmountTone,
  resolveCloseoutDifference,
  splitCloseoutPayments,
  splitCloseoutSettlements,
  sumCloseoutCostCny,
} from '../../src/views/operations/sales-orders/sales-order-closeout.logic'

function payment(overrides: Partial<SalesOrderCloseoutPaymentDto> = {}): SalesOrderCloseoutPaymentDto {
  return {
    id: 'payment-1',
    paymentType: 'BALANCE',
    origin: 'REVIEWED',
    amount: '1000.00',
    receivedAt: '2026-12-01T00:00:00.000Z',
    paymentMethod: null,
    remark: null,
    voidedAt: null,
    voidReason: null,
    ...overrides,
  }
}

function settlement(overrides: Partial<SalesOrderCloseoutSettlementDto> = {}): SalesOrderCloseoutSettlementDto {
  return {
    id: 'settlement-1',
    status: 'ACTIVE',
    slhBillNo: 'SRB/20261201-001',
    containerBatchNo: 'CB-001',
    shipmentNo: 'SHIP-1',
    purchaseOrderNo: 'PO-001',
    codAmountTwd: '129000.00',
    ntdSurchargeAmountTwd: '6000.00',
    payableAmountCny: '4555.00',
    settlementAmountCny: '19098.85',
    salesAmount: '165000.00',
    salesCurrency: 'TWD',
    paymentFeeAmountCny: '222.12',
    foreignUnitsPerCny: '5.2000',
    rateSource: 'SYSTEM',
    createdAt: '2026-12-01T02:00:00.000Z',
    ...overrides,
  }
}

test('已完成订单的收款差额非零时必须显式提示，正数待收、负数超收', () => {
  assert.deepEqual(
    resolveCloseoutDifference({ agreedTotalAmount: '165000.00', receivedAmount: '165000.00' }),
    { hasDifference: false, amount: '0.00' },
  )
  assert.deepEqual(
    resolveCloseoutDifference({ agreedTotalAmount: '165000.00', receivedAmount: '164500.00' }),
    { hasDifference: true, amount: '500.00' },
  )
  assert.deepEqual(
    resolveCloseoutDifference({ agreedTotalAmount: '165000.00', receivedAmount: '165200.00' }),
    { hasDifference: true, amount: '-200.00' },
  )
})

test('收款列表按作废状态拆分，作废记录不计入有效列表', () => {
  const split = splitCloseoutPayments([
    payment({ id: 'valid-1' }),
    payment({ id: 'voided-1', voidedAt: '2026-12-02T00:00:00.000Z', voidReason: '重复登记' }),
  ])
  assert.deepEqual(split.valid.map(row => row.id), ['valid-1'])
  assert.deepEqual(split.voided.map(row => row.id), ['voided-1'])
})

test('结算记录拆分为当前有效与历史，合计只由有效行承担', () => {
  const split = splitCloseoutSettlements([
    settlement(),
    settlement({ id: 'old-1', status: 'SUPERSEDED' }),
  ])
  assert.deepEqual(split.active.map(row => row.id), ['settlement-1'])
  assert.deepEqual(split.superseded.map(row => row.id), ['old-1'])
})

test('核算成本行按固定顺序输出，结算金额不出现，金流费只出现一次', () => {
  const profit: SalesOrderCloseoutProfitDto = {
    convertible: true,
    rateNote: null,
    rate: '5.2000',
    rateSource: 'SYSTEM',
    revenueCny: '31730.77',
    purchaseCostCny: '7000.00',
    packagingCostCny: '800.00',
    freightPayableCny: '4555.00',
    ntdSurchargeCny: '1153.85',
    paymentFeeCny: '222.12',
    grossProfitCny: '17999.80',
    purchaseCostIncomplete: false,
  }
  const rows = buildCloseoutCostRows(profit)
  assert.deepEqual(rows.map(row => row.id), ['purchase', 'packaging', 'freight', 'surcharge', 'fee'])
  assert.equal(rows.some(row => row.id === ('settlement' as never)), false)
  assert.equal(rows.filter(row => row.id === 'fee').length, 1)
  assert.equal(sumCloseoutCostCny(profit), '13730.97')
})

test('不可折算时成本行不含台币杂费，成本合计同步排除', () => {
  const profit: SalesOrderCloseoutProfitDto = {
    convertible: false,
    rateNote: 'NO_SETTLEMENT_RATE',
    rate: null,
    rateSource: 'SYSTEM',
    revenueCny: '0.00',
    purchaseCostCny: '7000.00',
    packagingCostCny: '800.00',
    freightPayableCny: '4555.00',
    ntdSurchargeCny: '0.00',
    paymentFeeCny: '222.12',
    grossProfitCny: '0.00',
    purchaseCostIncomplete: false,
  }
  assert.deepEqual(buildCloseoutCostRows(profit).map(row => row.id), ['purchase', 'packaging', 'freight', 'fee'])
  assert.equal(sumCloseoutCostCny(profit), '12577.12')
})

test('毛利正负决定汇总卡着色口径', () => {
  assert.equal(resolveCloseoutAmountTone('17999.80'), 'positive')
  assert.equal(resolveCloseoutAmountTone('-200.00'), 'negative')
  assert.equal(resolveCloseoutAmountTone('0.00'), 'neutral')
})

test('结算行金额按记录成对的币种返回，空值保留为空', () => {
  const rows = buildSettlementAmountRows(settlement({ payableAmountCny: null }))
  assert.deepEqual(rows, [
    { id: 'cod', label: '代收', value: '129000.00', currencyCode: 'TWD' },
    { id: 'surcharge', label: '杂费', value: '6000.00', currencyCode: 'TWD' },
    { id: 'payable', label: '应付', value: null, currencyCode: 'CNY' },
    { id: 'settlement', label: '结算金额', value: '19098.85', currencyCode: 'CNY' },
  ])
})

test('折算原因与来源使用业务文案，未知码原样透出', () => {
  assert.equal(describeRateNote('COD_WEIGHTED'), '多条结算汇率不一致，按代收台币加权')
  assert.equal(describeRateNote('NON_TWD_ORDER'), '非台币订单，不做结算折算')
  assert.equal(describeRateNote(null), null)
  assert.equal(describeRateNote('UNKNOWN'), 'UNKNOWN')
  assert.equal(describeRateSource('SYSTEM'), '系统汇率')
  assert.equal(describeRateSource(null), '混合来源')
  assert.equal(describePaymentOrigin('REVIEWED'), '表外水单')
  assert.equal(describePaymentOrigin('SEA_EXPRESS_COD_SETTLEMENT'), '海快代收')
})
