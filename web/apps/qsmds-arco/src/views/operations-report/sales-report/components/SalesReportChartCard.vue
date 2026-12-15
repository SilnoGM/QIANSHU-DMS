<script setup lang="ts">
import type { QsChartOption } from '@/components/business/QsChart/echarts'
import QsChart from '@/components/business/QsChart/index.vue'

defineOptions({ name: 'SalesReportChartCard' })

const props = withDefaults(defineProps<{
  title: string
  description?: string
  option: QsChartOption
  loading?: boolean
  empty?: boolean
  ariaLabel?: string
  height?: string | number
  emptyText?: string
}>(), {
  description: '',
  loading: false,
  empty: false,
  ariaLabel: '',
  height: '280px',
  emptyText: '暂无数据',
})
</script>

<template>
  <FaCard class="py-0 gap-0 min-w-0" content-class="flex flex-col gap-2 p-4 min-w-0">
    <div class="flex gap-3 min-w-0 items-start justify-between">
      <header class="min-w-0">
        <h2 class="text-base leading-6 font-semibold m-0">
          {{ props.title }}
        </h2>
        <p v-if="props.description !== ''" class="text-xs text-muted-foreground leading-5 m-0 mt-1">
          {{ props.description }}
        </p>
      </header>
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
