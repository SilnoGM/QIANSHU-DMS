/**
 * ECharts 主题桥。
 *
 * 项目主题色是 oklch 分量字符串（如 `0.527 0.154 150.069`），而 zrender 的
 * 颜色解析只支持 hex / rgb / hsl，不识别 oklch，因此图表颜色必须先在
 * 这里转成十六进制，不能把 `oklch(var(--x))` 直接传给 ECharts。
 */

export type ChartColorScheme = 'light' | 'dark'

export interface ChartThemeTokens {
  foreground: string
  mutedForeground: string
  border: string
  popover: string
  popoverForeground: string
  primary: string
}

export interface ResolvedChartTheme extends ChartThemeTokens {
  scheme: ChartColorScheme
  palette: readonly string[]
  fontFamily: string
}

/**
 * 图表分类色板。
 *
 * 项目没有 chart-1..8 色板，这里作为唯一真相源；首色沿用品牌绿，
 * 其余色相按可区分度排列，明暗两套分别保证在对应背景上的对比度。
 */
export const CHART_SERIES_COLORS: Record<ChartColorScheme, readonly string[]> = {
  light: [
    '#2f855a',
    '#2563eb',
    '#d97706',
    '#7c3aed',
    '#dc2626',
    '#0891b2',
    '#65a30d',
    '#db2777',
  ],
  dark: [
    '#4ade80',
    '#60a5fa',
    '#fbbf24',
    '#a78bfa',
    '#f87171',
    '#22d3ee',
    '#a3e635',
    '#f472b6',
  ],
}

const TOKEN_NAMES = {
  foreground: '--foreground',
  mutedForeground: '--muted-foreground',
  border: '--border',
  popover: '--popover',
  popoverForeground: '--popover-foreground',
  primary: '--primary',
} as const

function oklchError(triplet: string): Error {
  return new Error(`非法 oklch token: ${triplet}`)
}

/**
 * oklch（CSS Color 4）→ sRGB 十六进制。
 *
 * 输入是项目主题 token 的分量字符串，不接受用户输入；非法值直接抛错，
 * 避免静默回退成黑色让图表颜色问题被掩盖。
 */
export function oklchTripletToHex(triplet: string): string {
  const parts = triplet.trim().split(/\s+/u)
  if (parts.length !== 3) {
    throw oklchError(triplet)
  }

  const [lightness, chroma, hue] = parts.map(Number)
  if (![lightness, chroma, hue].every(Number.isFinite)) {
    throw oklchError(triplet)
  }

  const radian = (hue * Math.PI) / 180
  const a = chroma * Math.cos(radian)
  const b = chroma * Math.sin(radian)

  const l = (lightness + 0.3963377774 * a + 0.2158037573 * b) ** 3
  const m = (lightness - 0.1055613458 * a - 0.0638541728 * b) ** 3
  const s = (lightness - 0.0894841775 * a - 1.291485548 * b) ** 3

  const linearRgb = [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
    -0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s,
  ]

  const encoded = linearRgb.map((value) => {
    const channel = Math.min(1, Math.max(0, value))
    return channel <= 0.0031308
      ? 12.92 * channel
      : 1.055 * channel ** (1 / 2.4) - 0.055
  })

  return `#${encoded
    .map(channel => Math.round(channel * 255).toString(16).padStart(2, '0'))
    .join('')}`
}

/**
 * 给十六进制颜色追加透明度；非六位 hex 原样返回，便于调用方传 CSS 变量时不丢语义。
 */
export function withAlpha(color: string, alpha: number): string {
  const matched = color.match(/^#([\da-f]{6})$/iu)
  if (!matched) {
    return color
  }

  const value = Number.parseInt(matched[1], 16)
  const red = (value >> 16) & 0xFF
  const green = (value >> 8) & 0xFF
  const blue = value & 0xFF
  return `rgba(${red}, ${green}, ${blue}, ${alpha})`
}

/**
 * 从文档根节点读取主题 token。返回的是 CSS 变量原值（分量字符串），
 * 由 resolveChartTheme 统一转换。
 */
export function readChartThemeTokens(): ChartThemeTokens {
  const style = getComputedStyle(document.documentElement)
  const read = (name: string) => style.getPropertyValue(name).trim()

  return {
    foreground: read(TOKEN_NAMES.foreground),
    mutedForeground: read(TOKEN_NAMES.mutedForeground),
    border: read(TOKEN_NAMES.border),
    popover: read(TOKEN_NAMES.popover),
    popoverForeground: read(TOKEN_NAMES.popoverForeground),
    primary: read(TOKEN_NAMES.primary),
  }
}

/**
 * 读取当前主题并完成 oklch → hex 转换。
 *
 * 必须在主题属性（data-theme / data-base-color / .dark）已应用后调用；
 * 组件在 onMounted 之后初始化，满足该前提。
 */
export function resolveChartTheme(scheme: ChartColorScheme): ResolvedChartTheme {
  const tokens = readChartThemeTokens()

  return {
    scheme,
    palette: CHART_SERIES_COLORS[scheme],
    foreground: oklchTripletToHex(tokens.foreground),
    mutedForeground: oklchTripletToHex(tokens.mutedForeground),
    border: oklchTripletToHex(tokens.border),
    popover: oklchTripletToHex(tokens.popover),
    popoverForeground: oklchTripletToHex(tokens.popoverForeground),
    primary: oklchTripletToHex(tokens.primary),
    fontFamily: getComputedStyle(document.body).fontFamily,
  }
}

/**
 * 生成 ECharts 主题对象。
 *
 * 背景刻意设为透明：图表嵌在 FaCard / FaPageMain 内，背景由卡片负责。
 */
export function buildChartTheme(theme: ResolvedChartTheme): Record<string, unknown> {
  const createAxisTheme = () => ({
    axisLine: { lineStyle: { color: theme.border } },
    axisTick: { lineStyle: { color: theme.border } },
    axisLabel: { color: theme.mutedForeground },
    splitLine: { lineStyle: { color: withAlpha(theme.border, 0.55) } },
    nameTextStyle: { color: theme.mutedForeground },
  })

  return {
    color: [...theme.palette],
    backgroundColor: 'transparent',
    textStyle: {
      color: theme.foreground,
      fontFamily: theme.fontFamily,
    },
    title: {
      textStyle: { color: theme.foreground },
      subtextStyle: { color: theme.mutedForeground },
    },
    legend: {
      textStyle: { color: theme.mutedForeground },
    },
    tooltip: {
      backgroundColor: theme.popover,
      borderColor: theme.border,
      textStyle: { color: theme.popoverForeground },
    },
    categoryAxis: createAxisTheme(),
    valueAxis: createAxisTheme(),
    timeAxis: createAxisTheme(),
    logAxis: createAxisTheme(),
  }
}
