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
import QsSearchInput from '@/components/business/QsSearchInput/index.vue'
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
  keyword: string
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
  'update:keyword': [value: string]
  'search': [keyword: string]
  'resetFilters': []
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

const hasActiveFilter = computed(() =>
  !isDefaultFilter.value || props.keyword.trim() !== '')

const specificFilterLabel = computed(() => {
  if (props.filter.accountingState !== null) {
    return t(`orderProfitReport.list.filterAccounting.${props.filter.accountingState}`)
  }
  if (props.filter.packagingPending) {
    return t('orderProfitReport.list.filterPackagingPending')
  }
  return null
})

const quickFilters = computed<readonly {
  key: string
  label: string
  active: boolean
  filter: OrderProfitListFilterState
}[]>(() => [
  {
    key: 'all',
    label: t('orderProfitReport.list.filterAll'),
    active: isDefaultFilter.value,
    filter: DEFAULT_ORDER_PROFIT_LIST_FILTER,
  },
  {
    key: 'issues',
    label: t('orderProfitReport.list.filterIssues'),
    active: props.filter.flag === 'ISSUES',
    filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'ISSUES' },
  },
  {
    key: 'loss',
    label: t('orderProfitReport.list.filterLoss'),
    active: props.filter.flag === 'LOSS',
    filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'LOSS' },
  },
])

function applyFilter(filter: OrderProfitListFilterState): void {
  emit('applyFilter', filter)
}

function clearFilter(): void {
  applyFilter(DEFAULT_ORDER_PROFIT_LIST_FILTER)
}

function resetFilters(): void {
  emit('resetFilters')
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
  <div class="flex flex-col gap-3 min-w-0">
    <FaCard
      class="py-0 border-border/70 gap-0 min-w-0 shadow-sm"
      content-class="flex flex-wrap gap-x-3 gap-y-2 px-3 sm:px-4 py-3 items-center"
    >
      <div class="flex shrink-0 gap-2.5 min-w-0 items-center">
        <span class="text-primary rounded-xl bg-primary/10 flex shrink-0 size-9 ring-1 ring-primary/20 ring-inset items-center justify-center dark:bg-primary/15">
          <FaIcon name="i-lucide:list-filter" class="size-4" aria-hidden="true" />
        </span>
        <div class="min-w-0">
          <h2 class="text-sm text-foreground leading-5 tracking-tight font-semibold m-0 sm:text-base sm:leading-6">
            {{ t('orderProfitReport.list.title') }}
          </h2>
          <p class="qs-type-meta m-0 mt-0.5 truncate">
            {{ t('orderProfitReport.list.description', { total }) }}
          </p>
        </div>
      </div>

      <div class="ms-auto flex flex-wrap gap-2 w-full items-center sm:w-auto sm:justify-end">
        <div class="min-w-0 w-full lg:w-64 sm:w-56">
          <QsSearchInput
            :model-value="keyword"
            :disabled="loading"
            :loading="loading"
            :show-button="false"
            :debounce="300"
            :placeholder="t('orderProfitReport.list.searchPlaceholder')"
            :aria-label="t('orderProfitReport.list.searchPlaceholder')"
            class="w-full"
            @update:model-value="emit('update:keyword', $event)"
            @search="emit('search', $event)"
          />
        </div>

        <div class="flex flex-wrap gap-2 items-center">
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

        <span class="bg-border h-5 w-px hidden md:block" aria-hidden="true" />

        <div class="p-0.5 border border-border/50 rounded-lg bg-muted/40 flex flex-wrap gap-0.5 items-center">
          <FaButton
            v-for="item in quickFilters"
            :key="item.key"
            type="button"
            size="sm"
            :variant="item.active ? 'default' : 'ghost'"
            :aria-pressed="item.active"
            class="text-xs font-medium px-2.5 rounded-md h-7 min-w-0"
            @click="applyFilter(item.filter)"
          >
            {{ item.label }}
          </FaButton>
        </div>

        <button
          v-if="specificFilterLabel !== null"
          type="button"
          class="text-xs text-primary leading-4 px-2.5 border border-primary/35 rounded-full bg-primary/8 inline-flex gap-1 h-7 cursor-pointer transition-colors items-center hover:bg-primary/12"
          :title="t('orderProfitReport.list.clearFilter')"
          @click="clearFilter"
        >
          {{ specificFilterLabel }}
          <FaIcon name="i-lucide:x" class="size-3" aria-hidden="true" />
        </button>
      </div>
    </FaCard>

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

    <div v-if="loading && items.length === 0" class="flex flex-col gap-2.5" aria-hidden="true">
      <div
        v-for="index in 3"
        :key="index"
        class="p-4 border border-border/60 rounded-xl bg-card flex flex-col gap-3.5 animate-pulse motion-reduce:animate-none"
      >
        <div class="flex gap-3 items-start justify-between">
          <div class="flex flex-col gap-2">
            <span class="rounded bg-muted h-4 w-40" />
            <span class="rounded bg-muted h-3 w-56" />
          </div>
          <div class="flex gap-2 items-center">
            <span class="rounded bg-muted h-7 w-28" />
            <span class="rounded-full bg-muted size-8" />
          </div>
        </div>
        <span class="rounded-full bg-muted h-4 w-full" />
        <div class="gap-2 grid grid-cols-2 sm:grid-cols-6">
          <span v-for="cell in 6" :key="cell" class="rounded-lg bg-muted h-12 w-full" />
        </div>
      </div>
    </div>

    <FaEmpty
      v-else-if="!loading && error === null && items.length === 0"
      :icon="hasActiveFilter ? 'i-lucide:search-x' : 'i-lucide:receipt'"
      :title="hasActiveFilter ? t('orderProfitReport.list.emptyFiltered') : t('orderProfitReport.list.empty')"
      :description="hasActiveFilter ? undefined : t('orderProfitReport.list.emptyHint')"
      class="py-12 border border-border/70 rounded-xl border-dashed bg-card"
    >
      <FaButton
        v-if="hasActiveFilter"
        type="button"
        variant="outline"
        size="sm"
        @click="resetFilters"
      >
        {{ t('orderProfitReport.list.clearFilter') }}
      </FaButton>
    </FaEmpty>

    <ul
      v-if="items.length > 0"
      class="m-0 p-0 list-none flex flex-col gap-2.5"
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

    <FaCard
      v-if="total > 0"
      class="py-0 border-border/70 gap-0 min-w-0 shadow-sm"
      content-class="flex justify-center px-3 sm:px-4 py-3"
    >
      <FaPagination
        :page="page"
        :size="pageSize"
        :total="total"
        layout="total, prev, pager, next"
        :text-templates="{ total: value => t('orderProfitReport.list.pageTotal', { total: value }) }"
        @update:page="emit('update:page', $event)"
      />
    </FaCard>
  </div>
</template>
