/**
 * wx.showModal 的 confirmColor 只接受十六进制，不能用 WXSS 变量；
 * 这里与 styles/tokens.wxss 的 --color-danger 保持同步。
 */
export const DANGER_CONFIRM_COLOR = '#d92d20'

export function confirmModal(options: {
  title: string
  content: string
  confirmText?: string
  confirmColor?: string
}): Promise<boolean> {
  return new Promise<boolean>((resolve) => {
    wx.showModal({
      ...options,
      success: result => resolve(result.confirm),
      fail: () => resolve(false),
    })
  })
}
