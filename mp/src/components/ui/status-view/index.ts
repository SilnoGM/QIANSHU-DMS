type StatusMode = 'empty' | 'error' | 'loading' | 'placeholder'

const DEFAULT_ICONS: Record<Exclude<StatusMode, 'loading'>, string> = {
  empty: 'file',
  error: 'error-circle',
  placeholder: 'app',
}

const DEFAULT_TITLES: Record<Exclude<StatusMode, 'loading'>, string> = {
  empty: '暂无内容',
  error: '加载失败',
  placeholder: '功能建设中',
}

function normalizeMode(value: unknown): StatusMode {
  return value === 'error' || value === 'loading' || value === 'placeholder'
    ? value
    : 'empty'
}

Component({
  properties: {
    mode: {
      type: String,
      value: 'empty',
    },
    icon: {
      type: String,
      value: '',
    },
    title: {
      type: String,
      value: '',
    },
    description: {
      type: String,
      value: '',
    },
    actionText: {
      type: String,
      value: '',
    },
    skeletonRows: {
      type: Number,
      value: 3,
    },
  },

  data: {
    skeletonList: [0, 1, 2],
    iconName: DEFAULT_ICONS.empty,
    defaultTitle: DEFAULT_TITLES.empty,
  },

  observers: {
    'mode, icon'(mode: string, icon: string) {
      const normalized = normalizeMode(mode)
      if (normalized === 'loading') {
        return
      }
      this.setData({
        iconName: icon || DEFAULT_ICONS[normalized],
        defaultTitle: DEFAULT_TITLES[normalized],
      })
    },
    skeletonRows(value: number) {
      const count = Number.isFinite(value)
        ? Math.max(1, Math.min(10, Math.floor(value)))
        : 3
      this.setData({ skeletonList: Array.from({ length: count }) })
    },
  },

  lifetimes: {
    attached() {
      // 属性观察器在部分基础库的首次赋值不触发，挂载时补一次默认图标与标题。
      const normalized = normalizeMode(this.data.mode)
      if (normalized === 'loading') {
        return
      }
      this.setData({
        iconName: this.data.icon || DEFAULT_ICONS[normalized],
        defaultTitle: DEFAULT_TITLES[normalized],
      })
    },
  },

  methods: {
    onAction() {
      this.triggerEvent('action')
    },
  },
})
