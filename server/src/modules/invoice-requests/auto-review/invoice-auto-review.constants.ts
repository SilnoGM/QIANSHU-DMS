import { SYSTEM_AUTOMATION_ACCOUNT_ID } from '../../system-automation.constants'

/**
 * 开票审核自动托管的固定参数。
 *
 * 执行账号复用 DMS 系统托管账号（无角色、不可登录），通过开票访问层的显式豁免获得
 * 跨提交人操作能力；任务、重试与租约参数集中在这里，扫描命令与服务共用同一份真值。
 */
export const INVOICE_AUTO_REVIEW_SETTINGS_ID = 'default' as const

/** DMS 系统托管账号 ID，审计与状态历史外键使用。 */
export const INVOICE_AUTO_REVIEW_ACTOR_ID = SYSTEM_AUTOMATION_ACCOUNT_ID

/** 单轮最多处理的开票申请数，避免集中提交时长时间占用数据库连接。 */
export const INVOICE_AUTO_REVIEW_DEFAULT_LIMIT = 5
export const INVOICE_AUTO_REVIEW_MAX_LIMIT = 5

/**
 * 最多尝试次数（首次执行 + 3 次重试）；用尽后转人工并记录失败审计。
 * 计数在领取任务时递增，因此最后一次失败时 attempts 等于本值。
 */
export const INVOICE_AUTO_REVIEW_MAX_ATTEMPTS = 4

/** 第 1/2/3 次失败后的等待时间；长度等于 MAX_ATTEMPTS - 1。 */
export const INVOICE_AUTO_REVIEW_RETRY_DELAYS_MS = [
  60_000,
  300_000,
  900_000,
] as const

/** 领取租约；进程崩溃后超过该时间的 PROCESSING 任务可被重新领取。 */
export const INVOICE_AUTO_REVIEW_LEASE_MS = 10 * 60_000
