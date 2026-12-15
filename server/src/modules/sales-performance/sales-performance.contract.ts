/**
 * 首页业绩看板的稳定契约值。
 *
 * 排行榜固定台币与三个已确认状态；目标金额也固定台币，不参与汇率折算。
 */
export const SALES_PERFORMANCE_READ_PERMISSION = 'sales-performance:read' as const
export const SALES_PERFORMANCE_READ_TEAM_PERMISSION = 'sales-performance:read-team' as const
export const SALES_PERFORMANCE_MANAGE_PERMISSION = 'sales-performance:manage' as const

import { SALES_ORDER_EFFECTIVE_STATUSES } from '../sales-orders/domain/sales-order-effective-statuses'

export const SALES_PERFORMANCE_PERIOD_VALUES = ['MONTH', 'YEAR'] as const
export type SalesPerformancePeriod = (typeof SALES_PERFORMANCE_PERIOD_VALUES)[number]

export const SALES_PERFORMANCE_CURRENCY_CODE = 'TWD' as const
export const SALES_PERFORMANCE_ORDER_STATUSES = SALES_ORDER_EFFECTIVE_STATUSES

export const SALES_PERFORMANCE_LEADERBOARD_DEFAULT_LIMIT = 12
export const SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT = 12

export const SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN =
  /^[0-9]{1,12}(?:\.[0-9]{1,2})?$/u

export const SALES_PERFORMANCE_TARGET_MAX_INTEGER_DIGITS = 12
export const SALES_PERFORMANCE_TARGET_MIN_AMOUNT = '0.01'

/** 目标设置与排行榜参与只认运营人员角色；财务、采运、管理员可查看但不参与。 */
export const SALES_PERFORMANCE_PARTICIPANT_ROLE_CODE = 'operations_staff' as const

export const SALES_PERFORMANCE_TIME_ZONE = 'Asia/Shanghai' as const
