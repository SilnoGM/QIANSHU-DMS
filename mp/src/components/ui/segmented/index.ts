interface SegmentItem {
  label: string
  value: string
}

type SegmentTapEvent = {
  currentTarget: {
    dataset: {
      value?: unknown
    }
  }
}

Component({
  properties: {
    items: {
      type: Array,
      value: [] as SegmentItem[],
    },
    value: {
      type: String,
      value: '',
    },
  },

  methods: {
    onTap(event: SegmentTapEvent) {
      const value = event.currentTarget.dataset.value
      if (typeof value !== 'string' || value === this.data.value) {
        return
      }
      this.triggerEvent('change', { value })
    },
  },
})
