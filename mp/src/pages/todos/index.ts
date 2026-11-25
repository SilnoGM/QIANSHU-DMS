import { guardAuthenticatedPage } from '../../lib/session'
import { selectTabBar } from '../../lib/tab-bar'

interface FilterItem {
  label: string
  value: string
}

type FilterChangeEvent = {
  detail: {
    value?: unknown
  }
}

const FILTERS: FilterItem[] = [
  { label: '全部', value: 'all' },
  { label: '待处理', value: 'pending' },
  { label: '已完成', value: 'done' },
]

const EMPTY_DESCRIPTIONS: Record<string, string> = {
  all: '新的待办会出现在这里。',
  pending: '当前没有待处理事项。',
  done: '还没有已完成事项。',
}

Page({
  data: {
    filters: FILTERS,
    activeFilter: 'all',
    emptyDescription: EMPTY_DESCRIPTIONS.all,
  },

  onShow() {
    selectTabBar(this, 1)
    void guardAuthenticatedPage()
  },

  onFilterChange(event: FilterChangeEvent) {
    const value = event.detail.value
    if (typeof value !== 'string' || value === this.data.activeFilter) {
      return
    }
    this.setData({
      activeFilter: value,
      emptyDescription: EMPTY_DESCRIPTIONS[value] ?? EMPTY_DESCRIPTIONS.all,
    })
  },
})
