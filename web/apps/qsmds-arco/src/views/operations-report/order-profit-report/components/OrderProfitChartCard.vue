<script setup lang="ts">
import type { QsChartOption } from '@/components/business/QsChart/echarts'
import { computed } from 'vue'
import QsChart from '@/components/business/QsChart/index.vue'

defineOptions({ name: 'OrderProfitChartCard' })

const props = withDefaults(defineProps<{
  title: string
  description?: string
  icon?: string
  tone?: ChartTone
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

type ChartTone = 'primary' | 'amber' | 'violet' | 'blue' | 'sky'

/** 图标底色与右上角柔光按图表主题区分，和 KPI 卡片保持同一套语义色。 */
const TONE_CLASSES: Record<ChartTone, { icon: string, glow: string }> = {
  primary: {
    icon: 'text-primary bg-primary/10 ring-primary/20 dark:bg-primary/15',
    glow: 'bg-primary/10',
  },
  amber: {
    icon: 'text-amber-700 bg-amber-500/10 ring-amber-500/25 dark:text-amber-300 dark:bg-amber-400/10 dark:ring-amber-400/20',
    glow: 'bg-amber-500/10 dark:bg-amber-400/8',
  },
  violet: {
    icon: 'text-violet-600 bg-violet-500/10 ring-violet-500/20 dark:text-violet-300 dark:bg-violet-400/10 dark:ring-violet-400/20',
    glow: 'bg-violet-500/10 dark:bg-violet-400/8',
  },
  blue: {
    icon: 'text-blue-600 bg-blue-500/10 ring-blue-500/20 dark:text-blue-300 dark:bg-blue-400/10 dark:ring-blue-400/20',
    glow: 'bg-blue-500/10 dark:bg-blue-400/8',
  },
  sky: {
    icon: 'text-sky-600 bg-sky-500/10 ring-sky-500/20 dark:text-sky-300 dark:bg-sky-400/10 dark:ring-sky-400/20',
    glow: 'bg-sky-500/10 dark:bg-sky-400/8',
  },
}

const toneClasses = computed(() => TONE_CLASSES[props.tone])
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
