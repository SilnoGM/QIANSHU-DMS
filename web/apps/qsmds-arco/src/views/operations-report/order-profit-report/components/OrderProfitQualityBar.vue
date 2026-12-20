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

type QualityTone = 'amber' | 'destructive' | 'muted'

/** 质量条徽标按严重程度着色：可筛选问题带悬停反馈，纯提示项保持中性。 */
const TONE_CLASSES: Record<QualityTone, { pill: string, dot: string }> = {
  amber: {
    pill: 'text-amber-800 border-amber-500/30 bg-amber-500/10 hover:border-amber-500/50 hover:bg-amber-500/15 dark:text-amber-200 dark:border-amber-400/25 dark:bg-amber-400/10',
    dot: 'bg-amber-500 dark:bg-amber-300',
  },
  destructive: {
    pill: 'text-destructive border-destructive/30 bg-destructive/8 hover:border-destructive/50 hover:bg-destructive/12',
    dot: 'bg-destructive',
  },
  muted: {
    pill: 'text-muted-foreground border-border/60 bg-muted/35',
    dot: 'bg-muted-foreground/50',
  },
}

const groups = computed(() => {
  const kpis = props.kpis
  const meta = props.meta
  if (kpis === null) {
    return []
  }
  const items: {
    key: string
    label: string
    tone: QualityTone
    filter: OrderProfitListFilterState | null
  }[] = []
  if (kpis.costIncompleteOrderCount > 0) {
    items.push({
      key: 'costIncomplete',
      label: t('orderProfitReport.quality.costIncomplete', {
        count: formatOrderProfitCount(kpis.costIncompleteOrderCount),
      }),
      tone: 'amber',
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, accountingState: 'COST_INCOMPLETE' },
    })
  }
  if (kpis.rateMissingOrderCount > 0) {
    items.push({
      key: 'rateMissing',
      label: t('orderProfitReport.quality.rateMissing', {
        count: formatOrderProfitCount(kpis.rateMissingOrderCount),
      }),
      tone: 'destructive',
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
      tone: 'amber',
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, packagingPending: true },
    })
  }
  if (kpis.lossOrderCount > 0) {
    items.push({
      key: 'loss',
      label: t('orderProfitReport.quality.loss', {
        count: formatOrderProfitCount(kpis.lossOrderCount),
      }),
      tone: 'destructive',
      filter: { ...DEFAULT_ORDER_PROFIT_LIST_FILTER, flag: 'LOSS' },
    })
  }
  if ((meta?.excludedReplacementOrderCount ?? 0) > 0) {
    items.push({
      key: 'replacement',
      label: t('orderProfitReport.quality.replacementExcluded', {
        count: formatOrderProfitCount(meta?.excludedReplacementOrderCount ?? 0),
      }),
      tone: 'muted',
      filter: null,
    })
  }
  return items
})

const hasActionable = computed(() => groups.value.some(item => item.filter !== null))
</script>

<template>
  <section v-if="!loading && groups.length > 0" :aria-label="t('orderProfitReport.quality.sectionLabel')">
    <FaCard
      class="py-0 gap-0 min-w-0 shadow-sm overflow-hidden"
      :class="hasActionable
        ? 'border-amber-500/25 bg-gradient-to-r from-amber-500/8 via-card to-card dark:border-amber-400/20 dark:from-amber-400/8'
        : 'border-border/70'"
      content-class="relative flex flex-wrap gap-x-2.5 gap-y-2 px-3 items-center sm:px-4 py-3"
    >
      <span class="flex shrink-0 gap-2.5 items-center">
        <span
          class="rounded-xl flex shrink-0 size-8 ring-1 ring-inset items-center justify-center"
          :class="hasActionable
            ? 'text-amber-700 bg-amber-500/12 ring-amber-500/25 dark:text-amber-300 dark:bg-amber-400/10 dark:ring-amber-400/20'
            : 'text-muted-foreground bg-muted/60 ring-border/80'"
        >
          <FaIcon name="i-lucide:shield-alert" class="size-4" aria-hidden="true" />
        </span>
        <div class="flex flex-col min-w-0">
          <h2 class="qs-type-component-title m-0">
            {{ t('orderProfitReport.quality.sectionLabel') }}
          </h2>
          <span v-if="hasActionable" class="text-[11px] text-muted-foreground leading-4 hidden md:inline">
            {{ t('orderProfitReport.quality.filterHint') }}
          </span>
        </div>
      </span>

      <span class="bg-border h-5 w-px hidden lg:block" aria-hidden="true" />

      <template v-for="item in groups" :key="item.key">
        <button
          v-if="item.filter !== null"
          type="button"
          class="group/item text-xs leading-4 font-medium px-2.5 border rounded-full inline-flex gap-1.5 h-7 cursor-pointer transition-colors items-center focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
          :class="TONE_CLASSES[item.tone].pill"
          :title="t('orderProfitReport.quality.filterHint')"
          @click="emit('selectFilter', item.filter)"
        >
          <span
            class="rounded-full opacity-80 shrink-0 size-1.5"
            :class="TONE_CLASSES[item.tone].dot"
            aria-hidden="true"
          />
          {{ item.label }}
          <FaIcon
            name="i-lucide:chevron-right"
            class="opacity-50 size-3 transition-transform group-hover/item:translate-x-0.5 motion-reduce:transition-none"
            aria-hidden="true"
          />
        </button>
        <span
          v-else
          class="text-xs leading-4 px-2.5 border rounded-full inline-flex gap-1.5 h-7 items-center"
          :class="TONE_CLASSES[item.tone].pill"
        >
          <span
            class="rounded-full opacity-70 shrink-0 size-1.5"
            :class="TONE_CLASSES[item.tone].dot"
            aria-hidden="true"
          />
          {{ item.label }}
        </span>
      </template>
    </FaCard>
  </section>
</template>
