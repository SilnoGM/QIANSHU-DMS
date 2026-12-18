<script setup lang="ts">
import type { ReportCardTone } from '../../shared/report-card-theme'
import type { PurchaseReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { REPORT_CARD_TONE_CLASSES } from '../../shared/report-card-theme'
import { formatPurchaseReportAmount, formatPurchaseReportFull } from '../purchase-report.logic'

defineOptions({ name: 'PurchaseReportKpiCards' })

const props = withDefaults(defineProps<{
  kpis: PurchaseReportKpisDto | null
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
  const formatted = formatPurchaseReportAmount(amount)
  return formatted.startsWith('¥')
    ? { prefix: '¥', value: formatted.slice(1), unit: '' }
    : { prefix: '', value: formatted, unit: '' }
}

function splitCount(value: number | null): KpiDisplay {
  if (value === null) {
    return { prefix: '', value: '—', unit: '' }
  }
  return {
    prefix: '',
    value: value.toLocaleString('zh-CN'),
    unit: t('purchaseReport.kpi.orderUnit'),
  }
}

const cards = computed(() => {
  const kpis = props.kpis
  const purchaseAmount = splitAmount(kpis?.purchaseAmount ?? null)
  const orderCount = splitCount(kpis?.orderCount ?? null)
  const averageOrderAmount = splitAmount(kpis?.averageOrderAmount ?? null)
  const paidAmount = splitAmount(kpis?.paidAmount ?? null)
  const outstandingAmount = splitAmount(kpis?.outstandingAmount ?? null)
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
      key: 'purchaseAmount',
      icon: 'i-lucide:shopping-cart',
      tone: 'blue',
      label: t('purchaseReport.kpi.purchaseAmount'),
      ...purchaseAmount,
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.purchaseAmount),
      hint: t('purchaseReport.kpi.purchaseAmountHint'),
    },
    {
      key: 'orderCount',
      icon: 'i-lucide:clipboard-list',
      tone: 'sky',
      label: t('purchaseReport.kpi.orderCount'),
      ...orderCount,
      full: kpis === null ? '—' : `${kpis.orderCount} ${t('purchaseReport.kpi.orderUnit')}`,
      hint: t('purchaseReport.kpi.orderCountHint'),
    },
    {
      key: 'averageOrderAmount',
      icon: 'i-lucide:receipt-text',
      tone: 'violet',
      label: t('purchaseReport.kpi.averageOrderAmount'),
      ...averageOrderAmount,
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.averageOrderAmount),
      hint: t('purchaseReport.kpi.averageOrderAmountHint'),
    },
    {
      key: 'paidAmount',
      icon: 'i-lucide:hand-coins',
      tone: 'primary',
      label: t('purchaseReport.kpi.paidAmount'),
      ...paidAmount,
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.paidAmount),
      hint: t('purchaseReport.kpi.paidAmountHint'),
    },
    {
      key: 'outstandingAmount',
      icon: 'i-lucide:wallet',
      tone: 'amber',
      label: t('purchaseReport.kpi.outstandingAmount'),
      ...outstandingAmount,
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.outstandingAmount),
      hint: t('purchaseReport.kpi.outstandingAmountHint'),
    },
  ]
  return items
})
</script>

<template>
  <section :aria-label="t('purchaseReport.kpi.sectionLabel')" :aria-busy="loading">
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
