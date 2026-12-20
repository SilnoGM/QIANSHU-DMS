<script setup lang="ts">
import type {
  CalendarDateRangeCompleteValue,
  CalendarDateRangeValue,
} from '@fantastic-admin/components'
import type { DateValue } from '@internationalized/date'
import type {
  ShipmentReportGranularity,
  ShipmentReportPresetKey,
  ShipmentReportSelectOption,
} from '../shipment-report.logic'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import QsDateRangeFilter from '@/components/business/QsDateRangeFilter/index.vue'

defineOptions({ name: 'ShipmentReportFilterBar' })

const props = withDefaults(defineProps<{
  preset: ShipmentReportPresetKey
  dateRange: CalendarDateRangeValue
  granularity: ShipmentReportGranularity
  purchaseType: string
  purchaseTypeOptions: readonly ShipmentReportSelectOption[]
  canSelectIssuer: boolean
  issuerSelectValue: string
  issuerOptions: readonly ShipmentReportSelectOption[]
  maxDate: DateValue
  loading?: boolean
}>(), {
  loading: false,
})

const emit = defineEmits<{
  'update:dateRange': [value: CalendarDateRangeValue]
  'update:granularity': [granularity: ShipmentReportGranularity]
  'update:purchaseType': [value: string]
  'update:issuerSelectValue': [value: string]
  'complete': [value: CalendarDateRangeCompleteValue]
  'clear': []
  'selectPreset': [preset: ShipmentReportPresetKey]
}>()

const { t } = useI18n()

const PRESET_VALUES = ['thisMonth', 'lastMonth', 'last30Days', 'thisQuarter', 'lastQuarter', 'thisYear'] as const
const GRANULARITY_VALUES = ['day', 'week', 'month', 'quarter', 'year'] as const
const SELECTABLE_PRESETS = ['thisMonth', 'lastMonth', 'last30Days', 'thisQuarter', 'lastQuarter', 'thisYear', 'custom'] as const

const presetOptions = computed(() => PRESET_VALUES.map(value => ({
  value,
  label: t(`shipmentReport.filter.presets.${value}`),
})))
const granularityOptions = computed(() => GRANULARITY_VALUES.map(value => ({
  value,
  label: t(`shipmentReport.filter.granularity.${value}`),
})))
const selectPresetOptions = computed(() => [
  ...presetOptions.value,
  { value: 'custom', label: t('shipmentReport.filter.presets.custom') },
])
const dateRangeProxy = computed({
  get: () => props.dateRange,
  set: (value: CalendarDateRangeValue) => emit('update:dateRange', value),
})
const purchaseTypeOptionsForControl = computed(() => [...props.purchaseTypeOptions])
const issuerOptionsForControl = computed(() => [...props.issuerOptions])

function selectGranularity(value: ShipmentReportGranularity): void {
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
  emit('selectPreset', value as ShipmentReportPresetKey)
}

function handlePurchaseTypeChange(value: unknown): void {
  emit('update:purchaseType', typeof value === 'string' ? value : '')
}

function handleIssuerChange(value: unknown): void {
  emit('update:issuerSelectValue', typeof value === 'string' ? value : '')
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
          {{ t('shipmentReport.filter.title') }}
        </h2>
        <span class="text-[11px] text-muted-foreground leading-4 px-2 py-0.5 border border-border/60 rounded-full bg-muted/50 truncate">
          <b class="text-primary font-medium">{{ t('shipmentReport.filter.effectiveBadge') }}</b> · {{ t('shipmentReport.filter.byShippedDate') }}
        </span>
      </div>

      <span class="bg-border h-5 w-px hidden lg:block" aria-hidden="true" />

      <div class="flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label flex shrink-0 gap-1 items-center">
          <FaIcon name="i-lucide:calendar-range" class="text-muted-foreground size-3.5" aria-hidden="true" />
          {{ t('shipmentReport.filter.timeRangeLabel') }}
        </span>
        <FaSelect
          :model-value="preset"
          :options="selectPresetOptions"
          :aria-label="t('shipmentReport.filter.dateRangeLabel')"
          :disabled="loading"
          class="w-[100px]"
          @update:model-value="handlePresetSelect"
        />
        <div class="shrink-0">
          <QsDateRangeFilter
            v-model="dateRangeProxy"
            :max-value="maxDate"
            :calendar-label="t('shipmentReport.filter.dateRangeLabel')"
            :placeholder="t('shipmentReport.filter.dateRangePlaceholder')"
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
          {{ t('shipmentReport.filter.dimensionLabel') }}
        </span>
        <div
          class="p-0.5 border border-border/50 rounded-lg bg-muted/40 flex gap-0.5 items-center"
          role="group"
          :aria-label="t('shipmentReport.filter.granularityLabel')"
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

      <div class="flex gap-2 items-center">
        <span class="qs-type-compact-label shrink-0">{{ t('shipmentReport.filter.purchaseTypeLabel') }}</span>
        <FaSelect
          :model-value="purchaseType"
          :options="purchaseTypeOptionsForControl"
          :aria-label="t('shipmentReport.filter.purchaseTypeLabel')"
          :disabled="loading"
          class="w-[124px]"
          @update:model-value="handlePurchaseTypeChange"
        />
      </div>

      <div v-if="canSelectIssuer" class="ms-auto flex gap-2 items-center">
        <span class="qs-type-compact-label shrink-0">{{ t('shipmentReport.filter.issuerLabel') }}</span>
        <FaSelect
          :model-value="issuerSelectValue"
          :options="issuerOptionsForControl"
          :aria-label="t('shipmentReport.filter.issuerLabel')"
          :disabled="loading"
          class="w-[124px]"
          @update:model-value="handleIssuerChange"
        />
      </div>
    </div>
  </FaCard>
</template>
