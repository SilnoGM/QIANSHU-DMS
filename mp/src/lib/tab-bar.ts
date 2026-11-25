interface TabBarHandle {
  setData(data: Record<string, unknown>): void
}

interface PageWithTabBar {
  getTabBar?: () => TabBarHandle | undefined
}

/**
 * 自定义 tabBar 的选中态是每个 tab 页各自的实例；
 * 页面 onShow 时必须把自身索引写回，否则切换后高亮会停在旧页。
 *
 * 关键：离开页面时为了播放滑动，色块位置会被改成目标 tab；旧页面实例不会销毁。
 * 回到该页时必须先无动画归位，否则会从残留位置反向滑一次（抽搐）。
 */
export function selectTabBar(page: unknown, selected: number): void {
  const target = page as PageWithTabBar
  const tabBar = typeof target.getTabBar === 'function'
    ? target.getTabBar()
    : undefined

  if (tabBar === undefined) {
    return
  }

  tabBar.setData({
    selected,
    indicatorIndex: selected,
    animated: false,
  })
  // 归位完成后再开启过渡，后续点击才有滑动效果。
  setTimeout(() => {
    tabBar.setData({ animated: true })
  }, 60)
}
