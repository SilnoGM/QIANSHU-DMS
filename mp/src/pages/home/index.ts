import { errorMessage, loadMe } from '../../lib/auth'
import { openRoute, ROUTES, type RoutePath } from '../../lib/routes'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import type { MpMe } from '../../lib/types'

interface HomeEntry {
  label: string
  note: string
  route: RoutePath
}

type EntryTapEvent = {
  currentTarget: {
    dataset: {
      route?: unknown
    }
  }
}

const HOME_ENTRIES: HomeEntry[] = [
  { label: '开票', note: '申请与记录', route: ROUTES.invoice },
  { label: '采购', note: '采购单与货件', route: ROUTES.purchase },
  { label: '销售', note: '订单与收款', route: ROUTES.sales },
  { label: '财务', note: '资金与提款', route: ROUTES.finance },
  { label: '通知', note: '消息与提醒', route: ROUTES.notifications },
  { label: '我的资料', note: '个人信息', route: ROUTES.myProfile },
]

Page({
  data: {
    loading: true,
    me: null as MpMe | null,
    entries: HOME_ENTRIES,
    error: '',
  },

  onShow() {
    void this.load()
  },

  async load() {
    this.setData({ loading: true, error: '' })
    try {
      const me = await loadMe()
      this.setData({ loading: false, me })
    }
    catch (error) {
      this.setData({ loading: false, me: null, error: errorMessage(error) })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
  },

  /** dataset 值来自模板，仍按常量表反查，避免任意字符串进入导航函数。 */
  onEntry(event: EntryTapEvent) {
    const route = event.currentTarget.dataset.route
    const entry = HOME_ENTRIES.find(item => item.route === route)
    if (entry !== undefined) {
      openRoute(entry.route)
    }
  },
})
