import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 图片预览层级契约使用 Node.js 内置 runner。
import test from 'node:test'

function readRelativeSource(relativePath: string): string {
  return readFileSync(new URL(relativePath, import.meta.url), 'utf8')
}

test('图片预览固定在业务最高层之上的终态层级', () => {
  const contentSource = readRelativeSource(
    '../../../../packages/components/src/basic/image-preview/dialog/DialogContent.vue',
  )

  // 遮罩与全屏内容都必须压过业务最高档 3000，否则抬高弹窗内的预览会掉到下面。
  assert.match(contentSource, /<DialogOverlay class="z-4000" \/>/u)
  assert.match(contentSource, /fixed inset-0 z-4000/u)
  assert.doesNotMatch(contentSource, /z-2000/u)
})
