<script setup lang="ts">
import type { SalesReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { formatTwdAmount, formatTwdFull } from '../../personal-home/home.logic'

defineOptions({ name: 'SalesReportKpiCards' })

const props = withDefaults(defineProps<{
  kpis: SalesReportKpisDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const { t } = useI18n()

const cards = computed(() => {
  const kpis = props.kpis
  return [
    {
      key: 'salesAmount',
      icon: 'i-lucide:banknote',
      emphasized: true,
      label: t('salesReport.kpi.salesAmount'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.salesAmount),
      full: kpis === null ? '—' : formatTwdFull(kpis.salesAmount),
      hint: t('salesReport.kpi.salesAmountHint'),
    },
    {
      key: 'orderCount',
      icon: 'i-lucide:shopping-bag',
      emphasized: false,
      label: t('salesReport.kpi.orderCount'),
      value: kpis === null
        ? '—'
        : `${kpis.orderCount.toLocaleString('zh-TW')} ${t('salesReport.kpi.orderUnit')}`,
      full: kpis === null ? '—' : `${kpis.orderCount} ${t('salesReport.kpi.orderUnit')}`,
      hint: t('salesReport.kpi.orderCountHint'),
    },
    {
      key: 'averageOrderValue',
      icon: 'i-lucide:receipt-text',
      emphasized: false,
      label: t('salesReport.kpi.averageOrderValue'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.averageOrderValue),
      full: kpis === null ? '—' : formatTwdFull(kpis.averageOrderValue),
      hint: t('salesReport.kpi.averageOrderValueHint'),
    },
    {
      key: 'receivedAmount',
      icon: 'i-lucide:hand-coins',
      emphasized: false,
      label: t('salesReport.kpi.receivedAmount'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.receivedAmount),
      full: kpis === null ? '—' : formatTwdFull(kpis.receivedAmount),
      hint: t('salesReport.kpi.receivedAmountHint'),
    },
    {
      key: 'outstandingAmount',
      icon: 'i-lucide:wallet',
      emphasized: false,
      label: t('salesReport.kpi.outstandingAmount'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.outstandingAmount),
      full: kpis === null ? '—' : formatTwdFull(kpis.outstandingAmount),
      hint: t('salesReport.kpi.outstandingAmountHint'),
    },
  ]
})
</script>

<template>
  <section :aria-label="t('salesReport.kpi.sectionLabel')" :aria-busy="loading">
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
        class="py-0 gap-0 min-w-0 relative overflow-hidden"
        :class="card.emphasized ? 'border-primary/25 from-primary/[0.07] via-card to-card bg-gradient-to-br dark:from-primary/[0.15]' : ''"
        content-class="flex flex-col gap-1.5 p-3 sm:p-4 min-w-0"
      >
        <div class="flex gap-2 min-w-0 items-start justify-between">
          <span class="qs-type-compact-label pt-0.5 truncate">{{ card.label }}</span>
          <span
            class="border rounded-lg flex shrink-0 size-8 items-center justify-center"
            :class="card.emphasized
              ? 'bg-primary text-primary-foreground border-primary'
              : 'bg-primary/8 text-primary border-primary/10 dark:bg-primary/15'"
          >
            <FaIcon :name="card.icon" class="size-4" aria-hidden="true" />
          </span>
        </div>
        <strong
          class="text-[22px] leading-8 tracking-tight font-mono font-semibold truncate tabular-nums"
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
