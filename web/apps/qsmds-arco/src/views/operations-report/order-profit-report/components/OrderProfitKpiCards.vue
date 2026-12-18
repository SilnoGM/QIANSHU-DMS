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

const cards = computed(() => {
  const kpis = props.kpis
  return [
    {
      key: 'orderCount',
      icon: 'i-lucide:clipboard-check',
      label: t('orderProfitReport.kpi.orderCount'),
      value: kpis === null
        ? '—'
        : `${formatOrderProfitCount(kpis.orderCount)} ${t('orderProfitReport.kpi.orderUnit')}`,
      full: kpis === null
        ? '—'
        : `${kpis.orderCount} ${t('orderProfitReport.kpi.orderUnit')}`,
      hint: kpis === null
        ? '—'
        : t('orderProfitReport.kpi.orderCountHint', {
            total: formatOrderProfitCount(kpis.totalCompletedOrderCount),
            excluded: formatOrderProfitCount(kpis.excludedOrderCount),
            costIncomplete: formatOrderProfitCount(kpis.costIncompleteOrderCount),
            rateMissing: formatOrderProfitCount(kpis.rateMissingOrderCount),
          }),
      tone: 'neutral',
    },
    {
      key: 'revenue',
      icon: 'i-lucide:banknote',
      label: t('orderProfitReport.kpi.revenue'),
      value: kpis === null ? '—' : formatOrderProfitAmount(kpis.revenueCny),
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.revenueCny),
      hint: kpis === null
        ? '—'
        : t('orderProfitReport.kpi.revenueHint', {
            average: formatOrderProfitFull(kpis.averageRevenueCny),
          }),
      tone: 'neutral',
    },
    {
      key: 'cost',
      icon: 'i-lucide:receipt-text',
      label: t('orderProfitReport.kpi.cost'),
      value: kpis === null ? '—' : formatOrderProfitAmount(kpis.costCny),
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.costCny),
      hint: kpis === null
        ? '—'
        : t('orderProfitReport.kpi.costHint', {
            rate: formatOrderProfitPercent(kpis.costRatePercent),
          }),
      tone: 'neutral',
    },
    {
      key: 'grossProfit',
      icon: 'i-lucide:trending-up',
      label: t('orderProfitReport.kpi.grossProfit'),
      value: kpis === null ? '—' : formatOrderProfitAmount(kpis.grossProfitCny),
      full: kpis === null ? '—' : formatOrderProfitFull(kpis.grossProfitCny),
      hint: kpis === null
        ? '—'
        : t('orderProfitReport.kpi.grossProfitHint', {
            average: formatOrderProfitFull(kpis.averageOrderProfitCny),
            loss: formatOrderProfitCount(kpis.lossOrderCount),
          }),
      tone: kpis === null ? 'neutral' : Number(kpis.grossProfitCny) < 0 ? 'negative' : 'neutral',
    },
    {
      key: 'grossMargin',
      icon: 'i-lucide:percent',
      label: t('orderProfitReport.kpi.grossMargin'),
      value: kpis === null ? '—' : formatOrderProfitPercent(kpis.grossMarginPercent),
      full: kpis === null ? '—' : formatOrderProfitPercent(kpis.grossMarginPercent),
      hint: t('orderProfitReport.kpi.grossMarginHint'),
      tone: 'neutral',
    },
  ]
})
</script>

<template>
  <section :aria-label="t('orderProfitReport.kpi.sectionLabel')" :aria-busy="loading">
    <div
      v-if="loading"
      class="gap-2.5 grid grid-cols-2 md:grid-cols-3 xl:grid-cols-5"
    >
      <div
        v-for="index in 5"
        :key="index"
        class="p-3 border rounded-xl bg-card flex flex-col gap-3 animate-pulse sm:p-4 motion-reduce:animate-none"
        aria-hidden="true"
      >
        <div class="flex items-start justify-between">
          <span class="rounded bg-muted h-3 w-16" />
          <span class="rounded-lg bg-muted size-8" />
        </div>
        <span class="rounded bg-muted h-7 w-28" />
        <span class="rounded bg-muted h-3 w-24" />
      </div>
    </div>
    <div v-else class="gap-2.5 grid grid-cols-2 md:grid-cols-3 xl:grid-cols-5">
      <FaCard
        v-for="card in cards"
        :key="card.key"
        class="py-0 gap-0 min-w-0"
        content-class="flex flex-col gap-1.5 p-3 sm:p-4 min-w-0"
      >
        <div class="flex gap-2 min-w-0 items-start justify-between">
          <span class="qs-type-compact-label pt-0.5 truncate">{{ card.label }}</span>
          <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-8 items-center justify-center dark:bg-primary/15">
            <FaIcon :name="card.icon" class="size-4" aria-hidden="true" />
          </span>
        </div>
        <strong
          class="text-base leading-6 tracking-tight font-mono font-semibold truncate tabular-nums sm:text-[22px] sm:leading-8"
          :class="card.tone === 'negative' ? 'text-destructive' : ''"
          :title="card.full"
        >
          {{ card.value }}
        </strong>
        <span
          class="qs-type-meta leading-4 min-h-8 line-clamp-2"
          :title="card.hint"
        >
          {{ card.hint }}
        </span>
      </FaCard>
    </div>
  </section>
</template>
