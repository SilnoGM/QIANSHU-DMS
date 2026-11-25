import { ROUTES, type RoutePath } from './routes'

export interface AppEntry {
  label: string
  note: string
  icon: string
  route: RoutePath
}

/**
 * 业务入口的单一清单：首页快捷入口与「业务」tab 共用，
 * 新增业务域时只改这里和 app.json pages。
 */
export const BUSINESS_ENTRIES: AppEntry[] = [
  { label: '开票', note: '申请与记录', icon: 'bill', route: ROUTES.invoice },
  { label: '采购', note: '采购单与进度', icon: 'cart', route: ROUTES.purchase },
  { label: '销售', note: '销售订单', icon: 'chart-bar', route: ROUTES.sales },
  { label: '财务', note: '收付款与账单', icon: 'wallet', route: ROUTES.finance },
]
