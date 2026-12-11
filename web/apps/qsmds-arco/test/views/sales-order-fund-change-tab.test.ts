import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 资金账户变更页签契约使用 Node.js 内置 runner。
import test from 'node:test'

const ROOT = new URL('../../src/views/operations/sales-orders/', import.meta.url)

test('资金账户变更页签按批次展示业务流水，并同时给出个人与业务净额', async () => {
  const source = await readFile(new URL('sales-order-fund-change-tab.vue', ROOT), 'utf8')
  assert.match(source, /salesOrdersApi\.fundChanges\(/u)
  assert.match(source, /本单出单人个人账户净额/u)
  assert.match(source, /业务资金净额/u)
  assert.match(source, /data\.totals\.personal\.netCny/u)
  assert.match(source, /data\.totals\.business\.netCny/u)
  assert.match(source, /FUND_CHANGE_CATEGORY_OPTIONS/u)
  assert.match(source, /QsStatusSwitchToolbar/u)
  assert.match(source, /:items="categoryItems"/u)
  assert.doesNotMatch(source, /FUND_CHANGE_DIRECTION_OPTIONS|directionItems|directionModel/u)
  assert.match(source, /buildHiddenCategoryMessage/u)
  assert.match(source, /加载更多/u)
})

test('资金账户变更页签把账户分录折叠在批次内，并保留备货采购与原单参考区', async () => {
  const source = await readFile(new URL('sales-order-fund-change-tab.vue', ROOT), 'utf8')
  assert.match(source, /展开（/u)
  assert.match(source, /收起/u)
  assert.match(source, /i-lucide:chevron-down/u)
  assert.match(source, /备货采购整单付款（不计入本单净额）/u)
  assert.match(source, /原单转出参考（不计入本单账户）/u)
  assert.match(source, /原单出单人姓名与金额/u)
  assert.match(source, /describeFundChangeReversal/u)
  assert.match(source, /账户分录/u)
  assert.match(source, /来源信息/u)
  assert.match(source, /冲正原因/u)
  assert.match(source, /directionAccent/u)
})

test('资金账户变更页签只读、懒加载并在切走时取消请求', async () => {
  const source = await readFile(new URL('sales-order-fund-change-tab.vue', ROOT), 'utf8')
  assert.match(source, /watch\(\(\) => props\.active/u)
  assert.match(source, /onBeforeUnmount\(reset\)/u)
  // 只允许调用 fundChanges 读取；不引入保存/作废等写方法。
  assert.doesNotMatch(source, /salesOrdersApi\.(?!fundChanges\b)\w+/u)
  assert.doesNotMatch(source, /\bclient\.(?:post|patch|put|delete)\(/u)
  assert.doesNotMatch(source, /max-h-\d+/u)
})
