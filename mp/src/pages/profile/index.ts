import { errorMessage, loadMe, logout, removeBinding } from '../../lib/auth'
import { formatShanghai } from '../../lib/datetime'
import { openRoute, ROUTES } from '../../lib/routes'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'
import { enterTabPage } from '../../lib/tab-transition'
import type { MpBinding, MpMe } from '../../lib/types'
import { confirmModal } from '../../lib/ui'

interface BindingView extends MpBinding {
  boundAtText: string
  lastLoginAtText: string
}

type RemoveTapEvent = {
  currentTarget: {
    dataset: {
      id?: unknown
      current?: unknown
    }
  }
}

function toBindingView(binding: MpBinding): BindingView {
  return {
    ...binding,
    boundAtText: formatShanghai(binding.boundAt),
    lastLoginAtText: formatShanghai(binding.lastLoginAt),
  }
}

Page({
  data: {
    loading: true,
    me: null as MpMe | null,
    bindings: [] as BindingView[],
    version: 'dev',
    error: '',
    tabEnterClass: '',
    tabExitClass: '',
  },

  onShow() {
    selectTabBar(this, 2)
    enterTabPage(this, 2)
    const account = wx.getAccountInfoSync()
    this.setData({ version: account.miniProgram.version || 'dev' })
    void this.load()
  },

  async load() {
    this.setData({ loading: true, error: '' })
    try {
      const me = await loadMe()
      this.setData({
        loading: false,
        me,
        bindings: me.bindings.map(toBindingView),
      })
    }
    catch (error) {
      const message = errorMessage(error)
      this.setData({ loading: false, me: null, error: message })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
  },

  onMyProfile() {
    openRoute(ROUTES.myProfile)
  },

  async onRemove(event: RemoveTapEvent) {
    const id = event.currentTarget.dataset.id
    const current = event.currentTarget.dataset.current === true
    if (typeof id !== 'string' || id.length === 0) {
      return
    }

    const confirmed = await confirmModal({
      title: '移除微信绑定',
      content: current
        ? '移除当前微信后需要重新用工号密码绑定，是否继续？'
        : '移除后该微信需要重新用工号密码绑定，是否继续？',
      confirmText: '移除',
      confirmColor: '#e7000b',
    })
    if (!confirmed) {
      return
    }

    try {
      await removeBinding(id)
      if (current) {
        redirectToLogin()
        return
      }
      wx.showToast({ title: '已移除', icon: 'success' })
      await this.load()
    }
    catch (error) {
      wx.showToast({ title: errorMessage(error), icon: 'none' })
    }
  },

  async onLogout() {
    const confirmed = await confirmModal({
      title: '退出登录',
      content: '退出后下次进入需要重新登录。',
      confirmText: '退出',
    })
    if (!confirmed) {
      return
    }

    await logout()
    redirectToLogin()
  },
})
