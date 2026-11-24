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
