import { isDarkTheme } from '../lib/tab-bar'

interface TabBarItem {
  pagePath: string
  text: string
  icon: string
  activeIcon: string
  iconDark: string
  activeIconDark: string
}

type SwitchTapEvent = {
  currentTarget: {
    dataset: {
      index?: unknown
    }
  }
}

Component({
  data: {
    selected: 0,
    dark: false,
    items: [
      {
        pagePath: '/pages/business/index',
        text: '业务',
        icon: '/assets/tabbar/business.png',
        activeIcon: '/assets/tabbar/business-active.png',
        iconDark: '/assets/tabbar/business-dark.png',
        activeIconDark: '/assets/tabbar/business-active-dark.png',
      },
      {
        pagePath: '/pages/todos/index',
        text: '待办',
        icon: '/assets/tabbar/todos.png',
        activeIcon: '/assets/tabbar/todos-active.png',
        iconDark: '/assets/tabbar/todos-dark.png',
        activeIconDark: '/assets/tabbar/todos-active-dark.png',
      },
      {
        pagePath: '/pages/profile/index',
        text: '我的',
        icon: '/assets/tabbar/profile.png',
        activeIcon: '/assets/tabbar/profile-active.png',
        iconDark: '/assets/tabbar/profile-dark.png',
        activeIconDark: '/assets/tabbar/profile-active-dark.png',
      },
    ] as TabBarItem[],
  },

  lifetimes: {
    attached() {
      this.setData({ dark: isDarkTheme() })

      // 每个 tab 页各有一份 tabBar 实例，按当前路由兜底；
      // 页面 onShow 还会调用 selectTabBar 再同步一次。
      const pages = getCurrentPages()
      const current = pages[pages.length - 1] as { route?: string } | undefined
      const route = current?.route
      if (typeof route !== 'string') {
        return
      }
      const index = this.data.items.findIndex(item => item.pagePath === '/' + route)
      if (index >= 0) {
        this.setData({ selected: index })
      }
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

      // 再次点击当前 tab：回到页首。
      if (index === this.data.selected) {
        wx.pageScrollTo({ scrollTop: 0, duration: 0 })
        return
      }

      // 标准底栏不需要等待滑动动画：先给选中反馈，再立即切页。
      // 失败时恢复原选中项，避免视觉状态与真实页面不一致。
      const previous = this.data.selected
      this.setData({ selected: index })
      wx.switchTab({
        url: item.pagePath,
        fail: () => {
          this.setData({ selected: previous })
        },
      })
    },
  },
})
