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
      class="text-xs text-muted-foreground px-2.5 py-2 border border-border rounded-md border-dashed bg-muted/30"
    >
      {{ t('orderProfitReport.list.row.rateMissingHint') }}
    </div>
    <template v-else>
      <div
        v-if="model.segments.length > 0"
        class="rounded-full bg-muted flex h-2.5 w-full overflow-hidden"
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
      <div v-else class="rounded-full bg-muted h-2.5 w-full" aria-hidden="true" />
      <p
        v-if="model.overrunAmountCny !== null"
        class="text-xs text-destructive mb-0 mt-1"
      >
        {{ t('orderProfitReport.list.row.costOverrun', { amount: formatOrderProfitFull(model.overrunAmountCny) }) }}
      </p>
    </template>
  </div>
</template>
