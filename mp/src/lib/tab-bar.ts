interface TabBarHandle {
  setData(data: Record<string, unknown>): void
}

interface PageWithTabBar {
  getTabBar?: () => TabBarHandle | undefined
}

/**
 * 自定义 tabBar 的选中态是每个 tab 页各自的实例；
 * 页面 onShow 时必须把自身索引写回，否则切换后高亮会停在旧页。
 */
export function selectTabBar(page: unknown, selected: number): void {
  const target = page as PageWithTabBar
  const tabBar = typeof target.getTabBar === 'function'
    ? target.getTabBar()
    : undefined

  if (tabBar === undefined) {
    return
  }

  tabBar.setData({ selected })
}
