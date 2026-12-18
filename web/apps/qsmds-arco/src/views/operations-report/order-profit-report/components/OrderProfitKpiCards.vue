<script setup lang="ts">
import type { OrderProfitReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  formatOrderProfitAmount,
  formatOrderProfitCount,
  formatOrderProfitFull,
  formatOrderProfitPercent,
} from '../order-profit-report.logic'

defineOptions({ name: 'OrderProfitKpiCards' })

const props = withDefaults(defineProps<{
  kpis: OrderProfitReportKpisDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const { t } = useI18n()

type KpiTone = 'sky' | 'blue' | 'amber' | 'primary' | 'violet'

/** 每张卡片一个语义色：图标底色与顶部柔光共用，避免整页卡片千篇一律。 */
const TONE_CLASSES: Record<KpiTone, { icon: string, glow: string }> = {
  sky: {
    icon: 'text-sky-600 bg-sky-500/10 ring-sky-500/20 dark:text-sky-300 dark:bg-sky-400/10 dark:ring-sky-400/20',
    glow: 'bg-sky-500/14 dark:bg-sky-400/10',
  },
  blue: {
    icon: 'text-blue-600 bg-blue-500/10 ring-blue-500/20 dark:text-blue-300 dark:bg-blue-400/10 dark:ring-blue-400/20',
    glow: 'bg-blue-500/14 dark:bg-blue-400/10',
  },
  amber: {
    icon: 'text-amber-700 bg-amber-500/10 ring-amber-500/25 dark:text-amber-300 dark:bg-amber-400/10 dark:ring-amber-400/20',
    glow: 'bg-amber-500/14 dark:bg-amber-400/10',
  },
  primary: {
    icon: 'text-primary bg-primary/10 ring-primary/20 dark:bg-primary/15',
    glow: 'bg-primary/14',
  },
  violet: {
    icon: 'text-violet-600 bg-violet-500/10 ring-violet-500/20 dark:text-violet-300 dark:bg-violet-400/10 dark:ring-violet-400/20',
    glow: 'bg-violet-500/14 dark:bg-violet-400/10',
  },
}

interface KpiDisplay {
  readonly prefix: string
  readonly value: string
  readonly unit: string
}

function splitCurrencyAmount(amount: string | null): KpiDisplay {
  const formatted = formatOrderProfitAmount(amount)
  if (formatted === '—') {
    return { prefix: '', value: '—', unit: '' }
  }
  return formatted.startsWith('¥')
    ? { prefix: '¥', value: formatted.slice(1), unit: '' }
    : { prefix: '', value: formatted, unit: '' }
}

function splitPercent(value: string | null): KpiDisplay {
  const formatted = formatOrderProfitPercent(value)
  if (formatted === '—') {
    return { prefix: '', value: '—', unit: '' }
  }
  return formatted.endsWith('%')
    ? { prefix: '', value: formatted.slice(0, -1), unit: '%' }
    : { prefix: '', value: formatted, unit: '' }
}

const cards = computed(() => {
  const kpis = props.kpis
  const orderCountDisplay = kpis === null
    ? { prefix: '', value: '—', unit: '' }
    : { prefix: '', value: formatOrderProfitCount(kpis.orderCount), unit: t('orderProfitReport.kpi.orderUnit') }
  const revenueDisplay = splitCurrencyAmount(kpis?.revenueCny ?? null)
  const costDisplay = splitCurrencyAmount(kpis?.costCny ?? null)
  const grossProfitDisplay = splitCurrencyAmount(kpis?.grossProfitCny ?? null)
  const grossMarginDisplay = splitPercent(kpis?.grossMarginPercent ?? null)
  return [
    {
      key: 'orderCount',
      icon: 'i-lucide:clipboard-check',
      tone: 'sky' as const,
      label: t('orderProfitReport.kpi.orderCount'),
      prefix: orderCountDisplay.prefix,
      value: orderCountDisplay.value,
      unit: orderCountDisplay.unit,
      full: kpis === null
        ? '—'
        : `${kpis.orderCount} ${t('orderProfitReport.kpi.orderUnit')}`,
      hint: kpis === null
        ? ''
        : t('orderProfitReport.kpi.orderCountHint', {
            total: formatOrderProfitCount(kpis.totalCompletedOrderCount),
            excluded: formatOrderProfitCount(kpis.excludedOrderCount),
            costIncomplete: formatOrderProfitCount(kpis.costIncompleteOrderCount),
            rateMissing: formatOrderProfitCount(kpis.rateMissingOrderCount),
          }),
      negative: false,
    },
    {
      key: 'revenue',
      icon: 'i-lucide:banknote',
      tone: 'blue' as const,
      label: t('orderProfitReport.kpi.revenue'),
      prefix: revenueDisplay.prefix,
      value: revenueDisplay.value,
      unit: revenueDisplay.unit,
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.revenueCny),
      hint: kpis === null
        ? ''
        : t('orderProfitReport.kpi.revenueHint', {
            average: formatOrderProfitFull(kpis.averageRevenueCny),
          }),
      negative: false,
    },
    {
      key: 'cost',
      icon: 'i-lucide:receipt-text',
      tone: 'amber' as const,
      label: t('orderProfitReport.kpi.cost'),
      prefix: costDisplay.prefix,
      value: costDisplay.value,
      unit: costDisplay.unit,
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.costCny),
      hint: kpis === null
        ? ''
        : t('orderProfitReport.kpi.costHint', {
            rate: formatOrderProfitPercent(kpis.costRatePercent),
          }),
      negative: false,
    },
    {
      key: 'grossProfit',
      icon: 'i-lucide:trending-up',
      tone: 'primary' as const,
      label: t('orderProfitReport.kpi.grossProfit'),
      prefix: grossProfitDisplay.prefix,
      value: grossProfitDisplay.value,
      unit: grossProfitDisplay.unit,
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.grossProfitCny),
      hint: kpis === null
        ? ''
        : t('orderProfitReport.kpi.grossProfitHint', {
            average: formatOrderProfitFull(kpis.averageOrderProfitCny),
            loss: formatOrderProfitCount(kpis.lossOrderCount),
          }),
      negative: kpis !== null && Number(kpis.grossProfitCny) < 0,
    },
    {
      key: 'grossMargin',
      icon: 'i-lucide:percent',
      tone: 'violet' as const,
      label: t('orderProfitReport.kpi.grossMargin'),
      prefix: grossMarginDisplay.prefix,
      value: grossMarginDisplay.value,
      unit: grossMarginDisplay.unit,
      full: kpis === null ? '—' : formatOrderProfitPercent(kpis.grossMarginPercent),
      hint: t('orderProfitReport.kpi.grossMarginHint'),
      negative: kpis !== null
        && kpis.grossMarginPercent !== null
        && Number(kpis.grossMarginPercent) < 0,
    },
  ]
})
</script>

<template>
  <section :aria-label="t('orderProfitReport.kpi.sectionLabel')" :aria-busy="loading">
    <div
      v-if="loading"
      class="gap-3 grid grid-cols-2 md:grid-cols-3 xl:grid-cols-5"
    >
      <div
        v-for="index in 5"
        :key="index"
        class="p-3 border border-border/60 rounded-xl bg-card flex flex-col gap-3 animate-pulse sm:p-4 motion-reduce:animate-none"
        aria-hidden="true"
      >
        <div class="flex items-center justify-between">
          <span class="rounded bg-muted h-3 w-16" />
          <span class="rounded-xl bg-muted size-9" />
        </div>
        <span class="rounded bg-muted h-8 w-28" />
        <div class="pt-2.5 border-t border-border/40 flex flex-col gap-1.5">
          <span class="rounded bg-muted h-3 w-full" />
          <span class="rounded bg-muted h-3 w-2/3" />
        </div>
      </div>
    </div>
    <div v-else class="gap-3 grid grid-cols-2 md:grid-cols-3 xl:grid-cols-5">
      <FaCard
        v-for="card in cards"
        :key="card.key"
        class="group py-0 border-border/70 gap-0 min-w-0 shadow-sm transition-all duration-200 overflow-hidden hover:border-border hover:shadow-md motion-reduce:transition-none"
        content-class="relative flex flex-col gap-2.5 p-3 min-w-0 sm:p-4"
      >
        <span
          class="rounded-full opacity-70 size-32 pointer-events-none absolute blur-2xl -right-10 -top-12"
          :class="TONE_CLASSES[card.tone].glow"
          aria-hidden="true"
        />

        <div class="flex gap-2 min-w-0 items-center justify-between relative">
          <span class="text-xs text-muted-foreground leading-4 font-medium truncate">
            {{ card.label }}
          </span>
          <span
            class="rounded-xl flex shrink-0 size-9 ring-1 ring-inset items-center justify-center"
            :class="TONE_CLASSES[card.tone].icon"
          >
            <FaIcon :name="card.icon" class="size-4" aria-hidden="true" />
          </span>
        </div>

        <div class="flex gap-x-1 min-w-0 items-baseline relative">
          <span
            v-if="card.prefix !== ''"
            class="text-base text-muted-foreground/80 leading-none font-semibold"
          >
            {{ card.prefix }}
          </span>
          <strong
            class="text-[22px] leading-7 tracking-tight font-mono font-semibold truncate tabular-nums sm:text-[26px] sm:leading-9"
            :class="card.negative ? 'text-destructive' : 'text-foreground'"
            :title="card.full"
          >
            {{ card.value }}
          </strong>
          <span
            v-if="card.unit !== ''"
            class="text-xs text-muted-foreground leading-4 font-medium"
          >
            {{ card.unit }}
          </span>
        </div>

        <div class="pt-2.5 border-t border-border/50 min-w-0 relative">
          <p
            class="text-[11px] text-muted-foreground leading-4 m-0 min-h-8 line-clamp-2"
            :title="card.hint"
          >
            {{ card.hint }}
          </p>
        </div>
      </FaCard>
    </div>
  </section>
</template>
