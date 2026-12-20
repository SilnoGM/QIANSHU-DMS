/**
 * 静态节点续费的稳定契约：状态、权限码、编号、媒体用途与限额。
 *
 * 媒体用途必须与迁移里的 `media_assets_upload_purpose_check` 以及
 * `enforce_ready_media_asset_reference` 保持同一集合，否则上传能成功但引用会失败。
 */
export const PROXY_NODE_RENEWAL_STATUS_VALUES = [
  'PENDING_PAYMENT_CODE',
  'PENDING',
  'COMPLETED',
  'REJECTED',
  'WITHDRAWN',
  'VOIDED',
] as const
export type ProxyNodeRenewalStatusValue = (typeof PROXY_NODE_RENEWAL_STATUS_VALUES)[number]

export const PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES = [
  'ALL',
  ...PROXY_NODE_RENEWAL_STATUS_VALUES,
] as const
export type ProxyNodeRenewalStatusFilterValue = (typeof PROXY_NODE_RENEWAL_STATUS_FILTER_VALUES)[number]

/** 运营只看本人，财务看全部：读取权限分成两个码，不能靠数据范围兜底。 */
export const PROXY_NODE_RENEWAL_PERMISSION_READ_SELF = 'proxy-node-renewals:read-self'
export const PROXY_NODE_RENEWAL_PERMISSION_CREATE = 'proxy-node-renewals:create'
export const PROXY_NODE_RENEWAL_PERMISSION_READ = 'proxy-node-renewals:read'
export const PROXY_NODE_RENEWAL_PERMISSION_PAY = 'proxy-node-renewals:pay'
export const PROXY_NODE_RENEWAL_PERMISSION_CODES = [
  PROXY_NODE_RENEWAL_PERMISSION_READ_SELF,
  PROXY_NODE_RENEWAL_PERMISSION_CREATE,
  PROXY_NODE_RENEWAL_PERMISSION_READ,
  PROXY_NODE_RENEWAL_PERMISSION_PAY,
] as const

export const PROXY_NODE_RENEWAL_NO_RULE_CODE = 'PROXY_NODE_RENEWAL_NO'
export const PROXY_NODE_RENEWAL_NO_CONSUMER_CODE = 'PROXY_NODE_RENEWAL.CREATE'

/** 管理员补传收款码与财务上传付款截图各自独立用途，不与广告充值复用。 */
export const PROXY_NODE_RENEWAL_QR_POOL = 'payment-recipient'
export const PROXY_NODE_RENEWAL_QR_UPLOAD_PURPOSE = 'PROXY_NODE_RENEWAL_PAYMENT_QR'
export const PROXY_NODE_RENEWAL_PROOF_POOL = 'voucher'
export const PROXY_NODE_RENEWAL_PROOF_UPLOAD_PURPOSE = 'PROXY_NODE_RENEWAL_PAYMENT_PROOF'
export const PROXY_NODE_RENEWAL_MEDIA_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const
export const PROXY_NODE_RENEWAL_MEDIA_MAX_BYTES = 10n * 1024n * 1024n

/** 下载文件名按 MIME 固定扩展名，不沿用用户上传的文件名。 */
export const PROXY_NODE_RENEWAL_EXTENSION_BY_MIME: Readonly<Record<string, string>> = Object.freeze({
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
})

export const PROXY_NODE_RENEWAL_REASON_MAX_LENGTH = 500
