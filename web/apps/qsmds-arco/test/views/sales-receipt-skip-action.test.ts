import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 静态守卫列表与详情两个入口的过流程/退回行为。
import test from 'node:test'

const indexSource = readFileSync(new URL('../../src/views/workbenches/sales-receipts/index.vue', import.meta.url), 'utf8')
const detailSource = readFileSync(new URL('../../src/views/workbenches/sales-receipts/receipt-detail.vue', import.meta.url), 'utf8')
const locale = JSON.parse(readFileSync(new URL('../../src/locales/lang/salesReceipt/zh-cn.json', import.meta.url), 'utf8')) as Record<string, string>

test('待发群列表只在有审核权限时提供过流程，并先弹窗确认再提交', () => {
  assert.match(indexSource, /const canReview = computed\(\(\) => auth\('sales-receipts:review'\)\)/u)
  assert.match(indexSource, /v-if="row\.status === 'PENDING_REVIEW' && canReview"[\s\S]{0,400}requestRowAction\('skip', row\)/u)
  assert.match(indexSource, /salesReceiptsApi\.skipVoucher\(item\.id, payload/u)
  assert.match(indexSource, /salesReceipt\.skipVoucherConfirm/u)
  assert.match(indexSource, /salesReceipt\.skipVoucherIrreversible/u)
})

test('待确认列表提供退回待发群，同样要求审核权限并二次确认', () => {
  assert.match(indexSource, /v-else-if="row\.status === 'PENDING_CONFIRM' && canReview"[\s\S]{0,400}requestRowAction\('reopen', row\)/u)
  assert.match(indexSource, /salesReceiptsApi\.reopenVoucher\(item\.id, payload/u)
  assert.match(indexSource, /salesReceipt\.reopenVoucherConfirm/u)
  assert.match(indexSource, /salesReceipt\.reopenVoucherWarning/u)
})

test('详情页提供过流程与退回入口，并按跳过标记区分进度与待确认提示', () => {
  assert.match(detailSource, /prepare\('skip'\)/u)
  assert.match(detailSource, /prepare\('reopen'\)/u)
  assert.match(detailSource, /salesReceiptsApi\.skipVoucher\(item\.id, \{ expectedVersion: item\.version \}/u)
  assert.match(detailSource, /salesReceiptsApi\.reopenVoucher\(item\.id, \{ expectedVersion: item\.version \}/u)
  assert.match(detailSource, /voucherSendSkipped \? 'salesReceipt\.progress\.voucherSkipped' : 'salesReceipt\.progress\.voucherSent'/u)
  assert.match(detailSource, /voucherSendSkipped \? 'salesReceipt\.awaitingConfirmSkipped' : 'salesReceipt\.awaitingConfirm'/u)
})

test('过流程文案明确不发送企业微信且不可退回待发群', () => {
  assert.equal(locale['salesReceipt.skipVoucher'], '过流程')
  assert.match(locale['salesReceipt.skipVoucherIntro'], /不发送企业微信群通知/u)
  assert.match(locale['salesReceipt.skipVoucherIrreversible'], /不能退回待发群/u)
  assert.match(locale['salesReceipt.voucherPdfCannotSend'], /或直接过流程/u)
})

test('退回待发群文案说明可重新处理并会清除本次处理证据', () => {
  assert.equal(locale['salesReceipt.reopenVoucher'], '退回待发群')
  assert.match(locale['salesReceipt.reopenVoucherIntro'], /可重新发送水单或过流程/u)
  assert.match(locale['salesReceipt.reopenVoucherWarning'], /处理人与时间会被清除/u)
})
