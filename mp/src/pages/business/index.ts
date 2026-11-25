import { BUSINESS_ENTRIES } from '../../lib/app-entries'
import { errorMessage, loadMe } from '../../lib/auth'
import { openRoute } from '../../lib/routes'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'
import { enterTabPage } from '../../lib/tab-transition'
import type { MpMe } from '../../lib/types'

type EntryTapEvent = {
  currentTarget: {
    dataset: {
      route?: unknown
    }
  }
}

Page({
  data: {
    loading: true,
    me: null as MpMe | null,
    entries: BUSINESS_ENTRIES,
    error: '',
    tabEnterClass: '',
    tabExitClass: '',
  },

  onShow() {
    selectTabBar(this, 0)
    enterTabPage(this, 0)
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
    const entry = BUSINESS_ENTRIES.find(item => item.route === route)
    if (entry !== undefined) {
      openRoute(entry.route)
    }
  },
})
