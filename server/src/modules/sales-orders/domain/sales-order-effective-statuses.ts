import type { SalesOrderStatus } from '../../../generated/prisma/enums'

/**
 * 计入销售额、业绩与销售报表的有效订单状态：已确认、待对账、已完成。
 *
 * 草稿、已取消与已终止不进入销售金额口径；日历、业绩和销售报表必须共用这一份集合，
 * 避免三个入口各自维护状态列表产生口径漂移。
 */
export const SALES_ORDER_EFFECTIVE_STATUSES = [
  'CONFIRMED',
  'PENDING_RECONCILIATION',
  'COMPLETED',
] as const satisfies readonly SalesOrderStatus[]
