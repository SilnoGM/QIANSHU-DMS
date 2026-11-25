import { errorMessage, listBindings, removeBinding } from '../../lib/auth'
import { formatShanghai } from '../../lib/datetime'
import { redirectToLogin, requiresLogin } from '../../lib/session'
import type { MpBinding } from '../../lib/types'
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
    bindings: [] as BindingView[],
    error: '',
  },

  onShow() {
    void this.load()
  },

  async load() {
    this.setData({ loading: true, error: '' })
    try {
      const bindings = await listBindings()
      this.setData({ loading: false, bindings: bindings.map(toBindingView) })
    }
    catch (error) {
      this.setData({
        loading: false,
        bindings: [],
        error: errorMessage(error),
      })
      if (requiresLogin(error)) {
        redirectToLogin()
      }
    }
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
      confirmColor: '#ff3b30',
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
})
