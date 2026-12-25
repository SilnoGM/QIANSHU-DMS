/**
 * 运营杂费的稳定契约：类别、结算方式、状态、权限、编号、媒体用途与限额。
 *
 * 类别与结算方式的固定映射是资金的语义边界：非「其他」类别由服务端按映射派生，
 * 客户端不得提交结算方式；只有「其他」允许在按比例 / 公司全担 / 用户全担之间选择。
 * 媒体用途必须与迁移里的 `media_assets_upload_purpose_check` 与
 * `enforce_ready_media_asset_reference` 保持同一集合，否则上传能成功但引用会失败。
 */
export const OPERATING_MISC_EXPENSE_CATEGORY_VALUES = [
  'AD_ACCOUNT_OPENING',
  'ACCOUNT_PAGE_BM_LINE',
  'UNBAN_CERTIFICATION',
  'REPAIR',
  'RENT_PROPERTY',
  'UTILITY_AIRCON_HEAT',
  'OFFICE_DRINKING_WATER',
  'PUBLIC_VPN',
  'TAIWAN_ACCOUNT_TRANSFER',
  'MACHINE_VIEWING_SHARED',
  'DMS_DEVELOPMENT_MAINTENANCE',
  'OTHER',
] as const
export type OperatingMiscExpenseCategoryValue = (typeof OPERATING_MISC_EXPENSE_CATEGORY_VALUES)[number]

export const OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES = [
  'USER_COMPANY_SHARE',
  'COMPANY_FULL',
  'USER_FULL',
] as const
export type OperatingMiscExpenseSettlementModeValue = (typeof OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES)[number]

export const OPERATING_MISC_EXPENSE_STATUS_VALUES = ['POSTED', 'VOIDED'] as const
export type OperatingMiscExpenseStatusValue = (typeof OPERATING_MISC_EXPENSE_STATUS_VALUES)[number]

export const OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES = [
  'ALL',
  ...OPERATING_MISC_EXPENSE_STATUS_VALUES,
] as const
export type OperatingMiscExpenseStatusFilterValue = (typeof OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES)[number]

export const OPERATING_MISC_EXPENSE_CATEGORY_LABELS: Readonly<Record<OperatingMiscExpenseCategoryValue, string>> = Object.freeze({
  AD_ACCOUNT_OPENING: '广告开户',
  ACCOUNT_PAGE_BM_LINE: '个号/主页/BM/LINE',
  UNBAN_CERTIFICATION: '解封解限认证',
  REPAIR: '维修费',
  RENT_PROPERTY: '房租物业',
  UTILITY_AIRCON_HEAT: '水电空调暖气',
  OFFICE_DRINKING_WATER: '办公室饮用水',
  PUBLIC_VPN: '公共VPN',
  TAIWAN_ACCOUNT_TRANSFER: '台湾账户转账',
  MACHINE_VIEWING_SHARED: '展机看机均摊',
  DMS_DEVELOPMENT_MAINTENANCE: '千树DMS开发维护',
  OTHER: '其他',
})

export const OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_LABELS: Readonly<Record<OperatingMiscExpenseSettlementModeValue, string>> = Object.freeze({
  USER_COMPANY_SHARE: '用户与公司按比例',
  COMPANY_FULL: '公司全担',
  USER_FULL: '用户全担',
})

/**
 * 非「其他」类别的固定结算方式；`OTHER` 为 null，表示录入时必须显式选择。
 * 数据库 CHECK 约束与本表同口径，防止绕过服务端写入不合法组合。
 */
export const OPERATING_MISC_EXPENSE_CATEGORY_SETTLEMENT_MODES: Readonly<Record<
  OperatingMiscExpenseCategoryValue,
  OperatingMiscExpenseSettlementModeValue | null
>> = Object.freeze({
  AD_ACCOUNT_OPENING: 'USER_COMPANY_SHARE',
  ACCOUNT_PAGE_BM_LINE: 'USER_COMPANY_SHARE',
  UNBAN_CERTIFICATION: 'USER_COMPANY_SHARE',
  REPAIR: 'USER_COMPANY_SHARE',
  RENT_PROPERTY: 'COMPANY_FULL',
  UTILITY_AIRCON_HEAT: 'COMPANY_FULL',
  OFFICE_DRINKING_WATER: 'COMPANY_FULL',
  PUBLIC_VPN: 'USER_COMPANY_SHARE',
  TAIWAN_ACCOUNT_TRANSFER: 'USER_COMPANY_SHARE',
  MACHINE_VIEWING_SHARED: 'USER_COMPANY_SHARE',
  DMS_DEVELOPMENT_MAINTENANCE: 'COMPANY_FULL',
  OTHER: null,
})

export const OPERATING_MISC_EXPENSE_PERMISSION_READ = 'operating-misc-expenses:read'
/** 运营本人读取自己在杂费中的分摊金额，只服务日常运营报表本人口径，不开放财务杂费列表。 */
export const OPERATING_MISC_EXPENSE_PERMISSION_READ_SELF = 'operating-misc-expenses:read-self'
export const OPERATING_MISC_EXPENSE_PERMISSION_CREATE = 'operating-misc-expenses:create'
export const OPERATING_MISC_EXPENSE_PERMISSION_VOID = 'operating-misc-expenses:void'
export const OPERATING_MISC_EXPENSE_PERMISSION_CODES = [
  OPERATING_MISC_EXPENSE_PERMISSION_READ,
  OPERATING_MISC_EXPENSE_PERMISSION_READ_SELF,
  OPERATING_MISC_EXPENSE_PERMISSION_CREATE,
  OPERATING_MISC_EXPENSE_PERMISSION_VOID,
] as const

export const OPERATING_MISC_EXPENSE_NO_RULE_CODE = 'OPERATING_MISC_EXPENSE_NO'
export const OPERATING_MISC_EXPENSE_NO_CONSUMER_CODE = 'OPERATING_MISC_EXPENSE.CREATE'

export const OPERATING_MISC_EXPENSE_PROOF_POOL = 'voucher'
export const OPERATING_MISC_EXPENSE_PROOF_UPLOAD_PURPOSE = 'OPERATING_MISC_EXPENSE_PAYMENT_PROOF'
export const OPERATING_MISC_EXPENSE_MEDIA_MIME_TYPES = ['image/jpeg', 'image/png', 'image/webp'] as const
export const OPERATING_MISC_EXPENSE_MEDIA_MAX_BYTES = 10n * 1024n * 1024n
export const OPERATING_MISC_EXPENSE_EXTENSION_BY_MIME: Readonly<Record<string, string>> = Object.freeze({
  'image/jpeg': '.jpg',
  'image/png': '.png',
  'image/webp': '.webp',
})

export const OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH = 500
export const OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH = 500
export const OPERATING_MISC_EXPENSE_SUMMARY = '运营杂费'
