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

Component({
  data: {
    selected: 0,
    switching: false,
    animated: false,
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
    ready() {
      // 首帧先按当前 tab 就位，之后再开启过渡，避免进入页面时色块从左侧滑过来。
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
      this.setData({ selected: index, switching: true })
      setTimeout(() => {
        wx.switchTab({
          url: item.pagePath,
          complete: () => this.setData({ switching: false }),
        })
      }, SEGMENT_SLIDE_MS)
    },
  },
})
