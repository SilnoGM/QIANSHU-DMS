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

/**
 * 点击后、新页面 tabBar 实例创建前记录目标索引。
 * 不能只靠 attached 时的 getCurrentPages()：新页面尚未入栈时拿不到路由，
 * 会先画在默认的“业务”再滑向目标，看起来就是色块抽搐。
 */
let pendingTabIndex: number | null = null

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
      // 优先使用 onSwitch 记录的目标索引，保证新页面首帧就画在正确位置。
      if (pendingTabIndex !== null) {
        const index = pendingTabIndex
        pendingTabIndex = null
        if (index >= 0 && index < this.data.items.length) {
          this.setData({ selected: index })
          return
        }
      }

      // 冷启动或直接进入 tab 页时，再按当前路由兜底。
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

      // 先让选中色块滑到目标按钮，再切页；色块动效在切页前后保持连续。
      pendingTabIndex = index
      this.setData({ selected: index, switching: true })
      setTimeout(() => {
        wx.switchTab({
          url: item.pagePath,
          complete: () => this.setData({ switching: false }),
          fail: () => {
            pendingTabIndex = null
          },
        })
      }, SEGMENT_SLIDE_MS)
    },
  },
})
