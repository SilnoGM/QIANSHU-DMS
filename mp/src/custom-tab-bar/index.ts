interface TabBarItem {
  pagePath: string
  text: string
  icon: string
  activeIcon: string
  activeIconDark: string
}

type SwitchTapEvent = {
  currentTarget: {
    dataset: {
      index?: unknown
    }
  }
}

/** 与选中色块的 transform 过渡时长（220ms）留足余量，滑到位后再切换页面。 */
const SEGMENT_SLIDE_MS = 300

/** 每个 tabBar 实例只保留一个待执行切换；再次点击会取消并改投新目标。 */
const switchTimers = new WeakMap<object, ReturnType<typeof setTimeout>>()

function appPendingTabIndex(): number | null {
  const value = getApp<IAppOption>().globalData.pendingTabIndex
  return typeof value === 'number' ? value : null
}

function setAppPendingTabIndex(value: number | null): void {
  getApp<IAppOption>().globalData.pendingTabIndex = value
}

function clearSwitchTimer(instance: object): void {
  const timer = switchTimers.get(instance)
  if (timer !== undefined) {
    clearTimeout(timer)
    switchTimers.delete(instance)
  }
}

function isDarkTheme(): boolean {
  try {
    return wx.getSystemInfoSync().theme === 'dark'
  }
  catch {
    return false
  }
}

Component({
  data: {
    selected: 0,
    indicatorIndex: 0,
    animated: false,
    indicatorVisible: false,
    dark: false,
    items: [
      {
        pagePath: '/pages/business/index',
        text: '业务',
        icon: '/assets/tabbar/business.png',
        activeIcon: '/assets/tabbar/business-active.png',
        activeIconDark: '/assets/tabbar/business-active-dark.png',
      },
      {
        pagePath: '/pages/todos/index',
        text: '待办',
        icon: '/assets/tabbar/todos.png',
        activeIcon: '/assets/tabbar/todos-active.png',
        activeIconDark: '/assets/tabbar/todos-active-dark.png',
      },
      {
        pagePath: '/pages/profile/index',
        text: '我的',
        icon: '/assets/tabbar/profile.png',
        activeIcon: '/assets/tabbar/profile-active.png',
        activeIconDark: '/assets/tabbar/profile-active-dark.png',
      },
    ] as TabBarItem[],
  },

  lifetimes: {
    attached() {
      this.setData({ dark: isDarkTheme() })

      // 每个 tab 页各有一份 tabBar 实例，其模块作用域不共享；
      // 目标索引必须放在 App.globalData 里，新实例首帧才能直接落在正确位置。
      const pending = appPendingTabIndex()
      if (pending !== null) {
        setAppPendingTabIndex(null)
        if (pending >= 0 && pending < this.data.items.length) {
          this.setData({ selected: pending, indicatorIndex: pending })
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
          this.setData({ selected: index, indicatorIndex: index })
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

      // 再次点击当前 tab：取消尚未执行的切换并回到页首。
      if (index === this.data.selected) {
        clearSwitchTimer(this)
        setAppPendingTabIndex(null)
        this.restoreIndicator()
        wx.pageScrollTo({ scrollTop: 0, duration: 0 })
        return
      }

      // 只移动视觉色块，不改 selected：selected 表示“该页面是不是当前 tab”，
      // 被切走的页面会保留实例，改它会让下次返回时反向滑一次。
      clearSwitchTimer(this)
      setAppPendingTabIndex(index)
      this.setData({ indicatorIndex: index })

      const timer = setTimeout(() => {
        switchTimers.delete(this)
        wx.switchTab({
          url: item.pagePath,
          complete: () => {
            // 页面切走后仍可能残留几帧渲染；延后归位，避免旧页回闪一帧旧位置。
            setTimeout(() => {
              this.restoreIndicator()
            }, 240)
          },
          fail: () => {
            // 切换失败必须恢复，否则页面停留在目标位置且 pending 变成脏值。
            setAppPendingTabIndex(null)
            this.restoreIndicator()
          },
        })
      }, SEGMENT_SLIDE_MS)
      switchTimers.set(this, timer)
    },

    /** 无动画地把色块恢复到本页自己的 tab；切页后或取消切换时调用。 */
    restoreIndicator() {
      this.setData({
        indicatorIndex: this.data.selected,
        animated: false,
      })
      setTimeout(() => {
        this.setData({ animated: true })
      }, 60)
    },
  },
})
