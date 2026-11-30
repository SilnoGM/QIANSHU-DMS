import { errorMessage, loadMe } from '../../lib/auth'
import { formatShanghai } from '../../lib/datetime'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import type { MpMe } from '../../lib/types'

Page({
  data: {
    loading: true,
    error: '',
    passwordStatus: '',
    passwordVariant: 'info',
    accountLastLogin: '',
    currentBindingOpenid: '',
    currentBindingLastLogin: '',
    currentBindingBoundAt: '',
  },

  onShow() {
    void this.load()
  },

  async load() {
    this.setData({ loading: true, error: '' })
    try {
      const me: MpMe = await loadMe()
      const current = me.bindings.find(binding => binding.current) ?? null
      this.setData({
        loading: false,
        passwordStatus: me.user.mustChangePassword ? '需修改' : '已设置',
        passwordVariant: me.user.mustChangePassword ? 'warning' : 'success',
        accountLastLogin: formatShanghai(me.user.lastLoginAt),
        currentBindingOpenid: current?.maskedOpenid ?? '—',
        currentBindingLastLogin: formatShanghai(current?.lastLoginAt ?? null),
        currentBindingBoundAt: formatShanghai(current?.boundAt ?? null),
      })
    }
    catch (error) {
      this.setData({ loading: false, error: errorMessage(error) })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
  },
})
