import type { AnnouncementTheme } from '../../generated/prisma/enums'

export class AnnouncementValidationError extends Error {
  readonly code = 'ANNOUNCEMENT_INVALID'

  constructor(message: string) {
    super(message)
    this.name = 'AnnouncementValidationError'
  }
}

export interface NormalizedAnnouncementInput {
  readonly title: string
  readonly subtitle: string | null
  readonly badgeText: string | null
  readonly ctaLabel: string | null
  readonly linkUrl: string | null
  readonly theme: AnnouncementTheme
  readonly sortOrder: number
  readonly enabled: boolean
  readonly startsAt: Date | null
  readonly endsAt: Date | null
}

export interface AnnouncementInputShape {
  readonly title?: unknown
  readonly subtitle?: unknown
  readonly badgeText?: unknown
  readonly ctaLabel?: unknown
  readonly linkUrl?: unknown
  readonly theme?: unknown
  readonly sortOrder?: unknown
  readonly enabled?: unknown
  readonly startsAt?: unknown
  readonly endsAt?: unknown
}

const THEMES = new Set<AnnouncementTheme>(['GREEN', 'BLUE', 'PURPLE', 'AMBER'])

function optionalText(value: unknown, maxLength: number, field: string): string | null {
  if (value === undefined || value === null) {
    return null
  }
  if (typeof value !== 'string') {
    throw new AnnouncementValidationError(`${field}必须是字符串`)
  }
  const trimmed = value.trim()
  if (trimmed === '') {
    return null
  }
  if ([...trimmed].length > maxLength) {
    throw new AnnouncementValidationError(`${field}不能超过 ${maxLength} 个字符`)
  }
  return trimmed
}

function requiredText(value: unknown, maxLength: number): string {
  const text = optionalText(value, maxLength, '标题')
  if (text === null) {
    throw new AnnouncementValidationError('标题不能为空')
  }
  return text
}

/** 公告链接只允许 http(s) 或站内 / 路由，协议相对地址（//host）仍拒绝。 */
export function normalizeAnnouncementLink(value: unknown): string | null {
  const text = optionalText(value, 2048, '跳转链接')
  if (text === null) {
    return null
  }
  if (text.startsWith('/') && !text.startsWith('//')) {
    return text
  }
  try {
    const url = new URL(text)
    if (url.protocol === 'http:' || url.protocol === 'https:') {
      return text
    }
  }
  catch {
    // 非法 URL 统一落到下方业务错误，避免把底层解析信息暴露给调用方。
  }
  throw new AnnouncementValidationError('跳转链接必须是 http(s) 地址或站内路径')
}

function optionalDate(value: unknown, field: string): Date | null {
  if (value === undefined || value === null) {
    return null
  }
  if (typeof value !== 'string' || value.trim() === '') {
    return null
  }
  const date = new Date(value)
  if (Number.isNaN(date.getTime())) {
    throw new AnnouncementValidationError(`${field}不是有效时间`)
  }
  return date
}

function normalizeTheme(value: unknown): AnnouncementTheme {
  if (value === undefined || value === null) {
    return 'GREEN'
  }
  if (typeof value !== 'string' || !THEMES.has(value as AnnouncementTheme)) {
    throw new AnnouncementValidationError('公告主题无效')
  }
  return value as AnnouncementTheme
}

function normalizeSortOrder(value: unknown): number {
  if (value === undefined || value === null) {
    return 0
  }
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0) {
    throw new AnnouncementValidationError('排序值必须是非负整数')
  }
  return value
}

function normalizeEnabled(value: unknown): boolean {
  if (value === undefined || value === null) {
    return true
  }
  if (typeof value !== 'boolean') {
    throw new AnnouncementValidationError('启用状态必须是布尔值')
  }
  return value
}

export function normalizeAnnouncementCreate(input: AnnouncementInputShape): NormalizedAnnouncementInput {
  const normalized = {
    title: requiredText(input.title, 120),
    subtitle: optionalText(input.subtitle, 240, '副标题'),
    badgeText: optionalText(input.badgeText, 32, '角标文案'),
    ctaLabel: optionalText(input.ctaLabel, 32, '按钮文案'),
    linkUrl: normalizeAnnouncementLink(input.linkUrl),
    theme: normalizeTheme(input.theme),
    sortOrder: normalizeSortOrder(input.sortOrder),
    enabled: normalizeEnabled(input.enabled),
    startsAt: optionalDate(input.startsAt, '开始时间'),
    endsAt: optionalDate(input.endsAt, '结束时间'),
  }
  assertWindow(normalized.startsAt, normalized.endsAt)
  return normalized
}

export function normalizeAnnouncementUpdate(
  existing: NormalizedAnnouncementInput,
  input: AnnouncementInputShape,
): NormalizedAnnouncementInput {
  const normalized: NormalizedAnnouncementInput = {
    title: input.title === undefined ? existing.title : requiredText(input.title, 120),
    subtitle: input.subtitle === undefined ? existing.subtitle : optionalText(input.subtitle, 240, '副标题'),
    badgeText: input.badgeText === undefined ? existing.badgeText : optionalText(input.badgeText, 32, '角标文案'),
    ctaLabel: input.ctaLabel === undefined ? existing.ctaLabel : optionalText(input.ctaLabel, 32, '按钮文案'),
    linkUrl: input.linkUrl === undefined ? existing.linkUrl : normalizeAnnouncementLink(input.linkUrl),
    theme: input.theme === undefined ? existing.theme : normalizeTheme(input.theme),
    sortOrder: input.sortOrder === undefined ? existing.sortOrder : normalizeSortOrder(input.sortOrder),
    enabled: input.enabled === undefined ? existing.enabled : normalizeEnabled(input.enabled),
    startsAt: input.startsAt === undefined ? existing.startsAt : optionalDate(input.startsAt, '开始时间'),
    endsAt: input.endsAt === undefined ? existing.endsAt : optionalDate(input.endsAt, '结束时间'),
  }
  assertWindow(normalized.startsAt, normalized.endsAt)
  return normalized
}

export function assertWindow(startsAt: Date | null, endsAt: Date | null): void {
  if (startsAt !== null && endsAt !== null && endsAt.getTime() <= startsAt.getTime()) {
    throw new AnnouncementValidationError('结束时间必须晚于开始时间')
  }
}

export function announcementChangedFields(
  existing: NormalizedAnnouncementInput,
  next: NormalizedAnnouncementInput,
): string[] {
  const fields: string[] = []
  const compare = (key: keyof NormalizedAnnouncementInput): void => {
    const left = existing[key]
    const right = next[key]
    const leftValue = left instanceof Date ? left.toISOString() : left
    const rightValue = right instanceof Date ? right.toISOString() : right
    if (leftValue !== rightValue) {
      fields.push(key)
    }
  }
  for (const key of [
    'title',
    'subtitle',
    'badgeText',
    'ctaLabel',
    'linkUrl',
    'theme',
    'sortOrder',
    'enabled',
    'startsAt',
    'endsAt',
  ] as const) {
    compare(key)
  }
  return fields
}
