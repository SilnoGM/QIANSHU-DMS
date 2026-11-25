import { guardAuthenticatedPage } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'
import { enterTabPage } from '../../lib/tab-transition'

Page({
  data: {
    tabEnterClass: '',
    tabExitClass: '',
  },

  onShow() {
    selectTabBar(this, 1)
    enterTabPage(this, 1)
    void guardAuthenticatedPage()
  },
})
