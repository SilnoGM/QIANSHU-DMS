interface TabPageLike {
  setData(data: Record<string, unknown>): void
}

export const TAB_EXIT_DURATION_MS = 140

let lastTabIndex = -1

/** 在 switchTab 之前给当前页挂上滑出动画类，动画结束后再真正切换。 */
export function prepareTabExit(page: unknown, direction: 'left' | 'right'): void {
  const target = page as Partial<TabPageLike>
  if (typeof target.setData !== 'function') {
    return
  }

  target.setData({
    tabExitClass: direction === 'left' ? 'tab-exit-left' : 'tab-exit-right',
  })
}

/**
 * tab 页 onShow 时调用：按上一次所在 tab 判断滑入方向。
 * 从普通页面返回同一 tab 时不重放动画，避免每次返回都闪烁。
 */
export function enterTabPage(page: unknown, index: number): void {
  const target = page as TabPageLike
  const direction = lastTabIndex === -1 || index === lastTabIndex
    ? null
    : index > lastTabIndex ? 'right' : 'left'
  lastTabIndex = index

  // 先清空动画类，保证再次进入时同名动画能重新播放。
  target.setData({ tabEnterClass: '', tabExitClass: '' })
  if (direction === null) {
    return
  }

  const className = direction === 'right' ? 'tab-enter-right' : 'tab-enter-left'
  // 与上面的 setData 分开一次渲染，否则新增类可能被合并、动画不触发。
  setTimeout(() => {
    target.setData({ tabEnterClass: className })
  }, 16)
}
