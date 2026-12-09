<script setup lang="ts">
import type { SalesOrderCloseoutDto, SalesOrderListItemDto } from '@/api/generated/types.gen'
import type { CurrencyDescriptor } from '@/components/base/currency'

import salesOrdersApi from '@/api/modules/sales-orders'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import {
  buildCloseoutProfitRows,
  describePackagingStatus,
  describePaymentOrigin,
  describePaymentType,
  describePurchasePaymentStatus,
  describePurchaseStatus,
  describePurchaseType,
  describeRateNote,
  describeRateSource,
  resolveCloseoutDifference,
  splitCloseoutPayments,
  splitCloseoutSettlements,
} from './sales-order-closeout.logic'
import { getSalesOrderApiFailure, isSalesOrderAbortError } from './sales-order-create.logic'

defineOptions({ name: 'SalesOrderCloseoutModal' })

const props = defineProps<{
  currencies: readonly CurrencyDescriptor[]
  modelValue: boolean
  order: SalesOrderListItemDto | null
}>()

const emit = defineEmits<{ 'update:modelValue': [value: boolean] }>()

const account = useAppAccountStore()
const data = shallowRef<SalesOrderCloseoutDto | null>(null)
const loading = ref(false)
const loadError = ref('')
let controller: AbortController | null = null

const visible = computed({
  get: () => props.modelValue,
  set: value => emit('update:modelValue', value),
})

const currencyCode = computed(() => data.value?.order.currencyCode ?? props.order?.currencyCode ?? 'TWD')
const difference = computed(() => data.value === null
  ? { hasDifference: false, amount: '0.00' }
  : resolveCloseoutDifference(data.value.sales))
const paymentSplit = computed(() => splitCloseoutPayments(data.value?.receipts.payments ?? []))
const settlementSplit = computed(() => splitCloseoutSettlements(data.value?.settlements.items ?? []))
const profitRows = computed(() => data.value?.closeout === undefined
  ? []
  : buildCloseoutProfitRows(data.value.closeout))
const rateNoteText = computed(() => describeRateNote(data.value?.closeout?.rateNote))
const rateSourceText = computed(() => describeRateSource(data.value?.closeout?.rateSource))

function reset(): void {
  controller?.abort()
  controller = null
  data.value = null
  loading.value = false
  loadError.value = ''
}

async function load(): Promise<void> {
  const orderId = props.order?.id
  if (orderId === undefined) {
    return
  }
  reset()
  const request = new AbortController()
  controller = request
  loading.value = true
  try {
    const response = await salesOrdersApi.closeout(orderId, request.signal)
    if (request.signal.aborted) {
      return
    }
    data.value = response.data
  }
  catch (failure) {
    if (request.signal.aborted || isSalesOrderAbortError(failure)) {
      return
    }
    const parsed = getSalesOrderApiFailure(failure)
    loadError.value = parsed.requestId === undefined
      ? parsed.message
      : `${parsed.message}（requestId: ${parsed.requestId}）`
  }
  finally {
    if (controller === request) {
      controller = null
      loading.value = false
    }
  }
}

watch(() => props.modelValue, (open) => {
  if (open) {
    void load()
  }
  else {
    reset()
  }
})

watch(() => account.authEpoch, () => {
  if (props.modelValue) {
    reset()
    emit('update:modelValue', false)
  }
})

onDeactivated(() => {
  reset()
  emit('update:modelValue', false)
})
onBeforeUnmount(reset)

function close(): void {
  visible.value = false
}
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    title="结单核算"
    :description="order === null ? '汇总该订单的销售、采购、收款与结算情况。' : `${order.orderNo} · ${order.customerName}`"
    size="3xl"
    @update:model-value="close"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:calculator" class="text-primary size-4" aria-hidden="true" />
    </template>

    <div class="space-y-4">
      <FaAlert v-if="loadError" variant="destructive" :description="loadError" />
      <p v-if="loading" class="text-sm text-muted-foreground m-0">
        正在汇总销售、采购、收款与结算…
      </p>

      <template v-else-if="data">
        <section class="p-4 border border-border rounded-lg bg-muted/20">
          <div class="flex flex-wrap gap-x-6 gap-y-2 items-center justify-between">
            <div class="min-w-0">
              <p class="text-sm text-muted-foreground m-0">
                订单
              </p>
              <p class="font-mono font-semibold m-0 truncate">
                {{ data.order.orderNo }}
              </p>
            </div>
            <div class="min-w-0">
              <p class="text-sm text-muted-foreground m-0">
                客户
              </p>
              <p class="font-medium m-0 truncate">
                {{ data.order.customerName }}
              </p>
            </div>
            <div class="min-w-0">
              <p class="text-sm text-muted-foreground m-0">
                出单日期
              </p>
              <p class="m-0">
                {{ data.order.orderDate }}
              </p>
            </div>
            <div class="min-w-0">
              <p class="text-sm text-muted-foreground m-0">
                完成时间
              </p>
              <DateTimeDisplay :value="data.order.completedAt" class="qs-type-data" />
            </div>
            <FaTag variant="outline" class="qs-type-status-tag !text-[11px]">
              已完成
            </FaTag>
          </div>
        </section>

        <FaAlert
          v-if="difference.hasDifference"
          variant="destructive"
          title="收款与约定总额不一致"
          :description="`差额 ${difference.amount}（${Number(difference.amount) < 0 ? '超收' : '待收'}）。收入按约定总额核算，已收与差额单独展示，请核查收款作废或回冲记录。`"
        />

        <div class="gap-4 grid xl:grid-cols-2">
          <section class="p-4 border border-border rounded-lg space-y-3">
            <h3 class="text-sm font-medium m-0">
              销售情况
            </h3>
            <dl class="m-0 space-y-2">
              <div class="flex gap-3 items-baseline justify-between">
                <dt class="text-sm text-muted-foreground">
                  明细小计
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="data.sales.lineSubtotalAmount" :currency="currencyCode" :currencies="currencies" />
                </dd>
              </div>
              <div class="flex gap-3 items-baseline justify-between">
                <dt class="text-sm text-muted-foreground">
                  标准价小计
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="data.sales.standardSubtotalAmount" :currency="currencyCode" :currencies="currencies" />
                </dd>
              </div>
              <div class="flex gap-3 items-baseline justify-between">
                <dt class="text-sm text-muted-foreground">
                  约定总额
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="data.sales.agreedTotalAmount" :currency="currencyCode" :currencies="currencies" class="!text-base !font-semibold" />
                </dd>
              </div>
              <div class="flex gap-3 items-baseline justify-between">
                <dt class="text-sm text-muted-foreground">
                  定金 / 尾款
                </dt>
                <dd class="m-0 flex gap-2 items-baseline">
                  <AmountDisplay :value="data.sales.depositDueAmount" :currency="currencyCode" :currencies="currencies" :show-code="false" />
                  <span class="text-muted-foreground">/</span>
                  <AmountDisplay :value="data.sales.balanceDueAmount" :currency="currencyCode" :currencies="currencies" :show-code="false" />
                </dd>
              </div>
            </dl>
            <p class="text-xs text-muted-foreground m-0">
              收入按约定总额核算；实际收款在右侧单独展示。
            </p>
          </section>

          <section class="p-4 border border-border rounded-lg space-y-3">
            <h3 class="text-sm font-medium m-0">
              收款情况
            </h3>
            <div class="gap-2 grid grid-cols-3">
              <div class="p-2 rounded-md bg-muted/40">
                <p class="text-xs text-muted-foreground m-0">
                  已收
                </p>
                <AmountDisplay :value="data.receipts.receivedAmount" :currency="currencyCode" :currencies="currencies" class="!text-sm !font-semibold" />
              </div>
              <div class="p-2 rounded-md bg-muted/40">
                <p class="text-xs text-muted-foreground m-0">
                  待收
                </p>
                <AmountDisplay :value="data.receipts.outstandingAmount" :currency="currencyCode" :currencies="currencies" class="!text-sm !font-semibold" />
              </div>
              <div class="p-2 rounded-md bg-muted/40">
                <p class="text-xs text-muted-foreground m-0">
                  在途
                </p>
                <AmountDisplay :value="data.receipts.inFlightAmount" :currency="currencyCode" :currencies="currencies" class="!text-sm !font-semibold" />
              </div>
            </div>
            <div class="border border-border rounded-md max-h-52 overflow-y-auto divide-border divide-y">
              <div
                v-for="payment in paymentSplit.valid"
                :key="payment.id"
                class="p-2.5 flex gap-2 items-center justify-between"
              >
                <div class="min-w-0">
                  <p class="text-sm m-0 truncate">
                    {{ describePaymentType(payment.paymentType) }}
                    <span class="text-xs text-muted-foreground">· {{ describePaymentOrigin(payment.origin) }}</span>
                  </p>
                  <p class="text-xs text-muted-foreground m-0">
                    <DateTimeDisplay :value="payment.receivedAt" />
                  </p>
                </div>
                <AmountDisplay :value="payment.amount" :currency="currencyCode" :currencies="currencies" class="!text-sm" />
              </div>
              <p v-if="paymentSplit.valid.length === 0" class="text-sm text-muted-foreground m-0 p-3">
                暂无有效收款。
              </p>
            </div>
            <p v-if="paymentSplit.voided.length > 0" class="text-xs text-muted-foreground m-0">
              另有 {{ paymentSplit.voided.length }} 笔已作废收款，不计入已收。
            </p>
            <p v-if="data.receipts.inFlightCount > 0" class="text-xs text-muted-foreground m-0">
              在途表外收款 {{ data.receipts.inFlightCount }} 笔（待发群 {{ data.receipts.inFlightStatusCounts.PENDING_REVIEW }} / 待确认 {{ data.receipts.inFlightStatusCounts.PENDING_CONFIRM }} / 待入账 {{ data.receipts.inFlightStatusCounts.PENDING_POSTING }}），不计入已收，也不抵扣待收。
            </p>
          </section>
        </div>

        <section v-if="data.purchases" class="p-4 border border-border rounded-lg space-y-3">
          <div class="flex flex-wrap gap-2 items-baseline justify-between">
            <h3 class="text-sm font-medium m-0">
              采购情况
            </h3>
            <p class="text-xs text-muted-foreground m-0">
              采购成本按货件当前归属归集；付款为所属采购单整单口径。
            </p>
          </div>
          <div class="gap-2 grid sm:grid-cols-2">
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                本单货件采购成本（CNY）
              </p>
              <AmountDisplay :value="data.purchases.totals.ownedCostAmount" currency="CNY" :currencies="currencies" class="!text-lg !font-semibold" />
            </div>
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                所属采购单整单已付 / 未付（CNY）
              </p>
              <div class="flex gap-2 items-baseline">
                <AmountDisplay :value="data.purchases.totals.paidAmount" currency="CNY" :currencies="currencies" class="!text-sm" />
                <span class="text-muted-foreground">/</span>
                <AmountDisplay :value="data.purchases.totals.outstandingAmount" currency="CNY" :currencies="currencies" class="!text-sm" />
              </div>
            </div>
          </div>

          <FaAlert
            v-if="data.purchases.costIncompleteShipmentCount > 0"
            variant="default"
            icon="i-lucide:triangle-alert"
            :description="`${data.purchases.costIncompleteShipmentCount} 件货件缺少采购行分配，采购成本可能低估。`"
          />

          <div class="border border-border rounded-md divide-border divide-y">
            <div
              v-for="purchase in data.purchases.orders"
              :key="purchase.id"
              class="p-3 space-y-1"
            >
              <div class="flex flex-wrap gap-2 items-center justify-between">
                <span class="text-sm font-mono">{{ purchase.orderNo }}</span>
                <div class="flex flex-wrap gap-1">
                  <FaTag variant="outline" class="!text-[10px]">
                    {{ describePurchaseType(purchase.purchaseType) }}
                  </FaTag>
                  <FaTag variant="outline" class="!text-[10px]">
                    {{ describePurchaseStatus(purchase.orderStatus) }}
                  </FaTag>
                  <FaTag variant="outline" class="!text-[10px]">
                    {{ describePurchasePaymentStatus(purchase.paymentStatus) }}
                  </FaTag>
                </div>
              </div>
              <div class="text-sm flex flex-wrap gap-x-4 gap-y-1 items-baseline justify-between">
                <span class="text-muted-foreground">本单货件 {{ purchase.ownedShipmentCount }} 票</span>
                <AmountDisplay :value="purchase.ownedCostAmount" currency="CNY" :currencies="currencies" class="!text-sm" />
              </div>
              <p class="text-xs text-muted-foreground m-0">
                整单总额 {{ purchase.purchaseTotalAmount }} · 整单已付 {{ purchase.paidAmount }} · 整单未付 {{ purchase.outstandingAmount }}（CNY）
              </p>
            </div>
            <p v-if="data.purchases.orders.length === 0" class="text-sm text-muted-foreground m-0 p-3">
              本单没有当前归属的有效货件。
            </p>
          </div>

          <details v-if="data.purchases.shipments.length > 0" class="border border-border rounded-md">
            <summary class="text-sm p-2.5 cursor-pointer select-none">
              货件成本明细（{{ data.purchases.shipments.length }} 票）
            </summary>
            <div class="border-t border-border divide-border divide-y">
              <div
                v-for="shipment in data.purchases.shipments"
                :key="shipment.id"
                class="text-sm p-2.5 flex gap-2 items-center justify-between"
              >
                <span class="min-w-0 truncate">
                  {{ shipment.shipmentNo ?? '未编号' }}
                  <span class="text-xs text-muted-foreground">· {{ shipment.purchaseOrderNo }}</span>
                </span>
                <AmountDisplay :value="shipment.costAmount" currency="CNY" :currencies="currencies" class="!text-sm" />
              </div>
            </div>
          </details>

          <div class="space-y-2">
            <div class="flex flex-wrap gap-2 items-baseline justify-between">
              <h4 class="text-sm font-medium m-0">
                包装费
              </h4>
              <p class="text-xs text-muted-foreground m-0">
                合计 {{ data.purchases.packagingTotals.amount }} CNY · 待付 {{ data.purchases.packagingTotals.pendingAmount }} CNY
              </p>
            </div>
            <div class="border border-border rounded-md divide-border divide-y">
              <div
                v-for="cost in data.purchases.packagingCosts"
                :key="cost.id"
                class="text-sm p-2.5 flex gap-2 items-center justify-between"
              >
                <span class="min-w-0 truncate">
                  {{ cost.shipmentNo ?? '未编号' }} · {{ cost.packagingTypeName }}
                </span>
                <span class="flex shrink-0 gap-2 items-center">
                  <FaTag
                    variant="outline"
                    class="!text-[10px]"
                    :class="cost.status === 'PENDING_PAYMENT' ? 'border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300' : ''"
                  >
                    {{ describePackagingStatus(cost.status) }}
                  </FaTag>
                  <AmountDisplay :value="cost.amount" currency="CNY" :currencies="currencies" class="!text-sm" />
                </span>
              </div>
              <p v-if="data.purchases.packagingCosts.length === 0" class="text-sm text-muted-foreground m-0 p-2.5">
                没有包装费记录。
              </p>
            </div>
          </div>
        </section>

        <section class="p-4 border border-border rounded-lg space-y-3">
          <div class="flex flex-wrap gap-2 items-baseline justify-between">
            <h3 class="text-sm font-medium m-0">
              结算情况
            </h3>
            <p class="text-xs text-muted-foreground m-0">
              海运账单结算记录；结算金额是顺联航结回的净现金，不是费用。
            </p>
          </div>
          <div class="gap-2 grid sm:grid-cols-2 xl:grid-cols-4">
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                代收货款（TWD）
              </p>
              <AmountDisplay :value="data.settlements.totals.codAmountTwd" currency="TWD" :currencies="currencies" class="!text-sm !font-semibold" />
            </div>
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                NTD 杂费（TWD）
              </p>
              <AmountDisplay :value="data.settlements.totals.ntdSurchargeAmountTwd" currency="TWD" :currencies="currencies" class="!text-sm !font-semibold" />
            </div>
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                应付（CNY）
              </p>
              <AmountDisplay :value="data.settlements.totals.payableAmountCny" currency="CNY" :currencies="currencies" class="!text-sm !font-semibold" />
            </div>
            <div class="p-3 rounded-md bg-muted/40">
              <p class="text-xs text-muted-foreground m-0">
                结算金额（CNY）
              </p>
              <AmountDisplay :value="data.settlements.totals.settlementAmountCny" currency="CNY" :currencies="currencies" class="!text-sm !font-semibold" />
            </div>
          </div>
          <p class="text-xs text-muted-foreground m-0">
            金流费按销售单只计提一次：{{ data.settlements.paymentFeeOnceCny }} CNY。
          </p>

          <div class="border border-border rounded-md divide-border divide-y">
            <div
              v-for="settlement in settlementSplit.active"
              :key="settlement.id"
              class="p-3 space-y-1"
            >
              <div class="flex flex-wrap gap-2 items-center justify-between">
                <span class="text-sm font-mono">{{ settlement.slhBillNo }}</span>
                <span class="text-xs text-muted-foreground">
                  <DateTimeDisplay :value="settlement.createdAt" />
                </span>
              </div>
              <p class="text-xs text-muted-foreground m-0">
                柜次 {{ settlement.containerBatchNo }}
                · 货件 {{ settlement.shipmentNo ?? '未编号' }}
                · 采购单 {{ settlement.purchaseOrderNo }}
              </p>
              <div class="text-sm gap-x-4 gap-y-1 grid sm:grid-cols-2 xl:grid-cols-4">
                <span class="flex gap-2 items-baseline justify-between">
                  <span class="text-muted-foreground">代收</span>
                  <AmountDisplay :value="settlement.codAmountTwd" currency="TWD" :currencies="currencies" :show-code="false" class="!text-sm" />
                </span>
                <span class="flex gap-2 items-baseline justify-between">
                  <span class="text-muted-foreground">杂费</span>
                  <AmountDisplay :value="settlement.ntdSurchargeAmountTwd" currency="TWD" :currencies="currencies" :show-code="false" class="!text-sm" />
                </span>
                <span class="flex gap-2 items-baseline justify-between">
                  <span class="text-muted-foreground">应付</span>
                  <AmountDisplay :value="settlement.payableAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
                </span>
                <span class="flex gap-2 items-baseline justify-between">
                  <span class="text-muted-foreground">结算金额</span>
                  <AmountDisplay :value="settlement.settlementAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
                </span>
              </div>
              <p class="text-xs text-muted-foreground m-0">
                汇率 1 CNY = {{ settlement.foreignUnitsPerCny }} TWD（{{ describeRateSource(settlement.rateSource) }}）
                <template v-if="settlement.salesAmount !== null">
                  · 整单销售额 {{ settlement.salesAmount }} {{ settlement.salesCurrency }}（整单快照，不参与合计）
                </template>
              </p>
            </div>
            <p v-if="settlementSplit.active.length === 0" class="text-sm text-muted-foreground m-0 p-3">
              没有有效结算记录。
            </p>
          </div>

          <details v-if="settlementSplit.superseded.length > 0" class="border border-border rounded-md">
            <summary class="text-sm p-2.5 cursor-pointer select-none">
              历史结算记录（{{ settlementSplit.superseded.length }} 条，已被取代）
            </summary>
            <div class="border-t border-border divide-border divide-y">
              <div
                v-for="settlement in settlementSplit.superseded"
                :key="settlement.id"
                class="text-sm p-2.5 space-y-1"
              >
                <div class="flex flex-wrap gap-2 items-center justify-between">
                  <span class="font-mono">{{ settlement.slhBillNo }}</span>
                  <AmountDisplay :value="settlement.settlementAmountCny" currency="CNY" :currencies="currencies" class="!text-sm" />
                </div>
                <p class="text-xs text-muted-foreground m-0">
                  柜次 {{ settlement.containerBatchNo }} · 货件 {{ settlement.shipmentNo ?? '未编号' }} ·
                  汇率 {{ settlement.foreignUnitsPerCny }}（{{ describeRateSource(settlement.rateSource) }}）·
                  <DateTimeDisplay :value="settlement.createdAt" />
                </p>
              </div>
            </div>
          </details>
        </section>

        <section
          v-if="data.closeout"
          class="p-4 border rounded-lg space-y-3"
          :class="data.closeout.convertible ? 'border-primary/30 bg-primary/5' : 'border-border bg-muted/20'"
        >
          <h3 class="text-sm font-medium m-0">
            核算汇总
          </h3>
          <template v-if="data.closeout.convertible">
            <p class="text-xs text-muted-foreground m-0">
              折算汇率 1 CNY = {{ data.closeout.rate }} TWD（{{ rateSourceText }}）
              <template v-if="rateNoteText !== null">
                ；{{ rateNoteText }}
              </template>
            </p>
            <dl class="m-0 space-y-2">
              <div
                v-for="row in profitRows"
                :key="row.id"
                class="flex gap-3 items-baseline justify-between"
                :class="row.kind === 'total' ? 'pt-2 border-t border-border font-semibold' : ''"
              >
                <dt class="text-sm" :class="row.kind === 'cost' ? 'text-muted-foreground' : ''">
                  {{ row.kind === 'cost' ? `减 ${row.label}` : row.label }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay
                    :value="row.value"
                    currency="CNY"
                    :currencies="currencies"
                    :class="row.kind === 'total' ? '!text-base !font-semibold' : '!text-sm'"
                  />
                </dd>
              </div>
            </dl>
            <FaAlert
              v-if="data.closeout.purchaseCostIncomplete"
              variant="default"
              icon="i-lucide:triangle-alert"
              description="存在缺少采购行分配的货件，采购成本与毛利可能低估。"
            />
            <p class="text-xs text-muted-foreground m-0">
              收入按约定总额折算；结算金额不重复计入成本；金流费整单只计一次；采购成本按当前采购行实际单价。
            </p>
          </template>
          <p v-else class="text-sm text-muted-foreground m-0">
            {{ rateNoteText ?? '当前不具备折算条件，无法生成毛利汇总。' }}
          </p>
        </section>
      </template>
    </div>

    <template #footer>
      <FaButton type="button" variant="outline" @click="close">
        关闭
      </FaButton>
    </template>
  </QsGenericModal>
</template>
