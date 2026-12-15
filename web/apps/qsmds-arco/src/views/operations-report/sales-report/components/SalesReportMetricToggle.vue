<script setup lang="ts">
import type { SalesReportRankingMetric } from '../sales-report.logic'
import { useI18n } from 'vue-i18n'
import { SALES_REPORT_RANKING_METRICS } from '../sales-report.logic'

defineOptions({ name: 'SalesReportMetricToggle' })

const props = defineProps<{
  modelValue: SalesReportRankingMetric
}>()

const emit = defineEmits<{
  'update:modelValue': [value: SalesReportRankingMetric]
}>()

const { t } = useI18n()
</script>

<template>
  <div
    class="p-0.5 border border-border/50 rounded-md bg-muted/40 flex shrink-0 gap-0.5 items-center"
    role="group"
    :aria-label="t('salesReport.charts.metricToggleLabel')"
  >
    <FaButton
      v-for="option in SALES_REPORT_RANKING_METRICS"
      :key="option"
      type="button"
      size="sm"
      :variant="props.modelValue === option ? 'default' : 'ghost'"
      :aria-pressed="props.modelValue === option"
      class="text-xs px-2 h-7 min-w-0"
      @click="emit('update:modelValue', option)"
    >
      {{ t(`salesReport.charts.metric.${option}`) }}
    </FaButton>
  </div>
</template>
