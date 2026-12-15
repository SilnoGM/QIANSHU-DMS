import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 产品批量统计纯逻辑使用 Node.js 内置 runner。
import test from 'node:test'

import {
  buildProductBatchStatisticsRequest,
  countProductBatchStatisticsChanges,
  summarizeProductBatchStatistics,
  targetExcludeFromSalesReport,
} from '../../src/views/admin/product-management/list/product-batch-statistics.logic'

const PRODUCTS = [
  { id: '11111111-1111-4111-8111-111111111111', excludeFromSalesReport: false },
  { id: '22222222-2222-4222-8222-222222222222', excludeFromSalesReport: true },
  { id: '33333333-3333-4333-8333-333333333333', excludeFromSalesReport: false },
] as const

test('汇总已选产品当前参与/不参与统计数量', () => {
  assert.deepEqual(summarizeProductBatchStatistics(PRODUCTS), {
    selectedCount: 3,
    participatingCount: 2,
    excludedCount: 1,
  })
  assert.deepEqual(summarizeProductBatchStatistics([]), {
    selectedCount: 0,
    participatingCount: 0,
    excludedCount: 0,
  })
})

test('目标选择映射到布尔值并统计实际变更数量', () => {
  assert.equal(targetExcludeFromSalesReport('exclude'), true)
  assert.equal(targetExcludeFromSalesReport('participate'), false)
  assert.equal(countProductBatchStatisticsChanges(PRODUCTS, 'exclude'), 2)
  assert.equal(countProductBatchStatisticsChanges(PRODUCTS, 'participate'), 1)
  assert.equal(countProductBatchStatisticsChanges(
    [{ id: PRODUCTS[0].id, excludeFromSalesReport: true }],
    'exclude',
  ), 0)
})

test('批量请求包含全部已选 id 与目标标记', () => {
  assert.deepEqual(buildProductBatchStatisticsRequest(PRODUCTS, 'exclude'), {
    productIds: PRODUCTS.map(product => product.id),
    excludeFromSalesReport: true,
  })
  assert.deepEqual(buildProductBatchStatisticsRequest(PRODUCTS, 'participate'), {
    productIds: PRODUCTS.map(product => product.id),
    excludeFromSalesReport: false,
  })
})
