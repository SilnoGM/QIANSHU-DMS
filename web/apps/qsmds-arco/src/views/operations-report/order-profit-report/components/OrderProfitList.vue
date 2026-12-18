<script setup lang="ts">
import type {
  OrderProfitColors,
  OrderProfitListFilterState,
  OrderProfitListSortBy,
  OrderProfitListSortOrder,
} from '../order-profit-report.logic'
import type { OrderProfitReportOrderRowDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  DEFAULT_ORDER_PROFIT_LIST_FILTER,
} from '../order-profit-report.logic'
import OrderProfitRow from './OrderProfitRow.vue'

defineOptions({ name: 'OrderProfitList' })

const props = withDefaults(defineProps<{
  items: readonly OrderProfitReportOrderRowDto[]
  total: number
  page: number
  pageSize: number
  loading?: boolean
  error?: string | null
  sortBy: OrderProfitListSortBy
  sortOrder: OrderProfitListSortOrder
  filter: OrderProfitListFilterState
  canOpenCloseout: boolean
  colors: OrderProfitColors
}>(), {
  loading: false,
  error: null,
})

const emit = defineEmits<{
  'update:sortBy': [value: OrderProfitListSortBy]
  'update:sortOrder': [value: OrderProfitListSortOrder]
  'applyFilter': [filter: OrderProfitListFilterState]
  'update:page': [page: number]
  'retry': []
  'openCloseout': [row: OrderProfitReportOrderRowDto]
}>()

const { t } = useI18n()

const SORT_FIELDS = [
  'orderDate',
  'completedAt',
  'revenueCny',
  'grossProfitCny',
  'grossMarginPercent',
] as const satisfies readonly OrderProfitListSortBy[]

const sortOptions = computed(() => SORT_FIELDS.map(value => ({
  value,
  label: t(`orderProfitReport.list.sort.${value}`),
})))

const isDefaultFilter = computed(() =>
  props.filter.flag === 'ALL'
  && props.filter.accountingState === null
  && !props.filter.packagingPending)

const specificFilterLabel = computed(() => {
  if (props.filter.accountingState !== null) {
    return t(`orderProfitReport.list.filterAccounting.${props.filter.accountingState}`)
  }
  if (props.filter.packagingPending) {
    return t('orderProfitReport.list.filterPackagingPending')
  }
  return null
})

function applyFilter(filter: OrderProfitListFilterState): void {
  emit('applyFilter', filter)
}

function clearFilter(): void {
  applyFilter(DEFAULT_ORDER_PROFIT_LIST_FILTER)
}

function handleSortChange(value: unknown): void {
  if (typeof value !== 'string') {
    return
  }
  if (SORT_FIELDS.includes(value as OrderProfitListSortBy) && value !== props.sortBy) {
    emit('update:sortBy', value as OrderProfitListSortBy)
  }
}

function toggleSortOrder(): void {
  emit('update:sortOrder', props.sortOrder === 'desc' ? 'asc' : 'desc')
}
</script>

<template>
  <FaCard class="py-0 gap-0 min-w-0" content-class="flex flex-col gap-0 min-w-0">
    <div class="p-3 border-b border-border/50 flex flex-wrap gap-2 items-center sm:px-4">
      <div class="flex gap-2 min-w-0 items-center">
        <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-7 items-center justify-center dark:bg-primary/15">
          <FaIcon name="i-lucide:list-filter" class="size-4" aria-hidden="true" />
        </span>
        <div class="min-w-0">
          <h2 class="qs-type-component-title m-0">
            {{ t('orderProfitReport.list.title') }}
          </h2>
          <p class="qs-type-meta m-0 mt-0.5">
            {{ t('orderProfitReport.list.description', { total }) }}
          </p>
        </div>
      </div>

      <div class="flex flex-wrap gap-1.5 items-center">
        <FaButton
          type="button"
          size="sm"
          :variant="isDefaultFilter ? 'default' : 'ghost'"
          :aria-pressed="isDefaultFilter"
          class="text-xs px-2 h-7"
          @click="clearFilter"
        >
          {{ t('orderProfitReport.list.filterAll') }}
        </FaButton>
        <FaButton
          type="button"
          size="sm"
          :variant="filter.flag === 'ISSUES' ? 'default' : 'ghost'"
          :aria-pressed="filter.flag === 'ISSUES'"
          class="text-xs px-2 h-7"
          @click="applyFilter({ ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'ISSUES' })"
        >
          {{ t('orderProfitReport.list.filterIssues') }}
        </FaButton>
        <FaButton
          type="button"
          size="sm"
          :variant="filter.flag === 'LOSS' ? 'default' : 'ghost'"
          :aria-pressed="filter.flag === 'LOSS'"
          class="text-xs px-2 h-7"
          @click="applyFilter({ ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'LOSS' })"
        >
          {{ t('orderProfitReport.list.filterLoss') }}
        </FaButton>
        <button
          v-if="specificFilterLabel !== null"
          type="button"
          class="text-xs text-primary leading-4 px-2 border border-primary/35 rounded-full bg-primary/8 inline-flex gap-1 h-7 cursor-pointer items-center"
          :title="t('orderProfitReport.list.clearFilter')"
          @click="clearFilter"
        >
          {{ specificFilterLabel }}
          <FaIcon name="i-lucide:x" class="size-3" aria-hidden="true" />
        </button>
      </div>

      <div class="ms-auto flex flex-wrap gap-2 items-center">
        <span class="qs-type-compact-label shrink-0">{{ t('orderProfitReport.list.sortLabel') }}</span>
        <FaSelect
          :model-value="sortBy"
          :options="sortOptions"
          :aria-label="t('orderProfitReport.list.sortLabel')"
          :disabled="loading"
          class="w-[116px]"
          @update:model-value="handleSortChange"
        />
        <FaButton
          type="button"
          size="sm"
          variant="outline"
          class="px-2"
          :aria-label="sortOrder === 'desc' ? t('orderProfitReport.list.sortDesc') : t('orderProfitReport.list.sortAsc')"
          :title="sortOrder === 'desc' ? t('orderProfitReport.list.sortDesc') : t('orderProfitReport.list.sortAsc')"
          @click="toggleSortOrder"
        >
          <FaIcon
            :name="sortOrder === 'desc' ? 'i-lucide:arrow-down-wide-narrow' : 'i-lucide:arrow-up-narrow-wide'"
            class="size-4"
            aria-hidden="true"
          />
        </FaButton>
      </div>
    </div>

    <div class="p-3 flex flex-col gap-3 min-w-0 sm:p-4">
      <FaAlert
        v-if="error !== null"
        variant="destructive"
        icon="i-lucide:circle-alert"
      >
        <div class="flex flex-wrap gap-3 items-center justify-between">
          <span>{{ error }}</span>
          <FaButton type="button" size="sm" variant="outline" @click="emit('retry')">
            {{ t('orderProfitReport.retry') }}
          </FaButton>
        </div>
      </FaAlert>

      <div v-if="loading && items.length === 0" class="flex flex-col gap-2" aria-hidden="true">
        <div
          v-for="index in 3"
          :key="index"
          class="p-4 border border-border/50 rounded-xl flex flex-col gap-3 animate-pulse motion-reduce:animate-none"
        >
          <div class="flex items-center justify-between">
            <span class="rounded bg-muted h-4 w-40" />
            <span class="rounded bg-muted h-6 w-24" />
          </div>
          <span class="rounded bg-muted h-2.5 w-full" />
          <div class="gap-2 grid grid-cols-2 sm:grid-cols-5">
            <span v-for="cell in 5" :key="cell" class="rounded bg-muted h-3 w-full" />
          </div>
        </div>
      </div>

      <FaEmpty
        v-else-if="!loading && error === null && items.length === 0"
        :icon="isDefaultFilter ? 'i-lucide:receipt' : 'i-lucide:search-x'"
        :title="isDefaultFilter ? t('orderProfitReport.list.empty') : t('orderProfitReport.list.emptyFiltered')"
        :description="isDefaultFilter ? t('orderProfitReport.list.emptyHint') : undefined"
        class="py-10"
      >
        <FaButton
          v-if="!isDefaultFilter"
          type="button"
          variant="outline"
          size="sm"
          @click="clearFilter"
        >
          {{ t('orderProfitReport.list.clearFilter') }}
        </FaButton>
      </FaEmpty>

      <ul
        v-if="items.length > 0"
        class="m-0 p-0 list-none flex flex-col gap-2"
        :aria-busy="loading"
        :class="loading ? 'opacity-60' : ''"
      >
        <li v-for="row in items" :key="row.salesOrderId">
          <OrderProfitRow
            :row="row"
            :colors="colors"
            :can-open-closeout="canOpenCloseout"
            @open-closeout="emit('openCloseout', $event)"
          />
        </li>
      </ul>

      <FaPagination
        v-if="total > 0"
        :page="page"
        :size="pageSize"
        :total="total"
        layout="total, prev, pager, next"
        :text-templates="{ total: value => t('orderProfitReport.list.pageTotal', { total: value }) }"
        @update:page="emit('update:page', $event)"
      />
    </div>
  </FaCard>
</template>
