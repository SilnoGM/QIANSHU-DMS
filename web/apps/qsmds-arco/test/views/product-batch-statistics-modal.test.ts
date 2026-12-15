import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 批量统计弹窗契约使用 Node.js 内置 runner。
import test from 'node:test'

function readComponent(filename: string): string {
  return readFileSync(new URL(
    `../../src/views/admin/product-management/list/${filename}`,
    import.meta.url,
  ), 'utf8')
}

const modalSource = readComponent('product-batch-statistics-modal.vue')

test('批量统计弹窗提供明确的参与/不参与二选一与跳过提示', () => {
  assert.match(modalSource, /<QsGenericModal/u)
  assert.match(modalSource, /title="批量设置是否统计"/u)
  assert.match(modalSource, /size="sm"/u)
  assert.match(modalSource, /role="radiogroup"/u)
  assert.match(modalSource, /role="radio"/u)
  assert.match(modalSource, /参与报表统计/u)
  assert.match(modalSource, /不参与报表统计/u)
  assert.match(modalSource, /跳过/u)
  assert.match(modalSource, /aria-live="polite"/u)
  assert.match(modalSource, /确认设置/u)
  assert.match(modalSource, /取消/u)
})

test('批量统计弹窗调用专用原子接口并在成功后提示、关闭与刷新', () => {
  assert.match(modalSource, /productsApi\.batchUpdateReportStatistics/u)
  assert.match(modalSource, /useQsToast/u)
  assert.match(modalSource, /emit\('closed',/u)
  assert.match(modalSource, /emit\('update:modelValue', false\)/u)
  assert.match(modalSource, /requestId/u)
  assert.doesNotMatch(modalSource, /productMediaApi/)
})
