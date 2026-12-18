<script setup lang="ts">
import type { OrderProfitListFilterState } from '../order-profit-report.logic'
import type {
  OrderProfitReportKpisDto,
  OrderProfitReportMetaDto,
} from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  DEFAULT_ORDER_PROFIT_LIST_FILTER,
  formatOrderProfitCount,
  formatOrderProfitFull,
} from '../order-profit-report.logic'

defineOptions({ name: 'OrderProfitQualityBar' })

const props = withDefaults(defineProps<{
  kpis: OrderProfitReportKpisDto | null
  meta: OrderProfitReportMetaDto | null
  loading?: boolean
}>(), {
  loading: false,
})

const emit = defineEmits<{
  selectFilter: [filter: OrderProfitListFilterState]
}>()

const { t } = useI18n()

const groups = computed(() => {
  const kpis = props.kpis
  const meta = props.meta
  if (kpis === null) {
    return []
  }
  const items: {
    key: string
    label: string
    filter: OrderProfitListFilterState | null
  }[] = []
  if (kpis.costIncompleteOrderCount > 0) {
    items.push({
      key: 'costIncomplete',
      label: t('orderProfitReport.quality.costIncomplete', {
        count: formatOrderProfitCount(kpis.costIncompleteOrderCount),
      }),
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, accountingState: 'COST_INCOMPLETE' },
    })
  }
  if (kpis.rateMissingOrderCount > 0) {
    items.push({
      key: 'rateMissing',
      label: t('orderProfitReport.quality.rateMissing', {
        count: formatOrderProfitCount(kpis.rateMissingOrderCount),
      }),
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, accountingState: 'RATE_MISSING' },
    })
  }
  if (kpis.packagingPendingOrderCount > 0) {
    items.push({
      key: 'packagingPending',
      label: t('orderProfitReport.quality.packagingPending', {
        count: formatOrderProfitCount(kpis.packagingPendingOrderCount),
        amount: formatOrderProfitFull(kpis.packagingPendingAmountCny),
      }),
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, packagingPending: true },
    })
  }
  if (kpis.lossOrderCount > 0) {
    items.push({
      key: 'loss',
      label: t('orderProfitReport.quality.loss', {
        count: formatOrderProfitCount(kpis.lossOrderCount),
      }),
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'LOSS' },
    })
  }
  if ((meta?.excludedReplacementOrderCount ?? 0) > 0) {
    items.push({
      key: 'replacement',
      label: t('orderProfitReport.quality.replacementExcluded', {
        count: formatOrderProfitCount(meta?.excludedReplacementOrderCount ?? 0),
      }),
      filter: null,
    })
  }
  return items
})
</script>

<template>
  <section v-if="!loading && groups.length > 0" :aria-label="t('orderProfitReport.quality.sectionLabel')">
    <FaCard class="py-0 gap-0 min-w-0" content-class="flex flex-wrap gap-x-2 gap-y-1.5 px-3 sm:px-4 py-2.5 items-center">
      <span class="flex shrink-0 gap-1.5 items-center">
        <span class="text-primary border border-primary/10 rounded-lg bg-primary/8 flex shrink-0 size-7 items-center justify-center dark:bg-primary/15">
          <FaIcon name="i-lucide:shield-alert" class="size-4" aria-hidden="true" />
        </span>
        <h2 class="qs-type-component-title m-0">
          {{ t('orderProfitReport.quality.sectionLabel') }}
        </h2>
      </span>
      <template v-for="item in groups" :key="item.key">
        <button
          v-if="item.filter !== null"
          type="button"
          class="text-xs text-foreground leading-4 px-2 py-1 border border-border/70 rounded-full bg-muted/40 cursor-pointer hover:text-primary focus-visible:outline-none hover:border-primary/40 hover:bg-primary/8 focus-visible:ring-2 focus-visible:ring-ring"
          :title="t('orderProfitReport.quality.filterHint')"
          @click="emit('selectFilter', item.filter)"
        >
          {{ item.label }}
        </button>
        <span
          v-else
          class="text-xs text-muted-foreground leading-4 px-2 py-1 border border-border/60 rounded-full bg-muted/30"
        >
          {{ item.label }}
        </span>
      </template>
    </FaCard>
  </section>
</template>
