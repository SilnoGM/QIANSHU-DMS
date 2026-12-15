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
      label: t('salesReport.kpi.salesAmount'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.salesAmount),
      full: kpis === null ? '—' : formatTwdFull(kpis.salesAmount),
      hint: t('salesReport.kpi.salesAmountHint'),
    },
    {
      key: 'orderCount',
      label: t('salesReport.kpi.orderCount'),
      value: kpis === null
        ? '—'
        : `${kpis.orderCount.toLocaleString('zh-TW')} ${t('salesReport.kpi.orderUnit')}`,
      full: kpis === null ? '—' : `${kpis.orderCount} ${t('salesReport.kpi.orderUnit')}`,
      hint: t('salesReport.kpi.orderCountHint'),
    },
    {
      key: 'averageOrderValue',
      label: t('salesReport.kpi.averageOrderValue'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.averageOrderValue),
      full: kpis === null ? '—' : formatTwdFull(kpis.averageOrderValue),
      hint: t('salesReport.kpi.averageOrderValueHint'),
    },
    {
      key: 'receivedAmount',
      label: t('salesReport.kpi.receivedAmount'),
      value: kpis === null ? '—' : formatTwdAmount(kpis.receivedAmount),
      full: kpis === null ? '—' : formatTwdFull(kpis.receivedAmount),
      hint: t('salesReport.kpi.receivedAmountHint'),
    },
    {
      key: 'outstandingAmount',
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
      class="gap-3 grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-5"
    >
      <div
        v-for="index in 5"
        :key="index"
        class="p-4 border rounded-xl bg-card h-[92px] animate-pulse motion-reduce:animate-none"
        aria-hidden="true"
      />
    </div>
    <div v-else class="gap-3 grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-5">
      <FaCard
        v-for="card in cards"
        :key="card.key"
        class="py-0 gap-0 min-w-0"
        content-class="flex flex-col gap-1 p-4 min-w-0"
      >
        <span class="text-xs text-muted-foreground truncate">{{ card.label }}</span>
        <strong
          class="text-xl leading-7 font-semibold truncate tabular-nums"
          :title="card.full"
        >
          {{ card.value }}
        </strong>
        <span
          class="text-[11px] text-muted-foreground leading-4 truncate"
          :title="card.hint"
        >
          {{ card.hint }}
        </span>
      </FaCard>
    </div>
  </section>
</template>
