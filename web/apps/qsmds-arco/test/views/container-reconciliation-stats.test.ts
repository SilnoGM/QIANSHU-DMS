import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 与柜次领域其它纯逻辑测试保持一致。
import test from 'node:test'
import {
  CONTAINER_RECONCILED_ROW_CLASS,
  containerReconciliationFilterDefinitions,
  resolveContainerReconciliationStats,
} from '../../src/views/workbenches/containers/reconciliation-stats.logic'

test('全部明细都已被已完成批次覆盖时显示完全对账并以绿色呈现', () => {
  assert.deepEqual(resolveContainerReconciliationStats(10, 10), {
    state: 'ALL',
    reconciled: 10,
    total: 10,
    labelKey: 'slhBill.reconciliationStatus.COMPLETED',
    toneClass: 'text-emerald-600 dark:text-emerald-400',
    tagClass: 'text-emerald-700 border-emerald-500/30 bg-emerald-500/10 dark:text-emerald-300',
  })
})

test('部分明细已对账以琥珀色呈现，任意一行未对账都不能算完全对账', () => {
  for (const [reconciled, total] of [[7, 10], [1, 2], [9, 10]] as const) {
    const stats = resolveContainerReconciliationStats(reconciled, total)
    assert.equal(stats.state, 'PARTIAL')
    assert.equal(stats.reconciled, reconciled)
    assert.equal(stats.total, total)
    assert.equal(stats.labelKey, 'slhBill.reconciliationStatus.PARTIAL')
    assert.equal(stats.toneClass, 'text-amber-600 dark:text-amber-400')
    assert.equal(stats.tagClass, 'text-amber-700 border-amber-500/30 bg-amber-500/10 dark:text-amber-300')
  }
})

test('没有任何已对账行时显示未对账并以红色呈现', () => {
  const stats = resolveContainerReconciliationStats(0, 10)
  assert.equal(stats.state, 'NONE')
  assert.equal(stats.labelKey, 'slhBill.reconciliationStatus.PENDING')
  assert.equal(stats.toneClass, 'text-destructive')
  assert.equal(stats.tagClass, 'text-destructive border-destructive/30 bg-destructive/10')
})

test('空柜并入未对账，保证三态并集覆盖全部柜次', () => {
  const stats = resolveContainerReconciliationStats(0, 0)
  assert.equal(stats.state, 'NONE')
  assert.equal(stats.reconciled, 0)
  assert.equal(stats.total, 0)
  assert.equal(stats.labelKey, 'slhBill.reconciliationStatus.PENDING')
})

test('异常行数收敛到可展示范围，不出现已对账超过总行数', () => {
  const stats = resolveContainerReconciliationStats(5, 3)
  assert.equal(stats.reconciled, 3)
  assert.equal(stats.total, 3)
  assert.equal(stats.state, 'ALL')
  assert.equal(resolveContainerReconciliationStats(-1, 3).reconciled, 0)
  const empty = resolveContainerReconciliationStats(2, -3)
  assert.equal(empty.total, 0)
  assert.equal(empty.state, 'NONE')
})

test('页签顺序与文案复用账单域三态，不另造一套叫法', () => {
  assert.deepEqual(containerReconciliationFilterDefinitions, [
    { value: 'ALL', labelKey: 'slhBill.reconciliationStatus.all' },
    { value: 'NONE', labelKey: 'slhBill.reconciliationStatus.PENDING' },
    { value: 'PARTIAL', labelKey: 'slhBill.reconciliationStatus.PARTIAL' },
    { value: 'FULL', labelKey: 'slhBill.reconciliationStatus.COMPLETED' },
  ])
})

test('已对账行浅绿底覆盖普通列、固定列与深色模式', () => {
  assert.match(CONTAINER_RECONCILED_ROW_CLASS, /bg-emerald-50/u)
  assert.match(CONTAINER_RECONCILED_ROW_CLASS, /data-pinned/u)
  assert.match(CONTAINER_RECONCILED_ROW_CLASS, /dark:/u)
})

test('对账统计组件与绑定统计同构：两行、右对齐、标签承载文案', async () => {
  const source = await readFile(new URL('../../src/views/workbenches/containers/container-reconciliation-stats.vue', import.meta.url), 'utf8')
  assert.match(source, /<FaTag/u)
  assert.match(source, /:class="stats\.tagClass"/u)
  assert.match(source, /:class="stats\.toneClass"/u)
  assert.match(source, /flex-col/u)
  assert.match(source, /items-end/u)
  assert.match(source, /qs-type-data font-semibold/u)
})
