import { ROUTES, type RoutePath } from './routes'

export interface AppEntry {
  label: string
  note: string
  route: RoutePath
}

/**
 * 业务入口的单一清单：首页快捷入口与「业务」tab 共用，
 * 新增业务域时只改这里和 app.json pages。
 */
export const BUSINESS_ENTRIES: AppEntry[] = [
  { label: '开票', note: '申请、退回重填与发票照片', route: ROUTES.invoice },
  { label: '采购', note: '采购单查询、审核与货件跟踪', route: ROUTES.purchase },
  { label: '销售', note: '销售订单、收款与对账', route: ROUTES.sales },
  { label: '财务', note: '资金账户、提款与付款记录', route: ROUTES.finance },
]
