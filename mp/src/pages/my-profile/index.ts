import { errorMessage, loadMe } from '../../lib/auth'
import { redirectToLogin, requiresLogin } from '../../lib/session'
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
      this.setData({ loading: false, me: null, error: errorMessage(error) })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
  },
})
