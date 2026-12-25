<script setup lang="ts">
import type { OrderProfitColors, OrderProfitCostKey } from '../order-profit-report.logic'
import type { OrderProfitReportOrderRowDto } from '@/api/generated/types.gen'
import { computed } from 'vue'
import { useI18n } from 'vue-i18n'
import {
  buildOrderProfitCostBarModel,
  formatOrderProfitFull,
} from '../order-profit-report.logic'

defineOptions({ name: 'OrderProfitCostBar' })

const props = defineProps<{
  row: OrderProfitReportOrderRowDto
  colors: OrderProfitColors
}>()

const { t } = useI18n()

const costLabels = computed<Record<OrderProfitCostKey, string>>(() => ({
  PURCHASE: t('orderProfitReport.costs.PURCHASE'),
  PACKAGING: t('orderProfitReport.costs.PACKAGING'),
  FREIGHT: t('orderProfitReport.costs.FREIGHT'),
  NTD_SURCHARGE: t('orderProfitReport.costs.NTD_SURCHARGE'),
  PAYMENT_FEE: t('orderProfitReport.costs.PAYMENT_FEE'),
  INVOICE_COST: t('orderProfitReport.costs.INVOICE_COST'),
}))

const model = computed(() => buildOrderProfitCostBarModel(
  props.row,
  props.colors,
  costLabels.value,
  t('orderProfitReport.costs.PROFIT'),
))

const ariaLabel = computed(() => t('orderProfitReport.list.row.costBarAria', {
  revenue: formatOrderProfitFull(props.row.revenueCny),
  cost: formatOrderProfitFull(model.value.costTotalCny),
  profit: formatOrderProfitFull(model.value.grossProfitCny),
}))
</script>

<template>
  <div class="min-w-0">
    <div
      v-if="model.rateMissing"
      class="text-xs text-amber-700 px-3 py-2 border border-amber-500/35 rounded-lg border-dashed bg-amber-500/5 flex gap-2 items-center dark:text-amber-300"
    >
      <FaIcon name="i-lucide:circle-alert" class="shrink-0 size-3.5" aria-hidden="true" />
      <span>{{ t('orderProfitReport.list.row.rateMissingHint') }}</span>
    </div>
    <template v-else>
      <div class="p-0.5 border border-border/50 rounded-full bg-muted/50 flex h-4 w-full items-center">
        <div
          v-if="model.segments.length > 0"
          class="rounded-full flex h-full w-full overflow-hidden"
          role="img"
          :aria-label="ariaLabel"
        >
          <span
            v-for="segment in model.segments"
            :key="segment.key"
            class="h-full block"
            :style="{ width: `${segment.widthPercent}%`, backgroundColor: segment.color }"
            :title="`${segment.label} ${formatOrderProfitFull(segment.amount)}`"
          />
        </div>
      </div>
      <p
        v-if="model.overrunAmountCny !== null"
        class="text-xs text-destructive mb-0 mt-1.5 inline-flex gap-1 items-center"
      >
        <FaIcon name="i-lucide:circle-alert" class="shrink-0 size-3.5" aria-hidden="true" />
        {{ t('orderProfitReport.list.row.costOverrun', { amount: formatOrderProfitFull(model.overrunAmountCny) }) }}
      </p>
    </template>
  </div>
</template>
