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

test('弹窗结论先行：订单摘要与核算汇总在页签之前，明细进入五个页签', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  const summaryIndex = source.indexOf('毛利（CNY，参考）')
  const tabsIndex = source.indexOf('<FaTabs')
  assert.ok(summaryIndex >= 0, '应存在毛利汇总卡')
  assert.ok(tabsIndex > summaryIndex, '核算汇总必须排在页签之前')
  assert.match(source, /<FaTabs[\s\S]*?v-model="activeTab"[\s\S]*?:list="tabItems"/u)
  assert.match(source, /label: '销售情况'/u)
  assert.match(source, /label: '采购情况'/u)
  assert.match(source, /label: '收款情况'/u)
  assert.match(source, /label: '结算情况'/u)
  assert.match(source, /label: '开发票成本'/u)
  assert.match(source, /<template #invoices>/u)
  // 切换页签后正文回到顶部，避免新页签从中间开始显示。
  assert.match(source, /watch\(activeTab, resetBodyScroll/u)
  // UnoCSS 的 space-y 规则包在 :where() 里（零特异性），子元素上的 m-0 会把间距归零；
  // 本弹窗统一用 space-y 控制垂直节奏，禁止再出现 m-0。
  assert.doesNotMatch(source, /\bm-0\b/u)
  // 弹窗只提供一条阅读流，不再在弹窗内部嵌套可滚动付款列表。
  assert.doesNotMatch(source, /max-h-\d+/u)
})

test('结单核算弹窗只读调用聚合接口并复用统一金额组件', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /salesOrdersApi\.closeout\(/u)
  assert.match(source, /title="结单核算"/u)
  assert.match(source, /resolveCloseoutDifference/u)
  assert.match(source, /buildCloseoutCostRows/u)
  assert.match(source, /sumCloseoutCostCny/u)
  assert.match(source, /resolveCloseoutAmountTone/u)
  // 弹窗是纯只读视图，不允许出现任何写请求。
  assert.doesNotMatch(source, /\.post\(|\.patch\(|\.put\(|\.delete\(/u)
})

test('采购段展示本单货件成本并标注整单付款口径', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /本单货件采购成本/u)
  assert.match(source, /整单口径/u)
  assert.match(source, /所属采购单整单已付/u)
  assert.match(source, /ownedCostAmount/u)
})

test('毛利金额旁内联展示服务端毛利率，收入为零时不显示', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  // 口径由服务端给出（毛利 ÷ 收入），前端只负责展示，不重复计算。
  assert.match(source, /data\.closeout\.grossMarginPercent/u)
  // 展示形态固定为金额后的全角括号文本。
  assert.match(source, /（毛利率 \{\{ data\.closeout\.grossMarginPercent \}\}%）/u)
  assert.match(source, /tabular-nums/u)
})

test('结算段不重复展示整单销售额快照，金流费按整单一次呈现', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.doesNotMatch(source, /整单销售额/u)
  assert.match(source, /金流费（CNY，整单一次）/u)
  assert.match(source, /paymentFeeOnceCny/u)
  assert.match(source, /结算金额是顺联航结回的净现金/u)
})

test('结算情况之后提供资金账户变更页签，懒加载独立组件', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /label: '资金账户变更'/u)
  assert.match(source, /SalesOrderFundChangeTab/u)
  assert.match(source, /<template #funds>/u)
  assert.match(source, /:active="activeTab === 'funds'"/u)
})

test('NTD 杂费、结算金额与台币杂费折算卡展示整行/本单归属提示', async () => {
  const source = await readFile(new URL('sales-order-closeout-modal.vue', ROOT), 'utf8')
  assert.match(source, /buildNtdAttributionHint/u)
  assert.match(source, /buildSettlementAmountAttributionHint/u)
  assert.match(source, /buildSurchargeCnyHint/u)
  assert.match(source, /ntdAttributionHint/u)
  assert.match(source, /settlementAttributionHint/u)
  assert.match(source, /surchargeCnyHint/u)
})
