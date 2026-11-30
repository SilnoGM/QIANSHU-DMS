import { ST_CHARACTERS } from './data/opencc-st-characters.generated'
import { TS_CHARACTERS } from './data/opencc-ts-characters.generated'
import { TS_PHRASES } from './data/opencc-ts-phrases.generated'

/**
 * 解析 OpenCC 的 `键 值|键 值` 词典格式。
 * 词典在模块加载时一次性建表，查询期只做内存查找。
 */
function parseDictionary(data: string): ReadonlyMap<string, string> {
  const dictionary = new Map<string, string>()
  for (const entry of data.split('|')) {
    const separator = entry.indexOf(' ')
    if (separator <= 0) {
      continue
    }
    dictionary.set(entry.slice(0, separator), entry.slice(separator + 1))
  }
  return dictionary
}

const TS_CHARACTER_MAP = parseDictionary(TS_CHARACTERS)
const ST_CHARACTER_MAP = parseDictionary(ST_CHARACTERS)
const TS_PHRASE_MAP = parseDictionary(TS_PHRASES)

/** 短语例外的最大长度在 OpenCC 数据中固定为 10 个字符。 */
const MAX_PHRASE_LENGTH = 10

/**
 * 简体 -> 全部繁体候选。
 * TSCharacters 是繁 -> 简的多对一映射，反转后即可得到简体字的候选繁体字；
 * 同一个简体字最多对应 5 个候选（例如 `发` -> 發/髮）。
 */
const TRADITIONAL_CANDIDATES = (() => {
  const candidates = new Map<string, string[]>()
  for (const [traditional, simplified] of TS_CHARACTER_MAP) {
    const values = candidates.get(simplified)
    if (values === undefined) {
      candidates.set(simplified, [traditional])
    } else if (!values.includes(traditional)) {
      values.push(traditional)
    }
  }
  return candidates
})()

function replaceCharacters(
  value: string,
  dictionary: ReadonlyMap<string, string>,
): string {
  let result = ''
  for (const character of value) {
    result += dictionary.get(character) ?? character
  }
  return result
}

/**
 * 繁体（含地区异体）规范化为简体。
 *
 * 短语例外必须与字符映射在同一次扫描中完成：如果先替换短语再做逐字转换，
 * `乾隆` 会先命中短语表、随后又被字符表转成 `干隆`。这里优先匹配最长短语，
 * 命中后整段输出，未命中才逐字转换。
 */
export function toSimplified(value: string): string {
  const characters = Array.from(value)
  let result = ''

  for (let index = 0; index < characters.length;) {
    let matchedPhrase = false
    const maximumLength = Math.min(MAX_PHRASE_LENGTH, characters.length - index)
    for (let length = maximumLength; length >= 1; length -= 1) {
      const phrase = characters.slice(index, index + length).join('')
      const simplified = TS_PHRASE_MAP.get(phrase)
      if (simplified !== undefined) {
        result += simplified
        index += length
        matchedPhrase = true
        break
      }
    }
    if (!matchedPhrase) {
      const character = characters[index]
      result += TS_CHARACTER_MAP.get(character) ?? character
      index += 1
    }
  }

  return result
}

/** 简体 -> OpenCC 默认繁体；用于生成“最可能”的整体繁体变体。 */
export function toTraditionalDefault(value: string): string {
  return replaceCharacters(value, ST_CHARACTER_MAP)
}

/** 返回一个简体字的全部繁体候选（不含简体本身）。 */
export function traditionalCandidates(character: string): readonly string[] {
  return TRADITIONAL_CANDIDATES.get(character) ?? []
}

export const SEARCH_DICTIONARY_COUNTS = {
  tsCharacters: TS_CHARACTER_MAP.size,
  stCharacters: ST_CHARACTER_MAP.size,
  tsPhrases: TS_PHRASE_MAP.size,
} as const
