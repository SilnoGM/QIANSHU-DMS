interface TabBarHandle {
  setData(data: Record<string, unknown>): void
}

interface PageWithTabBar {
  getTabBar?: () => TabBarHandle | undefined
}

export function isDarkTheme(): boolean {
  try {
    return wx.getSystemInfoSync().theme === 'dark'
  }
  catch {
    return false
  }
}

/**
 * 自定义 tabBar 的选中态是每个 tab 页各自的实例；
 * 页面 onShow 时必须把自身索引写回，否则切换后高亮会停在旧页。
 * 底栏图标是两套 PNG，深色状态也要随页面显示同步。
 */
export function selectTabBar(page: unknown, selected: number): void {
  const target = page as PageWithTabBar
  const tabBar = typeof target.getTabBar === 'function'
    ? target.getTabBar()
    : undefined

  if (tabBar === undefined) {
    return
  }

  tabBar.setData({ selected, dark: isDarkTheme() })
}
