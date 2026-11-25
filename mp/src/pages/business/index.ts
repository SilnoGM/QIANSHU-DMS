import { BUSINESS_ENTRIES } from '../../lib/app-entries'
import { openRoute } from '../../lib/routes'
import { guardAuthenticatedPage } from '../../lib/session'

type EntryTapEvent = {
  currentTarget: {
    dataset: {
      route?: unknown
    }
  }
}

Page({
  data: {
    entries: BUSINESS_ENTRIES,
  },

  onShow() {
    void guardAuthenticatedPage()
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
