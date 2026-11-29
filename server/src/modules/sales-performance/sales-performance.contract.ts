/**
 * 首页业绩看板的稳定契约值。
 *
 * 排行榜固定台币与三个已确认状态；目标金额也固定台币，不参与汇率折算。
 */
export const SALES_PERFORMANCE_READ_PERMISSION = 'sales-performance:read' as const
export const SALES_PERFORMANCE_MANAGE_PERMISSION = 'sales-performance:manage' as const

export const SALES_PERFORMANCE_PERIOD_VALUES = ['MONTH', 'YEAR'] as const
export type SalesPerformancePeriod = (typeof SALES_PERFORMANCE_PERIOD_VALUES)[number]

export const SALES_PERFORMANCE_CURRENCY_CODE = 'TWD' as const
export const SALES_PERFORMANCE_ORDER_STATUSES = [
  'CONFIRMED',
  'PENDING_RECONCILIATION',
  'COMPLETED',
] as const

export const SALES_PERFORMANCE_LEADERBOARD_DEFAULT_LIMIT = 12
export const SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT = 12

export const SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN =
  /^[0-9]{1,12}(?:\.[0-9]{1,2})?$/u

export const SALES_PERFORMANCE_TARGET_MAX_INTEGER_DIGITS = 12
export const SALES_PERFORMANCE_TARGET_MIN_AMOUNT = '0.01'

/** 月初弹窗只面向销售参与人；财务、采运、管理员即使能看板也不被强制设定目标。 */
export const SALES_PERFORMANCE_PARTICIPANT_PERMISSION = 'sales-orders:create' as const

export const SALES_PERFORMANCE_TIME_ZONE = 'Asia/Shanghai' as const
