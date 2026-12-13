import type { CommunityPostCategory, CommunityPostStatus } from '../../generated/prisma/enums'

export const COMMUNITY_POST_CATEGORY_VALUES = ['INDUSTRY_NEWS', 'EXPERIENCE', 'TIPS', 'CHATTER'] as const
export const COMMUNITY_POST_STATUS_VALUES = ['PUBLISHED', 'HIDDEN', 'DELETED'] as const
export const COMMUNITY_POST_ADMIN_STATUS_VALUES = ['PUBLISHED', 'HIDDEN', 'DELETED'] as const
export const COMMUNITY_POST_STATUS_TRANSITION_VALUES = ['PUBLISHED', 'HIDDEN'] as const
export const COMMUNITY_COMMENT_SORT_VALUES = ['time', 'hot'] as const
export type CommunityCommentSort = typeof COMMUNITY_COMMENT_SORT_VALUES[number]

export const COMMUNITY_POST_TITLE_MAX_LENGTH = 120
export const COMMUNITY_POST_CONTENT_MAX_LENGTH = 5000

const CONTROL_CHARACTER_PATTERN = /\p{Cc}/u

function hasForbiddenControlCharacter(value: string): boolean {
  for (const character of value) {
    if (CONTROL_CHARACTER_PATTERN.test(character)
      && character !== '\n'
      && character !== '\r'
      && character !== '\t') {
      return true
    }
  }
  return false
}

export class CommunityPostValidationError extends Error {
  readonly code = 'COMMUNITY_POST_INVALID'

  constructor(message: string) {
    super(message)
    this.name = 'CommunityPostValidationError'
  }
}

export class CommunityPostNotFoundError extends Error {
  readonly code = 'COMMUNITY_POST_NOT_FOUND'

  constructor() {
    super('帖子不存在')
    this.name = 'CommunityPostNotFoundError'
  }
}

export class CommunityPostStateChangedError extends Error {
  readonly code = 'COMMUNITY_POST_STATE_CHANGED'

  constructor(message: string) {
    super(message)
    this.name = 'CommunityPostStateChangedError'
  }
}

export class CommunityCommentNotFoundError extends Error {
  readonly code = 'COMMUNITY_COMMENT_NOT_FOUND'

  constructor() {
    super('评论不存在')
    this.name = 'CommunityCommentNotFoundError'
  }
}

function normalizeText(
  value: unknown,
  maxLength: number,
  field: string,
  allowNewlines: boolean,
): string {
  if (typeof value !== 'string') {
    throw new CommunityPostValidationError(`${field}必须是字符串`)
  }
  const trimmed = value.trim()
  if (trimmed === '') {
    throw new CommunityPostValidationError(`${field}不能为空`)
  }
  if ([...trimmed].length > maxLength) {
    throw new CommunityPostValidationError(`${field}不能超过 ${maxLength} 个字符`)
  }
  if (hasForbiddenControlCharacter(trimmed)) {
    throw new CommunityPostValidationError(`${field}包含非法控制字符`)
  }
  if (!allowNewlines && /[\r\n]/u.test(trimmed)) {
    throw new CommunityPostValidationError(`${field}不能包含换行`)
  }
  return trimmed
}

export interface NormalizedCommunityPostCreate {
  readonly category: CommunityPostCategory
  readonly title: string
  readonly content: string
}

export function normalizeCommunityCommentSort(value: unknown): CommunityCommentSort {
  return value === 'hot' ? 'hot' : 'time'
}

export function normalizeCommunityPostCreate(input: {
  readonly category: unknown
  readonly title: unknown
  readonly content: unknown
}): NormalizedCommunityPostCreate {
  if (typeof input.category !== 'string'
    || !COMMUNITY_POST_CATEGORY_VALUES.includes(input.category as CommunityPostCategory)) {
    throw new CommunityPostValidationError('帖子分类无效')
  }
  return {
    category: input.category as CommunityPostCategory,
    title: normalizeText(input.title, COMMUNITY_POST_TITLE_MAX_LENGTH, '标题', false),
    content: normalizeText(input.content, COMMUNITY_POST_CONTENT_MAX_LENGTH, '正文', true),
  }
}

export function isCommunityPostStatus(value: unknown): value is CommunityPostStatus {
  return typeof value === 'string'
    && COMMUNITY_POST_STATUS_VALUES.includes(value as CommunityPostStatus)
}

export interface CommunityPostUpdateInput {
  category?: CommunityPostCategory
  title?: string
  content?: string
}

export function normalizeCommunityPostUpdate(input: {
  readonly category?: unknown
  readonly title?: unknown
  readonly content?: unknown
}): CommunityPostUpdateInput {
  if (input.category === undefined && input.title === undefined && input.content === undefined) {
    throw new CommunityPostValidationError('至少需要修改一个字段')
  }
  const normalized: CommunityPostUpdateInput = {}
  if (input.category !== undefined) {
    if (typeof input.category !== 'string'
      || !COMMUNITY_POST_CATEGORY_VALUES.includes(input.category as CommunityPostCategory)) {
      throw new CommunityPostValidationError('帖子分类无效')
    }
    normalized.category = input.category as CommunityPostCategory
  }
  if (input.title !== undefined) {
    normalized.title = normalizeText(input.title, COMMUNITY_POST_TITLE_MAX_LENGTH, '标题', false)
  }
  if (input.content !== undefined) {
    normalized.content = normalizeText(input.content, COMMUNITY_POST_CONTENT_MAX_LENGTH, '正文', true)
  }
  return normalized
}

export function normalizeCommunityCommentContent(value: unknown): string {
  return normalizeText(value, 1000, '评论', true)
}
