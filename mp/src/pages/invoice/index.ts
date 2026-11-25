import { guardAuthenticatedPage } from '../../lib/session'

Page({
  onShow() {
    void guardAuthenticatedPage()
  },
})
