import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 页面纯逻辑使用 Node.js 内置 runner。
import test from 'node:test'

import {
  filterOperatingMiscUserCandidates,
  findOperatingMiscCategoryMode,
  formatMoneyCents,
  moneyToCents,
  normalizePositiveMoney,
  OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABEL_KEYS,
  OPERATING_MISC_EXPENSE_STATUS_FILTER_OPTIONS,
  operatingMiscExpenseProofUrl,
  operatingMiscExpenseSettlementModeLabelKey,
  operatingMiscExpenseStatusMeta,
  splitOperatingMiscEvenly,
  summarizeOperatingMiscAllocation,
  sumOperatingMiscExpenseCounts,
} from '../../src/views/workbenches/operating-misc-expenses/logic'

test('status metadata covers posted and voided records', () => {
  assert.deepEqual(
    OPERATING_MISC_EXPENSE_STATUS_FILTER_OPTIONS.map(option => option.value),
    ['ALL', 'POSTED', 'VOIDED'],
  )
  assert.equal(operatingMiscExpenseStatusMeta('POSTED').labelKey, 'operatingMisc.status.posted')
  assert.equal(operatingMiscExpenseStatusMeta('VOIDED').labelKey, 'operatingMisc.status.voided')
  assert.match(operatingMiscExpenseStatusMeta('VOIDED').tagClass, /muted/u)
})

test('category and settlement mode labels cover all contract values', () => {
  assert.equal(Object.keys(OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS).length, 12)
  assert.equal(OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS.OTHER, 'operatingMisc.category.other')
  assert.equal(
    OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS.DMS_DEVELOPMENT_MAINTENANCE,
    'operatingMisc.category.dmsDevelopmentMaintenance',
  )
  assert.equal(Object.keys(OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABEL_KEYS).length, 3)
  assert.equal(operatingMiscExpenseSettlementModeLabelKey('UNKNOWN'), 'operatingMisc.mode.companyFull')
  assert.equal(
    findOperatingMiscCategoryMode({ categories: [{ value: 'REPAIR', settlementMode: 'USER_COMPANY_SHARE' }, { value: 'OTHER', settlementMode: null }] }, 'REPAIR'),
    'USER_COMPANY_SHARE',
  )
  assert.equal(findOperatingMiscCategoryMode({ categories: [{ value: 'OTHER', settlementMode: null }] }, 'OTHER'), null)
  assert.equal(findOperatingMiscCategoryMode(null, 'REPAIR'), null)
})

test('money helpers keep exact cents and detect positive values', () => {
  assert.equal(moneyToCents('100'), 10000n)
  assert.equal(moneyToCents(' 40.5 '), 4050n)
  assert.equal(moneyToCents('1.234'), null)
  assert.equal(moneyToCents('-1'), null)
  assert.equal(formatMoneyCents(10000n), '100.00')
  assert.equal(formatMoneyCents(-105n), '-1.05')
  assert.equal(normalizePositiveMoney('60'), '60.00')
  assert.equal(normalizePositiveMoney('0'), null)
  assert.equal(normalizePositiveMoney('0.001'), null)
})

test('even split assigns remainder cents to the last user', () => {
  assert.deepEqual(splitOperatingMiscEvenly('100', 3), ['33.33', '33.33', '33.34'])
  assert.deepEqual(splitOperatingMiscEvenly('100.00', 2), ['50.00', '50.00'])
  assert.deepEqual(splitOperatingMiscEvenly('0.01', 1), ['0.01'])
  assert.equal(splitOperatingMiscEvenly('0.01', 2), null)
  assert.equal(splitOperatingMiscEvenly('0', 2), null)
  assert.equal(splitOperatingMiscEvenly('100', 0), null)
})

test('allocation summary reports allocated total and difference against the expense total', () => {
  assert.deepEqual(summarizeOperatingMiscAllocation('100', [{ amount: '60' }, { amount: '40.00' }]), {
    valid: true,
    balanced: true,
    allocated: '100.00',
    difference: '0.00',
  })
  assert.deepEqual(summarizeOperatingMiscAllocation('100', [{ amount: '60' }]), {
    valid: true,
    balanced: false,
    allocated: '60.00',
    difference: '+40.00',
  })
  assert.deepEqual(summarizeOperatingMiscAllocation('100', [{ amount: '120' }]), {
    valid: true,
    balanced: false,
    allocated: '120.00',
    difference: '-20.00',
  })
  assert.equal(summarizeOperatingMiscAllocation('100', [{ amount: '0' }]).valid, false)
  assert.equal(summarizeOperatingMiscAllocation('100', []).valid, false)
})

test('user candidate search matches display name or username', () => {
  const candidates = [
    { id: '1', username: 'alice', displayName: '运营甲', avatarUrl: null, userShareRate: '30.00', selectable: true, unavailableReason: null },
    { id: '2', username: 'bob', displayName: '运营乙', avatarUrl: null, userShareRate: null, selectable: false, unavailableReason: 'FUND_ACCOUNT_MISSING' },
  ] as const
  assert.equal(filterOperatingMiscUserCandidates(candidates, '').length, 2)
  assert.equal(filterOperatingMiscUserCandidates(candidates, 'ALICE')[0]?.id, '1')
  assert.equal(filterOperatingMiscUserCandidates(candidates, '乙')[0]?.id, '2')
})

test('proof URL is scoped to the expense and status counts roll up ALL', () => {
  assert.equal(operatingMiscExpenseProofUrl('id-1'), '/api/operating-misc-expenses/id-1/payment-proof-content')
  assert.deepEqual(
    sumOperatingMiscExpenseCounts([
      { status: 'POSTED', count: 2 },
      { status: 'VOIDED', count: 1 },
    ]),
    { POSTED: 2, VOIDED: 1, ALL: 3 },
  )
})
