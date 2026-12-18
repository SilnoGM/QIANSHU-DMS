/**
 * 运营报表 KPI 与图表卡片的统一语义色。
 *
 * 图标底色与右上角柔光共用同一调色板，类名必须保持静态字符串，
 * 以便 UnoCSS 在构建扫描时完整收集；各报表卡片只从白名单中选择 tone。
 */
export type ReportCardTone = 'primary' | 'amber' | 'violet' | 'blue' | 'sky'

export interface ReportCardToneClasses {
  readonly icon: string
  readonly glow: string
}

export const REPORT_CARD_TONE_CLASSES: Record<ReportCardTone, ReportCardToneClasses> = {
  primary: {
    icon: 'text-primary bg-primary/10 ring-primary/20 dark:bg-primary/15',
    glow: 'bg-primary/14',
  },
  amber: {
    icon: 'text-amber-700 bg-amber-500/10 ring-amber-500/25 dark:text-amber-300 dark:bg-amber-400/10 dark:ring-amber-400/20',
    glow: 'bg-amber-500/14 dark:bg-amber-400/10',
  },
  violet: {
    icon: 'text-violet-600 bg-violet-500/10 ring-violet-500/20 dark:text-violet-300 dark:bg-violet-400/10 dark:ring-violet-400/20',
    glow: 'bg-violet-500/14 dark:bg-violet-400/10',
  },
  blue: {
    icon: 'text-blue-600 bg-blue-500/10 ring-blue-500/20 dark:text-blue-300 dark:bg-blue-400/10 dark:ring-blue-400/20',
    glow: 'bg-blue-500/14 dark:bg-blue-400/10',
  },
  sky: {
    icon: 'text-sky-600 bg-sky-500/10 ring-sky-500/20 dark:text-sky-300 dark:bg-sky-400/10 dark:ring-sky-400/20',
    glow: 'bg-sky-500/14 dark:bg-sky-400/10',
  },
}
