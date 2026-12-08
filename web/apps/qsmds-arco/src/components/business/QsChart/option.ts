import type { QsChartOption } from './echarts'

/**
 * 给业务 option 补图表容器级默认值。
 *
 * tooltip 默认限制在图表区域内，避免在抽屉、窄卡片或移动端溢出；
 * 业务显式传 `confine: false` 时保留业务选择。数组形式的 tooltip 不做处理。
 */
export function withChartOptionDefaults(option: QsChartOption): QsChartOption {
  const tooltip = option.tooltip
  if (!tooltip || Array.isArray(tooltip)) {
    return option
  }

  return {
    ...option,
    tooltip: { confine: true, ...tooltip },
  }
}
