import { Prisma } from '../../generated/prisma/client'
import {
  buildKeywordSearch,
  escapeLikePattern,
  keywordContains,
  normalizeKeyword,
  sqlKeywordContains,
  sqlKeywordIlike,
} from './keyword-search'

describe('buildKeywordSearch', () => {
  it('返回空搜索对象，不产生任何条件', () => {
    expect(buildKeywordSearch(undefined).isEmpty).toBe(true)
    expect(buildKeywordSearch('   ').isEmpty).toBe(true)
    expect(buildKeywordSearch('   ').variants).toEqual([])
  })

  it('同时保留原文和 NFKC 规范形', () => {
    const search = buildKeywordSearch('  ＡＢＣ１２３  ')
    expect(search.raw).toBe('ＡＢＣ１２３')
    expect(search.normalized).toBe('ABC123')
    expect(search.variants).toEqual(['ＡＢＣ１２３', 'ABC123'])
  })

  it('简体查询生成繁体候选', () => {
    const search = buildKeywordSearch('陈先生')
    expect(search.variants).toEqual(expect.arrayContaining(['陈先生', '陳先生']))
  })

  it('繁体查询归一为简体规范形', () => {
    const search = buildKeywordSearch('陳先生')
    expect(search.normalized).toBe('陳先生')
    expect(search.variants).toEqual(expect.arrayContaining(['陈先生', '陳先生']))
  })

  it('覆盖多对一繁体候选', () => {
    const search = buildKeywordSearch('头发')
    expect(search.variants).toEqual(expect.arrayContaining(['头发', '頭髮']))
  })

  it('组合替换覆盖短语级正确繁体', () => {
    const search = buildKeywordSearch('头发')
    expect(search.variants).toEqual(expect.arrayContaining(['頭髮', '頭發', '头髮']))
  })

  it('同时覆盖默认繁体与地区异体', () => {
    const search = buildKeywordSearch('后台')
    expect(search.variants).toEqual(expect.arrayContaining(['後台', '後臺']))
  })

  it('覆盖干字的全部繁体候选', () => {
    const search = buildKeywordSearch('干')
    expect(search.variants).toEqual(expect.arrayContaining(['干', '幹', '乾']))
  })

  it('ASCII 关键词只产生一个变体', () => {
    const search = buildKeywordSearch('QS-2026-001')
    expect(search.variants).toEqual(['QS-2026-001'])
  })

  it('短语例外不会被逐字转换', () => {
    const search = buildKeywordSearch('乾隆')
    expect(search.variants).toContain('乾隆')
    expect(search.variants).not.toContain('干隆')
  })

  it('遵守变体上限', () => {
    const search = buildKeywordSearch('后台关系', { maxVariants: 4 })
    expect(search.variants.length).toBeLessThanOrEqual(4)
  })

  it('超长关键词跳过组合替换但保留核心变体', () => {
    const search = buildKeywordSearch('后'.repeat(40))
    expect(search.variants.length).toBeLessThanOrEqual(16)
    expect(search.variants).toContain('后'.repeat(40))
    expect(search.variants).toContain('後'.repeat(40))
  })

  it('可以关闭繁体候选', () => {
    const search = buildKeywordSearch('后台', { includeTraditionalCandidates: false })
    expect(search.variants).toEqual(expect.arrayContaining(['后台', '後臺']))
    expect(search.variants).not.toContain('後台')
  })
})

describe('normalizeKeyword', () => {
  it('折叠空白并执行 NFKC', () => {
    expect(normalizeKeyword('  Ａ　Ｂ  ')).toBe('A B')
  })
})

describe('query helpers', () => {
  it('构造 Prisma contains 条件', () => {
    expect(keywordContains('陳先生')).toEqual({
      contains: '陳先生',
      mode: 'insensitive',
    })
  })

  it('转义 LIKE 通配符', () => {
    expect(escapeLikePattern('50%_a\\b')).toBe('50\\%\\_a\\\\b')
  })

  it('空变体生成恒假条件，避免意外全表匹配', () => {
    const contains = sqlKeywordContains(Prisma.sql`"name"`, [])
    const ilike = sqlKeywordIlike(Prisma.sql`"name"`, [])
    expect(contains.sql).toBe('FALSE')
    expect(ilike.sql).toBe('FALSE')
  })
})
