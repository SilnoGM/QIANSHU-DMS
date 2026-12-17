<script setup lang="ts">
import type { ShipmentReportKpisDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  formatShipmentCount,
  formatShipmentRate,
} from '../shipment-report.logic'

defineOptions({ name: 'ShipmentReportKpiCards' })

const props = withDefaults(defineProps<{
  kpis: ShipmentReportKpisDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const { t } = useI18n()

const cards = computed(() => {
  const kpis = props.kpis
  const shipmentUnit = t('shipmentReport.kpi.shipmentUnit')
  const quantityUnit = t('shipmentReport.kpi.quantityUnit')
  const dayUnit = t('shipmentReport.kpi.dayUnit')
  const countValue = (value: number): string =>
    `${formatShipmentCount(value)} ${shipmentUnit}`
  return [
    {
      key: 'shippedShipmentCount',
      icon: 'i-lucide:package',
      label: t('shipmentReport.kpi.shippedShipmentCount'),
      value: kpis === null ? '—' : countValue(kpis.shippedShipmentCount),
      full: kpis === null ? '—' : `${kpis.shippedShipmentCount} ${shipmentUnit}`,
      hint: kpis === null
        ? ''
        : t('shipmentReport.kpi.shippedHint', {
            quantity: `${formatShipmentCount(kpis.shippedQuantity)} ${quantityUnit}`,
          }),
    },
    {
      key: 'receivedShipmentCount',
      icon: 'i-lucide:warehouse',
      label: t('shipmentReport.kpi.receivedShipmentCount'),
      value: kpis === null ? '—' : countValue(kpis.receivedShipmentCount),
      full: kpis === null ? '—' : `${kpis.receivedShipmentCount} ${shipmentUnit}`,
      hint: kpis === null
        ? ''
        : t('shipmentReport.kpi.receivedHint', {
            rate: formatShipmentRate(kpis.receivedShipmentCount, kpis.shippedShipmentCount),
            quantity: `${formatShipmentCount(kpis.receivedQuantity)} ${quantityUnit}`,
          }),
    },
    {
      key: 'departedShipmentCount',
      icon: 'i-lucide:truck',
      label: t('shipmentReport.kpi.departedShipmentCount'),
      value: kpis === null ? '—' : countValue(kpis.departedShipmentCount),
      full: kpis === null ? '—' : `${kpis.departedShipmentCount} ${shipmentUnit}`,
      hint: kpis === null
        ? ''
        : t('shipmentReport.kpi.departedHint', {
            container: formatShipmentCount(kpis.containerLoadedShipmentCount),
            seaExpress: formatShipmentCount(kpis.seaExpressShipmentCount),
          }),
    },
    {
      key: 'deliveredShipmentCount',
      icon: 'i-lucide:package-check',
      label: t('shipmentReport.kpi.deliveredShipmentCount'),
      value: kpis === null ? '—' : countValue(kpis.deliveredShipmentCount),
      full: kpis === null ? '—' : `${kpis.deliveredShipmentCount} ${shipmentUnit}`,
      hint: kpis === null
        ? ''
        : t('shipmentReport.kpi.deliveredHint', {
            rate: formatShipmentRate(kpis.deliveredShipmentCount, kpis.shippedShipmentCount),
            quantity: `${formatShipmentCount(kpis.deliveredQuantity)} ${quantityUnit}`,
          }),
    },
    {
      key: 'averageDeliveryDays',
      icon: 'i-lucide:timer',
      label: t('shipmentReport.kpi.averageDeliveryDays'),
      value: kpis === null || kpis.averageDeliveryDays === null
        ? '—'
        : `${kpis.averageDeliveryDays} ${dayUnit}`,
      full: kpis === null || kpis.averageDeliveryDays === null
        ? '—'
        : `${kpis.averageDeliveryDays} ${dayUnit}`,
      hint: kpis === null
        ? ''
        : t('shipmentReport.kpi.averageDeliveryDaysHint', {
            sample: formatShipmentCount(kpis.deliverySampleCount),
          }),
    },
  ]
})
</script>

<template>
  <section :aria-label="t('shipmentReport.kpi.sectionLabel')" :aria-busy="loading">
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
