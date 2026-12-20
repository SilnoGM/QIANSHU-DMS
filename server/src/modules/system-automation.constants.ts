/**
 * DMS 系统托管账号的稳定标识与展示名。
 *
 * 该账号由迁移 20261126130000_purchase_auto_review 创建，始终保持无角色、不可登录：
 * 审计与历史外键引用固定 ID，后续任何迁移只允许改显示名/用户名，不得改变 ID 或授予角色。
 * 采购审核与开票审核自动托管共用同一账号。
 */
export const SYSTEM_AUTOMATION_ACCOUNT_ID =
  '00000000-0000-4000-8000-000000002449' as const

/** 20261218100000_invoice_auto_review 迁移后的统一登录名。 */
export const SYSTEM_AUTOMATION_USERNAME = 'dms-system-automation' as const

/** 迁移后的统一展示名。 */
export const SYSTEM_AUTOMATION_DISPLAY_NAME = 'DMS系统托管' as const
