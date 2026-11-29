import assert from 'node:assert/strict'
// eslint-disable-next-line test/no-import-node-test -- 简繁搜索纯函数使用 Node.js 内置 runner。
import test from 'node:test'
import {
  buildSearchVariants,
  comboboxSearchFilter,
  createSearchMatcher,
  matchesSearchKeyword,
  normalizeSearchKeyword,
  toSimplified,
} from '../../src/utils/search-keyword'

test('客户端词典把常见繁体转换为简体', () => {
  assert.equal(toSimplified('陳先生'), '陈先生')
  assert.equal(toSimplified('頭髮'), '头发')
  assert.equal(toSimplified('後臺'), '后台')
  assert.equal(toSimplified('乾隆'), '乾隆')
})

test('客户端生成简体与繁体双向变体', () => {
  const simplified = buildSearchVariants('陈先生')
  assert.ok(simplified.includes('陈先生'))
  assert.ok(simplified.includes('陳先生'))

  const traditional = buildSearchVariants('陳先生')
  assert.ok(traditional.includes('陈先生'))
  assert.ok(traditional.includes('陳先生'))

  const hair = buildSearchVariants('头发')
  assert.ok(hair.includes('頭髮'))
})

test('客户端同样覆盖多对一与地区异体', () => {
  const backstage = buildSearchVariants('后台')
  assert.ok(backstage.includes('後台'))
  assert.ok(backstage.includes('後臺'))

  const dry = buildSearchVariants('干')
  assert.ok(dry.includes('幹'))
  assert.ok(dry.includes('乾'))
})

test('ASCII 与全角输入走同一条规范化路径', () => {
  assert.deepEqual(buildSearchVariants('QS-2026-001'), ['QS-2026-001'])
  assert.equal(normalizeSearchKeyword('  Ａ　Ｂ  '), 'A B')
  const fullWidth = buildSearchVariants('ＡＢＣ１２３')
  assert.ok(fullWidth.includes('ＡＢＣ１２３'))
  assert.ok(fullWidth.includes('ABC123'))
})

test('遵守变体上限', () => {
  assert.ok(buildSearchVariants('后台关系', { maxVariants: 4 }).length <= 4)
})

test('内存匹配器支持双向简繁与空关键词', () => {
  assert.equal(matchesSearchKeyword('陈先生', ['陳先生']), true)
  assert.equal(matchesSearchKeyword('陳先生', ['陈先生']), true)
  assert.equal(matchesSearchKeyword('头发', ['頭髮']), true)
  assert.equal(matchesSearchKeyword('', ['任意值']), true)
  assert.equal(matchesSearchKeyword('不存在', ['任意值']), false)
  assert.equal(matchesSearchKeyword('abc', [null, undefined, 'ABC-123']), true)
})

test('匹配器在循环外预编译且忽略大小写', () => {
  const matcher = createSearchMatcher('travel')
  assert.equal(matcher(['Travel Agency']), true)
  assert.equal(matcher([null, 'other']), false)
})

test('组合框 filter 直接复用简繁匹配', () => {
  assert.equal(comboboxSearchFilter('陈', { label: '陳先生' }), true)
  assert.equal(comboboxSearchFilter('陈', { label: '林先生' }), false)
})
