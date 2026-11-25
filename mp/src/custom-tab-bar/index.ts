interface TabBarItem {
  pagePath: string
  text: string
  icon: string
  activeIcon: string
}

type SwitchTapEvent = {
  currentTarget: {
    dataset: {
      index?: unknown
    }
  }
}

/** 与选中色块的 transform 过渡时长保持一致，滑到位后再切换页面。 */
const SEGMENT_SLIDE_MS = 220

function appPendingTabIndex(): number | null {
  const value = getApp<IAppOption>().globalData.pendingTabIndex
  return typeof value === 'number' ? value : null
}

function setAppPendingTabIndex(value: number | null): void {
  getApp<IAppOption>().globalData.pendingTabIndex = value
}

Component({
  data: {
    selected: 0,
    switching: false,
    animated: false,
    indicatorVisible: false,
    items: [
      {
        pagePath: '/pages/business/index',
        text: '业务',
        icon: '/assets/tabbar/business.png',
        activeIcon: '/assets/tabbar/business-active.png',
      },
      {
        pagePath: '/pages/todos/index',
        text: '待办',
        icon: '/assets/tabbar/todos.png',
        activeIcon: '/assets/tabbar/todos-active.png',
      },
      {
        pagePath: '/pages/profile/index',
        text: '我的',
        icon: '/assets/tabbar/profile.png',
        activeIcon: '/assets/tabbar/profile-active.png',
      },
    ] as TabBarItem[],
  },

  lifetimes: {
    attached() {
      // 每个 tab 页各有一份 tabBar 实例，其模块作用域不共享；
      // 目标索引必须放在 App.globalData 里，新实例首帧才能直接落在正确位置。
      const pending = appPendingTabIndex()
      if (pending !== null) {
        setAppPendingTabIndex(null)
        if (pending >= 0 && pending < this.data.items.length) {
          this.setData({ selected: pending })
          return
        }
      }

      // 冷启动或直接进入 tab 页时，按当前路由兜底。
      const pages = getCurrentPages()
      const current = pages[pages.length - 1] as { route?: string } | undefined
      const route = current?.route
      if (typeof route === 'string') {
        const index = this.data.items.findIndex(item => item.pagePath === '/' + route)
        if (index >= 0) {
          this.setData({ selected: index })
        }
      }
    },

    ready() {
      // 首帧隐藏色块，就位后再显示；之后再开启过渡，避免进入页面时从左侧滑来。
      setTimeout(() => {
        this.setData({ indicatorVisible: true })
      }, 0)
      setTimeout(() => {
        this.setData({ animated: true })
      }, 60)
    },
  },

  methods: {
    onSwitch(event: SwitchTapEvent) {
      const index = Number(event.currentTarget.dataset.index)
      if (!Number.isInteger(index)) {
        return
      }

      const item = this.data.items[index]
      if (item === undefined) {
        return
      }

      // 再次点击当前 tab 时回到页首，符合小程序底部导航的常见预期。
      if (index === this.data.selected) {
        wx.pageScrollTo({ scrollTop: 0, duration: 0 })
        return
      }
      if (this.data.switching) {
        return
      }

      // 先让选中色块滑到目标按钮，再切页；目标索引写入 App.globalData，
      // 新页面 tabBar 实例 attached 时直接消费，避免切页后再滑一次。
      setAppPendingTabIndex(index)
      this.setData({ selected: index, switching: true })
      setTimeout(() => {
        wx.switchTab({
          url: item.pagePath,
          complete: () => this.setData({ switching: false }),
          fail: () => setAppPendingTabIndex(null),
        })
      }, SEGMENT_SLIDE_MS)
    },
  },
})
