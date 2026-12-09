import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
// eslint-disable-next-line test/no-import-node-test -- 结单核算页面契约使用 Node.js 内置 runner。
import test from 'node:test'

const ROOT = new URL('../../src/views/operations/sales-orders/', import.meta.url)

test('已完成行的更多菜单提供结单核算，只读角色也有入口', async () => {
  const source = await readFile(new URL('index.vue', ROOT), 'utf8')
  assert.match(source, /import SalesOrderCloseoutModal from '\.\/sales-order-closeout-modal\.vue'/u)
  assert.match(source, /order\.orderStatus === 'COMPLETED'[\s\S]*?label: '结单核算'/u)
  // 菜单项不带左侧图标：与相邻的「详情」保持一致的纯文字菜单。
  assert.doesNotMatch(source, /label: '结单核算',\s*icon/u)
  assert.match(source, /function openSalesOrderCloseout/u)
  assert.match(source, /<FaDropdown\s+v-if="detailMenuItems\(row\)\.length > 0"/u)
  assert.match(source, /只读角色：行内详情 \+ 已完成行「结单核算」下拉/u)
  assert.match(source, /<SalesOrderCloseoutModal[\s\S]*?v-model="closeoutModalVisible"/u)
})

test('结单核算弹窗只读调用聚合接口并覆盖四段与核算汇总', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /salesOrdersApi\.closeout\(/u)
  assert.match(source, /title="结单核算"/u)
  assert.match(source, /销售情况/u)
  assert.match(source, /收款情况/u)
  assert.match(source, /采购情况/u)
  assert.match(source, /结算情况/u)
  assert.match(source, /核算汇总/u)
  assert.match(source, /金流费按销售单只计提一次/u)
  assert.match(source, /结算金额是顺联航结回的净现金，不是费用/u)
  assert.match(source, /resolveCloseoutDifference/u)
  // 弹窗是纯只读视图，不允许出现任何写请求。
  assert.doesNotMatch(source, /\.post\(|\.patch\(|\.put\(|\.delete\(/u)
})

test('采购段展示本单货件成本并标注整单付款口径', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /本单货件采购成本/u)
  assert.match(source, /付款为所属采购单整单口径/u)
  assert.match(source, /整单已付/u)
  assert.match(source, /ownedCostAmount/u)
})
