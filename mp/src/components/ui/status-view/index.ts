Component({
  properties: {
    mode: {
      type: String,
      value: 'empty',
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
  },

  observers: {
    skeletonRows(value: number) {
      const count = Number.isFinite(value)
        ? Math.max(1, Math.min(10, Math.floor(value)))
        : 3
      this.setData({ skeletonList: Array.from({ length: count }) })
    },
  },

  methods: {
    onAction() {
      this.triggerEvent('action')
    },
  },
})
