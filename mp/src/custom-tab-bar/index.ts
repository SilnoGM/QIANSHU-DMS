interface TabBarItem {
  pagePath: string
  text: string
  icon: string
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
    items: [
      {
        pagePath: '/pages/business/index',
        text: '业务',
        icon: 'view-module',
      },
      {
        pagePath: '/pages/todos/index',
        text: '待办',
        icon: 'task',
      },
      {
        pagePath: '/pages/profile/index',
        text: '我的',
        icon: 'user',
      },
    ] as TabBarItem[],
  },

  lifetimes: {
    attached() {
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
