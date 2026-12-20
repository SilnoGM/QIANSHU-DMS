<script setup lang="ts">
import type {
  CalendarDateRangeCompleteValue,
  CalendarDateRangeValue,
} from '@fantastic-admin/components'
import type { DateValue } from '@internationalized/date'
import type {
  OrderProfitReportGranularity,
  OrderProfitReportPresetKey,
  OrderProfitSelectOption,
} from '../order-profit-report.logic'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import QsDateRangeFilter from '@/components/business/QsDateRangeFilter/index.vue'

defineOptions({ name: 'OrderProfitFilterBar' })

const props = withDefaults(defineProps<{
  preset: OrderProfitReportPresetKey
  dateRange: CalendarDateRangeValue
  granularity: OrderProfitReportGranularity
  canSelectIssuer: boolean
  issuerSelectValue: string
  issuerOptions: readonly OrderProfitSelectOption[]
  supplierSelectValue: string
  supplierOptions: readonly OrderProfitSelectOption[]
  supplierLoading?: boolean
  maxDate: DateValue
  loading?: boolean
}>(), {
  loading: false,
  supplierLoading: false,
})

const emit = defineEmits<{
  'update:dateRange': [value: CalendarDateRangeValue]
  'update:granularity': [granularity: OrderProfitReportGranularity]
  'update:issuerSelectValue': [value: string]
  'update:supplierSelectValue': [value: string]
  'complete': [value: CalendarDateRangeCompleteValue]
  'clear': []
  'selectPreset': [preset: OrderProfitReportPresetKey]
}>()

const { t } = useI18n()

const PRESET_VALUES = ['thisMonth', 'lastMonth', 'last30Days', 'thisQuarter', 'lastQuarter', 'thisYear'] as const
const GRANULARITY_VALUES = ['day', 'week', 'month', 'quarter', 'year'] as const
const SELECTABLE_PRESETS = ['thisMonth', 'lastMonth', 'last30Days', 'thisQuarter', 'lastQuarter', 'thisYear', 'custom'] as const

const presetOptions = computed(() => PRESET_VALUES.map(value => ({
  value,
  label: t(`orderProfitReport.filter.presets.${value}`),
})))
const granularityOptions = computed(() => GRANULARITY_VALUES.map(value => ({
  value,
  label: t(`orderProfitReport.filter.granularity.${value}`),
})))
const selectPresetOptions = computed(() => [
  ...presetOptions.value,
  { value: 'custom', label: t('orderProfitReport.filter.presets.custom') },
])
const dateRangeProxy = computed({
  get: () => props.dateRange,
  set: (value: CalendarDateRangeValue) => emit('update:dateRange', value),
})
const issuerOptionsForControl = computed(() => [...props.issuerOptions])
const supplierOptionsForControl = computed(() => [...props.supplierOptions])

function selectGranularity(value: OrderProfitReportGranularity): void {
  if (value !== props.granularity) {
    emit('update:granularity', value)
  }
}

function handlePresetSelect(value: unknown): void {
  if (typeof value !== 'string') {
    return
  }
  if (!SELECTABLE_PRESETS.includes(value as (typeof SELECTABLE_PRESETS)[number])) {
    return
  }
  emit('selectPreset', value as OrderProfitReportPresetKey)
}

function handleIssuerChange(value: unknown): void {
  emit('update:issuerSelectValue', typeof value === 'string' ? value : '')
}

function handleSupplierChange(value: unknown): void {
  emit('update:supplierSelectValue', typeof value === 'string' ? value : '')
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-w-0" content-class="flex items-center px-3 sm:px-4 py-2.5 min-w-0">
    <div class="flex flex-wrap gap-x-2 gap-y-2 min-w-0 w-full items-center">
      <div class="flex flex-wrap gap-2 min-w-0 items-center">
        <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-7 items-center justify-center dark:bg-primary/15">
          <FaIcon name="i-lucide:sliders-horizontal" class="size-4" aria-hidden="true" />
        </span>
        <h2 class="qs-type-component-title m-0">
          {{ t('orderProfitReport.filter.title') }}
        </h2>
        <span class="text-[11px] text-muted-foreground leading-4 px-2 py-0.5 border border-border/60 rounded-full bg-muted/50 truncate">
          <b class="text-primary font-medium">CNY</b> · {{ t('orderProfitReport.filter.byOrderDate') }}
        </span>
      </div>

      <span class="bg-border h-5 w-px hidden lg:block" aria-hidden="true" />

      <div class="flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label flex shrink-0 gap-1 items-center">
          <FaIcon name="i-lucide:calendar-range" class="text-muted-foreground size-3.5" aria-hidden="true" />
          {{ t('orderProfitReport.filter.timeRangeLabel') }}
        </span>
        <FaSelect
          :model-value="preset"
          :options="selectPresetOptions"
          :aria-label="t('orderProfitReport.filter.dateRangeLabel')"
          :disabled="loading"
          class="w-[100px]"
          @update:model-value="handlePresetSelect"
        />
        <div class="shrink-0">
          <QsDateRangeFilter
            v-model="dateRangeProxy"
            :max-value="maxDate"
            :calendar-label="t('orderProfitReport.filter.dateRangeLabel')"
            :placeholder="t('orderProfitReport.filter.dateRangePlaceholder')"
            width-class="w-[280px]"
            @complete="emit('complete', $event)"
            @clear="emit('clear')"
          />
        </div>
      </div>

      <span class="bg-border h-5 w-px hidden lg:block" aria-hidden="true" />

      <div class="flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label flex shrink-0 gap-1 items-center">
          <FaIcon name="i-lucide:layers" class="text-muted-foreground size-3.5" aria-hidden="true" />
          {{ t('orderProfitReport.filter.dimensionLabel') }}
        </span>
        <div
          class="p-0.5 border border-border/50 rounded-lg bg-muted/40 flex gap-0.5 items-center"
          role="group"
          :aria-label="t('orderProfitReport.filter.granularityLabel')"
        >
          <FaButton
            v-for="option in granularityOptions"
            :key="option.value"
            type="button"
            size="sm"
            :variant="granularity === option.value ? 'default' : 'ghost'"
            :aria-pressed="granularity === option.value"
            class="px-2 min-w-8"
            @click="selectGranularity(option.value)"
          >
            {{ option.label }}
          </FaButton>
        </div>
      </div>

      <div class="ms-auto flex flex-wrap gap-2 items-center">
        <div class="flex gap-2 items-center">
          <span class="qs-type-compact-label shrink-0">{{ t('orderProfitReport.filter.supplierLabel') }}</span>
          <FaSelect
            :model-value="supplierSelectValue"
            :options="supplierOptionsForControl"
            :aria-label="t('orderProfitReport.filter.supplierLabel')"
            :disabled="loading || supplierLoading"
            class="w-[132px]"
            @update:model-value="handleSupplierChange"
          />
        </div>

        <div v-if="canSelectIssuer" class="flex gap-2 items-center">
          <span class="qs-type-compact-label shrink-0">{{ t('orderProfitReport.filter.issuerLabel') }}</span>
          <FaSelect
            :model-value="issuerSelectValue"
            :options="issuerOptionsForControl"
            :aria-label="t('orderProfitReport.filter.issuerLabel')"
            :disabled="loading"
            class="w-[124px]"
            @update:model-value="handleIssuerChange"
          />
        </div>
      </div>
    </div>
  </FaCard>
</template>
