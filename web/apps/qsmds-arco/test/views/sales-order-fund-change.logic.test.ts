import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 资金账户变更展示口径使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildFundChangeQuery,
  buildHiddenCategoryMessage,
  describeFundChangeAccountSummary,
  describeFundChangeCategory,
  describeFundChangeDirection,
  describeFundChangeReversal,
  describeFundChangeSourceRole,
  FUND_CHANGE_CATEGORY_OPTIONS,
  resolveFundChangeAmountTone,
  resolveFundChangeTone,
} from '../../src/views/operations/sales-orders/sales-order-fund-change.logic'

test('资金变更类别、来源角色、账户摘要与方向使用业务文案', () => {
  assert.equal(describeFundChangeCategory('RECEIPT'), '收款')
  assert.equal(describeFundChangeCategory('SLH_SETTLEMENT'), '海运结算')
  assert.equal(describeFundChangeCategory('INVOICE_COST'), '开发票成本')
  assert.equal(describeFundChangeSourceRole('CURRENT_ORDER'), '现单')
  assert.equal(describeFundChangeSourceRole('ORIGIN_ORDER'), '原单分摊')
  assert.equal(describeFundChangeAccountSummary('CURRENT_AND_COMPANY'), '本单出单人 + 公司')
  assert.equal(describeFundChangeAccountSummary('OTHER_ACCOUNT'), '其他运营账户')
  assert.equal(describeFundChangeDirection('IN'), '入账')
  assert.equal(describeFundChangeDirection('OUT'), '出账')
  assert.equal(describeFundChangeDirection('NONE'), '无净额')
})

test('冲正状态只在非 NONE 时给出标签', () => {
  assert.equal(describeFundChangeReversal('NONE'), null)
  assert.equal(describeFundChangeReversal('REVERSED'), '已冲正')
  assert.equal(describeFundChangeReversal('REVERSAL'), '冲正记录')
})

test('类别筛选选项包含全部并覆盖所有类别', () => {
  assert.equal(FUND_CHANGE_CATEGORY_OPTIONS[0]?.value, 'ALL')
  assert.deepEqual(
    FUND_CHANGE_CATEGORY_OPTIONS.map(option => option.value),
    ['ALL', 'RECEIPT', 'PURCHASE', 'PACKAGING', 'STORAGE', 'SLH_SETTLEMENT', 'SEA_EXPRESS', 'INVOICE_COST', 'OTHER'],
  )
})

test('查询参数按类别与分页原样构造', () => {
  assert.deepEqual(buildFundChangeQuery('RECEIPT', 2, 20), {
    category: 'RECEIPT',
    page: 2,
    pageSize: 20,
  })
})

test('缺少源域权限时只提示被隐藏的类别', () => {
  assert.equal(buildHiddenCategoryMessage([]), null)
  assert.equal(
    buildHiddenCategoryMessage(['PURCHASE', 'PACKAGING', 'STORAGE']),
    '缺少采购付款、包装木架、寄仓调货读取权限，对应资金流水未展示。',
  )
  assert.equal(
    buildHiddenCategoryMessage(['INVOICE_COST']),
    '缺少开发票成本读取权限，对应资金流水未展示。',
  )
})

test('方向与金额正负使用同一套着色口径', () => {
  assert.equal(resolveFundChangeTone('IN'), 'positive')
  assert.equal(resolveFundChangeTone('OUT'), 'negative')
  assert.equal(resolveFundChangeTone('NONE'), 'neutral')
  assert.equal(resolveFundChangeAmountTone('173.00'), 'positive')
  assert.equal(resolveFundChangeAmountTone('-129.00'), 'negative')
  assert.equal(resolveFundChangeAmountTone('0.00'), 'neutral')
  assert.equal(resolveFundChangeAmountTone('-0.00'), 'neutral')
})
