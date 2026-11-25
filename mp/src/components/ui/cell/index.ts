Component({
  options: {
    multipleSlots: true,
  },

  properties: {
    title: {
      type: String,
      value: '',
    },
    value: {
      type: String,
      value: '',
    },
    note: {
      type: String,
      value: '',
    },
    icon: {
      type: String,
      value: '',
    },
    arrow: {
      type: Boolean,
      value: false,
    },
    disabled: {
      type: Boolean,
      value: false,
    },
    hover: {
      type: Boolean,
      value: true,
    },
    divider: {
      type: Boolean,
      value: true,
    },
    showIcon: {
      type: Boolean,
      value: false,
    },
  },

  methods: {
    onTap() {
      if (this.data.disabled) {
        return
      }
      this.triggerEvent('tap')
    },
  },
})
