<script setup lang="ts">
import type {
  CalendarDateRangeCompleteValue,
  CalendarDateRangeValue,
} from '@fantastic-admin/components'
import type { DateValue } from '@internationalized/date'
import type {
  IssuerSelectOption,
  SalesReportGranularity,
  SalesReportPresetKey,
} from '../sales-report.logic'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import QsDateRangeFilter from '@/components/business/QsDateRangeFilter/index.vue'

defineOptions({ name: 'SalesReportFilterBar' })

const props = withDefaults(defineProps<{
  preset: SalesReportPresetKey
  dateRange: CalendarDateRangeValue
  granularity: SalesReportGranularity
  canSelectIssuer: boolean
  issuerSelectValue: string
  issuerOptions: readonly IssuerSelectOption[]
  maxDate: DateValue
  loading?: boolean
}>(), {
  loading: false,
})

const emit = defineEmits<{
  'update:dateRange': [value: CalendarDateRangeValue]
  'update:granularity': [granularity: SalesReportGranularity]
  'update:issuerSelectValue': [value: string]
  'complete': [value: CalendarDateRangeCompleteValue]
  'clear': []
  'selectPreset': [preset: Exclude<SalesReportPresetKey, 'custom'>]
}>()

const { t } = useI18n()

const PRESET_VALUES = ['thisMonth', 'lastMonth', 'last30Days', 'thisYear'] as const
const GRANULARITY_VALUES = ['day', 'week', 'month'] as const

const presetOptions = computed(() => PRESET_VALUES.map(value => ({
  value,
  label: t(`salesReport.filter.presets.${value}`),
})))
const granularityOptions = computed(() => GRANULARITY_VALUES.map(value => ({
  value,
  label: t(`salesReport.filter.granularity.${value}`),
})))
const dateRangeProxy = computed({
  get: () => props.dateRange,
  set: (value: CalendarDateRangeValue) => emit('update:dateRange', value),
})
const issuerOptionsForControl = computed(() => [...props.issuerOptions])

function selectGranularity(value: SalesReportGranularity): void {
  if (value !== props.granularity) {
    emit('update:granularity', value)
  }
}

function handleIssuerChange(value: unknown): void {
  emit('update:issuerSelectValue', typeof value === 'string' ? value : '')
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-w-0" content-class="p-3 sm:p-4">
    <div class="flex flex-wrap gap-3 items-center justify-between">
      <div class="flex flex-wrap gap-3 items-center">
        <div
          class="flex flex-wrap gap-1 items-center"
          role="group"
          :aria-label="t('salesReport.filter.dateRangeLabel')"
        >
          <FaButton
            v-for="option in presetOptions"
            :key="option.value"
            type="button"
            size="sm"
            :variant="preset === option.value ? 'default' : 'outline'"
            :aria-pressed="preset === option.value"
            @click="emit('selectPreset', option.value)"
          >
            {{ option.label }}
          </FaButton>
          <span
            v-if="preset === 'custom'"
            class="text-xs text-muted-foreground px-1"
            aria-live="polite"
          >
            {{ t('salesReport.filter.presets.custom') }}
          </span>
        </div>

        <QsDateRangeFilter
          v-model="dateRangeProxy"
          :max-value="maxDate"
          :calendar-label="t('salesReport.filter.dateRangeLabel')"
          :placeholder="t('salesReport.filter.dateRangePlaceholder')"
          width-class="w-[260px]"
          @complete="emit('complete', $event)"
          @clear="emit('clear')"
        />

        <div
          class="flex gap-1 items-center"
          role="group"
          :aria-label="t('salesReport.filter.granularityLabel')"
        >
          <FaButton
            v-for="option in granularityOptions"
            :key="option.value"
            type="button"
            size="sm"
            :variant="granularity === option.value ? 'default' : 'outline'"
            :aria-pressed="granularity === option.value"
            @click="selectGranularity(option.value)"
          >
            {{ option.label }}
          </FaButton>
        </div>
      </div>

      <div v-if="canSelectIssuer" class="flex gap-2 items-center">
        <span class="text-xs text-muted-foreground">{{ t('salesReport.filter.viewLabel') }}</span>
        <FaSelect
          :model-value="issuerSelectValue"
          :options="issuerOptionsForControl"
          :aria-label="t('salesReport.filter.viewLabel')"
          :disabled="loading"
          class="w-44"
          @update:model-value="handleIssuerChange"
        />
      </div>
    </div>
  </FaCard>
</template>
