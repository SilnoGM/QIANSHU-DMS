<script setup lang="ts">
import { useI18n } from 'vue-i18n'

interface PurchaseReportMetricOption {
  readonly value: string
  readonly label: string
}

defineOptions({ name: 'PurchaseReportMetricToggle' })

const props = defineProps<{
  modelValue: string
  options: readonly PurchaseReportMetricOption[]
}>()

const emit = defineEmits<{
  'update:modelValue': [value: string]
}>()

const { t } = useI18n()
</script>

<template>
  <div
    class="p-0.5 border border-border/60 rounded-lg bg-muted/50 flex shrink-0 gap-0.5 items-center"
    role="group"
    :aria-label="t('purchaseReport.charts.metricToggleLabel')"
  >
    <FaButton
      v-for="option in props.options"
      :key="option.value"
      type="button"
      size="sm"
      :variant="props.modelValue === option.value ? 'default' : 'ghost'"
      :aria-pressed="props.modelValue === option.value"
      class="text-xs font-medium px-2.5 rounded-md h-7 min-w-0"
      @click="emit('update:modelValue', option.value)"
    >
      {{ option.label }}
    </FaButton>
  </div>
</template>
