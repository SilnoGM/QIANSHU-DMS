Component({
  options: {
    multipleSlots: true,
  },

  properties: {
    loading: {
      type: Boolean,
      value: false,
    },
    error: {
      type: String,
      value: '',
    },
    empty: {
      type: Boolean,
      value: false,
    },
    placeholder: {
      type: Boolean,
      value: false,
    },
    emptyTitle: {
      type: String,
      value: '',
    },
    emptyDescription: {
      type: String,
      value: '',
    },
    retryText: {
      type: String,
      value: '重试',
    },
    tabPage: {
      type: Boolean,
      value: false,
    },
  },

  methods: {
    onRetry() {
      this.triggerEvent('retry')
    },
  },
})
