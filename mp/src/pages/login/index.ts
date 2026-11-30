import { bind, errorMessage, loginSilently } from '../../lib/auth'
import { ROUTES } from '../../lib/routes'
import { clearLoggedOut, isLoggedOut } from '../../lib/token'

type InputChangeEvent = { detail: { value: string } }

Page({
  data: {
    loading: true,
    unbound: false,
    submitting: false,
    loggedOut: false,
    username: '',
    password: '',
    usernameFocused: false,
    passwordFocused: false,
    error: '',
  },

  onShow() {
    void this.bootstrap()
  },

  async bootstrap() {
    if (isLoggedOut()) {
      this.setData({
        loading: false,
        unbound: false,
        loggedOut: true,
        error: '',
      })
      return
    }

    this.setData({ loading: true, unbound: false, loggedOut: false, error: '' })
    try {
      const result = await loginSilently()
      if (result.status === 'BOUND') {
        wx.switchTab({ url: ROUTES.business })
        return
      }
      this.setData({ loading: false, unbound: true })
    }
    catch (error) {
      this.setData({
        loading: false,
        unbound: false,
        error: errorMessage(error),
      })
    }
  },

  onWechatLogin() {
    clearLoggedOut()
    this.setData({ loggedOut: false })
    void this.bootstrap()
  },

  onRetry() {
    void this.bootstrap()
  },

  onUsername(event: InputChangeEvent) {
    this.setData({ username: event.detail.value, error: '' })
  },

  onPassword(event: InputChangeEvent) {
    this.setData({ password: event.detail.value, error: '' })
  },

  onUsernameFocus() {
    this.setData({ usernameFocused: true })
  },

  onUsernameBlur() {
    this.setData({ usernameFocused: false })
  },

  onPasswordFocus() {
    this.setData({ passwordFocused: true })
  },

  onPasswordBlur() {
    this.setData({ passwordFocused: false })
  },

  async onSubmit() {
    if (this.data.submitting) {
      return
    }

    const username = this.data.username.trim()
    const password = this.data.password
    if (username.length === 0 || password.length === 0) {
      this.setData({ error: '请输入账号和密码' })
      return
    }

    this.setData({ submitting: true, error: '' })
    try {
      const result = await bind(username, password)
      wx.showToast({
        title: result.addedBinding ? '已新增微信绑定' : '登录成功',
        icon: 'success',
      })
      wx.switchTab({ url: ROUTES.business })
    }
    catch (error) {
      this.setData({ error: errorMessage(error) })
    }
    finally {
      this.setData({ submitting: false })
    }
  },
})
