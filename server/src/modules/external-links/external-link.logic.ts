import type {
  ExternalLinkCreateDto,
  ExternalLinkIconKey,
  ExternalLinkUpdateDto,
} from './external-link.dto'
import { EXTERNAL_LINK_ICON_KEYS } from './external-link.dto'

export interface NormalizedExternalLinkInput {
  readonly name: string
  readonly url: string
  readonly description: string | null
  readonly iconKey: ExternalLinkIconKey
  readonly sortOrder: number
  readonly enabled: boolean
}

export class ExternalLinkValidationError extends Error {
  readonly code = 'EXTERNAL_LINK_INVALID'

  constructor(message: string) {
    super(message)
    this.name = 'ExternalLinkValidationError'
  }
}

function normalizeText(value: unknown, field: string, min: number, max: number): string {
  if (typeof value !== 'string') {
    throw new ExternalLinkValidationError(`${field}必须是字符串`)
  }
  const trimmed = value.trim()
  if ([...trimmed].length < min || [...trimmed].length > max) {
    throw new ExternalLinkValidationError(`${field}长度必须在 ${min} 到 ${max} 个字符之间`)
  }
  return trimmed
}

function normalizeIconKey(value: unknown): ExternalLinkIconKey {
  if (typeof value !== 'string' || !EXTERNAL_LINK_ICON_KEYS.includes(value as ExternalLinkIconKey)) {
    throw new ExternalLinkValidationError('图标不在允许的范围内')
  }
  return value as ExternalLinkIconKey
}

/** 外链只允许 http(s)，并拒绝把用户名/密码嵌入地址，防止后台配置泄露凭据。 */
function normalizeUrl(value: unknown): string {
  const raw = normalizeText(value, '链接地址', 1, 2048)
  let parsed: URL
  try {
    parsed = new URL(raw)
  }
  catch {
    throw new ExternalLinkValidationError('链接地址必须是完整的 http(s) 地址')
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new ExternalLinkValidationError('链接地址必须是完整的 http(s) 地址')
  }
  if (parsed.username !== '' || parsed.password !== '') {
    throw new ExternalLinkValidationError('链接地址不能包含用户名或密码')
  }
  return parsed.toString()
}

/** 描述是可选展示文案；空串统一存 NULL，避免卡片出现空白副标题。 */
function normalizeDescription(value: unknown): string | null {
  if (value === undefined || value === null) {
    return null
  }
  if (typeof value !== 'string') {
    throw new ExternalLinkValidationError('描述必须是字符串')
  }
  const trimmed = value.trim()
  if (trimmed === '') {
    return null
  }
  if ([...trimmed].length > 120) {
    throw new ExternalLinkValidationError('描述最多 120 个字符')
  }
  return trimmed
}

function normalizeSortOrder(value: unknown, fallback = 0): number {
  if (value === undefined || value === null) {
    return fallback
  }
  if (typeof value !== 'number' || !Number.isInteger(value) || value < 0 || value > 100_000) {
    throw new ExternalLinkValidationError('排序必须是 0 到 100000 之间的整数')
  }
  return value
}

export function normalizeExternalLinkCreate(
  input: ExternalLinkCreateDto,
): NormalizedExternalLinkInput {
  return {
    name: normalizeText(input.name, '名称', 1, 60),
    url: normalizeUrl(input.url),
    description: normalizeDescription(input.description),
    iconKey: normalizeIconKey(input.iconKey),
    sortOrder: normalizeSortOrder(input.sortOrder),
    enabled: input.enabled ?? true,
  }
}

export function normalizeExternalLinkUpdate(
  current: NormalizedExternalLinkInput,
  input: ExternalLinkUpdateDto,
): NormalizedExternalLinkInput {
  return {
    name: input.name === undefined ? current.name : normalizeText(input.name, '名称', 1, 60),
    url: input.url === undefined ? current.url : normalizeUrl(input.url),
    description: input.description === undefined
      ? current.description
      : normalizeDescription(input.description),
    iconKey: input.iconKey === undefined ? current.iconKey : normalizeIconKey(input.iconKey),
    sortOrder: input.sortOrder === undefined
      ? current.sortOrder
      : normalizeSortOrder(input.sortOrder),
    enabled: input.enabled === undefined ? current.enabled : input.enabled,
  }
}

export function externalLinkChangedFields(
  current: NormalizedExternalLinkInput,
  next: NormalizedExternalLinkInput,
): string[] {
  const fields: string[] = []
  if (current.name !== next.name) fields.push('name')
  if (current.url !== next.url) fields.push('url')
  if (current.description !== next.description) fields.push('description')
  if (current.iconKey !== next.iconKey) fields.push('iconKey')
  if (current.sortOrder !== next.sortOrder) fields.push('sortOrder')
  if (current.enabled !== next.enabled) fields.push('enabled')
  return fields
}
