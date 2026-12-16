<script setup lang="ts">
import type { PurchaseReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import { formatPurchaseReportAmount, formatPurchaseReportFull } from '../purchase-report.logic'

defineOptions({ name: 'PurchaseReportKpiCards' })

const props = withDefaults(defineProps<{
  kpis: PurchaseReportKpisDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const { t } = useI18n()

const cards = computed(() => {
  const kpis = props.kpis
  return [
    {
      key: 'purchaseAmount',
      icon: 'i-lucide:shopping-cart',
      label: t('purchaseReport.kpi.purchaseAmount'),
      value: kpis === null ? '—' : formatPurchaseReportAmount(kpis.purchaseAmount),
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.purchaseAmount),
      hint: t('purchaseReport.kpi.purchaseAmountHint'),
    },
    {
      key: 'orderCount',
      icon: 'i-lucide:clipboard-list',
      label: t('purchaseReport.kpi.orderCount'),
      value: kpis === null
        ? '—'
        : `${kpis.orderCount.toLocaleString('zh-CN')} ${t('purchaseReport.kpi.orderUnit')}`,
      full: kpis === null ? '—' : `${kpis.orderCount} ${t('purchaseReport.kpi.orderUnit')}`,
      hint: t('purchaseReport.kpi.orderCountHint'),
    },
    {
      key: 'averageOrderAmount',
      icon: 'i-lucide:receipt-text',
      label: t('purchaseReport.kpi.averageOrderAmount'),
      value: kpis === null ? '—' : formatPurchaseReportAmount(kpis.averageOrderAmount),
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.averageOrderAmount),
      hint: t('purchaseReport.kpi.averageOrderAmountHint'),
    },
    {
      key: 'paidAmount',
      icon: 'i-lucide:hand-coins',
      label: t('purchaseReport.kpi.paidAmount'),
      value: kpis === null ? '—' : formatPurchaseReportAmount(kpis.paidAmount),
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.paidAmount),
      hint: t('purchaseReport.kpi.paidAmountHint'),
    },
    {
      key: 'outstandingAmount',
      icon: 'i-lucide:wallet',
      label: t('purchaseReport.kpi.outstandingAmount'),
      value: kpis === null ? '—' : formatPurchaseReportAmount(kpis.outstandingAmount),
      full: kpis === null ? '—' : formatPurchaseReportFull(kpis.outstandingAmount),
      hint: t('purchaseReport.kpi.outstandingAmountHint'),
    },
  ]
})
</script>

<template>
  <section :aria-label="t('purchaseReport.kpi.sectionLabel')" :aria-busy="loading">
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
