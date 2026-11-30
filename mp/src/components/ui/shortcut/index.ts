Component({
  properties: {
    title: {
      type: String,
      value: '',
    },
    description: {
      type: String,
      value: '',
    },
    route: {
      type: String,
      value: '',
    },
  },

  methods: {
    onTap() {
      this.triggerEvent('tap', { route: this.data.route })
    },
  },
})
