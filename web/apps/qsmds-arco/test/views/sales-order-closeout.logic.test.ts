import type {
  SalesOrderCloseoutPaymentDto,
  SalesOrderCloseoutProfitDto,
  SalesOrderCloseoutSettlementDto,
  SalesOrderCloseoutSettlementsAttributionDto,
} from '../../src/api/generated/types.gen'
import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 结单核算弹窗展示口径使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildCloseoutCostRows,
  buildNtdAttributionHint,
  buildSettlementAmountAttributionHint,
  buildSettlementAmountRows,
  buildSurchargeCnyHint,
  describeCloseoutInvoiceStatus,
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
    invoiceCostCny: '130.20',
    grossProfitCny: '17869.60',
    purchaseCostIncomplete: false,
  }
  const rows = buildCloseoutCostRows(profit)
  assert.deepEqual(rows.map(row => row.id), ['purchase', 'packaging', 'freight', 'surcharge', 'fee', 'invoice'])
  assert.equal(rows.some(row => row.id === ('settlement' as never)), false)
  assert.equal(rows.filter(row => row.id === 'fee').length, 1)
  assert.equal(sumCloseoutCostCny(profit), '13861.17')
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
    invoiceCostCny: '130.20',
    grossProfitCny: '0.00',
    purchaseCostIncomplete: false,
  }
  assert.deepEqual(buildCloseoutCostRows(profit).map(row => row.id), ['purchase', 'packaging', 'freight', 'fee', 'invoice'])
  assert.equal(sumCloseoutCostCny(profit), '12707.32')
})

test('关联发票状态文案按业务展示且未知值原样透出', () => {
  assert.equal(describeCloseoutInvoiceStatus('SETTLED'), '已结算入账')
  assert.equal(describeCloseoutInvoiceStatus('ISSUED'), '已开出邮寄')
  assert.equal(describeCloseoutInvoiceStatus('UNKNOWN'), 'UNKNOWN')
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

function attribution(overrides: {
  ntd?: Partial<SalesOrderCloseoutSettlementsAttributionDto['ntd']>
  settlementAmount?: Partial<SalesOrderCloseoutSettlementsAttributionDto['settlementAmount']>
} = {}): SalesOrderCloseoutSettlementsAttributionDto {
  return {
    ntd: {
      totalTwd: '2700.00',
      currentTwd: '1000.00',
      originTwd: '1700.00',
      companyTwd: '0.00',
      legacyTwd: '0.00',
      totalCny: '519.23',
      currentCny: '192.31',
      originCny: '326.92',
      companyCny: '0.00',
      legacyCny: '0.00',
      originIssuers: [{ displayName: '王扬磊', amountTwd: '1700.00' }],
      legacyCount: 0,
      ...overrides.ntd,
    },
    settlementAmount: {
      totalCny: '12092.77',
      currentCny: '12419.69',
      originCny: '-326.92',
      companyCny: '0.00',
      legacyCny: '0.00',
      legacyCount: 0,
      ...overrides.settlementAmount,
    },
  }
}

function hintText(hint: ReturnType<typeof buildNtdAttributionHint>): string {
  return hint === null
    ? ''
    : hint.parts.map(part => part.kind === 'text' ? part.text : `${part.value} ${part.currency}`).join('')
}

test('NTD 杂费提示区分整行、本单和原单出单人，并标出应转出', () => {
  const hint = buildNtdAttributionHint(attribution())
  assert.equal(hint?.tone, 'warning')
  const text = hintText(hint)
  assert.match(text, /整行 2700\.00 TWD/u)
  assert.match(text, /本单 1000\.00 TWD/u)
  assert.match(text, /原单 王扬磊 1700\.00 TWD/u)
  assert.match(text, /应转出/u)
})

test('NTD 无拆分时提示整行与本单一致，不制造额外告警', () => {
  const hint = buildNtdAttributionHint(attribution({
    ntd: {
      currentTwd: '2700.00',
      originTwd: '0.00',
      originCny: '0.00',
      originIssuers: [],
    },
  }))
  assert.equal(hint?.tone, 'neutral')
  assert.match(hintText(hint), /整行 = 本单/u)
})

test('NTD 无快照旧记录标记未分摊，不冒充本单承担', () => {
  const hint = buildNtdAttributionHint(attribution({
    ntd: {
      currentTwd: '0.00',
      originTwd: '0.00',
      originCny: '0.00',
      originIssuers: [],
      legacyTwd: '2700.00',
      legacyCny: '519.23',
      legacyCount: 1,
    },
  }))
  assert.equal(hint?.tone, 'warning')
  assert.match(hintText(hint), /未分摊旧记录/u)
})

test('结算金额提示给出整行、本单应入账和原单应转出', () => {
  const hint = buildSettlementAmountAttributionHint(attribution())
  assert.equal(hint?.tone, 'warning')
  const text = hintText(hint)
  assert.match(text, /整行 12092\.77 CNY/u)
  assert.match(text, /本单应入账 12419\.69 CNY/u)
  assert.match(text, /原单应转出 -326\.92 CNY/u)
})

test('台币杂费折算小字给出整行含原单与本单实际承担', () => {
  const hint = buildSurchargeCnyHint(attribution(), { convertible: true })
  assert.equal(hint?.tone, 'warning')
  const text = hintText(hint)
  assert.match(text, /整行，含原单 326\.92 CNY/u)
  assert.match(text, /本单 192\.31 CNY/u)
})

test('不可折算或缺少人民币口径时不显示台币杂费折算小字', () => {
  assert.equal(buildSurchargeCnyHint(attribution(), { convertible: false }), null)
  assert.equal(buildSurchargeCnyHint(
    attribution({ ntd: { currentCny: null, originCny: null } }),
    { convertible: true },
  ), null)
})
