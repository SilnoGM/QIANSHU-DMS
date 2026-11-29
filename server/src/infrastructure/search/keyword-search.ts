import { Prisma } from '../../generated/prisma/client'
import {
  toSimplified,
  toTraditionalDefault,
  traditionalCandidates,
} from './search-dictionary'

export const DEFAULT_MAX_KEYWORD_VARIANTS = 16
/** 超过该长度的关键词不再做组合替换：长备注的组合爆炸没有业务收益。 */
export const DEFAULT_MAX_VARIANT_SOURCE_LENGTH = 32

export interface KeywordSearchOptions {
  readonly maxVariants?: number
  readonly maxVariantSourceLength?: number
  /** regions 等已经统一存简体的场景可以关闭 S->T 候选，保持原有排名逻辑。 */
  readonly includeTraditionalCandidates?: boolean
}

export interface KeywordSearch {
  /** 原始 trim 值；承运商单号等必须保持全半角字符身份。 */
  readonly raw: string
  /** NFKC + 空白折叠 + trim。 */
  readonly normalized: string
  readonly variants: readonly string[]
  readonly isEmpty: boolean
}

const EMPTY_KEYWORD_SEARCH: KeywordSearch = Object.freeze({
  raw: '',
  normalized: '',
  variants: Object.freeze([]),
  isEmpty: true,
})

/**
 * 关键词统一入口。
 *
 * 变体顺序固定为：原文 -> NFKC -> 简体规范形 -> 默认繁体形 -> 单字替换 -> 组合替换。
 * 调用方只需把 variants 展开成 OR 条件，不需要理解简繁差异。
 */
export function buildKeywordSearch(
  raw: string | undefined | null,
  options: KeywordSearchOptions = {},
): KeywordSearch {
  const rawValue = typeof raw === 'string' ? raw.trim() : ''
  if (rawValue.length === 0) {
    return EMPTY_KEYWORD_SEARCH
  }

  const normalized = normalizeKeyword(rawValue)
  const maxVariants = resolvePositiveInteger(
    options.maxVariants,
    DEFAULT_MAX_KEYWORD_VARIANTS,
  )
  const maxSourceLength = resolvePositiveInteger(
    options.maxVariantSourceLength,
    DEFAULT_MAX_VARIANT_SOURCE_LENGTH,
  )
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

  if (!isAsciiOnly(normalized)) {
    const simplified = toSimplified(normalized)
    add(simplified)
    add(toTraditionalDefault(simplified))

    if (
      options.includeTraditionalCandidates !== false
      && Array.from(simplified).length <= maxSourceLength
      && variants.size < maxVariants
    ) {
      addTraditionalCandidates(simplified, variants, maxVariants)
    }
  }

  return {
    raw: rawValue,
    normalized,
    variants: Object.freeze([...variants]),
    isEmpty: false,
  }
}

export function normalizeKeyword(value: string): string {
  return value.normalize('NFKC').replace(/\s+/gu, ' ').trim()
}

/** Prisma 标量过滤：每个变体一个 contains，调用方负责展开成 OR。 */
export function keywordContains(value: string): Prisma.StringFilter {
  return { contains: value, mode: 'insensitive' }
}

/** 原生 SQL 子串条件：对每个变体生成 POSITION(LOWER(..) IN LOWER(..)) > 0。 */
export function sqlKeywordContains(
  column: Prisma.Sql,
  variants: readonly string[],
): Prisma.Sql {
  if (variants.length === 0) {
    return Prisma.sql`FALSE`
  }
  return Prisma.sql`(${Prisma.join(
    variants.map(variant => Prisma.sql`
      POSITION(LOWER(${variant}) IN LOWER(COALESCE(${column}, ''))) > 0
    `),
    ' OR ',
  )})`
}

/** 原生 SQL ILIKE 条件；每个变体都单独转义 LIKE 通配符。 */
export function sqlKeywordIlike(
  column: Prisma.Sql,
  variants: readonly string[],
): Prisma.Sql {
  if (variants.length === 0) {
    return Prisma.sql`FALSE`
  }
  return Prisma.sql`(${Prisma.join(
    variants.map(variant => Prisma.sql`${column} ILIKE ${`%${escapeLikePattern(variant)}%`}`),
    ' OR ',
  )})`
}

export function escapeLikePattern(value: string): string {
  return value.replace(/[\\%_]/gu, '\\$&')
}

function resolvePositiveInteger(
  value: number | undefined,
  fallback: number,
): number {
  return Number.isSafeInteger(value) && (value as number) > 0
    ? value as number
    : fallback
}

function isAsciiOnly(value: string): boolean {
  return !/[^\x20-\x7E]/u.test(value)
}

/**
 * 单字替换优先于组合替换：存量数据通常只有个别字写成繁体，
 * 16 条上限下无法容纳完整笛卡尔积，必须先覆盖“改动最少”的等价形式。
 */
function addTraditionalCandidates(
  simplified: string,
  variants: Set<string>,
  maxVariants: number,
): void {
  const characters = Array.from(simplified)
  const positions = characters
    .map((character, index) => ({
      index,
      candidates: traditionalCandidates(character),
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
      if (!tryAdd(replaceAt(characters, position.index, candidate))) {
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

function replaceAt(
  characters: readonly string[],
  index: number,
  value: string,
): string {
  const next = [...characters]
  next[index] = value
  return next.join('')
}
