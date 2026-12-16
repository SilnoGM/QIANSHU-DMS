import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 静态守卫订单卡片、确认框、列表页签与详情展示的取消行为。
import test from 'node:test'

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8')
const orderRequestsSource = read('../../src/views/workbenches/sales-receipts/order-receipt-requests.vue')
const modalSource = read('../../src/views/operations/sales-orders/sales-order-records-modal.vue')
const indexSource = read('../../src/views/workbenches/sales-receipts/index.vue')
const detailSource = read('../../src/views/workbenches/sales-receipts/receipt-detail.vue')
const locales = {
  'zh-cn': JSON.parse(read('../../src/locales/lang/salesReceipt/zh-cn.json')) as Record<string, string>,
  'zh-tw': JSON.parse(read('../../src/locales/lang/salesReceipt/zh-tw.json')) as Record<string, string>,
  'en': JSON.parse(read('../../src/locales/lang/salesReceipt/en.json')) as Record<string, string>,
}

test('订单收款卡片只在待发群/待确认且有提交权限时提供取消，并允许已取消申请修改后重提', () => {
  assert.match(orderRequestsSource, /emit\('cancel', item\)/u)
  assert.match(orderRequestsSource, /item\.status === 'PENDING_REVIEW' \|\| item\.status === 'PENDING_CONFIRM'\) && canSubmit/u)
  assert.match(orderRequestsSource, /item\.status === 'REJECTED' \|\| item\.status === 'CANCELLED'\) && canSubmit/u)
  assert.match(modalSource, /@cancel="requestCancelReceipt"/u)
  assert.match(modalSource, /label: '已取消', value: 'CANCELLED'/u)
  assert.match(modalSource, /'APPROVED', 'REJECTED', 'CANCELLED'\]\.includes/u)
  assert.match(modalSource, /receiptCancelTarget\.status === 'PENDING_CONFIRM' && !receiptCancelTarget\.voucherSendSkipped/u)
  assert.match(modalSource, /receiptCancelReason\.length/u)
  assert.match(modalSource, /buildReceiptCancelRequest\(target, receiptCancelReason\.value\)/u)
  assert.match(modalSource, /salesReceiptsApi\.cancel\(request\.orderId, request\.requestId, request\.payload, controller\.signal\)/u)
  assert.match(modalSource, /receiptCancelError\.value = `\$\{getSalesOrderApiFailure\(failure\)\.message\} \$\{t\('salesReceipt\.refreshRequired'\)\}`/u)
})

test('财务列表与详情保留已取消记录并提供取消页签与取消信息', () => {
  assert.match(indexSource, /'APPROVED', 'REJECTED', 'CANCELLED', 'VOIDED'\] as const/u)
  assert.match(indexSource, /'REJECTED' \|\| value === 'CANCELLED'/u)
  assert.match(indexSource, /item\.status === 'CANCELLED'[\s\S]{0,120}text-muted-foreground/u)
  assert.match(indexSource, /row\.original\.cancelledBy/u)
  assert.match(indexSource, /row\.original\.cancelReason/u)
  assert.match(detailSource, /salesReceipt\.progress\.cancelled/u)
  assert.match(detailSource, /item\.status === 'CANCELLED' \? item\.cancelledBy : item\.reviewedBy/u)
  assert.match(detailSource, /detail\.status === 'CANCELLED' \? detail\.cancelReason/u)
  assert.match(detailSource, /traceLabel\.cancelledBy/u)
})

test('三语种均提供取消按钮、确认、原因与状态文案', () => {
  for (const [locale, messages] of Object.entries(locales)) {
    for (const key of [
      'salesReceipt.cancelRequest',
      'salesReceipt.cancelRequestConfirm',
      'salesReceipt.cancelRequestIntro',
      'salesReceipt.cancelRequestWarning',
      'salesReceipt.cancelRequestGroupSentWarning',
      'salesReceipt.cancelReason',
      'salesReceipt.cancelReasonRequired',
      'salesReceipt.cancelReasonPlaceholder',
      'salesReceipt.cancelledAt',
      'salesReceipt.status.CANCELLED',
      'salesReceipt.progress.cancelled',
      'salesReceipt.traceLabel.cancelledBy',
    ]) {
      assert.ok(messages[key]?.trim().length, `${locale} missing ${key}`)
    }
  }
  assert.equal(locales['zh-cn']['salesReceipt.status.CANCELLED'], '已取消')
  assert.match(locales['zh-cn']['salesReceipt.cancelRequestWarning'], /释放待审核金额/u)
  assert.match(locales['zh-cn']['salesReceipt.cancelRequestGroupSentWarning'], /不会撤回/u)
})
