const CONTACT_EMAIL = 'lxn001019@gmail.com'

interface PrivacyCapableWx {
  openPrivacyContract?: (options: { fail: () => void }) => void
}

function openPrivacyContract(): void {
  const capability = wx as unknown as PrivacyCapableWx
  if (typeof capability.openPrivacyContract !== 'function') {
    return
  }
  capability.openPrivacyContract({
    fail: () => {
      wx.showToast({ title: '请从右上角菜单查看隐私保护指引', icon: 'none' })
    },
  })
}

Page({
  data: {
    version: 'dev',
    canOpenPrivacy: false,
    contactEmail: CONTACT_EMAIL,
    year: new Date().getFullYear(),
  },

  onLoad() {
    const account = wx.getAccountInfoSync()
    const capability = wx as unknown as PrivacyCapableWx
    this.setData({
      version: account.miniProgram.version || 'dev',
      canOpenPrivacy: typeof capability.openPrivacyContract === 'function',
    })
  },

  onOpenPrivacy() {
    openPrivacyContract()
  },

  onCopyEmail() {
    wx.setClipboardData({
      data: CONTACT_EMAIL,
      success: () => {
        wx.showToast({ title: '邮箱已复制', icon: 'none' })
      },
    })
  },
})
