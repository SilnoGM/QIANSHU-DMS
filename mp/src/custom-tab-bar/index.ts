import { prepareTabExit, TAB_EXIT_DURATION_MS } from '../lib/tab-transition'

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

Component({
  data: {
    selected: 0,
    switching: false,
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

      const direction = index > this.data.selected ? 'left' : 'right'
      const pages = getCurrentPages()
      const current = pages[pages.length - 1]
      if (current !== undefined) {
        // 当前页先滑出，动画结束后再切换，避免两页瞬间硬切。
        prepareTabExit(current, direction)
      }

      this.setData({ switching: true })
      setTimeout(() => {
        wx.switchTab({
          url: item.pagePath,
          complete: () => this.setData({ switching: false }),
        })
      }, TAB_EXIT_DURATION_MS)
    },
  },
})
