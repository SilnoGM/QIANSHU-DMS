import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
// eslint-disable-next-line test/no-import-node-test -- 组件源码契约使用 Node.js 内置 runner。
import test from 'node:test'

function readRelativeSource(relativePath: string): string {
  return readFileSync(new URL(relativePath, import.meta.url), 'utf8')
}

test('QsSearchInput 统一用 normalizeSearchKeyword 收敛提交值', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )

  assert.match(source, /defineOptions\(\{ name: 'QsSearchInput' \}\)/u)
  assert.match(source, /import \{ normalizeSearchKeyword \} from '@\/utils\/search-keyword'/u)
  assert.match(source, /function emitSearch\(\): void/u)
  assert.match(source, /const next = normalizeSearchKeyword\(draft\.value\)/u)
  assert.match(source, /emit\('search', next\)/u)
})

test('QsSearchInput 保留 Enter、按钮与清空三种提交入口', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )

  assert.match(source, /@keyup\.enter="submit"/u)
  assert.match(source, /@click="submit"/u)
  assert.match(source, /@clear="handleClear"/u)
  assert.match(source, /emit\('clear'\)/u)
  assert.match(source, /\sclearable(?:\s|>)/u)
  assert.match(source, /type="text"/u)
  assert.match(source, /enterkeyhint="search"/u)
})

test('QsSearchInput 搜索按钮不得成为所在表单的隐式提交按钮', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )

  // 组件会被放进 FaForm（渲染原生 form）内，未声明 type 的 FaButton 默认是 submit，
  // 点搜索或按 Enter 会触发外层表单保存。
  assert.match(source, /<FaButton[^>]*\stype="button"[^>]*@click="submit"/u)
})

test('QsSearchInput 支持提交式、防抖式与逐键式三种时序', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )

  assert.match(source, /debounce\?: number/u)
  assert.match(source, /submitOnInput\?: boolean/u)
  assert.match(source, /useDebounceFn/u)
  assert.match(source, /props\.submitOnInput/u)
  assert.match(source, /props\.submitOnInput \|\| props\.debounce > 0/u)
  assert.match(source, /props\.debounce > 0/u)
})

test('QsSearchInput 不在受控回写时重复发出搜索', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )

  assert.match(source, /let syncingDraft = false/u)
  assert.match(source, /if \(syncingDraft\) \{/u)
  assert.match(source, /watch\(modelValue, \(value\) => \{/u)
})

test('QsSearchInput 不请求 API，也不承载业务字段', () => {
  const source = readRelativeSource(
    '../../src/components/business/QsSearchInput/index.vue',
  )
  const readme = readRelativeSource(
    '../../src/components/business/QsSearchInput/README.md',
  )

  assert.doesNotMatch(source, /@\/api\/modules|axios|fetch\(/u)
  assert.match(readme, /不请求 API/u)
  assert.match(readme, /normalizeSearchKeyword/u)
})
