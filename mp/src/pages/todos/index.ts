import { guardAuthenticatedPage } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'

Page({
  onShow() {
    selectTabBar(this, 1)
    void guardAuthenticatedPage()
  },
})
