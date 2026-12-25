<script setup lang="ts">
import type { ReportCardTone } from '../../shared/report-card-theme'
import type { DailyOperationsReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { REPORT_CARD_TONE_CLASSES } from '../../shared/report-card-theme'
import {
  formatDailyOperationsAmount,
  formatDailyOperationsCount,
  formatDailyOperationsFull,
  formatInvoiceFaceAmountTwd,
} from '../daily-operations-report.logic'

defineOptions({ name: 'DailyOperationsReportKpiCards' })

const props = withDefaults(defineProps<{
  kpis: DailyOperationsReportKpisDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const { t } = useI18n()

interface KpiDisplay {
  readonly prefix: string
  readonly value: string
  readonly unit: string
}

function splitAmount(amount: string | null): KpiDisplay {
  if (amount === null) {
    return { prefix: '', value: '—', unit: '' }
  }
  const formatted = formatDailyOperationsAmount(amount)
  return formatted.startsWith('¥')
    ? { prefix: '¥', value: formatted.slice(1), unit: '' }
    : { prefix: '', value: formatted, unit: '' }
}

const cards = computed(() => {
  const kpis = props.kpis
  const totalDisplay = splitAmount(kpis?.totalAmountCny ?? null)
  const items: {
    key: string
    icon: string
    tone: ReportCardTone
    label: string
    prefix: string
    value: string
    unit: string
    full: string
    hint: string
  }[] = [
    {
      key: 'total',
      icon: 'i-lucide:wallet',
      tone: 'primary',
      label: t('dailyOperationsReport.kpi.total'),
      ...totalDisplay,
      full: kpis === null ? '—' : formatDailyOperationsFull(kpis.totalAmountCny),
      hint: kpis === null
        ? ''
        : t('dailyOperationsReport.kpi.totalHint', {
            company: formatDailyOperationsFull(kpis.companyAmountCny),
            user: formatDailyOperationsFull(kpis.userAmountCny),
            count: formatDailyOperationsCount(kpis.totalCount),
          }),
    },
  ]
  const categoryMeta = {
    INVOICE: { icon: 'i-lucide:receipt-text', tone: 'blue' as const, label: t('dailyOperationsReport.categories.INVOICE') },
    ADVERTISING: { icon: 'i-lucide:megaphone', tone: 'violet' as const, label: t('dailyOperationsReport.categories.ADVERTISING') },
    PROXY_NODE: { icon: 'i-lucide:server', tone: 'sky' as const, label: t('dailyOperationsReport.categories.PROXY_NODE') },
    MISC: { icon: 'i-lucide:list-checks', tone: 'amber' as const, label: t('dailyOperationsReport.categories.MISC') },
  } as const
  for (const category of kpis?.categories ?? []) {
    const meta = categoryMeta[category.domain]
    const display = splitAmount(category.amountCny)
    const countText = formatDailyOperationsCount(category.count)
    const hint = category.domain === 'INVOICE'
      ? t('dailyOperationsReport.kpi.invoiceHint', {
          count: countText,
          face: formatInvoiceFaceAmountTwd(kpis?.invoiceFaceAmountTwd ?? null),
        })
      : t('dailyOperationsReport.kpi.categoryHint', {
          count: countText,
          company: formatDailyOperationsFull(category.companyAmountCny),
          user: formatDailyOperationsFull(category.userAmountCny),
        })
    items.push({
      key: category.domain,
      icon: meta.icon,
      tone: meta.tone,
      label: meta.label,
      ...display,
      full: formatDailyOperationsFull(category.amountCny),
      hint,
    })
  }
  return items
})
</script>

<template>
  <section :aria-label="t('dailyOperationsReport.kpi.sectionLabel')" :aria-busy="loading">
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
          :class="REPORT_CARD_TONE_CLASSES[card.tone].glow"
          aria-hidden="true"
        />

        <div class="flex gap-2 min-w-0 items-center justify-between relative">
          <span class="text-xs text-muted-foreground leading-4 font-medium truncate">
            {{ card.label }}
          </span>
          <span
            class="rounded-xl flex shrink-0 size-9 ring-1 ring-inset items-center justify-center"
            :class="REPORT_CARD_TONE_CLASSES[card.tone].icon"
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
