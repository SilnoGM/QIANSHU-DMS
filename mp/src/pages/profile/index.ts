import { resolveAvatar } from '../../lib/avatar'
import { errorMessage, loadMe, logout } from '../../lib/auth'
import { openRoute, ROUTES } from '../../lib/routes'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'
import type { MpMe } from '../../lib/types'
import { confirmModal, DANGER_CONFIRM_COLOR } from '../../lib/ui'

Page({
  data: {
    loading: true,
    me: null as MpMe | null,
    avatarSrc: '',
    error: '',
  },

  onShow() {
    selectTabBar(this, 2)
    void this.load()
  },

  async load() {
    this.setData({ loading: true, error: '' })
    try {
      const me = await loadMe()
      this.setData({ loading: false, me })
      const avatarSrc = await resolveAvatar(me.user)
      if (this.data.me?.user.id === me.user.id) {
        this.setData({ avatarSrc: avatarSrc ?? '' })
      }
    }
    catch (error) {
      this.setData({ loading: false, me: null, error: errorMessage(error) })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
  },

  onPersonalInfo() {
    openRoute(ROUTES.myProfile)
  },

  onBindings() {
    openRoute(ROUTES.bindings)
  },

  onSecurity() {
    openRoute(ROUTES.security)
  },

  onAbout() {
    openRoute(ROUTES.about)
  },

  async onLogout() {
    const confirmed = await confirmModal({
      title: '退出登录',
      content: '退出后下次进入需要重新登录。',
      confirmText: '退出',
      confirmColor: DANGER_CONFIRM_COLOR,
    })
    if (!confirmed) {
      return
    }

    await logout()
    redirectToLogin()
  },
})
