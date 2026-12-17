import { createHash } from 'node:crypto'

import { PROXY_NODE_RENEWAL_REASON_MAX_LENGTH } from './proxy-node-renewal.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const REQUEST_KEY_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/iu

/**
 * 财务侧静态续费详情页的绝对地址（站内哈希路由）。
 * 与运营「复制信息」的链接指向同一页面，补收款码与付款都在这一页完成。
 */
export function buildProxyNodeRenewalDetailUrl(appOrigin: string, requestId: string): string {
  return `${appOrigin}/#/qs-finance/realtime-payments/proxy-node-renewals/${encodeURIComponent(requestId)}`
}

/** 续费花费金额只接受正数、最多两位小数；返回固定两位小数字符串。 */
export function normalizeProxyNodeRenewalCost(value: string): string {
  const normalized = value.trim()
  if (!AMOUNT_PATTERN.test(normalized)) {
    throw new RangeError('金额格式无效')
  }
  const [integer, fraction = ''] = normalized.split('.')
  const cents = BigInt(integer) * 100n + BigInt(fraction.padEnd(2, '0'))
  if (cents <= 0n) {
    throw new RangeError('金额必须大于 0')
  }
  return `${integer}.${fraction.padEnd(2, '0')}`
}

/** 驳回与作废原因必填；调用方负责给出缺少原因时的业务文案。 */
export function normalizeProxyNodeRenewalReason(value: string): string {
  const normalized = value.trim()
  if (normalized.length === 0 || normalized.length > PROXY_NODE_RENEWAL_REASON_MAX_LENGTH) {
    throw new RangeError(`原因不能为空且不能超过 ${PROXY_NODE_RENEWAL_REASON_MAX_LENGTH} 个字符`)
  }
  return normalized
}

export function requireProxyNodeRenewalRequestKey(value: unknown): string {
  if (typeof value !== 'string' || !REQUEST_KEY_PATTERN.test(value)) {
    throw new RangeError('缺少或非法的 Idempotency-Key 请求头')
  }
  return value.toLowerCase()
}

export function requireProxyNodeRenewalMediaId(value: unknown): string {
  if (typeof value !== 'string' || !UUID_PATTERN.test(value)) {
    throw new RangeError('媒体资产 id 无效')
  }
  return value.toLowerCase()
}

export function hashProxyNodeRenewalRequestKey(value: string): Uint8Array<ArrayBuffer> {
  const bytes = new Uint8Array(32)
  bytes.set(createHash('sha256').update(value).digest())
  return bytes
}

/**
 * 编号指纹绑定全部不可变申请内容：申请内容只有节点，同一幂等键改节点必须冲突，
 * 不能复用旧单号生成一张内容不同的申请。
 */
export function hashProxyNodeRenewalNumberFingerprint(input: {
  readonly applicantUserId: string
  readonly proxyNodeId: string
  readonly requestKey: string
}): string {
  return createHash('sha256').update(JSON.stringify({
    format: 'proxy-node-renewal.create.v1',
    applicantUserId: input.applicantUserId,
    proxyNodeId: input.proxyNodeId,
    requestKey: input.requestKey,
  })).digest('hex')
}

function formatShanghaiDate(value: Date): string {
  return new Intl.DateTimeFormat('en-CA', {
    day: '2-digit',
    month: '2-digit',
    timeZone: 'Asia/Shanghai',
    year: 'numeric',
  }).format(value).replaceAll('-', '')
}

function safeDisplayName(value: string): string {
  return value
    .replace(/[<>:"/\\|?*\p{Cc}\p{Cf}]/gu, '_')
    .replace(/\s+/gu, ' ')
    .trim()
    .slice(0, 80) || '申请人'
}

function requireExtension(extension: string): string {
  const normalized = extension.toLowerCase()
  if (!['.jpg', '.png', '.webp'].includes(normalized)) {
    throw new RangeError('图片扩展名无效')
  }
  return normalized
}

/** 付款截图展示名：申请人-静态节点续费-{YYYYMMDD}，只改展示名不改对象键。 */
export function buildProxyNodeRenewalProofFilename(input: {
  readonly displayName: string
  readonly extension: string
  readonly uploadedAt: Date
}): string {
  return [
    safeDisplayName(input.displayName),
    '-静态节点续费-',
    formatShanghaiDate(input.uploadedAt),
    requireExtension(input.extension),
  ].join('')
}

/** 收款码展示名：管理员-静态节点续费收款码-{YYYYMMDD}，只改展示名不改对象键。 */
export function buildProxyNodeRenewalQrFilename(input: {
  readonly displayName: string
  readonly extension: string
  readonly uploadedAt: Date
}): string {
  return [
    safeDisplayName(input.displayName),
    '-静态节点续费收款码-',
    formatShanghaiDate(input.uploadedAt),
    requireExtension(input.extension),
  ].join('')
}
