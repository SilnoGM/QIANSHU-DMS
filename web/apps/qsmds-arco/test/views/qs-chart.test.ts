import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { join } from 'node:path'
// eslint-disable-next-line test/no-import-node-test -- QsChart 基础契约使用 Node.js 内置 runner。
import test from 'node:test'
import { fileURLToPath } from 'node:url'
import {
  buildChartTheme,
  CHART_SERIES_COLORS,
  oklchTripletToHex,
  withAlpha,
} from '../../src/components/business/QsChart/chart-theme'
import { withChartOptionDefaults } from '../../src/components/business/QsChart/option'

const chartRoot = fileURLToPath(new URL('../../src/components/business/QsChart', import.meta.url))
const srcRoot = fileURLToPath(new URL('../../src', import.meta.url))

function readChartSource(fileName: string): string {
  return readFileSync(join(chartRoot, fileName), 'utf8')
}

function hexToRgb(hex: string): number[] {
  return [1, 3, 5].map(offset => Number.parseInt(hex.slice(offset, offset + 2), 16))
}

function walkSourceFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((entry) => {
    const fullPath = join(dir, entry.name)
    if (entry.isDirectory()) {
      return walkSourceFiles(fullPath)
    }
    return /\.(?:ts|vue)$/u.test(entry.name) ? [fullPath] : []
  })
}

test('oklch token 转换为 zrender 可解析的十六进制颜色', () => {
  assert.equal(oklchTripletToHex('1 0 0'), '#ffffff')
  assert.equal(oklchTripletToHex('0 0 0'), '#000000')

  const gray = hexToRgb(oklchTripletToHex('0.5 0 0'))
  assert.ok(gray.every(channel => channel === gray[0]))
  assert.ok(gray[0] > 0 && gray[0] < 255)

  const green = hexToRgb(oklchTripletToHex('0.527 0.154 150.069'))
  assert.ok(green[1] > green[0] && green[1] > green[2], '绿色主题 token 应解析为绿色主导')

  assert.throws(() => oklchTripletToHex('not-a-token'), /oklch/u)
  assert.throws(() => oklchTripletToHex('0.5 0.1'), /oklch/u)
})

test('十六进制颜色可以追加透明度且非法输入原样返回', () => {
  assert.equal(withAlpha('#112233', 0.5), 'rgba(17, 34, 51, 0.5)')
  assert.equal(withAlpha('oklch(var(--border))', 0.5), 'oklch(var(--border))')
})

test('图表主题使用对应明暗调色板与语义 token', () => {
  const light = buildChartTheme({
    scheme: 'light',
    palette: CHART_SERIES_COLORS.light,
    foreground: '#111111',
    mutedForeground: '#666666',
    border: '#dddddd',
    popover: '#ffffff',
    popoverForeground: '#111111',
    primary: '#2f855a',
    fontFamily: 'Noto Sans SC',
  })
  const dark = buildChartTheme({
    scheme: 'dark',
    palette: CHART_SERIES_COLORS.dark,
    foreground: '#fafafa',
    mutedForeground: '#a1a1a1',
    border: '#333333',
    popover: '#1a1a1a',
    popoverForeground: '#fafafa',
    primary: '#4ade80',
    fontFamily: 'Noto Sans SC',
  })

  assert.deepEqual(light.color, [...CHART_SERIES_COLORS.light])
  assert.deepEqual(dark.color, [...CHART_SERIES_COLORS.dark])
  assert.equal(light.backgroundColor, 'transparent')
  assert.deepEqual(light.textStyle, { color: '#111111', fontFamily: 'Noto Sans SC' })
  assert.deepEqual((light.title as { textStyle: unknown }).textStyle, { color: '#111111' })
  assert.deepEqual((light.categoryAxis as { axisLabel: unknown }).axisLabel, { color: '#666666' })
  assert.equal((light.tooltip as { backgroundColor: string }).backgroundColor, '#ffffff')
  assert.equal((light.tooltip as { borderColor: string }).borderColor, '#dddddd')
  assert.equal(
    (light.valueAxis as { splitLine: { lineStyle: { color: string } } }).splitLine.lineStyle.color,
    'rgba(221, 221, 221, 0.55)',
  )
})

test('图表 option 默认把 tooltip 限制在容器内且允许业务覆盖', () => {
  const base = {
    xAxis: { type: 'category' as const, data: [] },
    yAxis: { type: 'value' as const },
    series: [],
  }

  assert.deepEqual(withChartOptionDefaults(base), base)

  const withTooltip = { ...base, tooltip: { trigger: 'axis' as const } }
  assert.deepEqual(withChartOptionDefaults(withTooltip).tooltip, {
    confine: true,
    trigger: 'axis',
  })

  const explicit = { ...base, tooltip: { trigger: 'item' as const, confine: false } }
  assert.equal((withChartOptionDefaults(explicit).tooltip as { confine: boolean }).confine, false)

  const arrayTooltip = { ...base, tooltip: [{ trigger: 'axis' as const }] }
  assert.deepEqual(withChartOptionDefaults(arrayTooltip), arrayTooltip)
})

test('QsChart 是唯一的 ECharts 运行时入口且封装具备生命周期清理', () => {
  const chartEntry = readChartSource('echarts.ts')
  for (const path of ['echarts/core', 'echarts/charts', 'echarts/components', 'echarts/renderers']) {
    assert.match(chartEntry, new RegExp(`from '${path}'`, 'u'))
  }
  assert.doesNotMatch(chartEntry, /from 'echarts'/u)

  const wrapper = readChartSource('index.vue')
  for (const token of [
    'ResizeObserver',
    '.dispose()',
    'onBeforeUnmount',
    'onActivated',
    'role="img"',
    'aria-label',
  ]) {
    assert.match(wrapper, new RegExp(token.replace(/[.*+?^${}()|[\]\\]/gu, '\\$&'), 'u'))
  }
})

function hasFullEchartsValueImport(source: string): boolean {
  return source.split('\n').some((line) => {
    const trimmed = line.trim()
    if (!trimmed.startsWith('import ') || trimmed.startsWith('import type ')) {
      return false
    }
    return trimmed.includes(`from 'echarts'`) || trimmed.includes('from "echarts"')
  })
}

test('正式应用不存在 ECharts 全量值导入', () => {
  const offenders = walkSourceFiles(srcRoot)
    .filter(file => hasFullEchartsValueImport(readFileSync(file, 'utf8')))
  assert.deepEqual(offenders, [])
})
