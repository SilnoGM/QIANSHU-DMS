Component({
  properties: {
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
