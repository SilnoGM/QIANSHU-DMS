import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 与柜次领域其它纯逻辑测试保持一致。
import test from 'node:test'
import {
  containerStatusFilterDefinitions,
  resolveContainerStatusCount,
  resolveContainerStatusFilter,
} from '../../src/views/workbenches/containers/container-status-filter.logic'

test('七个页签按全部、绑定三态、对账三态排序，文案复用各维度既有叫法', () => {
  assert.deepEqual(containerStatusFilterDefinitions.map(item => [item.value, item.labelKey]), [
    ['ALL', 'containerPage.bindingFilterAll'],
    ['BINDING_FULL', 'containerPage.bindingAll'],
    ['BINDING_PARTIAL', 'containerPage.bindingPartial'],
    ['BINDING_NONE', 'containerPage.bindingNone'],
    ['RECONCILIATION_NONE', 'slhBill.reconciliationStatus.PENDING'],
    ['RECONCILIATION_PARTIAL', 'slhBill.reconciliationStatus.PARTIAL'],
    ['RECONCILIATION_FULL', 'slhBill.reconciliationStatus.COMPLETED'],
  ])
})

test('七个页签互斥：任一维度生效时另一个维度固定为 ALL', () => {
  for (const item of containerStatusFilterDefinitions) {
    assert.equal(item.bindingState === 'ALL' || item.reconciliationState === 'ALL', true, item.value)
  }
  assert.deepEqual(resolveContainerStatusFilter('BINDING_PARTIAL'), {
    value: 'BINDING_PARTIAL',
    labelKey: 'containerPage.bindingPartial',
    bindingState: 'PARTIAL',
    reconciliationState: 'ALL',
  })
  assert.deepEqual(resolveContainerStatusFilter('RECONCILIATION_FULL'), {
    value: 'RECONCILIATION_FULL',
    labelKey: 'slhBill.reconciliationStatus.COMPLETED',
    bindingState: 'ALL',
    reconciliationState: 'FULL',
  })
  assert.equal(resolveContainerStatusFilter('EMPTY'), undefined)
})

test('页签计数只取自己维度：全部取总数，绑定取绑定分布，对账取对账分布', () => {
  const source = {
    bindingCounts: [
      { value: 'ALL', count: 39 },
      { value: 'FULL', count: 16 },
      { value: 'PARTIAL', count: 23 },
      { value: 'NONE', count: 0 },
    ],
    reconciliationCounts: [
      { value: 'ALL', count: 39 },
      { value: 'FULL', count: 0 },
      { value: 'PARTIAL', count: 1 },
      { value: 'NONE', count: 38 },
    ],
  }
  const count = (value: string) => resolveContainerStatusCount(resolveContainerStatusFilter(value)!, source)
  assert.equal(count('ALL'), 39)
  assert.equal(count('BINDING_FULL'), 16)
  assert.equal(count('BINDING_PARTIAL'), 23)
  assert.equal(count('BINDING_NONE'), 0)
  assert.equal(count('RECONCILIATION_NONE'), 38)
  assert.equal(count('RECONCILIATION_PARTIAL'), 1)
  assert.equal(count('RECONCILIATION_FULL'), 0)
})

test('计数缺失时回落为 0，不把未返回的维度当成有数据', () => {
  assert.equal(resolveContainerStatusCount(resolveContainerStatusFilter('RECONCILIATION_FULL')!, {
    bindingCounts: [],
    reconciliationCounts: [],
  }), 0)
  assert.equal(resolveContainerStatusCount(resolveContainerStatusFilter('ALL')!, {
    bindingCounts: [],
    reconciliationCounts: [{ value: 'ALL', count: 7 }],
  }), 7)
})
