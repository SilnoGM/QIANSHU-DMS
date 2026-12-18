<script setup lang="ts">
import type { OrderProfitColors, OrderProfitCostKey } from '../order-profit-report.logic'
import type { OrderProfitReportOrderRowDto } from '@/api/generated/types.gen'
import { computed, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import {
  formatOrderProfitFull,
  formatOrderProfitOriginalAmount,
  formatOrderProfitPercent,
  isOrderProfitLoss,
  resolveOrderProfitAmountTone,
} from '../order-profit-report.logic'
import OrderProfitCostBar from './OrderProfitCostBar.vue'

defineOptions({ name: 'OrderProfitRow' })

const props = defineProps<{
  row: OrderProfitReportOrderRowDto
  colors: OrderProfitColors
  canOpenCloseout: boolean
}>()

const emit = defineEmits<{
  openCloseout: [row: OrderProfitReportOrderRowDto]
}>()

const { t } = useI18n()
const expanded = ref(false)

watch(() => props.row.salesOrderId, () => {
  expanded.value = false
})

const costLabels = computed<Record<OrderProfitCostKey, string>>(() => ({
  PURCHASE: t('orderProfitReport.costs.PURCHASE'),
  PACKAGING: t('orderProfitReport.costs.PACKAGING'),
  FREIGHT: t('orderProfitReport.costs.FREIGHT'),
  NTD_SURCHARGE: t('orderProfitReport.costs.NTD_SURCHARGE'),
  PAYMENT_FEE: t('orderProfitReport.costs.PAYMENT_FEE'),
}))

const costItems = computed(() => [
  { key: 'PURCHASE' as const, color: props.colors.purchase, value: props.row.purchaseCostCny },
  { key: 'PACKAGING' as const, color: props.colors.packaging, value: props.row.packagingCostCny },
  { key: 'FREIGHT' as const, color: props.colors.freight, value: props.row.freightPayableCny },
  { key: 'NTD_SURCHARGE' as const, color: props.colors.ntdSurcharge, value: props.row.ntdSurchargeCny },
  { key: 'PAYMENT_FEE' as const, color: props.colors.paymentFee, value: props.row.paymentFeeCny },
])

const isLoss = computed(() => isOrderProfitLoss(props.row))
const profitTone = computed(() => resolveOrderProfitAmountTone(props.row.grossProfitCny))
const profitToneClass = computed(() => {
  if (profitTone.value === 'negative') {
    return 'text-destructive'
  }
  if (profitTone.value === 'positive') {
    return 'text-primary'
  }
  return ''
})

const badges = computed(() => {
  const items: { key: string, label: string, tone: 'amber' | 'destructive' }[] = []
  if (props.row.accountingState === 'COST_INCOMPLETE') {
    items.push({
      key: 'costIncomplete',
      label: t('orderProfitReport.list.row.badges.costIncomplete'),
      tone: 'amber',
    })
  }
  if (props.row.accountingState === 'RATE_MISSING') {
    items.push({
      key: 'rateMissing',
      label: t('orderProfitReport.list.row.badges.rateMissing'),
      tone: 'destructive',
    })
  }
  if (Number(props.row.packagingPendingAmountCny) > 0) {
    items.push({
      key: 'packagingPending',
      label: t('orderProfitReport.list.row.badges.packagingPending'),
      tone: 'amber',
    })
  }
  if (isLoss.value) {
    items.push({
      key: 'loss',
      label: t('orderProfitReport.list.row.badges.loss'),
      tone: 'destructive',
    })
  }
  return items
})

const rateSourceText = computed(() => {
  if (props.row.rate === null) {
    return '—'
  }
  return props.row.rateSource === null
    ? t('orderProfitReport.list.row.expand.rateSourceText.MIXED')
    : t(`orderProfitReport.list.row.expand.rateSourceText.${props.row.rateSource}`)
})

const rateNoteText = computed(() =>
  props.row.rateNote === null
    ? null
    : t(`orderProfitReport.list.row.expand.rateNote.${props.row.rateNote}`))

const qualityNotes = computed(() => {
  const notes: string[] = []
  if (props.row.accountingState === 'RATE_MISSING') {
    notes.push(t('orderProfitReport.list.row.expand.conversionUnavailable'))
  }
  if (props.row.ownedShipmentCount === 0) {
    notes.push(t('orderProfitReport.list.row.expand.noOwnedShipment'))
  }
  else if (props.row.missingPurchaseCostShipmentCount > 0) {
    notes.push(t('orderProfitReport.list.row.expand.missingCostShipmentNote', {
      count: props.row.missingPurchaseCostShipmentCount,
    }))
  }
  return notes
})

function badgeClass(tone: 'amber' | 'destructive'): string {
  return tone === 'amber'
    ? 'text-amber-700 border-amber-500/35 bg-amber-500/10 dark:text-amber-300'
    : 'text-destructive border-destructive/35 bg-destructive/10'
}
</script>

<template>
  <article
    class="p-3 border border-border/60 rounded-xl bg-card flex flex-col gap-3 min-w-0 sm:p-4"
    :aria-label="row.orderNo"
  >
    <div class="flex flex-col gap-3 min-w-0 justify-between sm:flex-row sm:items-start">
      <div class="flex flex-col gap-1.5 min-w-0">
        <div class="flex flex-wrap gap-2 min-w-0 items-center">
          <span class="text-sm font-mono font-semibold break-all">{{ row.orderNo }}</span>
          <span
            v-for="badge in badges"
            :key="badge.key"
            class="text-[11px] leading-4 px-2 py-0.5 border rounded-full"
            :class="badgeClass(badge.tone)"
          >
            {{ badge.label }}
          </span>
        </div>
        <div class="text-xs text-muted-foreground flex flex-wrap gap-x-3 gap-y-1 items-center">
          <span class="inline-flex gap-1 items-center">
            <FaIcon name="i-lucide:user-round" class="size-3.5" aria-hidden="true" />
            {{ row.customerName }}
          </span>
          <span>
            {{ t('orderProfitReport.list.row.labels.issuer') }} {{ row.issuer.displayName }}
          </span>
          <span>
            {{ t('orderProfitReport.list.row.labels.orderDate') }} {{ row.orderDate }}
          </span>
          <span v-if="row.completedAt !== null" class="inline-flex gap-1 items-center">
            {{ t('orderProfitReport.list.row.labels.completedAt') }}
            <DateTimeDisplay :value="row.completedAt" />
          </span>
          <span>{{ row.currencyCode }}</span>
        </div>
      </div>

      <div class="flex shrink-0 gap-2 items-center sm:justify-end">
        <div class="text-right">
          <span class="qs-type-compact-label block">{{ t('orderProfitReport.kpi.grossProfit') }}</span>
          <strong
            class="text-base leading-6 font-mono font-semibold block tabular-nums sm:text-lg"
            :class="profitToneClass"
            :title="formatOrderProfitFull(row.grossProfitCny)"
          >
            {{ formatOrderProfitFull(row.grossProfitCny) }}
          </strong>
          <span class="text-xs text-muted-foreground">
            {{ t('orderProfitReport.list.row.labels.grossMargin') }} {{ formatOrderProfitPercent(row.grossMarginPercent) }}
          </span>
        </div>
        <FaButton
          type="button"
          variant="ghost"
          size="sm"
          class="px-2"
          :aria-expanded="expanded"
          :aria-label="expanded ? t('orderProfitReport.list.collapse') : t('orderProfitReport.list.expand')"
          @click="expanded = !expanded"
        >
          <FaIcon :name="expanded ? 'i-lucide:chevron-up' : 'i-lucide:chevron-down'" class="size-4" aria-hidden="true" />
        </FaButton>
      </div>
    </div>

    <div class="flex flex-col gap-2 min-w-0">
      <div class="text-xs flex flex-wrap gap-x-4 gap-y-1 items-baseline">
        <span>
          {{ t('orderProfitReport.list.row.labels.revenue') }}
          <strong class="font-mono font-semibold tabular-nums">{{ formatOrderProfitFull(row.revenueCny) }}</strong>
        </span>
        <span>
          {{ t('orderProfitReport.list.row.labels.cost') }}
          <strong class="font-mono font-semibold tabular-nums">{{ formatOrderProfitFull(row.costTotalCny) }}</strong>
        </span>
        <span v-if="row.rate !== null" class="text-muted-foreground">
          {{ t('orderProfitReport.list.row.expand.rate') }} {{ row.rate }}
        </span>
      </div>

      <OrderProfitCostBar :row="row" :colors="colors" />

      <dl class="gap-x-4 gap-y-1 grid grid-cols-2 min-w-0 sm:grid-cols-3 xl:grid-cols-5">
        <div
          v-for="item in costItems"
          :key="item.key"
          class="flex gap-1.5 min-w-0 items-center"
        >
          <span
            class="rounded-full shrink-0 size-2"
            :style="{ backgroundColor: item.color }"
            aria-hidden="true"
          />
          <dt class="qs-type-meta truncate">
            {{ costLabels[item.key] }}
          </dt>
          <dd class="qs-type-data font-mono ml-auto truncate" :title="formatOrderProfitFull(item.value)">
            {{ formatOrderProfitFull(item.value) }}
          </dd>
        </div>
      </dl>
    </div>

    <div
      v-if="expanded"
      class="pt-3 border-t border-border/50 gap-3 grid grid-cols-1 min-w-0 lg:grid-cols-3 sm:grid-cols-2"
    >
      <section class="flex flex-col gap-1.5 min-w-0">
        <h3 class="qs-type-compact-label m-0">
          {{ t('orderProfitReport.list.row.expand.incomeTitle') }}
        </h3>
        <dl class="text-xs m-0 gap-1 grid grid-cols-[auto_1fr]">
          <dt class="text-muted-foreground">
            {{ t('orderProfitReport.list.row.expand.agreedTotal') }}
          </dt>
          <dd class="font-mono m-0 text-right">
            {{ formatOrderProfitOriginalAmount(row.agreedTotalAmount, row.currencyCode) }}
          </dd>
          <dt class="text-muted-foreground">
            {{ t('orderProfitReport.list.row.expand.rate') }}
          </dt>
          <dd class="font-mono m-0 text-right">
            {{ row.rate ?? '—' }}
          </dd>
          <dt class="text-muted-foreground">
            {{ t('orderProfitReport.list.row.expand.rateSource') }}
          </dt>
          <dd class="m-0 text-right">
            {{ rateSourceText }}
          </dd>
          <dt class="text-muted-foreground">
            {{ t('orderProfitReport.list.row.labels.revenue') }}
          </dt>
          <dd class="font-mono m-0 text-right">
            {{ formatOrderProfitFull(row.revenueCny) }}
          </dd>
        </dl>
        <p v-if="rateNoteText !== null" class="qs-type-meta m-0">
          {{ rateNoteText }}
        </p>
      </section>

      <section class="flex flex-col gap-1.5 min-w-0">
        <h3 class="qs-type-compact-label m-0">
          {{ t('orderProfitReport.list.row.expand.costTitle') }}
        </h3>
        <dl class="text-xs m-0 gap-1 grid grid-cols-[auto_1fr]">
          <template v-for="item in costItems" :key="item.key">
            <dt class="text-muted-foreground inline-flex gap-1.5 items-center">
              <span
                class="rounded-full shrink-0 size-2"
                :style="{ backgroundColor: item.color }"
                aria-hidden="true"
              />
              {{ costLabels[item.key] }}
            </dt>
            <dd class="font-mono m-0 text-right">
              {{ formatOrderProfitFull(item.value) }}
            </dd>
          </template>
          <dt class="text-foreground font-medium pt-1 border-t border-border/50">
            {{ t('orderProfitReport.list.row.expand.costTotal') }}
          </dt>
          <dd class="font-mono font-semibold m-0 pt-1 text-right border-t border-border/50">
            {{ formatOrderProfitFull(row.costTotalCny) }}
          </dd>
        </dl>
      </section>

      <section class="flex flex-col gap-1.5 min-w-0">
        <h3 class="qs-type-compact-label m-0">
          {{ t('orderProfitReport.list.row.expand.qualityTitle') }}
        </h3>
        <ul class="text-xs text-muted-foreground m-0 pl-4 list-disc flex flex-col gap-1">
          <li>{{ t('orderProfitReport.list.row.expand.ownedShipmentCount', { count: row.ownedShipmentCount }) }}</li>
          <li v-if="row.missingPurchaseCostShipmentCount > 0">
            {{ t('orderProfitReport.list.row.expand.missingCostShipmentCount', { count: row.missingPurchaseCostShipmentCount }) }}
          </li>
          <li>{{ t('orderProfitReport.list.row.expand.settlementCount', { count: row.settlementCount }) }}</li>
          <li v-if="Number(row.packagingPendingAmountCny) > 0">
            {{ t('orderProfitReport.list.row.expand.packagingPending', { amount: formatOrderProfitFull(row.packagingPendingAmountCny) }) }}
          </li>
        </ul>
        <p
          v-for="note in qualityNotes"
          :key="note"
          class="text-xs text-amber-700 m-0 dark:text-amber-300"
        >
          {{ note }}
        </p>
        <div v-if="canOpenCloseout" class="mt-1">
          <FaButton
            type="button"
            size="sm"
            variant="outline"
            @click="emit('openCloseout', row)"
          >
            <FaIcon name="i-lucide:calculator" class="size-3.5" aria-hidden="true" />
            {{ t('orderProfitReport.list.viewCloseout') }}
          </FaButton>
        </div>
      </section>
    </div>
  </article>
</template>
