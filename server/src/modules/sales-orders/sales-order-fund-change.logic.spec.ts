import {
  buildOriginTransferReferences,
  buildSharedPurchaseReferences,
  mergeSalesOrderFundChangeLinks,
  resolveSalesOrderFundChangeAccountSummary,
  resolveSalesOrderFundChangeAmount,
  sumSalesOrderFundChangeTotals,
} from './sales-order-fund-change.logic'

const ISSUER_USER_ID = 'issuer-user'
const OTHER_USER_ID = 'other-user'

describe('mergeSalesOrderFundChangeLinks', () => {
  it('同一批次被多个来源命中时保留更具体的类别与来源角色，并合并备注', () => {
    expect(mergeSalesOrderFundChangeLinks([
      { batchId: 'batch-1', category: 'RECEIPT', sourceRole: 'GENERAL', note: '含代收回填' },
      { batchId: 'batch-1', category: 'SLH_SETTLEMENT', sourceRole: 'CURRENT_ORDER', note: '海运结算' },
      { batchId: 'batch-2', category: 'PURCHASE' },
    ])).toEqual([
      {
        batchId: 'batch-1',
        category: 'SLH_SETTLEMENT',
        sourceRole: 'CURRENT_ORDER',
        note: '含代收回填；海运结算',
      },
      {
        batchId: 'batch-2',
        category: 'PURCHASE',
        sourceRole: 'GENERAL',
        note: null,
      },
    ])
  })

  it('已存在具体来源角色时不被后续 GENERAL 覆盖', () => {
    expect(mergeSalesOrderFundChangeLinks([
      { batchId: 'batch-1', category: 'SLH_SETTLEMENT', sourceRole: 'ORIGIN_ORDER' },
      { batchId: 'batch-1', category: 'OTHER', sourceRole: 'GENERAL' },
    ])[0]).toMatchObject({
      category: 'SLH_SETTLEMENT',
      sourceRole: 'ORIGIN_ORDER',
    })
  })
})

describe('resolveSalesOrderFundChangeAmount', () => {
  it('按分录方向汇总有符号金额并给出资金方向', () => {
    expect(resolveSalesOrderFundChangeAmount([
      { direction: 'CREDIT', amount: '100.00' },
      { direction: 'DEBIT', amount: '20.00' },
    ])).toEqual({ signedAmountCny: '80.00', direction: 'IN' })

    expect(resolveSalesOrderFundChangeAmount([
      { direction: 'DEBIT', amount: '100.00' },
      { direction: 'CREDIT', amount: '20.00' },
    ])).toEqual({ signedAmountCny: '-80.00', direction: 'OUT' })

    expect(resolveSalesOrderFundChangeAmount([
      { direction: 'CREDIT', amount: '30.00' },
      { direction: 'DEBIT', amount: '30.00' },
    ])).toEqual({ signedAmountCny: '0.00', direction: 'NONE' })
  })
})

describe('resolveSalesOrderFundChangeAccountSummary', () => {
  it('区分本单出单人、公司、双方和其他账户', () => {
    expect(resolveSalesOrderFundChangeAccountSummary([
      { direction: 'CREDIT', amount: '1.00', accountTarget: 'USER', accountUserId: ISSUER_USER_ID },
    ], ISSUER_USER_ID)).toBe('CURRENT_ISSUER')

    expect(resolveSalesOrderFundChangeAccountSummary([
      { direction: 'DEBIT', amount: '1.00', accountTarget: 'COMPANY', accountUserId: null },
    ], ISSUER_USER_ID)).toBe('COMPANY_ONLY')

    expect(resolveSalesOrderFundChangeAccountSummary([
      { direction: 'CREDIT', amount: '1.00', accountTarget: 'USER', accountUserId: ISSUER_USER_ID },
      { direction: 'CREDIT', amount: '1.00', accountTarget: 'COMPANY', accountUserId: null },
    ], ISSUER_USER_ID)).toBe('CURRENT_AND_COMPANY')

    expect(resolveSalesOrderFundChangeAccountSummary([
      { direction: 'CREDIT', amount: '1.00', accountTarget: 'USER', accountUserId: OTHER_USER_ID },
    ], ISSUER_USER_ID)).toBe('OTHER_ACCOUNT')

    expect(resolveSalesOrderFundChangeAccountSummary([], ISSUER_USER_ID)).toBe('OTHER_ACCOUNT')
  })
})

describe('sumSalesOrderFundChangeTotals', () => {
  it('业务净额包含全部账户，个人净额只统计本单出单人 USER 分录', () => {
    expect(sumSalesOrderFundChangeTotals([
      {
        entries: [
          { direction: 'CREDIT', amount: '70.00', accountTarget: 'USER', accountUserId: ISSUER_USER_ID },
          { direction: 'CREDIT', amount: '30.00', accountTarget: 'COMPANY', accountUserId: null },
        ],
      },
      {
        entries: [
          { direction: 'DEBIT', amount: '70.00', accountTarget: 'USER', accountUserId: ISSUER_USER_ID },
          { direction: 'DEBIT', amount: '30.00', accountTarget: 'COMPANY', accountUserId: null },
        ],
      },
      {
        entries: [
          { direction: 'CREDIT', amount: '50.00', accountTarget: 'USER', accountUserId: OTHER_USER_ID },
        ],
      },
    ], ISSUER_USER_ID)).toEqual({
      business: { inflowCny: '150.00', outflowCny: '100.00', netCny: '50.00' },
      personal: { inflowCny: '70.00', outflowCny: '70.00', netCny: '0.00', hasEntries: true },
    })
  })

  it('没有本单出单人分录时个人净额为零且 hasEntries=false', () => {
    expect(sumSalesOrderFundChangeTotals([
      {
        entries: [
          { direction: 'CREDIT', amount: '50.00', accountTarget: 'USER', accountUserId: OTHER_USER_ID },
        ],
      },
    ], ISSUER_USER_ID)).toEqual({
      business: { inflowCny: '50.00', outflowCny: '0.00', netCny: '50.00' },
      personal: { inflowCny: '0.00', outflowCny: '0.00', netCny: '0.00', hasEntries: false },
    })
  })
})

describe('buildSharedPurchaseReferences', () => {
  it('按采购单汇总非作废付款，金额不重复计算作废付款', () => {
    expect(buildSharedPurchaseReferences([
      { purchaseOrderNo: 'PO-1', amount: '100.00', paidAt: '2026-12-01T00:00:00.000Z', paymentType: 'DEPOSIT', voidedAt: null },
      { purchaseOrderNo: 'PO-1', amount: '200.00', paidAt: '2026-12-03T00:00:00.000Z', paymentType: 'BALANCE', voidedAt: null },
      { purchaseOrderNo: 'PO-1', amount: '999.00', paidAt: '2026-12-04T00:00:00.000Z', paymentType: 'BALANCE', voidedAt: '2026-12-05T00:00:00.000Z' },
      { purchaseOrderNo: 'PO-2', amount: '50.00', paidAt: '2026-12-02T00:00:00.000Z', paymentType: 'DEPOSIT', voidedAt: null },
    ])).toEqual([
      {
        purchaseOrderNo: 'PO-1',
        paidAmountCny: '300.00',
        paymentCount: 2,
        latestPaidAt: '2026-12-03T00:00:00.000Z',
      },
      {
        purchaseOrderNo: 'PO-2',
        paidAmountCny: '50.00',
        paymentCount: 1,
        latestPaidAt: '2026-12-02T00:00:00.000Z',
      },
    ])
  })
})

describe('buildOriginTransferReferences', () => {
  it('按原单出单人聚合应转出金额，忽略零金额', () => {
    expect(buildOriginTransferReferences([
      { issuerDisplayName: '王扬磊', settlementAmountCny: '-100.00' },
      { issuerDisplayName: '王扬磊', settlementAmountCny: '-200.00' },
      { issuerDisplayName: '赵继普', settlementAmountCny: '-50.00' },
      { issuerDisplayName: '赵继普', settlementAmountCny: '0.00' },
      { issuerDisplayName: null, settlementAmountCny: '-10.00' },
    ])).toEqual([
      { issuerDisplayName: '王扬磊', amountCny: '300.00', count: 2 },
      { issuerDisplayName: '赵继普', amountCny: '50.00', count: 1 },
      { issuerDisplayName: '未知出单人', amountCny: '10.00', count: 1 },
    ])
  })
})
