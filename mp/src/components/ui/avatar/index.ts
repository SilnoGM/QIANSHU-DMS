function initialOf(name: string): string {
  const trimmed = name.trim()
  return trimmed.length > 0 ? trimmed.slice(0, 1) : '?'
}

function avatarState(name: string, size: number) {
  const dimension = Number.isFinite(size) && size > 0 ? size : 72
  return {
    initial: initialOf(name),
    fontSize: Math.max(20, Math.round(dimension * 0.4)),
  }
}

Component({
  properties: {
    src: {
      type: String,
      value: '',
    },
    name: {
      type: String,
      value: '',
    },
    size: {
      type: Number,
      value: 72,
    },
  },

  data: {
    failed: false,
    initial: '?',
    fontSize: 28,
  },

  observers: {
    'src, name, size'(src: string, name: string, size: number) {
      this.setData({
        failed: false,
        ...avatarState(name, size),
      })
    },
  },

  lifetimes: {
    attached() {
      this.setData(avatarState(this.data.name, this.data.size))
    },
  },

  methods: {
    onError() {
      this.setData({ failed: true })
    },
  },
})
