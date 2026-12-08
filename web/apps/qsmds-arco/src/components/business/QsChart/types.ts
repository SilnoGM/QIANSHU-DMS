import type { EChartsType, QsChartOption } from './echarts'

export interface QsChartProps {
  option: QsChartOption
  height?: string | number
  loading?: boolean
  empty?: boolean
  emptyText?: string
  updateMode?: 'merge' | 'replace'
  ariaLabel?: string
}

export interface QsChartExpose {
  getInstance: () => EChartsType | undefined
  resize: () => void
}
