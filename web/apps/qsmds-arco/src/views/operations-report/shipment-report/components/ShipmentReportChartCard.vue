<script setup lang="ts">
import type { QsChartOption } from '@/components/business/QsChart/echarts'
import QsChart from '@/components/business/QsChart/index.vue'

defineOptions({ name: 'ShipmentReportChartCard' })

const props = withDefaults(defineProps<{
  title: string
  description?: string
  icon?: string
  option: QsChartOption
  loading?: boolean
  empty?: boolean
  ariaLabel?: string
  height?: string | number
  emptyText?: string
}>(), {
  description: '',
  icon: '',
  loading: false,
  empty: false,
  ariaLabel: '',
  height: '280px',
  emptyText: '暂无数据',
})
</script>

<template>
  <FaCard class="py-0 gap-0 min-w-0" content-class="flex flex-col gap-3 p-4 min-w-0">
    <div class="flex gap-3 min-w-0 items-start justify-between">
      <div class="flex gap-2.5 min-w-0 items-start">
        <span
          v-if="props.icon !== ''"
          class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-8 items-center justify-center dark:bg-primary/15"
        >
          <FaIcon :name="props.icon" class="size-4" aria-hidden="true" />
        </span>
        <header class="min-w-0">
          <h2 class="qs-type-component-title m-0">
            {{ props.title }}
          </h2>
          <p v-if="props.description !== ''" class="qs-type-meta m-0 mt-0.5">
            {{ props.description }}
          </p>
        </header>
      </div>
      <slot name="actions" />
    </div>
    <QsChart
      :option="props.option"
      :loading="props.loading"
      :empty="props.empty"
      :height="props.height"
      :aria-label="props.ariaLabel"
      :empty-text="props.emptyText"
      update-mode="replace"
    />
  </FaCard>
</template>
