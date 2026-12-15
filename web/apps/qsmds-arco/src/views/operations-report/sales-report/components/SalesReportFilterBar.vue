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

const PRESET_VALUES = ['thisMonth', 'lastMonth', 'last30Days', 'thisQuarter', 'lastQuarter', 'thisYear'] as const
const GRANULARITY_VALUES = ['day', 'week', 'month', 'quarter', 'year'] as const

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
  <FaCard class="py-0 gap-0 min-w-0" content-class="flex flex-col p-0 min-w-0">
    <div class="px-3 pb-3 pt-3 border-b border-border/60 flex flex-wrap gap-3 items-center justify-between sm:px-4 sm:pt-4">
      <div class="flex flex-wrap gap-2 min-w-0 items-center">
        <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-7 items-center justify-center dark:bg-primary/15">
          <FaIcon name="i-lucide:sliders-horizontal" class="size-4" aria-hidden="true" />
        </span>
        <h2 class="qs-type-component-title m-0">
          {{ t('salesReport.filter.title') }}
        </h2>
        <span class="text-[11px] text-primary leading-4 font-medium px-2 py-0.5 border border-primary/15 rounded-full bg-primary/8">
          TWD
        </span>
        <span class="text-[11px] text-muted-foreground leading-4 px-2 py-0.5 border border-border/60 rounded-full bg-muted/50">
          {{ t('salesReport.filter.includesReplacementParts') }}
        </span>
      </div>

      <div v-if="canSelectIssuer" class="flex gap-2 items-center">
        <span class="qs-type-compact-label">{{ t('salesReport.filter.viewLabel') }}</span>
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

    <div class="px-3 py-3 flex flex-wrap gap-x-4 gap-y-3 items-center sm:px-4">
      <div class="flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label shrink-0">
          {{ t('salesReport.filter.timeRangeLabel') }}
        </span>
        <div
          class="p-1 rounded-lg bg-muted/50 flex flex-wrap gap-1 items-center"
          role="group"
          :aria-label="t('salesReport.filter.dateRangeLabel')"
        >
          <FaButton
            v-for="option in presetOptions"
            :key="option.value"
            type="button"
            size="sm"
            :variant="preset === option.value ? 'default' : 'ghost'"
            :aria-pressed="preset === option.value"
            class="px-3 min-w-12"
            @click="emit('selectPreset', option.value)"
          >
            {{ option.label }}
          </FaButton>
          <span
            v-if="preset === 'custom'"
            class="text-xs text-muted-foreground px-1.5"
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
          width-class="w-[248px]"
          @complete="emit('complete', $event)"
          @clear="emit('clear')"
        />
      </div>

      <span class="bg-border h-5 w-px hidden sm:block" aria-hidden="true" />

      <div class="flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label shrink-0">
          {{ t('salesReport.filter.dimensionLabel') }}
        </span>
        <div
          class="p-1 rounded-lg bg-muted/50 flex gap-1 items-center"
          role="group"
          :aria-label="t('salesReport.filter.granularityLabel')"
        >
          <FaButton
            v-for="option in granularityOptions"
            :key="option.value"
            type="button"
            size="sm"
            :variant="granularity === option.value ? 'default' : 'ghost'"
            :aria-pressed="granularity === option.value"
            class="px-3 min-w-10"
            @click="selectGranularity(option.value)"
          >
            {{ option.label }}
          </FaButton>
        </div>
      </div>
    </div>
  </FaCard>
</template>
