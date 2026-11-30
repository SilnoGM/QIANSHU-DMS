import { ST_CHARACTERS, TS_CHARACTERS, TS_PHRASES } from './search-dictionary.generated'

/**
 * 客户端简繁搜索工具。
 *
 * 算法与 `server/src/infrastructure/search/keyword-search.ts` 保持一致：
 * 服务端负责数据库搜索，客户端负责内存过滤与组合框过滤；两份黄金用例相同，
 * 修改任何一侧都必须同步另一侧。
 */

const DEFAULT_MAX_VARIANTS = 16
const DEFAULT_MAX_VARIANT_SOURCE_LENGTH = 32
const MAX_PHRASE_LENGTH = 10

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

const TRADITIONAL_CANDIDATES = (() => {
  const candidates = new Map<string, string[]>()
  for (const [traditional, simplified] of TS_CHARACTER_MAP) {
    const values = candidates.get(simplified)
    if (values === undefined) {
      candidates.set(simplified, [traditional])
    }
    else if (!values.includes(traditional)) {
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

/** 繁体规范化为简体；短语例外与字符映射在同一次扫描中完成。 */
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

export function normalizeSearchKeyword(value: string): string {
  return value.normalize('NFKC').replace(/\s+/gu, ' ').trim()
}

/**
 * 生成简繁等价变体，顺序与服务端一致：
 * 原文 -> NFKC -> 简体规范形 -> 默认繁体形 -> 单字替换 -> 组合替换。
 */
export function buildSearchVariants(
  raw: string,
  options: { maxVariants?: number } = {},
): readonly string[] {
  const rawValue = raw.trim()
  if (rawValue.length === 0) {
    return []
  }

  const normalized = normalizeSearchKeyword(rawValue)
  const maxVariants = Number.isSafeInteger(options.maxVariants)
    && (options.maxVariants as number) > 0
    ? options.maxVariants as number
    : DEFAULT_MAX_VARIANTS
  const variants = new Set<string>()

  function add(value: string): boolean {
    if (value.length === 0 || variants.size >= maxVariants) {
      return variants.size < maxVariants
    }
    variants.add(value)
    return variants.size < maxVariants
  }

  add(rawValue)
  add(normalized)

  if (/[^\x20-\x7E]/u.test(normalized)) {
    const simplified = toSimplified(normalized)
    add(simplified)
    add(replaceCharacters(simplified, ST_CHARACTER_MAP))

    if (
      Array.from(simplified).length <= DEFAULT_MAX_VARIANT_SOURCE_LENGTH
      && variants.size < maxVariants
    ) {
      addTraditionalCandidates(simplified, variants, maxVariants)
    }
  }

  return [...variants]
}

function addTraditionalCandidates(
  simplified: string,
  variants: Set<string>,
  maxVariants: number,
): void {
  const characters = Array.from(simplified)
  const positions = characters
    .map((character, index) => ({
      index,
      candidates: TRADITIONAL_CANDIDATES.get(character) ?? [],
    }))
    .filter(position => position.candidates.length > 0)

  if (positions.length === 0 || variants.size >= maxVariants) {
    return
  }

  function tryAdd(value: string): boolean {
    if (variants.size >= maxVariants) {
      return false
    }
    variants.add(value)
    return variants.size < maxVariants
  }

  for (const position of positions) {
    for (const candidate of position.candidates) {
      const next = [...characters]
      next[position.index] = candidate
      if (!tryAdd(next.join(''))) {
        return
      }
    }
  }

  if (positions.length < 2 || variants.size >= maxVariants) {
    return
  }

  const combination = [...characters]

  function search(depth: number, changed: number): boolean {
    if (variants.size >= maxVariants) {
      return false
    }
    if (depth === positions.length) {
      return changed >= 2 ? tryAdd(combination.join('')) : true
    }

    const position = positions[depth]
    const original = combination[position.index]

    if (!search(depth + 1, changed)) {
      combination[position.index] = original
      return false
    }
    for (const candidate of position.candidates) {
      combination[position.index] = candidate
      if (!search(depth + 1, changed + 1)) {
        combination[position.index] = original
        return false
      }
    }
    combination[position.index] = original
    return true
  }

  search(0, 0)
}

function normalizeForMatch(value: string): string {
  return value.normalize('NFKC').toLowerCase()
}

/**
 * 预编译关键词匹配器：在列表循环外调用一次，避免每行重复生成变体。
 */
export function createSearchMatcher(
  keyword: string,
): (values: readonly (null | string | undefined)[]) => boolean {
  const variants = buildSearchVariants(keyword).map(normalizeForMatch)
  if (variants.length === 0) {
    return () => true
  }

  return values => values.some((value) => {
    if (value === null || value === undefined) {
      return false
    }
    const haystack = normalizeForMatch(value)
    return variants.some(variant => haystack.includes(variant))
  })
}

export function matchesSearchKeyword(
  keyword: string,
  values: readonly (null | string | undefined)[],
): boolean {
  return createSearchMatcher(keyword)(values)
}

/** FaCombobox 的 filter 签名：只按选项展示名匹配。 */
export function comboboxSearchFilter(
  searchValue: string,
  option: { label: string },
): boolean {
  return matchesSearchKeyword(searchValue, [option.label])
}
