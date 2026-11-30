import { SEARCH_DICTIONARY_COUNTS, toSimplified, toTraditionalDefault, traditionalCandidates } from './search-dictionary'

describe('search dictionary', () => {
  it('加载固定版本的 OpenCC 词典并保持条数稳定', () => {
    expect(SEARCH_DICTIONARY_COUNTS).toEqual({
      tsCharacters: 3512,
      stCharacters: 3881,
      tsPhrases: 477,
    })
  })

  it('把常见繁体转换为简体', () => {
    expect(toSimplified('陳先生')).toBe('陈先生')
    expect(toSimplified('頭髮')).toBe('头发')
    expect(toSimplified('後臺')).toBe('后台')
    expect(toSimplified('裡面')).toBe('里面')
  })

  it('应用短语例外，避免乾隆被逐字转成干隆', () => {
    expect(toSimplified('乾隆')).toBe('乾隆')
    expect(toSimplified('乾坤')).toBe('乾坤')
    expect(toSimplified('乾乾淨淨')).toBe('干干净净')
  })

  it('生成 OpenCC 默认繁体', () => {
    // STCharacters 只保证逐字默认值，`发` 的默认是 `發`；短语级正确写法由搜索变体的组合替换补齐。
    expect(toTraditionalDefault('头发')).toBe('頭發')
    expect(toTraditionalDefault('后台')).toBe('後臺')
    expect(toTraditionalDefault('干')).toBe('幹')
  })

  it('返回简体字的全部繁体候选', () => {
    expect(traditionalCandidates('发')).toEqual(expect.arrayContaining(['發', '髮']))
    expect(traditionalCandidates('干')).toEqual(expect.arrayContaining(['乾', '幹']))
    expect(traditionalCandidates('台')).toEqual(expect.arrayContaining(['臺', '檯', '颱']))
    expect(traditionalCandidates('a')).toEqual([])
  })
})
