<script setup lang="ts">
import type { InvoiceFormLine } from '../invoice-form.logic'
import type { InvoiceSalesOrderSelection } from '../invoice-sales-order.logic'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { onBeforeRouteLeave, useRoute, useRouter } from 'vue-router'
import exchangeRatesApi from '@/api/modules/exchange-rates'
import invoiceRequestsApi from '@/api/modules/invoice-requests'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import MoneyInput from '@/components/base/MoneyInput/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { formatExchangeRate } from '@/utils/exchange-rate'
import { canVerifyBuyer, isBuyerVerificationRequired } from '../invoice-buyer-verification.logic'
import { buildCompanyLookupUrl } from '../invoice-company-lookup.logic'

import { calculateEstimatedCostCny, INVOICE_MAILING_FEE_CNY, INVOICE_SERVICE_FEE_RATE } from '../invoice-cost.logic'
import { resolveDuplicateFieldErrors, resolveInvoiceFailureKey } from '../invoice-failure.logic'
import { buildInvoiceSubmitPayload, calculateInvoiceTotals, emptyInvoiceFormLine, INVOICE_QUANTITY_MAX, INVOICE_REQUEST_LINE_LIMIT, parsePositiveInteger, stepQuantityValue } from '../invoice-form.logic'
import InvoiceSalesOrderSelectorModal from '../invoice-sales-order-selector-modal.vue'
import { parseDuplicateSuspects } from '../invoice-status.logic'

/**
 * 开票申请表单：新建与「重新填写」共用本页。
 *
 * 金额只由系统算（数量 × 单价），汇总走 AmountDisplay（台币）；提交前二次确认；
 * 离开确认覆盖四类出口：路由离开、路由参数变化、刷新/关标签、提交进行中。
 * 校验是手工的：buildInvoiceSubmitPayload 返回第一个不合格字段，页面按下标红该字段。
 */
const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const account = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()

const editingId = computed(() => (typeof route.query.id === 'string' ? route.query.id : null))
const editingVersion = ref<number | null>(null)
const buyerName = ref('')
const buyerTaxId = ref('')
const invoiceRemark = ref('')
const internalRemark = ref('')
const recipientName = ref('')
const recipientPhone = ref('')
const recipientAddress = ref('')
const lines = ref<InvoiceFormLine[]>([emptyInvoiceFormLine()])
const salesOrderId = ref<string | null>(null)
const salesOrder = ref<InvoiceSalesOrderSelection | null>(null)
const salesOrderSelectorOpen = ref(false)
const salesOrderOwnerUserId = computed(() => account.userId || null)
/** 票面含税总计：null 表示按明细自动计算；手填后不再被明细覆盖。 */
const totalAmount = ref<string | null>(null)
const totalDirty = ref(false)
/** 开票主体核验：只有走完弹窗里的两步才会置为 true。 */
const buyerVerified = ref(false)
const verifyOpen = ref(false)
const verifyLinkOpened = ref(false)
const buyerVerifiable = computed(() => canVerifyBuyer(buyerName.value, buyerTaxId.value))
const verificationRequired = computed(() => isBuyerVerificationRequired(buyerTaxId.value))
const loadError = ref<string | null>(null)
const loadFailed = ref(false)
const submitting = ref(false)
const submitError = ref<string | null>(null)
const fieldError = ref<string | null>(null)
const returnedReason = ref<string | null>(null)
const confirmOpen = ref(false)
const duplicateOpen = ref(false)
const discardOpen = ref(false)
const duplicateSuspects = ref<ReturnType<typeof parseDuplicateSuspects>>([])
const dirty = ref(false)

const totals = computed(() => calculateInvoiceTotals(lines.value, totalDirty.value ? (totalAmount.value ?? '') : ''))
/** 未手工改过总计时跟随明细自动填充；手填后交给容差校验，不再覆盖用户输入。 */
watch(() => totals.value.computedTotalAmount, (value) => {
  if (!totalDirty.value && value !== null) {
    totalAmount.value = String(value)
  }
})
function onTotalInput(): void {
  totalDirty.value = true
  markDirty()
}
const canAddLine = computed(() => lines.value.length < INVOICE_REQUEST_LINE_LIMIT)
const invoiceCurrency = 'TWD'
const amountCurrency = ref<string | null>(invoiceCurrency)
/** 票面金额是整数元：只在本页把 TWD 的小数位压到 0，不回写全局货币目录。 */
const invoiceCurrencies = computed(() => currencyCatalog.currencies.value.map(entry => (
  entry.code === invoiceCurrency ? { ...entry, minorUnit: 0 as const } : entry
)))
const serviceFeePercent = Math.round(INVOICE_SERVICE_FEE_RATE * 100)

/** 预估成本用的当前台币汇率（1 人民币兑多少台币）；加载失败或缺失时为 null。 */
const costRate = ref<string | null>(null)
const costRateState = ref<'loading' | 'ready' | 'unavailable'>('loading')

const estimatedCostCny = computed(() => {
  if (costRate.value === null || totals.value.totalAmount === null) {
    return null
  }
  return calculateEstimatedCostCny(totals.value.totalAmount, Number(costRate.value))
})

const costHint = computed(() => {
  if (costRateState.value === 'loading') {
    return ''
  }
  return costRate.value === null ? t('invoiceRequest.cost.rateUnavailable') : t('invoiceRequest.cost.hint', { rate: formatExchangeRate(costRate.value) })
})

function markDirty(): void {
  dirty.value = true
  fieldError.value = null
}

/** 开关不做真实切换：打开先弹核验，关闭直接置回未核验。 */
function requestBuyerVerify(value: boolean | undefined): void {
  if (value) {
    verifyLinkOpened.value = false
    verifyOpen.value = true
    return
  }
  buyerVerified.value = false
  markDirty()
}

function openVerifyLink(): void {
  const taxId = buyerTaxId.value.trim()
  if (!isBuyerVerificationRequired(taxId)) {
    return
  }
  // 用临时 <a> 触发：不依赖 window.open 的返回值（带 noopener 时它恒为 null），
  // 因此无论新标签是否被浏览器拦截，都进入「核验无误」这一步；被拦截时用弹窗里的链接兜底。
  const link = document.createElement('a')
  link.href = buildCompanyLookupUrl(taxId)
  link.target = '_blank'
  link.rel = 'noopener noreferrer'
  link.click()
  verifyLinkOpened.value = true
}

function confirmBuyerVerified(): void {
  buyerVerified.value = true
  verifyOpen.value = false
  verifyLinkOpened.value = false
  fieldError.value = null
  markDirty()
}

/** 信息有误：关闭弹窗并清空抬头与统编，开关保持关闭，等用户重新填写后核验。 */
function refillBuyerInfo(): void {
  verifyOpen.value = false
  verifyLinkOpened.value = false
  buyerName.value = ''
  buyerTaxId.value = ''
  buyerVerified.value = false
  fieldError.value = null
  markDirty()
}

function onVerifyOpenChange(value: boolean): void {
  if (!value) {
    verifyLinkOpened.value = false
  }
}

// 抬头或统编一改，之前的核验就不再对应当前主体，必须重新核验。
watch([buyerName, buyerTaxId], () => {
  buyerVerified.value = false
})

function addLine(): void {
  if (!canAddLine.value) {
    return
  }
  lines.value = [...lines.value, emptyInvoiceFormLine()]
  markDirty()
}

function stepQuantity(index: number, delta: number): void {
  const line = lines.value[index]
  if (line === undefined) {
    return
  }
  const next = stepQuantityValue(line.quantity, delta)
  if (next === line.quantity) {
    return
  }
  lines.value = lines.value.map((entry, current) => (
    current === index ? { ...entry, quantity: next } : entry
  ))
  markDirty()
}

function removeLine(index: number): void {
  lines.value = lines.value.filter((_, current) => current !== index)
  markDirty()
}

function lineFieldError(index: number, field: 'productName' | 'quantity' | 'unitPrice'): boolean {
  return fieldError.value === `lines.${index}.${field}` || fieldError.value === 'lines'
}

function currentPayload(): ReturnType<typeof buildInvoiceSubmitPayload> {
  return buildInvoiceSubmitPayload({
    buyerName: buyerName.value,
    buyerTaxId: buyerTaxId.value,
    invoiceRemark: invoiceRemark.value,
    internalRemark: internalRemark.value,
    recipientName: recipientName.value,
    recipientPhone: recipientPhone.value,
    recipientAddress: recipientAddress.value,
    lines: lines.value,
    totalAmount: totalAmount.value ?? '',
    buyerVerified: buyerVerified.value,
    salesOrderId: salesOrderId.value,
  })
}

function chooseSalesOrder(selection: InvoiceSalesOrderSelection): void {
  salesOrderId.value = selection.id
  salesOrder.value = selection
  salesOrderSelectorOpen.value = false
  markDirty()
}

function clearSalesOrder(): void {
  if (salesOrderId.value === null && salesOrder.value === null) {
    return
  }
  salesOrderId.value = null
  salesOrder.value = null
  salesOrderSelectorOpen.value = false
  markDirty()
}

async function loadForRefill(id: string): Promise<void> {
  loadFailed.value = false
  try {
    const { data } = await invoiceRequestsApi.get(id, new AbortController().signal)
    editingVersion.value = data.version
    buyerName.value = data.buyerName
    buyerTaxId.value = data.buyerTaxId
    invoiceRemark.value = data.invoiceRemark ?? ''
    internalRemark.value = data.internalRemark ?? ''
    recipientName.value = data.recipientName
    recipientPhone.value = data.recipientPhone
    recipientAddress.value = data.recipientAddress
    lines.value = data.lines.map(line => ({ productName: line.productName, quantity: String(line.quantity), unitPrice: line.unitPrice }))
    const linkedSalesOrderId = data.salesOrderId ?? null
    salesOrderId.value = linkedSalesOrderId
    salesOrder.value = linkedSalesOrderId === null
      ? null
      : {
          id: linkedSalesOrderId,
          orderNo: data.salesOrderNo ?? '',
          customerName: data.salesOrderCustomerName ?? '',
          orderStatus: data.salesOrderStatus ?? '',
        }
    // 退回重填：票面总计必须回填并锁定，否则按 5% 重算会把舍入差改回去。
    totalAmount.value = data.totalAmount
    totalDirty.value = true
    returnedReason.value = data.history.filter(entry => entry.action === 'RETURN').at(-1)?.reason ?? null
    dirty.value = false
  }
  catch (error) {
    loadFailed.value = true
    loadError.value = t(resolveInvoiceFailureKey(error))
  }
}

/** 预估成本模块只读当前台币汇率；失败不阻塞表单，模块内提示「汇率暂不可用」。 */
async function loadCostRate(): Promise<void> {
  try {
    const response = await exchangeRatesApi.list(new AbortController().signal)
    const current = response.data.items.find(entry => entry.currency.code === 'TWD')?.currentRate
    costRate.value = current?.foreignUnitsPerCny ?? null
  }
  catch {
    costRate.value = null
  }
  costRateState.value = costRate.value === null ? 'unavailable' : 'ready'
}

onMounted(async () => {
  if (editingId.value !== null) {
    await loadForRefill(editingId.value)
  }
})

onMounted(() => {
  void loadCostRate()
})

function requestSubmit(): void {
  submitError.value = null
  const built = currentPayload()
  if ('invalidField' in built) {
    fieldError.value = built.invalidField
    return
  }
  fieldError.value = null
  confirmOpen.value = true
}

async function send(duplicateAcknowledged: boolean): Promise<void> {
  const built = currentPayload()
  if ('invalidField' in built) {
    fieldError.value = built.invalidField
    return
  }
  submitting.value = true
  submitError.value = null
  // 收尾动作必须发生在释放 submitting 之后：弹窗的程序化关闭与路由离开守卫都把
  // submitting 视为硬阻止，提前收尾会被拒绝——弹窗被回写为打开、导航被静默取消，
  // 单据已在服务端创建却看起来像没提交成功。
  let outcome: 'success' | 'duplicate' | 'failed' = 'failed'
  try {
    const signal = new AbortController().signal
    const payload = duplicateAcknowledged ? { ...built.payload, duplicateAcknowledged: true } : built.payload
    if (editingId.value === null) {
      // 提交是唯一带幂等键的动作：同一个键重放只会恢复同一张单。
      await invoiceRequestsApi.submit(payload, crypto.randomUUID(), signal)
    }
    else {
      if (editingVersion.value === null) {
        throw new Error('missing version')
      }
      await invoiceRequestsApi.resubmit(editingId.value, { ...payload, expectedVersion: editingVersion.value }, signal)
    }
    outcome = 'success'
  }
  catch (error) {
    const suspects = parseDuplicateSuspects(resolveDuplicateFieldErrors(error))
    if (suspects.length > 0) {
      // 四项比对命中：列出相似单再确认，确认后带 duplicateAcknowledged 重发。
      duplicateSuspects.value = suspects
      outcome = 'duplicate'
    }
    else {
      submitError.value = t(resolveInvoiceFailureKey(error))
    }
  }
  finally {
    submitting.value = false
  }

  if (outcome === 'success') {
    dirty.value = false
    confirmOpen.value = false
    duplicateOpen.value = false
    await router.push({ name: 'qsOperationsInvoicesRecords' })
  }
  else if (outcome === 'duplicate') {
    confirmOpen.value = false
    duplicateOpen.value = true
  }
}

// 离开确认：脏表单才拦；提交中硬阻止；确认放弃后 resolve(true) 放行。
let pendingNavigationResolver: ((value: boolean) => void) | null = null
function beforeUnload(event: BeforeUnloadEvent): void {
  if (!dirty.value || submitting.value) {
    return
  }
  event.preventDefault()
  event.returnValue = ''
}

onMounted(() => window.addEventListener('beforeunload', beforeUnload))
onBeforeUnmount(() => {
  window.removeEventListener('beforeunload', beforeUnload)
  pendingNavigationResolver?.(false)
})
onBeforeRouteLeave(() => {
  if (submitting.value) {
    return false
  }
  if (!dirty.value) {
    return true
  }
  return new Promise<boolean>((resolve) => {
    pendingNavigationResolver = resolve
    discardOpen.value = true
  })
})

function finishLeave(allowed: boolean): void {
  discardOpen.value = false
  const resolve = pendingNavigationResolver
  pendingNavigationResolver = null
  if (allowed) {
    dirty.value = false
  }
  resolve?.(allowed)
}

const pageTitle = computed(() => editingId.value === null ? t('invoiceRequest.create.title') : t('invoiceRequest.form.resubmit'))
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="pageTitle" :description="t('invoiceRequest.create.description')">
      <FaButton variant="outline" class="min-h-11 sm:min-h-9" @click="router.push({ name: 'qsOperationsInvoicesRecords' })">
        <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />{{ t('invoiceRequest.action.viewRecords') }}
      </FaButton>
    </FaPageHeader>

    <FaPageMain main-class="min-w-0 overflow-visible" class="min-w-0">
      <FaAlert v-if="returnedReason !== null" variant="destructive" icon="i-lucide:circle-alert" :title="t('invoiceRequest.form.returnedBanner')" class="mb-4">
        <template #description>
          <span>{{ t('invoiceRequest.detail.returnReason') }}：{{ returnedReason }}</span>
        </template>
      </FaAlert>
      <FaAlert v-if="loadFailed" variant="destructive" icon="i-lucide:circle-alert" :title="loadError ?? t('invoiceRequest.detail.loadFailed')" class="mb-4" />
      <FaAlert v-if="submitError !== null" variant="destructive" icon="i-lucide:circle-alert" :title="submitError" role="alert" class="mb-4" />

      <FaForm :disabled="submitting" class="min-w-0 space-y-6">
        <FaCard :title="t('invoiceRequest.form.buyerSection')" content-class="gap-4 grid grid-cols-1 md:grid-cols-12">
          <FaFormItem name="buyerName" :label="t('invoiceRequest.field.buyerName')" required :auto-bind="false" class="md:col-span-7">
            <FaInput
              v-model="buyerName"
              class="w-full"
              maxlength="200"
              :disabled="submitting"
              :aria-invalid="fieldError === 'buyerName'"
              @update:model-value="markDirty"
            />
            <p v-if="fieldError === 'buyerName'" role="alert" class="text-xs text-destructive m-0 mt-1">
              {{ t('invoiceRequest.error.validation') }}
            </p>
          </FaFormItem>
          <FaFormItem name="buyerTaxId" :label="t('invoiceRequest.field.buyerTaxId')" required :auto-bind="false" class="md:col-span-5">
            <FaInput
              v-model="buyerTaxId"
              class="w-full"
              inputmode="numeric"
              maxlength="8"
              input-class="font-mono! tabular-nums"
              :disabled="submitting"
              :aria-invalid="fieldError === 'buyerTaxId'"
              @update:model-value="markDirty"
            />
            <p v-if="fieldError === 'buyerTaxId'" role="alert" class="text-xs text-destructive m-0 mt-1">
              {{ t('invoiceRequest.error.taxIdFormat') }}
            </p>
          </FaFormItem>
          <FaFormItem
            name="buyerVerified"
            :label="t('invoiceRequest.form.buyerVerify')"
            :description="t('invoiceRequest.form.buyerVerifyHint')"
            :auto-bind="false"
            class="md:col-span-12"
          >
            <div class="flex gap-3 items-center">
              <FaSwitch
                :model-value="buyerVerified"
                :disabled="submitting || !buyerVerifiable"
                :aria-label="t('invoiceRequest.form.buyerVerify')"
                @update:model-value="requestBuyerVerify"
              />
              <span v-if="buyerVerified" class="text-xs text-primary">{{ t('invoiceRequest.form.buyerVerified') }}</span>
              <span v-else-if="!verificationRequired && buyerTaxId.trim() !== ''" class="text-xs text-muted-foreground">
                {{ t('invoiceRequest.form.buyerVerifySkipped') }}
              </span>
            </div>
            <p v-if="fieldError === 'buyerVerified'" role="alert" class="text-xs text-destructive m-0 mt-1">
              {{ t('invoiceRequest.error.buyerVerifyRequired') }}
            </p>
          </FaFormItem>
        </FaCard>

        <FaCard :title="t('invoiceRequest.form.salesOrderSection')" :description="t('invoiceRequest.form.salesOrderHint')" content-class="space-y-3">
          <div v-if="salesOrder !== null" class="p-4 border border-border rounded-xl bg-muted/30 flex flex-wrap gap-3 items-center justify-between">
            <div class="min-w-0 space-y-1">
              <p class="qs-type-body-medium m-0 break-all">
                {{ salesOrder.orderNo }}
              </p>
              <p class="qs-type-meta m-0 break-words">
                {{ salesOrder.customerName }}
                <template v-if="salesOrder.orderStatus !== ''">
                  · {{ t(`invoiceRequest.salesOrderStatus.${salesOrder.orderStatus}`) }}
                </template>
              </p>
            </div>
            <div class="flex flex-wrap gap-2 items-center">
              <FaButton type="button" variant="outline" class="min-h-11 sm:min-h-9" :disabled="submitting" @click="salesOrderSelectorOpen = true">
                {{ t('invoiceRequest.form.salesOrderChange') }}
              </FaButton>
              <FaButton type="button" variant="outline" class="min-h-11 sm:min-h-9" :disabled="submitting" @click="clearSalesOrder">
                {{ t('invoiceRequest.form.salesOrderClear') }}
              </FaButton>
            </div>
          </div>
          <div v-else class="p-4 border border-dashed border-border rounded-xl bg-muted/20 flex flex-wrap gap-3 items-center justify-between">
            <span class="qs-type-description">{{ t('invoiceRequest.form.salesOrderNone') }}</span>
            <FaButton type="button" variant="outline" class="min-h-11 sm:min-h-9" :disabled="submitting" @click="salesOrderSelectorOpen = true">
              <FaIcon name="i-lucide:link-2" aria-hidden="true" />{{ t('invoiceRequest.form.salesOrderSelect') }}
            </FaButton>
          </div>
        </FaCard>

        <FaCard :title="t('invoiceRequest.form.linesSection')" :description="t('invoiceRequest.form.lineLimit')" content-class="space-y-4">
          <div class="border border-border rounded-xl bg-background overflow-x-auto">
            <table class="text-sm min-w-[48rem] w-full border-collapse table-fixed">
              <caption class="sr-only">
                {{ t('invoiceRequest.form.linesSection') }}
              </caption>
              <thead class="bg-muted/45">
                <tr>
                  <th scope="col" class="font-medium p-3 text-left w-12">
                    #
                  </th>
                  <th scope="col" class="font-medium p-3 text-left">
                    {{ t('invoiceRequest.field.productName') }}
                  </th>
                  <th scope="col" class="font-medium p-3 text-right w-40">
                    {{ t('invoiceRequest.field.quantity') }}
                  </th>
                  <th scope="col" class="font-medium p-3 text-right w-52">
                    {{ t('invoiceRequest.form.unitPriceExTax') }}
                  </th>
                  <th scope="col" class="font-medium p-3 text-right w-36">
                    {{ t('invoiceRequest.field.amount') }}
                  </th>
                  <th scope="col" class="font-medium p-3 text-right w-16">
                    <span class="sr-only">{{ t('invoiceRequest.form.removeLine') }}</span>
                  </th>
                </tr>
              </thead>
              <tbody>
                <tr v-for="(line, index) in lines" :key="index" class="align-middle border-b border-border last:border-b-0">
                  <td class="qs-type-meta p-3">
                    {{ index + 1 }}
                  </td>
                  <td class="p-3">
                    <FaInput
                      v-model="line.productName"
                      class="w-full"
                      maxlength="200"
                      :placeholder="t('invoiceRequest.placeholder.productName')"
                      :disabled="submitting"
                      :aria-invalid="lineFieldError(index, 'productName')"
                      :aria-label="t('invoiceRequest.field.productName')"
                      @update:model-value="markDirty"
                    />
                  </td>
                  <td class="p-3">
                    <div class="flex gap-1 items-center">
                      <FaButton
                        type="button"
                        variant="outline"
                        size="icon"
                        class="shrink-0 min-h-11 min-w-11 sm:min-h-9 sm:min-w-9"
                        :disabled="submitting || (parsePositiveInteger(line.quantity) ?? 0) <= 1"
                        :aria-label="t('invoiceRequest.form.decreaseQuantity')"
                        @click="stepQuantity(index, -1)"
                      >
                        <FaIcon name="i-lucide:minus" aria-hidden="true" />
                      </FaButton>
                      <FaInput
                        v-model="line.quantity"
                        class="w-full"
                        inputmode="numeric"
                        maxlength="7"
                        input-class="text-center font-mono! tabular-nums"
                        :aria-label="t('invoiceRequest.field.quantity')"
                        :disabled="submitting"
                        :aria-invalid="lineFieldError(index, 'quantity')"
                        @update:model-value="markDirty"
                      />
                      <FaButton
                        type="button"
                        variant="outline"
                        size="icon"
                        class="shrink-0 min-h-11 min-w-11 sm:min-h-9 sm:min-w-9"
                        :disabled="submitting || (parsePositiveInteger(line.quantity) ?? 0) >= INVOICE_QUANTITY_MAX"
                        :aria-label="t('invoiceRequest.form.increaseQuantity')"
                        @click="stepQuantity(index, 1)"
                      >
                        <FaIcon name="i-lucide:plus" aria-hidden="true" />
                      </FaButton>
                    </div>
                  </td>
                  <td class="p-3">
                    <MoneyInput
                      v-model="line.unitPrice"
                      v-model:currency="amountCurrency"
                      :currencies="invoiceCurrencies"
                      :currency-selectable="false"
                      :clearable="false"
                      min="1"
                      :aria-label="t('invoiceRequest.field.unitPrice')"
                      :disabled="submitting"
                      :aria-invalid="lineFieldError(index, 'unitPrice')"
                      @update:model-value="markDirty"
                    />
                  </td>
                  <td class="p-3 text-right">
                    <AmountDisplay
                      :value="totals.lineAmounts[index]"
                      :currency="invoiceCurrency"
                      :currencies="currencyCatalog.currencies.value"
                      :minor-unit="0"
                      :show-code="false"
                    />
                  </td>
                  <td class="p-3 text-right">
                    <FaButton
                      type="button"
                      variant="ghost"
                      size="icon"
                      class="min-h-11 min-w-11 sm:min-h-9 sm:min-w-9"
                      :aria-label="`${t('invoiceRequest.form.removeLine')} ${index + 1}`"
                      :disabled="submitting || lines.length <= 1"
                      @click="removeLine(index)"
                    >
                      <FaIcon name="i-lucide:trash-2" aria-hidden="true" />
                    </FaButton>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
          <p v-if="fieldError === 'lines' || lineFieldError(0, 'quantity')" role="alert" class="text-xs text-destructive m-0">
            {{ t('invoiceRequest.form.lineLimit') }}
          </p>
          <div class="flex flex-wrap gap-2 items-center justify-between">
            <p class="text-xs text-muted-foreground m-0">
              {{ t('invoiceRequest.form.amountHint') }}
            </p>
            <FaButton type="button" variant="outline" class="min-h-11 sm:min-h-9" :disabled="submitting || !canAddLine" @click="addLine">
              <FaIcon name="i-lucide:list-plus" aria-hidden="true" />{{ t('invoiceRequest.form.addLine', { current: lines.length, limit: INVOICE_REQUEST_LINE_LIMIT }) }}
            </FaButton>
          </div>
          <div class="gap-3 grid grid-cols-1 md:grid-cols-3">
            <div class="p-4 border border-border rounded-xl flex flex-col gap-2">
              <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.field.salesAmount') }}</span>
              <AmountDisplay
                :value="totals.salesAmount === null ? null : String(totals.salesAmount)"
                :currency="invoiceCurrency"
                :currencies="currencyCatalog.currencies.value"
                :minor-unit="0"
                class="text-lg font-semibold self-end"
              />
            </div>
            <div class="p-4 border border-border rounded-xl flex flex-col gap-2">
              <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.form.taxAmountWithRate') }}</span>
              <AmountDisplay
                :value="totals.taxAmount === null ? null : String(totals.taxAmount)"
                :currency="invoiceCurrency"
                :currencies="currencyCatalog.currencies.value"
                :minor-unit="0"
                class="text-lg font-semibold self-end"
              />
              <p class="text-xs text-muted-foreground m-0">
                {{ t('invoiceRequest.form.taxToleranceHint') }}
              </p>
            </div>
            <div class="p-4 border border-border rounded-xl bg-primary/5 flex flex-col gap-2">
              <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.field.totalAmount') }}</span>
              <MoneyInput
                v-model="totalAmount"
                v-model:currency="amountCurrency"
                :currencies="invoiceCurrencies"
                :currency-selectable="false"
                :disabled="submitting"
                min="1"
                input-class="text-lg font-bold"
                autocomplete="off"
                :aria-invalid="fieldError === 'totalAmount' || totals.totalInvalid"
                :aria-label="t('invoiceRequest.field.totalAmount')"
                @update:model-value="onTotalInput"
              />
              <p class="text-xs text-muted-foreground m-0">
                {{ t('invoiceRequest.form.totalAmountHint') }}
              </p>
              <p v-if="totals.totalInvalid" role="alert" class="text-xs text-destructive m-0">
                {{ t('invoiceRequest.error.totalTolerance') }}
              </p>
              <p v-else-if="totals.taxAdjusted" class="text-xs text-muted-foreground m-0">
                {{ t('invoiceRequest.form.taxAdjusted') }}
              </p>
            </div>
          </div>
        </FaCard>

        <FaCard :title="t('invoiceRequest.form.remarkSection')" content-class="gap-4 grid grid-cols-1 md:grid-cols-2">
          <FaFormItem name="invoiceRemark" :label="t('invoiceRequest.field.invoiceRemark')" :description="t('invoiceRequest.form.invoiceRemarkHint')" :auto-bind="false">
            <FaInput
              v-model="invoiceRemark"
              class="w-full"
              maxlength="500"
              :disabled="submitting"
              @update:model-value="markDirty"
            />
          </FaFormItem>
          <FaFormItem name="internalRemark" :label="t('invoiceRequest.field.internalRemark')" :description="t('invoiceRequest.form.internalRemarkHint')" :auto-bind="false">
            <FaInput v-model="internalRemark" class="w-full" maxlength="500" :disabled="submitting" @update:model-value="markDirty" />
          </FaFormItem>
        </FaCard>

        <FaCard :title="t('invoiceRequest.form.recipientSection')" content-class="gap-4 grid grid-cols-1 md:grid-cols-12">
          <FaFormItem name="recipientName" :label="t('invoiceRequest.field.recipientName')" required :auto-bind="false" class="md:col-span-3">
            <FaInput
              v-model="recipientName"
              class="w-full"
              :disabled="submitting"
              :aria-invalid="fieldError === 'recipientName'"
              @update:model-value="markDirty"
            />
          </FaFormItem>
          <FaFormItem name="recipientPhone" :label="t('invoiceRequest.field.recipientPhone')" required :description="t('invoiceRequest.form.recipientPhoneHint')" :auto-bind="false" class="md:col-span-4">
            <FaInput
              v-model="recipientPhone"
              class="w-full"
              :disabled="submitting"
              :aria-invalid="fieldError === 'recipientPhone'"
              @update:model-value="markDirty"
            />
          </FaFormItem>
          <FaFormItem name="recipientAddress" :label="t('invoiceRequest.field.recipientAddress')" required :auto-bind="false" class="md:col-span-5">
            <FaInput
              v-model="recipientAddress"
              class="w-full"
              :disabled="submitting"
              :aria-invalid="fieldError === 'recipientAddress'"
              @update:model-value="markDirty"
            />
          </FaFormItem>
        </FaCard>
      </FaForm>

      <FaCard :title="t('invoiceRequest.cost.section')" class="mt-6" content-class="space-y-3">
        <div class="gap-3 grid grid-cols-1 md:grid-cols-3">
          <div class="p-4 border border-border rounded-xl flex flex-col gap-2">
            <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.cost.serviceFeeRate') }}</span>
            <span class="text-lg qs-type-data-emphasis font-semibold self-end">{{ serviceFeePercent }}%</span>
          </div>
          <div class="p-4 border border-border rounded-xl flex flex-col gap-2">
            <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.cost.mailingFee') }}</span>
            <AmountDisplay
              :value="String(INVOICE_MAILING_FEE_CNY)"
              currency="CNY"
              :currencies="currencyCatalog.currencies.value"
              class="text-lg font-semibold self-end"
            />
          </div>
          <div class="p-4 border border-border rounded-xl bg-destructive/5 flex flex-col gap-2">
            <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.cost.estimatedCost') }}</span>
            <AmountDisplay
              :value="estimatedCostCny === null ? null : String(estimatedCostCny)"
              currency="CNY"
              :currencies="currencyCatalog.currencies.value"
              class="text-lg font-bold self-end"
            />
          </div>
        </div>
        <p v-if="costHint !== ''" class="text-xs text-muted-foreground m-0">
          {{ costHint }}
        </p>
      </FaCard>
    </FaPageMain>

    <FaFixedBar position="bottom" class="pb-[max(1rem,env(safe-area-inset-bottom))] border-t border-border">
      <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :disabled="submitting" @click="router.push({ name: 'qsOperationsInvoicesRecords' })">
          {{ t('invoiceRequest.common.cancel') }}
        </FaButton>
        <div class="flex flex-col gap-3 sm:flex-row sm:gap-6 sm:items-center">
          <div class="gap-2 hidden items-baseline sm:flex">
            <span class="text-xs text-muted-foreground">{{ t('invoiceRequest.form.totalPreview') }}</span>
            <AmountDisplay
              :value="totals.totalAmount === null ? null : String(totals.totalAmount)"
              :currency="invoiceCurrency"
              :currencies="currencyCatalog.currencies.value"
              :minor-unit="0"
              class="text-base font-bold"
            />
          </div>
          <FaButton type="button" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :loading="submitting" :disabled="submitting" @click="requestSubmit">
            {{ editingId === null ? t('invoiceRequest.form.submit') : t('invoiceRequest.form.resubmit') }}
          </FaButton>
        </div>
      </div>
    </FaFixedBar>

    <QsGenericModal
      v-model="confirmOpen"
      :title="t('invoiceRequest.form.submitConfirmTitle')"
      :description="t('invoiceRequest.form.submitConfirmBody', { count: lines.length, total: totals.totalAmount ?? 0 })"
      size="sm"
      :submitting="submitting"
      :error="submitError"
    >
      <template #footer>
        <FaButton type="button" variant="outline" :disabled="submitting" @click="confirmOpen = false">
          {{ t('invoiceRequest.form.continueEditing') }}
        </FaButton>
        <FaButton type="button" :loading="submitting" :disabled="submitting" @click="send(false)">
          {{ t('invoiceRequest.common.confirm') }}
        </FaButton>
      </template>
    </QsGenericModal>

    <QsGenericModal v-model="duplicateOpen" :title="t('invoiceRequest.form.duplicateTitle')" :description="t('invoiceRequest.form.duplicateBody')" size="md" :submitting="submitting">
      <ul class="m-0 p-0 list-none space-y-2">
        <li v-for="suspect in duplicateSuspects" :key="suspect.invoiceNo" class="flex flex-wrap gap-x-3 gap-y-1 items-baseline">
          <span class="qs-type-data-emphasis">{{ suspect.invoiceNo }}</span>
          <FaTag variant="outline" class="qs-type-status-tag">
            {{ t(`invoiceRequest.status.${suspect.status}`) }}
          </FaTag>
          <span class="qs-type-data">{{ suspect.submittedAt }}</span>
        </li>
      </ul>
      <template #footer>
        <FaButton type="button" variant="outline" :disabled="submitting" @click="duplicateOpen = false">
          {{ t('invoiceRequest.form.continueEditing') }}
        </FaButton>
        <FaButton type="button" :loading="submitting" :disabled="submitting" @click="send(true)">
          {{ t('invoiceRequest.form.duplicateConfirm') }}
        </FaButton>
      </template>
    </QsGenericModal>

    <QsGenericModal
      :model-value="discardOpen"
      :title="t('invoiceRequest.form.discardTitle')"
      :description="t('invoiceRequest.form.discardBody')"
      size="sm"
      @update:model-value="$event ? (discardOpen = true) : finishLeave(false)"
    >
      <template #footer>
        <FaButton type="button" variant="outline" @click="finishLeave(false)">
          {{ t('invoiceRequest.form.continueEditing') }}
        </FaButton>
        <FaButton type="button" variant="destructive" @click="finishLeave(true)">
          {{ t('invoiceRequest.form.confirmDiscard') }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
  <InvoiceSalesOrderSelectorModal
    v-model="salesOrderSelectorOpen"
    :owner-user-id="salesOrderOwnerUserId"
    :selected-order-id="salesOrderId"
    :allow-clear="salesOrderId !== null"
    :submitting="submitting"
    @confirm="chooseSalesOrder"
    @clear="clearSalesOrder"
  />
  <QsGenericModal
    v-model="verifyOpen"
    :title="t('invoiceRequest.form.buyerVerifyTitle')"
    size="sm"
    @update:model-value="onVerifyOpenChange"
  >
    <dl class="text-sm m-0 gap-x-4 gap-y-2 grid grid-cols-[auto,1fr]">
      <dt class="text-muted-foreground">
        {{ t('invoiceRequest.form.buyerVerifyName') }}
      </dt>
      <dd class="m-0 break-words">
        {{ buyerName }}
      </dd>
      <dt class="text-muted-foreground">
        {{ t('invoiceRequest.form.buyerVerifyTaxId') }}
      </dt>
      <dd class="m-0 break-words">
        {{ buyerTaxId }}
      </dd>
    </dl>
    <p v-if="verifyLinkOpened" class="text-xs text-muted-foreground m-0 mt-3">
      {{ t('invoiceRequest.form.buyerVerifyFallback') }}
      <a
        :href="buildCompanyLookupUrl(buyerTaxId)"
        target="_blank"
        rel="noopener noreferrer"
        class="underline"
      >{{ t('invoiceRequest.form.buyerVerifyOpen') }}</a>
    </p>
    <template #footer>
      <FaButton type="button" variant="destructive" class="min-h-11 sm:min-h-9" @click="refillBuyerInfo">
        <FaIcon name="i-lucide:rotate-ccw" aria-hidden="true" />{{ t('invoiceRequest.form.buyerVerifyRefill') }}
      </FaButton>
      <FaButton v-if="!verifyLinkOpened" type="button" class="min-h-11 sm:min-h-9" @click="openVerifyLink">
        <FaIcon name="i-lucide:external-link" aria-hidden="true" />{{ t('invoiceRequest.form.buyerVerifyOpen') }}
      </FaButton>
      <FaButton v-else type="button" class="min-h-11 sm:min-h-9" @click="confirmBuyerVerified">
        <FaIcon name="i-lucide:check" aria-hidden="true" />{{ t('invoiceRequest.form.buyerVerifyConfirm') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
