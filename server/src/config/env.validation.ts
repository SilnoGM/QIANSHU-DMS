import type { MediaStorageDriver } from './media.config'
import { normalizeMediaEnvironment } from './media.config'

const NODE_ENV_VALUES = ['development', 'test', 'production'] as const
const DEFAULT_APP_ORIGIN = 'http://127.0.0.1:9000'
const DEFAULT_TRUST_PROXY_HOPS = 0
const MAX_TRUST_PROXY_HOPS = 2
const DEFAULT_ARGON2_CONCURRENCY = 2
const MAX_ARGON2_CONCURRENCY = 64
const DEFAULT_ARGON2_QUEUE_LIMIT = 32
const MAX_ARGON2_QUEUE_LIMIT = 4_096
const HMAC_KEY_BYTES = 32
const LOOPBACK_HOSTS = new Set(['127.0.0.1', 'localhost', '[::1]'])
const AUTH_HMAC_KEY_NAMES = [
  'AUTH_USERNAME_HMAC_KEY',
  'AUTH_USER_ID_HMAC_KEY',
  'AUTH_IP_HMAC_KEY',
] as const

type NodeEnvironment = (typeof NODE_ENV_VALUES)[number]
type AuthHmacKeyName = (typeof AUTH_HMAC_KEY_NAMES)[number]

function validationError(key: string, constraint: string): Error {
  // 环境变量可能包含密码或连接信息，因此异常只描述键名和固定约束，绝不拼接原值或底层解析器错误。
  return new Error(`Environment validation failed: ${key} ${constraint}`)
}

function normalizeNodeEnvironment(value: unknown): NodeEnvironment {
  const nodeEnvironment = value ?? 'development'

  if (
    typeof nodeEnvironment !== 'string' ||
    !NODE_ENV_VALUES.includes(nodeEnvironment as NodeEnvironment)
  ) {
    throw validationError(
      'NODE_ENV',
      'must be one of development, test, production',
    )
  }

  return nodeEnvironment as NodeEnvironment
}

function normalizePort(value: unknown): number {
  if (value === undefined) {
    return 3000
  }

  // Record 输入在类型层允许任意值；先收窄到环境变量实际支持的原始类型，避免触发恶意 valueOf 或泄漏转换异常。
  if (typeof value !== 'string' && typeof value !== 'number') {
    throw validationError(
      'PORT',
      'must be an integer between 1 and 65535',
    )
  }

  const port = Number(value)

  if (!Number.isInteger(port) || port < 1 || port > 65535) {
    throw validationError(
      'PORT',
      'must be an integer between 1 and 65535',
    )
  }

  return port
}

function normalizeDatabaseUrl(value: unknown): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    throw validationError('DATABASE_URL', 'is required')
  }

  const databaseUrl = value.trim()

  if (
    !databaseUrl.startsWith('postgres://') &&
    !databaseUrl.startsWith('postgresql://')
  ) {
    throw validationError(
      'DATABASE_URL',
      'must use postgres:// or postgresql:// URL',
    )
  }

  let parsedUrl: URL

  try {
    parsedUrl = new URL(databaseUrl)
  } catch {
    throw validationError('DATABASE_URL', 'must be a valid URL')
  }

  if (parsedUrl.protocol !== 'postgres:' && parsedUrl.protocol !== 'postgresql:') {
    throw validationError(
      'DATABASE_URL',
      'must use postgres:// or postgresql:// URL',
    )
  }

  return databaseUrl
}

function normalizeBoundedInteger(
  key: string,
  value: unknown,
  defaultValue: number,
  minimum: number,
  maximum: number,
): number {
  if (value === undefined || value === '') {
    return defaultValue
  }

  if (typeof value !== 'string' && typeof value !== 'number') {
    throw validationError(
      key,
      `must be an integer between ${minimum} and ${maximum}`,
    )
  }

  const normalized = Number(value)
  if (
    !Number.isInteger(normalized) ||
    normalized < minimum ||
    normalized > maximum
  ) {
    throw validationError(
      key,
      `must be an integer between ${minimum} and ${maximum}`,
    )
  }

  return normalized
}

function normalizeAppOrigin(
  value: unknown,
  nodeEnvironment: NodeEnvironment,
): string {
  if (typeof value !== 'string' || value.trim().length === 0) {
    if (nodeEnvironment === 'production') {
      throw validationError('APP_ORIGIN', 'is required')
    }

    return DEFAULT_APP_ORIGIN
  }

  const candidate = value.trim()
  let parsed: URL

  try {
    parsed = new URL(candidate)
  }
  catch {
    throw validationError('APP_ORIGIN', 'must be a valid absolute origin')
  }

  if (
    parsed.username !== '' ||
    parsed.password !== '' ||
    parsed.pathname !== '/' ||
    parsed.search !== '' ||
    parsed.hash !== ''
  ) {
    throw validationError(
      'APP_ORIGIN',
      'must be an origin without credentials, path, query, or fragment',
    )
  }

  if (nodeEnvironment === 'production') {
    if (parsed.protocol !== 'https:') {
      throw validationError('APP_ORIGIN', 'must use https in production')
    }
  }
  else {
    if (
      (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') ||
      !LOOPBACK_HOSTS.has(parsed.hostname)
    ) {
      throw validationError(
        'APP_ORIGIN',
        'must use an exact loopback host outside production',
      )
    }
  }

  return parsed.origin
}

/** 32 字节 base64url 密钥的共同形状：认证 HMAC key 与媒体链接签名密钥共用。 */
function normalizeUrlSigningKey(
  key: string,
  value: unknown,
  nodeEnvironment: NodeEnvironment,
): string | undefined {
  if (typeof value !== 'string' || value.trim().length === 0) {
    if (nodeEnvironment === 'production') {
      throw validationError(key, 'is required in production')
    }

    return undefined
  }

  const candidate = value.trim()
  let decoded: Buffer

  try {
    decoded = Buffer.from(candidate, 'base64url')
  }
  catch {
    throw validationError(
      key,
      'must be base64url encoding exactly 32 bytes',
    )
  }

  // round-trip 同时拒绝 padding、非 canonical 字符和 Node 宽松解码接受的尾随垃圾。
  if (
    decoded.length !== HMAC_KEY_BYTES ||
    decoded.toString('base64url') !== candidate
  ) {
    throw validationError(
      key,
      'must be base64url encoding exactly 32 bytes',
    )
  }

  return candidate
}

function normalizeAuthHmacKey(
  key: AuthHmacKeyName,
  value: unknown,
  nodeEnvironment: NodeEnvironment,
): string | undefined {
  return normalizeUrlSigningKey(key, value, nodeEnvironment)
}

function normalizeAuthHmacKeys(
  input: Record<string, unknown>,
  nodeEnvironment: NodeEnvironment,
): Partial<Record<AuthHmacKeyName, string>> {
  const normalized: Partial<Record<AuthHmacKeyName, string>> = {}

  for (const key of AUTH_HMAC_KEY_NAMES) {
    const value = normalizeAuthHmacKey(key, input[key], nodeEnvironment)
    if (value !== undefined) {
      normalized[key] = value
    }
  }

  const values = Object.values(normalized)
  if (new Set(values).size !== values.length) {
    throw validationError('AUTH_HMAC_KEYS', 'must be distinct')
  }

  return normalized
}

/**
 * IPFoxy 与静态节点凭证的启动校验。
 *
 * 两个 API 凭据必须同时提供；只要启用了 IPFoxy，就必须提供 32-byte 的
 * base64url 密钥用于静态节点密码加密。错误信息只报键名和固定约束，
 * 绝不包含 token 或密钥原值。
 */
function normalizeIpfoxyEnvironment(
  input: Record<string, unknown>,
): {
  IPFOXY_API_ID: string | null
  IPFOXY_API_TOKEN: string | null
  PROXY_NODE_SECRET_KEY: string | null
} {
  const readOptionalSecret = (key: string, pattern: RegExp): string | null => {
    const value = input[key]
    if (value === undefined || value === '') {
      return null
    }
    if (typeof value !== 'string' || !pattern.test(value.trim())) {
      throw validationError(key, 'has an invalid format')
    }
    return value.trim()
  }

  const apiId = readOptionalSecret('IPFOXY_API_ID', /^\S{4,128}$/u)
  const apiToken = readOptionalSecret('IPFOXY_API_TOKEN', /^\S{8,512}$/u)

  if ((apiId === null) !== (apiToken === null)) {
    throw validationError(
      'IPFOXY_API_ID',
      'and IPFOXY_API_TOKEN must be provided together',
    )
  }

  const rawSecretKey = input.PROXY_NODE_SECRET_KEY
  let secretKey: string | null = null
  if (rawSecretKey !== undefined && rawSecretKey !== '') {
    if (typeof rawSecretKey !== 'string') {
      throw validationError('PROXY_NODE_SECRET_KEY', 'has an invalid format')
    }
    const candidate = rawSecretKey.trim()
    const decoded = Buffer.from(candidate, 'base64url')
    if (
      decoded.length !== 32
      || decoded.toString('base64url') !== candidate
    ) {
      throw validationError(
        'PROXY_NODE_SECRET_KEY',
        'must be a 32-byte canonical base64url key',
      )
    }
    secretKey = candidate
  }

  if (apiId !== null && secretKey === null) {
    throw validationError(
      'PROXY_NODE_SECRET_KEY',
      'is required when IPFoxy is configured',
    )
  }

  return {
    IPFOXY_API_ID: apiId,
    IPFOXY_API_TOKEN: apiToken,
    PROXY_NODE_SECRET_KEY: secretKey,
  }
}

function normalizeOptionalCredential(
  value: unknown,
  key: string,
): string | null {
  if (value === undefined || value === null) {
    return null
  }
  if (typeof value !== 'string') {
    throw validationError(key, 'must be a string')
  }

  const trimmed = value.trim()
  if (trimmed.length === 0) {
    return null
  }
  if (trimmed.length > 256 || /\s/u.test(trimmed)) {
    throw validationError(key, 'must be a token without whitespace')
  }
  return trimmed
}

/**
 * 企业微信应用 Secret 的静态加密密钥；只有配置 WECOM 应用时才需要。
 * 只校验格式，不在这里要求必填，避免未启用 WECOM 的环境启动失败。
 */
function normalizeWecomEnvironment(
  input: Record<string, unknown>,
): { WECOM_APP_SECRET_KEY: string | null } {
  const raw = input.WECOM_APP_SECRET_KEY
  if (raw === undefined || raw === '') {
    return { WECOM_APP_SECRET_KEY: null }
  }
  if (typeof raw !== 'string') {
    throw validationError('WECOM_APP_SECRET_KEY', 'has an invalid format')
  }
  const candidate = raw.trim()
  const decoded = Buffer.from(candidate, 'base64url')
  if (decoded.length !== 32 || decoded.toString('base64url') !== candidate) {
    throw validationError(
      'WECOM_APP_SECRET_KEY',
      'must be a 32-byte canonical base64url key',
    )
  }
  return { WECOM_APP_SECRET_KEY: candidate }
}

/**
 * 校验并规范化 Nest 配置输入。
 *
 * 保留未知键是为了让 Nest ConfigModule 仍可向后续、独立的配置命名空间传递环境变量；
 * 本函数只接管当前启动基线明确拥有的键，避免无意删除宿主环境中的其他配置。
 */
export function validateEnvironment(
  input: Record<string, unknown>,
): Record<string, unknown> & {
  NODE_ENV: NodeEnvironment
  PORT: number
  DATABASE_URL: string
  APP_ORIGIN: string
  TRUST_PROXY_HOPS: number
  AUTH_ARGON2_CONCURRENCY: number
  AUTH_ARGON2_QUEUE_LIMIT: number
  MEDIA_CONTENT_DELIVERY_MODE: 'application' | 'internal_redirect'
  MEDIA_COS_BUCKET: string | null
  MEDIA_COS_REGION: string | null
  MEDIA_STORAGE_DRIVER: MediaStorageDriver
  MEDIA_FFMPEG_PATH: string
  MEDIA_FFPROBE_PATH: string
  MEDIA_QPDF_PATH: string
  MEDIA_STORAGE_ROOT: string
  MEDIA_STAGING_TTL_HOURS: number
  MEDIA_TRASH_RETENTION_DAYS: number
  IPFOXY_API_ID: string | null
  IPFOXY_API_TOKEN: string | null
  PROXY_NODE_SECRET_KEY: string | null
  MP_APP_ID: string | null
  MP_APP_SECRET: string | null
  WECOM_APP_SECRET_KEY: string | null
  AUTH_USERNAME_HMAC_KEY?: string
  AUTH_USER_ID_HMAC_KEY?: string
  AUTH_IP_HMAC_KEY?: string
} {
  const nodeEnvironment = normalizeNodeEnvironment(input.NODE_ENV)
  const hmacKeys = normalizeAuthHmacKeys(input, nodeEnvironment)
  const mediaEnvironment = normalizeMediaEnvironment(input)
  const ipfoxyEnvironment = normalizeIpfoxyEnvironment(input)
  const wecomEnvironment = normalizeWecomEnvironment(input)
  const normalized: Record<string, unknown> & {
    NODE_ENV: NodeEnvironment
    PORT: number
    DATABASE_URL: string
    APP_ORIGIN: string
    TRUST_PROXY_HOPS: number
    AUTH_ARGON2_CONCURRENCY: number
    AUTH_ARGON2_QUEUE_LIMIT: number
    MEDIA_CONTENT_DELIVERY_MODE: 'application' | 'internal_redirect'
    MEDIA_COS_BUCKET: string | null
    MEDIA_COS_REGION: string | null
    MEDIA_STORAGE_DRIVER: MediaStorageDriver
    MEDIA_FFMPEG_PATH: string
    MEDIA_FFPROBE_PATH: string
    MEDIA_QPDF_PATH: string
    MEDIA_STORAGE_ROOT: string
    MEDIA_STAGING_TTL_HOURS: number
    MEDIA_TRASH_RETENTION_DAYS: number
    IPFOXY_API_ID: string | null
    IPFOXY_API_TOKEN: string | null
    PROXY_NODE_SECRET_KEY: string | null
    MP_APP_ID: string | null
    MP_APP_SECRET: string | null
    WECOM_APP_SECRET_KEY: string | null
  } = {
    ...input,
    MP_APP_ID: normalizeOptionalCredential(input.MP_APP_ID, 'MP_APP_ID'),
    MP_APP_SECRET: normalizeOptionalCredential(input.MP_APP_SECRET, 'MP_APP_SECRET'),
    NODE_ENV: nodeEnvironment,
    PORT: normalizePort(input.PORT),
    DATABASE_URL: normalizeDatabaseUrl(input.DATABASE_URL),
    APP_ORIGIN: normalizeAppOrigin(input.APP_ORIGIN, nodeEnvironment),
    TRUST_PROXY_HOPS: normalizeBoundedInteger(
      'TRUST_PROXY_HOPS',
      input.TRUST_PROXY_HOPS,
      DEFAULT_TRUST_PROXY_HOPS,
      0,
      MAX_TRUST_PROXY_HOPS,
    ),
    AUTH_ARGON2_CONCURRENCY: normalizeBoundedInteger(
      'AUTH_ARGON2_CONCURRENCY',
      input.AUTH_ARGON2_CONCURRENCY,
      DEFAULT_ARGON2_CONCURRENCY,
      1,
      MAX_ARGON2_CONCURRENCY,
    ),
    AUTH_ARGON2_QUEUE_LIMIT: normalizeBoundedInteger(
      'AUTH_ARGON2_QUEUE_LIMIT',
      input.AUTH_ARGON2_QUEUE_LIMIT,
      DEFAULT_ARGON2_QUEUE_LIMIT,
      0,
      MAX_ARGON2_QUEUE_LIMIT,
    ),
    ...mediaEnvironment,
    ...ipfoxyEnvironment,
    ...wecomEnvironment,
    ...hmacKeys,
  }

  // 非 production 的空占位符代表启动时生成随机进程级 key，不能把空字符串留给 ConfigService。
  for (const key of AUTH_HMAC_KEY_NAMES) {
    if (!(key in hmacKeys)) {
      delete normalized[key]
    }
  }

  return normalized
}
