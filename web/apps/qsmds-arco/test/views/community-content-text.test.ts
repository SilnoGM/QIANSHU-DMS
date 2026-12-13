import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 社群正文纯文本提取使用 Node.js 内置 runner 验证。
import test from 'node:test'
import { communityContentText, plainTextToHtml } from '../../src/views/community/content-text'

test('纯文本转 HTML 会转义标签并保留段落', () => {
  assert.equal(
    plainTextToHtml('第一段\n换行\n\n第二段 <script>'),
    '<p>第一段<br>换行</p><p>第二段 &lt;script&gt;</p>',
  )
})

test('无 DOM 环境下从 HTML 提取纯文本', () => {
  assert.equal(
    communityContentText('<p>第一段</p><p>第二段</p>'),
    '第一段 第二段',
  )
  assert.equal(communityContentText('   '), '')
})
