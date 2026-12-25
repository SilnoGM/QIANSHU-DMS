<script setup lang="ts">
import type { SalesOrderCloseoutDto } from '@/api/generated/types.gen'
import type { CurrencyDescriptor } from '@/components/base/currency'

import salesOrdersApi from '@/api/modules/sales-orders'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import {
  buildCloseoutCostRows,
  buildNtdAttributionHint,
  buildSettlementAmountAttributionHint,
  buildSettlementAmountRows,
  buildSurchargeCnyHint,
  describeCloseoutInvoiceStatus,
  describePackagingStatus,
  describePaymentOrigin,
  describePaymentType,
  describePurchasePaymentStatus,
  describePurchaseType,
  describeRateNote,
  describeRateSource,
  resolveCloseoutAmountTone,
  resolveCloseoutDifference,
  splitCloseoutPayments,
  splitCloseoutSettlements,
  sumCloseoutCostCny,
} from './sales-order-closeout.logic'
import { getSalesOrderApiFailure, isSalesOrderAbortError } from './sales-order-create.logic'
import SalesOrderFundChangeTab from './sales-order-fund-change-tab.vue'

defineOptions({ name: 'SalesOrderCloseoutModal' })

const props = defineProps<{
  currencies: readonly CurrencyDescriptor[]
  modelValue: boolean
  /** 结单核算弹窗只需要最小订单标识：销售单列表与利润报表行都可直接复用。 */
  order: {
    readonly id: string
    readonly orderNo: string
    readonly customerName: string
    readonly currencyCode: string
  } | null
}>()

const emit = defineEmits<{ 'update:modelValue': [value: boolean] }>()

type CloseoutTab = 'sales' | 'purchases' | 'receipts' | 'settlements' | 'invoices' | 'funds'

const account = useAppAccountStore()
const data = shallowRef<SalesOrderCloseoutDto | null>(null)
const loading = ref(false)
const loadError = ref('')
const activeTab = ref<string | number>('sales')
const modalBody = useTemplateRef<HTMLElement>('modalBody')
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
const costRows = computed(() => data.value?.closeout === undefined
  ? []
  : buildCloseoutCostRows(data.value.closeout))
const costTotalCny = computed(() => data.value?.closeout === undefined
  ? '0.00'
  : sumCloseoutCostCny(data.value.closeout))
const grossTone = computed(() => data.value?.closeout === undefined || !data.value.closeout.convertible
  ? 'neutral'
  : resolveCloseoutAmountTone(data.value.closeout.grossProfitCny))
const rateNoteText = computed(() => describeRateNote(data.value?.closeout?.rateNote))
const rateSourceText = computed(() => describeRateSource(data.value?.closeout?.rateSource))
const ntdAttributionHint = computed(() => buildNtdAttributionHint(data.value?.settlements.attribution))
const settlementAttributionHint = computed(() => buildSettlementAmountAttributionHint(data.value?.settlements.attribution))
const surchargeCnyHint = computed(() => data.value?.closeout === undefined
  ? null
  : buildSurchargeCnyHint(data.value.settlements.attribution, data.value.closeout))

/** 销售页签只放金额结构；已收/待收归到收款页签，避免两处重复。 */
const salesRows = computed(() => {
  const sales = data.value?.sales
  if (sales === undefined) {
    return []
  }
  return [
    { id: 'lineSubtotal', label: '明细小计', value: sales.lineSubtotalAmount, emphasis: false },
    { id: 'standardSubtotal', label: '标准价小计', value: sales.standardSubtotalAmount, emphasis: false },
    { id: 'agreedTotal', label: '约定总额', value: sales.agreedTotalAmount, emphasis: true },
    { id: 'depositDue', label: '定金', value: sales.depositDueAmount, emphasis: false },
    { id: 'balanceDue', label: '尾款', value: sales.balanceDueAmount, emphasis: false },
  ]
})

const tabItems = computed(() => {
  const items: { label: string, value: CloseoutTab }[] = [
    { label: '销售情况', value: 'sales' },
    { label: '收款情况', value: 'receipts' },
    { label: '结算情况', value: 'settlements' },
  ]
  if (data.value?.invoices !== undefined) {
    items.push({ label: '开发票成本', value: 'invoices' })
  }
  items.push({ label: '资金账户变更', value: 'funds' })
  if (data.value?.purchases !== undefined) {
    items.splice(1, 0, { label: '采购情况', value: 'purchases' })
  }
  return items
})

function reset(): void {
  controller?.abort()
  controller = null
  data.value = null
  loading.value = false
  loadError.value = ''
  activeTab.value = 'sales'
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

/**
 * 页签切换后把弹窗正文滚回顶部：汇总卡在上方，如果沿用上一个页签的滚动位置，
 * 新页签会从中间开始显示，容易被误认为内容缺失。
 */
function resetBodyScroll(): void {
  let element = modalBody.value?.parentElement ?? null
  while (element !== null) {
    const { overflowY } = getComputedStyle(element)
    if ((overflowY === 'auto' || overflowY === 'scroll') && element.scrollHeight > element.clientHeight) {
      element.scrollTo({ top: 0 })
      return
    }
    element = element.parentElement
  }
}

watch(activeTab, resetBodyScroll, { flush: 'post' })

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

    <div ref="modalBody" class="space-y-6">
      <FaAlert v-if="loadError" variant="destructive" :description="loadError" />

      <div v-if="loading" class="space-y-4">
        <div class="space-y-4" aria-hidden="true">
          <div class="rounded-2xl bg-muted h-36 motion-safe:animate-pulse motion-reduce:animate-none" />
          <div class="rounded-lg bg-muted h-10 motion-safe:animate-pulse motion-reduce:animate-none" />
          <div class="rounded-xl bg-muted h-72 motion-safe:animate-pulse motion-reduce:animate-none" />
        </div>
        <span class="sr-only" role="status">正在汇总销售、采购、收款与结算</span>
      </div>

      <template v-else-if="data">
        <section
          class="border rounded-2xl overflow-hidden"
          :class="data.closeout === undefined ? 'border-border' : 'border-primary/30'"
        >
          <div class="px-4 py-4 border-b border-border/60 bg-muted/20 sm:px-6">
            <div class="gap-x-6 gap-y-4 grid grid-cols-2 sm:grid-cols-4">
              <div class="min-w-0 space-y-1">
                <p class="qs-type-compact-label">
                  订单
                </p>
                <p class="qs-type-data-emphasis truncate">
                  {{ data.order.orderNo }}
                </p>
              </div>
              <div class="min-w-0 space-y-1">
                <p class="qs-type-compact-label">
                  客户
                </p>
                <p class="qs-type-body-medium truncate">
                  {{ data.order.customerName }}
                </p>
              </div>
              <div class="min-w-0 space-y-1">
                <p class="qs-type-compact-label">
                  出单 / 完成
                </p>
                <p class="qs-type-description flex flex-wrap gap-x-1 items-baseline">
                  <span>{{ data.order.orderDate }}</span>
                  <span class="text-border">·</span>
                  <DateTimeDisplay :value="data.order.completedAt" class="!text-muted-foreground" />
                </p>
              </div>
              <div class="min-w-0 space-y-1">
                <p class="qs-type-compact-label">
                  状态
                </p>
                <p class="flex gap-2 items-center">
                  <FaTag variant="outline" class="qs-type-status-tag !text-[11px]">
                    已完成
                  </FaTag>
                  <span class="qs-type-meta">{{ currencyCode }}</span>
                </p>
              </div>
            </div>
          </div>

          <div v-if="data.closeout" class="px-4 py-5 bg-primary/5 space-y-4 sm:px-6 sm:py-6">
            <div class="flex flex-wrap gap-4 items-start justify-between">
              <div class="min-w-0 space-y-1">
                <div class="flex gap-2 items-center">
                  <span class="rounded-full bg-primary h-3.5 w-1" aria-hidden="true" />
                  <p class="qs-type-compact-label">
                    毛利（CNY，参考）
                  </p>
                </div>
                <template v-if="data.closeout.convertible">
                  <div class="mt-1 flex flex-wrap items-baseline">
                    <AmountDisplay
                      :value="data.closeout.grossProfitCny"
                      currency="CNY"
                      :currencies="currencies"
                      :show-code="false"
                      class="!text-3xl !font-semibold"
                      :class="grossTone === 'positive' ? '!text-primary' : grossTone === 'negative' ? '!text-destructive' : ''"
                    />
                    <span
                      v-if="data.closeout.grossMarginPercent"
                      class="qs-type-body-medium whitespace-nowrap tabular-nums"
                      :class="grossTone === 'positive' ? 'text-primary' : grossTone === 'negative' ? 'text-destructive' : 'text-muted-foreground'"
                    >
                      （毛利率 {{ data.closeout.grossMarginPercent }}%）
                    </span>
                  </div>
                  <p class="qs-type-meta flex flex-wrap gap-x-1.5 items-baseline">
                    <span>收入</span>
                    <AmountDisplay :value="data.closeout.revenueCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                    <span class="text-border">−</span>
                    <span>成本</span>
                    <AmountDisplay :value="costTotalCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                  </p>
                </template>
                <template v-else>
                  <p class="qs-type-body-medium mt-1">
                    无法折算毛利
                  </p>
                  <p class="qs-type-meta">
                    {{ rateNoteText ?? '当前不具备折算条件' }}
                  </p>
                </template>
              </div>
              <div v-if="data.closeout.convertible" class="px-3.5 py-3 rounded-lg bg-card space-y-1 sm:text-right">
                <p class="qs-type-compact-label">
                  折算汇率
                </p>
                <p class="qs-type-data-emphasis">
                  1 CNY = {{ data.closeout.rate }} TWD
                </p>
                <p class="qs-type-meta">
                  {{ rateSourceText }}<template v-if="rateNoteText !== null">
                    · {{ rateNoteText }}
                  </template>
                </p>
              </div>
            </div>

            <div class="gap-2.5 grid grid-cols-2 sm:grid-cols-3 xl:grid-cols-6">
              <div
                v-for="row in costRows"
                :key="row.id"
                class="px-3.5 py-3 rounded-lg bg-card space-y-1"
              >
                <p class="qs-type-compact-label">
                  {{ row.label }}
                </p>
                <AmountDisplay :value="row.value" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                <p
                  v-if="row.id === 'surcharge' && surchargeCnyHint"
                  class="qs-type-meta leading-relaxed"
                  :class="surchargeCnyHint.tone === 'warning' ? 'text-amber-700 dark:text-amber-300' : 'text-muted-foreground'"
                >
                  <template v-for="(part, index) in surchargeCnyHint.parts" :key="index">
                    <span v-if="part.kind === 'text'">{{ part.text }}</span>
                    <AmountDisplay
                      v-else
                      :value="part.value"
                      :currency="part.currency"
                      :currencies="currencies"
                      :show-code="false"
                      class="!text-xs !font-normal"
                    />
                  </template>
                </p>
              </div>
            </div>

            <FaAlert
              v-if="data.closeout.purchaseCostIncomplete"
              variant="default"
              icon="i-lucide:triangle-alert"
              description="存在缺少采购行分配的货件，采购成本与毛利可能低估。"
            />
            <p class="qs-type-meta leading-relaxed">
              收入按约定总额÷结算汇率；结算金额是顺联航结回的净现金，不重复计入成本；金流费整单只计一次；采购成本按当前采购行实际单价；开发票成本只计入关联且已结算入账的发票。
            </p>
          </div>
          <p v-else class="qs-type-description px-4 py-5 sm:px-5">
            缺少采购读取权限，未生成核算汇总。
          </p>
        </section>

        <FaAlert
          v-if="difference.hasDifference"
          variant="destructive"
          title="收款与约定总额不一致"
          :description="`差额 ${difference.amount}（${Number(difference.amount) < 0 ? '超收' : '待收'}）。收入按约定总额核算，已收与差额单独展示，请核查收款作废或回冲记录。`"
        />

        <FaTabs
          v-model="activeTab"
          :list="tabItems"
          class="closeout-tabs"
          list-class="w-full rounded-none bg-background"
          content-class="pt-4 min-w-0"
        >
          <template #sales>
            <div class="space-y-3">
              <p class="qs-type-meta">
                订单币种 {{ currencyCode }}；金额按订单原币展示，收入按约定总额核算。
              </p>
              <dl class="border border-border rounded-xl bg-card divide-border divide-y">
                <div
                  v-for="row in salesRows"
                  :key="row.id"
                  class="px-4 py-3.5 flex gap-4 items-baseline justify-between"
                  :class="row.emphasis ? 'bg-primary/5' : ''"
                >
                  <dt :class="row.emphasis ? 'qs-type-body-medium' : 'qs-type-description'">
                    {{ row.label }}
                  </dt>
                  <dd>
                    <AmountDisplay
                      :value="row.value"
                      :currency="currencyCode"
                      :currencies="currencies"
                      :show-code="false"
                      :class="row.emphasis ? '!text-base !font-semibold' : '!text-sm'"
                    />
                  </dd>
                </div>
              </dl>
            </div>
          </template>

          <template #purchases>
            <div v-if="data.purchases" class="space-y-3">
              <div class="gap-3 grid sm:grid-cols-2">
                <div class="px-4 py-4 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    本单货件采购成本（CNY）
                  </p>
                  <AmountDisplay :value="data.purchases.totals.ownedCostAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xl !font-semibold" />
                </div>
                <div class="px-4 py-4 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    所属采购单整单已付 / 未付（CNY）
                  </p>
                  <p class="mt-1 flex gap-2 items-baseline">
                    <AmountDisplay :value="data.purchases.totals.paidAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base" />
                    <span class="text-border">/</span>
                    <AmountDisplay :value="data.purchases.totals.outstandingAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base" />
                  </p>
                </div>
              </div>

              <FaAlert
                v-if="data.purchases.costIncompleteShipmentCount > 0"
                variant="default"
                icon="i-lucide:triangle-alert"
                :description="`${data.purchases.costIncompleteShipmentCount} 件货件缺少采购行分配，采购成本可能低估。`"
              />

              <section class="space-y-4">
                <div class="flex flex-wrap gap-2 items-baseline justify-between">
                  <h4 class="qs-type-compact-title">
                    采购单（{{ data.purchases.orders.length }}）
                  </h4>
                  <p class="qs-type-meta">
                    本单成本按货件当前归属归集
                  </p>
                </div>
                <div class="border border-border rounded-xl bg-card divide-border divide-y">
                  <div
                    v-for="purchase in data.purchases.orders"
                    :key="purchase.id"
                    class="px-4 py-3.5 space-y-3"
                  >
                    <div class="flex flex-wrap gap-2 items-center justify-between">
                      <span class="qs-type-data-emphasis">{{ purchase.orderNo }}</span>
                      <span class="flex flex-wrap gap-1.5">
                        <FaTag variant="outline" class="!text-[10px]">
                          {{ describePurchaseType(purchase.purchaseType) }}
                        </FaTag>
                        <FaTag variant="outline" class="!text-[10px]">
                          {{ describePurchasePaymentStatus(purchase.paymentStatus) }}
                        </FaTag>
                      </span>
                    </div>
                    <div class="flex gap-4 items-baseline justify-between">
                      <span class="qs-type-meta">本单 {{ purchase.ownedShipmentCount }} 票</span>
                      <AmountDisplay :value="purchase.ownedCostAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm !font-semibold" />
                    </div>
                    <p class="qs-type-meta flex flex-wrap gap-x-1.5 gap-y-1 items-baseline">
                      <span>整单口径：总额</span>
                      <AmountDisplay :value="purchase.purchaseTotalAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                      <span class="text-border">·</span>
                      <span>已付</span>
                      <AmountDisplay :value="purchase.paidAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                      <span class="text-border">·</span>
                      <span>未付</span>
                      <AmountDisplay :value="purchase.outstandingAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                    </p>
                  </div>
                  <p v-if="data.purchases.orders.length === 0" class="qs-type-description px-4 py-5">
                    本单没有当前归属的有效货件。
                  </p>
                </div>
              </section>

              <details v-if="data.purchases.shipments.length > 0" class="border border-border rounded-xl bg-card">
                <summary class="qs-type-description px-4 py-3.5 cursor-pointer select-none">
                  货件成本明细（{{ data.purchases.shipments.length }} 票）
                </summary>
                <div class="border-t border-border divide-border divide-y">
                  <div
                    v-for="shipment in data.purchases.shipments"
                    :key="shipment.id"
                    class="px-4 py-3 flex gap-3 items-center justify-between"
                  >
                    <span class="qs-type-description min-w-0 truncate">
                      {{ shipment.shipmentNo ?? '未编号' }}
                      <span class="qs-type-meta">· {{ shipment.purchaseOrderNo }}</span>
                    </span>
                    <AmountDisplay :value="shipment.costAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
                  </div>
                </div>
              </details>

              <section class="space-y-4">
                <div class="flex flex-wrap gap-2 items-baseline justify-between">
                  <h4 class="qs-type-compact-title">
                    包装费
                  </h4>
                  <p class="qs-type-meta flex gap-x-2 items-baseline">
                    <span>合计</span>
                    <AmountDisplay :value="data.purchases.packagingTotals.amount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                    <span class="text-border">·</span>
                    <span>待付</span>
                    <AmountDisplay :value="data.purchases.packagingTotals.pendingAmount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
                  </p>
                </div>
                <div class="border border-border rounded-xl bg-card divide-border divide-y">
                  <div
                    v-for="cost in data.purchases.packagingCosts"
                    :key="cost.id"
                    class="px-4 py-3 flex gap-3 items-center justify-between"
                  >
                    <span class="qs-type-description min-w-0 truncate">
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
                      <AmountDisplay :value="cost.amount" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
                    </span>
                  </div>
                  <p v-if="data.purchases.packagingCosts.length === 0" class="qs-type-description px-4 py-5">
                    没有包装费记录。
                  </p>
                </div>
              </section>
            </div>
          </template>

          <template #receipts>
            <div class="space-y-3">
              <div class="gap-2.5 grid grid-cols-3">
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    已收
                  </p>
                  <AmountDisplay :value="data.receipts.receivedAmount" :currency="currencyCode" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    待收
                  </p>
                  <AmountDisplay :value="data.receipts.outstandingAmount" :currency="currencyCode" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    在途（{{ data.receipts.inFlightCount }} 笔）
                  </p>
                  <AmountDisplay :value="data.receipts.inFlightAmount" :currency="currencyCode" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
              </div>

              <p v-if="data.receipts.inFlightCount > 0" class="text-xs text-amber-700 leading-relaxed px-4 py-3 rounded-lg bg-amber-500/8 flex gap-2 items-start dark:text-amber-300">
                <FaIcon name="i-lucide:info" aria-hidden="true" class="mt-0.5 shrink-0 size-3.5" />
                <span>在途表外收款：待发群 {{ data.receipts.inFlightStatusCounts.PENDING_REVIEW }} / 待确认 {{ data.receipts.inFlightStatusCounts.PENDING_CONFIRM }} / 待入账 {{ data.receipts.inFlightStatusCounts.PENDING_POSTING }}；不计入已收，也不抵扣待收。</span>
              </p>

              <div class="border border-border rounded-xl bg-card divide-border divide-y">
                <div
                  v-for="payment in paymentSplit.valid"
                  :key="payment.id"
                  class="px-4 py-3.5 flex gap-3 items-center justify-between"
                >
                  <div class="min-w-0 space-y-1">
                    <p class="qs-type-body-medium truncate">
                      {{ describePaymentType(payment.paymentType) }}
                      <span class="qs-type-meta">· {{ describePaymentOrigin(payment.origin) }}</span>
                    </p>
                    <p class="qs-type-meta">
                      <DateTimeDisplay :value="payment.receivedAt" class="!text-xs !text-muted-foreground" />
                    </p>
                  </div>
                  <AmountDisplay :value="payment.amount" :currency="currencyCode" :currencies="currencies" :show-code="false" class="!text-sm !font-semibold" />
                </div>
                <p v-if="paymentSplit.valid.length === 0" class="qs-type-description px-4 py-5">
                  暂无有效收款。
                </p>
              </div>

              <p v-if="paymentSplit.voided.length > 0" class="qs-type-meta">
                另有 {{ paymentSplit.voided.length }} 笔已作废收款，不计入已收。
              </p>
            </div>
          </template>

          <template #settlements>
            <div class="space-y-3">
              <div class="gap-2.5 grid grid-cols-2 sm:grid-cols-4">
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    代收（TWD）
                  </p>
                  <AmountDisplay :value="data.settlements.totals.codAmountTwd" currency="TWD" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    NTD 杂费（TWD）
                  </p>
                  <AmountDisplay :value="data.settlements.totals.ntdSurchargeAmountTwd" currency="TWD" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                  <p
                    v-if="ntdAttributionHint"
                    class="qs-type-meta leading-relaxed"
                    :class="ntdAttributionHint.tone === 'warning' ? 'text-amber-700 dark:text-amber-300' : 'text-muted-foreground'"
                  >
                    <template v-for="(part, index) in ntdAttributionHint.parts" :key="index">
                      <span v-if="part.kind === 'text'">{{ part.text }}</span>
                      <AmountDisplay
                        v-else
                        :value="part.value"
                        :currency="part.currency"
                        :currencies="currencies"
                        :show-code="false"
                        class="!text-xs !font-normal"
                      />
                    </template>
                  </p>
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    应付（CNY）
                  </p>
                  <AmountDisplay :value="data.settlements.totals.payableAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    结算金额（CNY）
                  </p>
                  <AmountDisplay :value="data.settlements.totals.settlementAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                  <p
                    v-if="settlementAttributionHint"
                    class="qs-type-meta leading-relaxed"
                    :class="settlementAttributionHint.tone === 'warning' ? 'text-amber-700 dark:text-amber-300' : 'text-muted-foreground'"
                  >
                    <template v-for="(part, index) in settlementAttributionHint.parts" :key="index">
                      <span v-if="part.kind === 'text'">{{ part.text }}</span>
                      <AmountDisplay
                        v-else
                        :value="part.value"
                        :currency="part.currency"
                        :currencies="currencies"
                        :show-code="false"
                        class="!text-xs !font-normal"
                      />
                    </template>
                  </p>
                </div>
              </div>

              <div class="px-4 py-3.5 rounded-xl bg-muted/40 flex gap-3 items-baseline justify-between">
                <p class="qs-type-compact-label">
                  金流费（CNY，整单一次）
                </p>
                <AmountDisplay :value="data.settlements.paymentFeeOnceCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm !font-semibold" />
              </div>

              <p class="qs-type-meta leading-relaxed px-4 py-3 rounded-lg bg-muted/40">
                结算金额是顺联航结回的净现金，不重复计入成本；金流费整单只计一次，行内费用不可横向相加。
              </p>

              <section class="space-y-4">
                <h4 class="qs-type-compact-title">
                  有效结算记录（{{ settlementSplit.active.length }}）
                </h4>
                <div class="border border-border rounded-xl bg-card divide-border divide-y">
                  <div
                    v-for="settlement in settlementSplit.active"
                    :key="settlement.id"
                    class="px-4 py-4 space-y-3"
                  >
                    <div class="flex flex-wrap gap-2 items-center justify-between">
                      <span class="qs-type-data-emphasis">{{ settlement.slhBillNo }}</span>
                      <span class="qs-type-meta">
                        <DateTimeDisplay :value="settlement.createdAt" class="!text-xs !text-muted-foreground" />
                      </span>
                    </div>
                    <p class="qs-type-meta">
                      柜次 {{ settlement.containerBatchNo }}
                      · 货件 {{ settlement.shipmentNo ?? '未编号' }}
                      · 采购单 {{ settlement.purchaseOrderNo }}
                    </p>
                    <div class="gap-2 grid grid-cols-2 sm:grid-cols-4">
                      <div
                        v-for="amount in buildSettlementAmountRows(settlement)"
                        :key="amount.id"
                        class="px-3 py-2.5 rounded-lg bg-muted/40 space-y-1"
                      >
                        <p class="qs-type-compact-label">
                          {{ amount.label }}（{{ amount.currencyCode }}）
                        </p>
                        <AmountDisplay :value="amount.value" :currency="amount.currencyCode" :currencies="currencies" :show-code="false" class="!text-sm" />
                      </div>
                    </div>
                    <p class="qs-type-meta">
                      汇率 1 CNY = {{ settlement.foreignUnitsPerCny }} TWD（{{ describeRateSource(settlement.rateSource) }}）
                    </p>
                  </div>
                  <p v-if="settlementSplit.active.length === 0" class="qs-type-description px-4 py-5">
                    没有有效结算记录。
                  </p>
                </div>
              </section>

              <details v-if="settlementSplit.superseded.length > 0" class="border border-border rounded-xl bg-card">
                <summary class="qs-type-description px-4 py-3.5 cursor-pointer select-none">
                  历史结算记录（{{ settlementSplit.superseded.length }} 条，已被取代）
                </summary>
                <div class="border-t border-border divide-border divide-y">
                  <div
                    v-for="settlement in settlementSplit.superseded"
                    :key="settlement.id"
                    class="px-4 py-3.5 space-y-1.5"
                  >
                    <div class="flex flex-wrap gap-2 items-center justify-between">
                      <span class="qs-type-data-emphasis">{{ settlement.slhBillNo }}</span>
                      <AmountDisplay :value="settlement.settlementAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
                    </div>
                    <p class="qs-type-meta">
                      柜次 {{ settlement.containerBatchNo }} · 货件 {{ settlement.shipmentNo ?? '未编号' }} ·
                      汇率 {{ settlement.foreignUnitsPerCny }}（{{ describeRateSource(settlement.rateSource) }}）·
                      <DateTimeDisplay :value="settlement.createdAt" class="!text-xs !text-muted-foreground" />
                    </p>
                  </div>
                </div>
              </details>
            </div>
          </template>

          <template #invoices>
            <div v-if="data.invoices" class="space-y-4">
              <div class="gap-2.5 grid grid-cols-1 sm:grid-cols-3">
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    开发票成本（CNY，已结算）
                  </p>
                  <AmountDisplay :value="data.invoices.totals.invoiceCostCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-base !font-semibold" />
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    关联发票
                  </p>
                  <p class="qs-type-data-emphasis">
                    {{ data.invoices.totals.linkedCount }} 张
                  </p>
                  <p class="qs-type-meta">
                    已结算 {{ data.invoices.totals.settledCount }} · 未结算 {{ data.invoices.totals.unsettledCount }} · 已取消 {{ data.invoices.totals.cancelledCount }}
                  </p>
                </div>
                <div class="px-3.5 py-3.5 rounded-xl bg-muted/40 space-y-1">
                  <p class="qs-type-compact-label">
                    计入规则
                  </p>
                  <p class="qs-type-meta leading-relaxed">
                    只累计关联且已结算入账发票的入账成本；不校验发票金额与订单金额。
                  </p>
                </div>
              </div>

              <div class="border border-border rounded-xl bg-card divide-border divide-y">
                <div
                  v-for="invoice in data.invoices.items"
                  :key="invoice.id"
                  class="px-4 py-3.5 flex flex-wrap gap-3 items-center justify-between"
                >
                  <div class="min-w-0 space-y-1">
                    <div class="flex flex-wrap gap-2 items-center">
                      <span class="qs-type-data-emphasis break-all">{{ invoice.invoiceNo }}</span>
                      <FaTag variant="outline" class="!text-[10px]">
                        {{ describeCloseoutInvoiceStatus(invoice.status) }}
                      </FaTag>
                    </div>
                    <p class="qs-type-meta">
                      提交 <QsPersonDisplay :display-name="invoice.creatorName" size="sm" /> ·
                      <DateTimeDisplay :value="invoice.submittedAt" class="!text-xs !text-muted-foreground" />
                      <template v-if="invoice.settledAt !== null">
                        · 结算 <DateTimeDisplay :value="invoice.settledAt" class="!text-xs !text-muted-foreground" />
                      </template>
                    </p>
                  </div>
                  <div class="text-right space-y-1">
                    <p class="qs-type-meta">
                      票面总计
                      <AmountDisplay :value="invoice.totalAmount" currency="TWD" :currencies="currencies" :minor-unit="0" :show-code="false" class="!text-xs" />
                    </p>
                    <p v-if="invoice.settleAmountCny !== null" class="qs-type-body-medium">
                      入账成本
                      <AmountDisplay :value="invoice.settleAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm !font-semibold" />
                    </p>
                    <p v-else class="qs-type-meta">
                      未结算，不计入成本
                    </p>
                  </div>
                </div>
                <p v-if="data.invoices.items.length === 0" class="qs-type-description px-4 py-5">
                  本单尚未关联开票申请单。
                </p>
              </div>
            </div>
          </template>

          <template #funds>
            <SalesOrderFundChangeTab
              :active="activeTab === 'funds'"
              :currencies="currencies"
              :issuer-display-name="data.order.issuer.displayName"
              :order-id="data.order.id"
            />
          </template>
        </FaTabs>
      </template>
    </div>

    <template #footer>
      <FaButton type="button" variant="outline" @click="close">
        关闭
      </FaButton>
    </template>
  </QsGenericModal>
</template>

<style scoped>
.closeout-tabs :deep([data-slot="tabs-list"]) {
  gap: 1.5rem;
  justify-content: flex-start;
  padding: 0;
  border-bottom: 1px solid oklch(var(--border));
}

.closeout-tabs :deep([data-slot="tabs-trigger"]) {
  flex: none;
  width: auto;
  height: 100%;
  padding: 0 0.25rem;
  color: oklch(var(--muted-foreground));
  background: transparent;
  border: 0;
  border-bottom: 2px solid transparent;
  border-radius: 0;
  box-shadow: none;
}

.closeout-tabs :deep([data-slot="tabs-trigger"][data-state="active"]) {
  font-weight: var(--qs-type-weight-semibold, 600);
  color: oklch(var(--primary));
  border-bottom-color: oklch(var(--primary));
}
</style>
