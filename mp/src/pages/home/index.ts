import { errorMessage, loadMe } from '../../lib/auth'
import { MpApiError } from '../../lib/request'
import type { MpMe } from '../../lib/types'

Page({
  data: {
    loading: true,
    me: null as MpMe | null,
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
      const message = errorMessage(error)
      const requiresLogin = error instanceof MpApiError
        && (error.statusCode === 401 || error.code === 'MP_BINDING_REQUIRED')
      this.setData({ loading: false, me: null, error: message })
      if (requiresLogin) {
        wx.reLaunch({ url: '/pages/login/index' })
      }
    }
  },

  onProfile() {
    wx.navigateTo({ url: '/pages/profile/index' })
  },
})
