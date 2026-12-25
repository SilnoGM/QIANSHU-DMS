<script setup lang="ts">
import type { ReportCardTone } from '../../shared/report-card-theme'
import type { QsChartOption } from '@/components/business/QsChart/echarts'
import { computed } from 'vue'
import QsChart from '@/components/business/QsChart/index.vue'
import { REPORT_CARD_TONE_CLASSES } from '../../shared/report-card-theme'

defineOptions({ name: 'DailyOperationsReportChartCard' })

const props = withDefaults(defineProps<{
  title: string
  description?: string
  icon?: string
  tone?: ReportCardTone
  option: QsChartOption
  loading?: boolean
  empty?: boolean
  ariaLabel?: string
  height?: string | number
  emptyText?: string
}>(), {
  description: '',
  icon: '',
  tone: 'primary',
  loading: false,
  empty: false,
  ariaLabel: '',
  height: '280px',
  emptyText: '暂无数据',
})

const toneClasses = computed(() => REPORT_CARD_TONE_CLASSES[props.tone])
</script>

<template>
  <FaCard
    class="group py-0 border-border/70 gap-0 min-w-0 shadow-sm transition-shadow duration-200 overflow-hidden hover:shadow-md motion-reduce:transition-none"
    content-class="relative flex flex-col gap-3 p-4 sm:p-5 min-w-0"
  >
    <span
      class="rounded-full opacity-60 size-44 pointer-events-none absolute blur-3xl -right-12 -top-20"
      :class="toneClasses.glow"
      aria-hidden="true"
    />

    <div class="flex gap-3 min-w-0 items-start justify-between relative">
      <div class="flex gap-3 min-w-0 items-center">
        <span
          v-if="props.icon !== ''"
          class="rounded-xl flex shrink-0 size-9 ring-1 ring-inset items-center justify-center"
          :class="toneClasses.icon"
        >
          <FaIcon :name="props.icon" class="size-4" aria-hidden="true" />
        </span>
        <header class="min-w-0">
          <h2 class="text-sm text-foreground leading-5 tracking-tight font-semibold m-0 sm:text-base sm:leading-6">
            {{ props.title }}
          </h2>
          <p
            v-if="props.description !== ''"
            class="text-xs text-muted-foreground leading-4 m-0 mt-0.5 line-clamp-2"
            :title="props.description"
          >
            {{ props.description }}
          </p>
        </header>
      </div>
      <div class="flex shrink-0 items-center relative">
        <slot name="actions" />
      </div>
    </div>

    <div class="min-w-0 relative">
      <QsChart
        :option="props.option"
        :loading="props.loading"
        :empty="props.empty"
        :height="props.height"
        :aria-label="props.ariaLabel"
        :empty-text="props.emptyText"
        update-mode="replace"
      />
    </div>
  </FaCard>
</template>
