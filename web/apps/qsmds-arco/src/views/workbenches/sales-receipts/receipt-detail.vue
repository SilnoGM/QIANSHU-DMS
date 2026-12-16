<script setup lang="ts">
import type { SalesReceiptApprovalContextDto, SalesReceiptRequestDetailDto } from '@/api/generated/types.gen'
import salesOrdersApi from '@/api/modules/sales-orders'
import salesReceiptsApi from '@/api/modules/sales-receipts'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { formatExchangeRate } from '@/utils/exchange-rate'
import { getSalesOrderApiFailure } from '../../operations/sales-orders/sales-order-create.logic'
import ReceiptDetailSection from './receipt-detail-section.vue'
import { paymentMethodClass, receiptAmountClass } from './receipt-display'
import ReceiptPostingSummary from './receipt-posting-summary.vue'
import ReceiptVoucher from './receipt-voucher.vue'

const props = defineProps<{ requestId: string | null }>()
const emit = defineEmits<{ close: [], changed: [] }>()
const { t } = useI18n()
const { auth } = useAppAuth()
const accountStore = useAppAccountStore()
const toast = useQsToast()
const currencyCatalog = useCurrencyCatalog()
const detail = shallowRef<SalesReceiptRequestDetailDto | null>(null)
const context = shallowRef<SalesReceiptApprovalContextDto | null>(null)
const loading = ref(false)
const busy = ref(false)
const error = ref('')
const contextError = ref('')
const reason = ref('')
const actionSection = ref<HTMLElement | null>(null)
const action = ref<'send' | 'skip' | 'reopen' | 'confirmReceipt' | 'approve' | 'reject' | 'void' | null>(null)
let controller: AbortController | null = null
/** 水单必须是图片；PDF 凭证不能发群，只能驳回重传或直接过流程。 */
const canSendVoucher = computed(() => detail.value?.voucher.mediaType === 'IMAGE')
const actionIcon = computed(() => action.value === 'approve'
  ? 'i-lucide:badge-check'
  : action.value === 'reject'
    ? 'i-lucide:message-square-warning'
    : action.value === 'send'
      ? 'i-lucide:send'
      : action.value === 'skip'
        ? 'i-lucide:chevron-right'
        : action.value === 'reopen'
          ? 'i-lucide:arrow-left'
          : action.value === 'confirmReceipt'
            ? 'i-lucide:circle-check'
            : 'i-lucide:undo-2')
const actionIntro = computed(() => action.value === 'approve'
  ? t('salesReceipt.previewIntro')
  : action.value === 'reject'
    ? t('salesReceipt.rejectIntro')
    : action.value === 'send'
      ? t('salesReceipt.sendVoucherIntro')
      : action.value === 'skip'
        ? t('salesReceipt.skipVoucherIntro')
        : action.value === 'reopen'
          ? t('salesReceipt.reopenVoucherIntro')
          : action.value === 'confirmReceipt'
            ? t('salesReceipt.confirmReceiptIntro')
            : t('salesReceipt.voidIntro'))
const actionShowsReason = computed(() => action.value === 'approve' || action.value === 'reject' || action.value === 'void')
const actionNeedsReason = computed(() => action.value === 'reject' || action.value === 'void')
const actionSubmitLabel = computed(() => {
  if (action.value === 'send') {
    return t('salesReceipt.sendVoucher')
  }
  if (action.value === 'skip') {
    return t('salesReceipt.skipVoucher')
  }
  if (action.value === 'reopen') {
    return t('salesReceipt.reopenVoucher')
  }
  if (action.value === 'confirmReceipt') {
    return t('salesReceipt.confirmReceipt')
  }
  return action.value === null ? '' : t(`salesReceipt.${action.value}`)
})
/** 在途状态的一句话说明，让财务知道当前卡在哪一步。 */
const statusHint = computed(() => {
  if (detail.value?.status === 'PENDING_REVIEW') {
    return t('salesReceipt.awaitingVoucherSend')
  }
  if (detail.value?.status === 'PENDING_CONFIRM') {
    return t(detail.value.voucherSendSkipped ? 'salesReceipt.awaitingConfirmSkipped' : 'salesReceipt.awaitingConfirm')
  }
  if (detail.value?.status === 'PENDING_POSTING') {
    return t('salesReceipt.awaitingPosting')
  }
  return ''
})
interface ReceiptProgressStep {
  id: string
  label: string
  person: SalesReceiptRequestDetailDto['submittedBy'] | null
  at: string | null
}
/** 三步流转的处理进度：未发生的步骤显示占位，历史一次性审核只展示提交与入账。 */
const progressSteps = computed<ReceiptProgressStep[]>(() => {
  const item = detail.value
  if (!item) {
    return []
  }
  return [
    { id: 'submitted', label: t('salesReceipt.progress.submitted'), person: item.submittedBy, at: item.submittedAt },
    // 过流程与发群共用处理人/时间，标签必须按标记区分，避免把「未发群」显示成已发送。
    { id: 'voucherSent', label: t(item.voucherSendSkipped ? 'salesReceipt.progress.voucherSkipped' : 'salesReceipt.progress.voucherSent'), person: item.voucherSentBy, at: item.voucherSentAt },
    { id: 'confirmed', label: t('salesReceipt.progress.confirmed'), person: item.confirmedBy, at: item.confirmedAt },
    // 驳回发生在哪一步都会写 reviewed_*，取消则写 cancelled_*；标签必须区分终态，避免把处理人显示成入账人。
    {
      id: 'posted',
      label: t(
        item.status === 'REJECTED'
          ? 'salesReceipt.progress.rejected'
          : item.status === 'CANCELLED' ? 'salesReceipt.progress.cancelled' : 'salesReceipt.progress.posted',
      ),
      person: item.status === 'CANCELLED' ? item.cancelledBy : item.reviewedBy,
      at: item.status === 'CANCELLED' ? item.cancelledAt : item.reviewedAt,
    },
  ]
})
const visible = computed({ get: () => props.requestId !== null, set: (value) => {
  if (!value && !busy.value) {
    emit('close')
  }
} })
const canRead = computed(() => auth('sales-receipts:read'))
const canReview = computed(() => auth('sales-receipts:review'))
const canVoid = computed(() => auth('sales-receipts:void'))
const receiptStatusClass = computed(() => detail.value?.status === 'CANCELLED'
  ? 'border-border bg-muted/60 text-muted-foreground'
  : detail.value?.status === 'REJECTED'
    ? 'border-destructive/30 bg-destructive/10 text-destructive'
    : detail.value?.status === 'APPROVED'
      ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-700 dark:text-emerald-300'
      : 'border-amber-500/30 bg-amber-500/10 text-amber-700 dark:text-amber-300')
const voidPreview = computed(() => {
  const posting = detail.value?.approvedPayment?.posting
  return posting ? { ...posting, entries: posting.entries.map(entry => ({ ...entry, direction: 'DEBIT' })) } : null
})
interface TraceRow {
  id: string
  label: string
  person?: { avatarUrl: string | null, id: string, name: string }
  value?: boolean | null | number | string
}

const traceRows = computed<TraceRow[]>(() => {
  const item = detail.value
  if (!item) {
    return []
  }
  const payment = item.approvedPayment
  const rows: TraceRow[] = [
    { id: 'requestId', label: t('salesReceipt.traceLabel.requestId'), value: item.id },
    { id: 'numberingIssuanceId', label: t('salesReceipt.traceLabel.numberingIssuanceId'), value: item.numberingIssuanceId },
    { id: 'requestVersion', label: t('salesReceipt.traceLabel.requestVersion'), value: item.version },
    { id: 'salesOrderId', label: t('salesReceipt.traceLabel.salesOrderId'), value: item.salesOrderId },
    { id: 'orderVersion', label: t('salesReceipt.traceLabel.orderVersion'), value: item.salesOrder.version },
    {
      id: 'accountOwner',
      label: t('salesReceipt.traceLabel.accountOwner'),
      person: { id: item.accountOwner.id, name: item.accountOwner.name, avatarUrl: item.accountOwner.avatarUrl },
    },
    {
      id: 'submittedBy',
      label: t('salesReceipt.traceLabel.submittedBy'),
      person: { id: item.submittedBy.id, name: item.submittedBy.name, avatarUrl: item.submittedBy.avatarUrl },
    },
    ...(item.reviewedBy
      ? [{
          id: 'reviewedBy',
          label: t('salesReceipt.traceLabel.reviewedBy'),
          person: { id: item.reviewedBy.id, name: item.reviewedBy.name, avatarUrl: item.reviewedBy.avatarUrl },
        }]
      : []),
    ...(item.cancelledBy
      ? [{
          id: 'cancelledBy',
          label: t('salesReceipt.traceLabel.cancelledBy'),
          person: { id: item.cancelledBy.id, name: item.cancelledBy.name, avatarUrl: item.cancelledBy.avatarUrl },
        }]
      : []),
    { id: 'voucherMediaAssetId', label: t('salesReceipt.traceLabel.voucherMediaAssetId'), value: item.voucher.mediaAssetId },
    { id: 'resubmittedFromId', label: t('salesReceipt.traceLabel.resubmittedFromId'), value: item.resubmittedFromId },
    { id: 'paymentId', label: t('salesReceipt.traceLabel.paymentId'), value: payment?.id },
    { id: 'paymentOrigin', label: t('salesReceipt.traceLabel.paymentOrigin'), value: payment?.origin },
    { id: 'paymentMethodValue', label: t('salesReceipt.traceLabel.paymentMethodValue'), value: item.paymentMethod },
    { id: 'fundPostingBatchId', label: t('salesReceipt.traceLabel.fundPostingBatchId'), value: payment?.fundPostingBatchId },
    { id: 'fundReversalBatchId', label: t('salesReceipt.traceLabel.fundReversalBatchId'), value: payment?.fundReversalBatchId },
    { id: 'exchangeRateId', label: t('salesReceipt.traceLabel.exchangeRateId'), value: payment?.exchangeRateId },
    { id: 'exchangeRateVersion', label: t('salesReceipt.traceLabel.exchangeRateVersion'), value: payment?.exchangeRateVersionSnapshot },
    { id: 'ruleVersionId', label: t('salesReceipt.traceLabel.ruleVersionId'), value: payment?.posting?.ruleVersionId },
    { id: 'ruleRevision', label: t('salesReceipt.traceLabel.ruleRevision'), value: payment?.posting?.ruleRevisionSnapshot },
    { id: 'reversalRuleVersionId', label: t('salesReceipt.traceLabel.reversalRuleVersionId'), value: payment?.reversal?.ruleVersionId },
    { id: 'reversalRuleRevision', label: t('salesReceipt.traceLabel.reversalRuleRevision'), value: payment?.reversal?.ruleRevisionSnapshot },
    ...Object.entries(context.value?.expectedContext ?? {}).map(([key, value]) => ({
      id: `preview.${key}`,
      label: t(`salesReceipt.traceLabel.preview.${key}`),
      value,
    })),
  ]
  return rows.filter(row => row.person !== undefined || (row.value !== null && row.value !== undefined))
})
async function load(): Promise<void> {
  controller?.abort()
  detail.value = null
  context.value = null
  action.value = null
  reason.value = ''
  error.value = ''
  contextError.value = ''
  if (props.requestId === null || !canRead.value) {
    return
  }
  const current = new AbortController()
  controller = current
  loading.value = true
  try {
    const response = await salesReceiptsApi.detail(props.requestId, current.signal)
    if (!current.signal.aborted && canRead.value) {
      detail.value = response.data
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      error.value = getSalesOrderApiFailure(failure).message
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}
async function prepare(next: 'send' | 'skip' | 'reopen' | 'confirmReceipt' | 'approve' | 'reject' | 'void'): Promise<void> {
  if (!detail.value || busy.value) {
    return
  }
  action.value = next
  reason.value = ''
  context.value = null
  contextError.value = ''
  // 操作区位于详情末尾，键盘或鼠标触发后将视口与焦点一起带到预览/原因区。
  await nextTick()
  actionSection.value?.scrollIntoView({ block: 'start', behavior: 'instant' })
  actionSection.value?.focus({ preventScroll: true })
  if (next !== 'approve') {
    return
  }
  busy.value = true
  const current = controller ?? new AbortController()
  try {
    const response = await salesReceiptsApi.approvalContext(detail.value.id, current.signal)
    if (!current.signal.aborted) {
      context.value = response.data
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      contextError.value = getSalesOrderApiFailure(failure).message
    }
  }
  finally {
    busy.value = false
  }
}
async function submit(): Promise<void> {
  const item = detail.value
  const operation = action.value
  if (!item || !operation || busy.value) {
    return
  }
  if (actionNeedsReason.value && !reason.value.trim()) {
    contextError.value = t('salesReceipt.reasonRequired')
    return
  }
  if (operation === 'approve' && !context.value) {
    return
  }
  busy.value = true
  contextError.value = ''
  const current = controller ?? new AbortController()
  try {
    if (operation === 'send') {
      await salesReceiptsApi.sendVoucher(item.id, { expectedVersion: item.version }, current.signal)
    }
    else if (operation === 'skip') {
      await salesReceiptsApi.skipVoucher(item.id, { expectedVersion: item.version }, current.signal)
    }
    else if (operation === 'reopen') {
      await salesReceiptsApi.reopenVoucher(item.id, { expectedVersion: item.version }, current.signal)
    }
    else if (operation === 'confirmReceipt') {
      await salesReceiptsApi.confirm(item.id, { expectedVersion: item.version }, current.signal)
    }
    else if (operation === 'approve' && context.value) {
      await salesReceiptsApi.approve(item.id, { expectedVersion: item.version, expectedContext: context.value.expectedContext, reason: reason.value.trim() || undefined }, current.signal)
    }
    else if (operation === 'reject') {
      await salesReceiptsApi.reject(item.id, { expectedVersion: item.version, reason: reason.value.trim() }, current.signal)
    }
    else if (operation === 'void' && item.approvedPayment) {
      await salesOrdersApi.voidPayment(item.salesOrderId, item.approvedPayment.id, { expectedOrderVersion: item.salesOrder.version, reason: reason.value.trim() }, current.signal)
    }
    if (current.signal.aborted) {
      return
    }
    toast.success(t('salesReceipt.saved'))
    emit('changed')
    if (operation === 'send' || operation === 'skip' || operation === 'reopen' || operation === 'approve' || operation === 'void') {
      // 成功关闭由业务流程发出，不走提交期间禁止手动关闭的 visible setter。
      emit('close')
    }
    else {
      // 确认收到后停留在详情，便于财务继续入账；列表由 changed 事件刷新计数。
      await load()
    }
  }
  catch (failure) {
    if (current.signal.aborted) {
      return
    }
    // 任何失败均撤销旧预览，下一次通过必须重新读取上下文并人工确认。
    context.value = null
    contextError.value = `${getSalesOrderApiFailure(failure).message} ${t('salesReceipt.refreshRequired')}`
  }
  finally {
    busy.value = false
  }
}
watch(() => [props.requestId, canRead.value, accountStore.authEpoch] as const, () => {
  void load()
}, { immediate: true })
watch([canReview, canVoid], () => {
  context.value = null
  action.value = null
})
onBeforeUnmount(() => controller?.abort())
</script>

<template>
  <QsGenericModal v-model="visible" :title="t('salesReceipt.detail')" :description="detail ? (detail.collectionNo || t('salesReceipt.unnumbered')) : undefined" size="xl" :loading="loading" :error="error || null" :submitting="busy" :dismiss-on-escape="!busy" :dismiss-on-overlay="!busy">
    <template #header-leading>
      <FaIcon name="i-lucide:hand-coins" class="size-5" />
    </template>
    <template #error-actions>
      <FaButton variant="outline" @click="load">
        {{ t('salesReceipt.refresh') }}
      </FaButton>
    </template>
    <div v-if="detail" class="min-w-0 space-y-4">
      <section class="p-4 border border-border rounded-xl bg-muted/15 min-w-0 space-y-5 sm:p-5">
        <div class="flex flex-wrap gap-3 items-start justify-between">
          <div class="min-w-0 space-y-1">
            <p class="qs-type-compact-label m-0">
              {{ t('salesReceipt.collectionNo') }}
            </p><p class="qs-type-data-emphasis m-0 select-all break-all">
              {{ detail.collectionNo || t('salesReceipt.unnumbered') }}
            </p>
          </div>
          <div class="flex flex-wrap gap-2">
            <FaTag variant="outline" class="qs-type-status-tag" :class="receiptStatusClass">
              {{ t(`salesReceipt.status.${detail.status}`) }}
            </FaTag>
            <FaTag v-if="detail.approvedPayment?.voidedAt" variant="outline" class="text-destructive qs-type-status-tag border-destructive/30 bg-destructive/5">
              {{ t('salesReceipt.voided') }}
            </FaTag>
            <FaTag v-if="detail.resubmittedFromId" variant="outline" class="qs-type-status-tag">
              {{ t('salesReceipt.resubmitted') }}
            </FaTag>
          </div>
        </div>
        <div class="min-w-0 space-y-2">
          <p class="qs-type-compact-label m-0">
            {{ t('salesReceipt.amount') }}
          </p>
          <div tabindex="0" :aria-label="t('salesReceipt.amount')" class="max-w-full overflow-x-auto [&_[data-currency]]:text-3xl [&_[data-currency]]:leading-10 [&_[data-currency]]:font-bold">
            <AmountDisplay :class="receiptAmountClass(detail.amount)" :value="detail.amount" :currency="detail.currencyCode" :currencies="currencyCatalog.currencies.value" />
          </div>
          <div class="flex flex-wrap gap-2 items-center">
            <FaTag variant="outline">
              {{ t(`salesReceipt.type.${detail.paymentType}`) }}
            </FaTag><span class="qs-type-meta">{{ detail.currencyCode }}</span>
          </div>
        </div>
        <p v-if="statusHint" class="qs-type-meta m-0 flex gap-2 items-start">
          <FaIcon name="i-lucide:info" class="mt-0.5 shrink-0 size-4" aria-hidden="true" />{{ statusHint }}
        </p>
        <p v-if="detail.status === 'PENDING_REVIEW' && !canSendVoucher" class="qs-type-meta text-amber-700 dark:text-amber-300 m-0 flex gap-2 items-start">
          <FaIcon name="i-lucide:file-warning" class="mt-0.5 shrink-0 size-4" aria-hidden="true" />{{ t('salesReceipt.voucherPdfCannotSend') }}
        </p>
      </section>
      <ReceiptDetailSection :title="t('salesReceipt.progressTitle')" icon="i-lucide:list-checks">
        <ol class="m-0 p-0 list-none space-y-3">
          <li v-for="step in progressSteps" :key="step.id" class="flex flex-wrap gap-x-4 gap-y-1 items-center justify-between">
            <div class="flex gap-2 items-center min-w-0">
              <FaIcon :name="step.person ? 'i-lucide:circle-check-big' : 'i-lucide:circle-dashed'" :class="step.person ? 'text-primary' : 'text-muted-foreground'" class="size-4 shrink-0" aria-hidden="true" />
              <span class="qs-type-body">{{ step.label }}</span>
            </div>
            <div class="flex gap-2 items-center min-w-0 text-muted-foreground">
              <QsPersonDisplay v-if="step.person" :display-name="step.person.name" size="sm" :avatar-url="step.person.avatarUrl" />
              <DateTimeDisplay v-if="step.at" :value="step.at" />
              <span v-if="!step.person && !step.at" class="qs-type-meta">—</span>
            </div>
          </li>
        </ol>
      </ReceiptDetailSection>
      <div class="gap-4 grid md:grid-cols-[minmax(0,1.6fr)_minmax(0,1fr)]">
        <ReceiptDetailSection :title="t('salesReceipt.receiptInfo')" icon="i-lucide:clipboard-list">
          <dl class="m-0 gap-x-6 gap-y-4 grid sm:grid-cols-2">
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.orderNumber') }}
              </dt><dd class="qs-type-data m-0 break-all">
                {{ detail.salesOrder.orderNo }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.customer') }}
              </dt><dd class="qs-type-body m-0 break-words">
                {{ detail.salesOrder.customerName }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.owner') }}
              </dt><dd class="m-0 min-w-0">
                <QsPersonDisplay :display-name="detail.accountOwner.name" size="sm" class="max-w-full" :avatar-url="detail.accountOwner.avatarUrl" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.orderStatus') }}
              </dt><dd class="m-0">
                <FaTag variant="outline">
                  {{ t(`salesReceipt.orderState.${detail.salesOrder.orderStatus}`) }}
                </FaTag>
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.receivedAt') }}
              </dt><dd class="m-0 overflow-x-auto">
                <DateTimeDisplay :value="detail.receivedAt" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.method') }}
              </dt><dd class="m-0">
                <FaTag variant="outline" class="max-w-full whitespace-normal break-words" :class="paymentMethodClass(detail.paymentMethod)">
                  {{ detail.paymentMethodNameSnapshot }}
                </FaTag>
              </dd>
            </div>
            <div class="sm:col-span-2">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.remark') }}
              </dt><dd class="qs-type-body m-0 whitespace-pre-wrap break-words">
                {{ detail.remark || '—' }}
              </dd>
            </div>
          </dl>
        </ReceiptDetailSection>
        <ReceiptDetailSection :title="t('salesReceipt.voucherTitle')" icon="i-lucide:paperclip">
          <div class="flex flex-wrap gap-3 min-w-0 items-center">
            <ReceiptVoucher :voucher="detail.voucher" :url="`/api/sales-receipt-requests/${encodeURIComponent(detail.id)}/voucher`" />
            <div class="flex-1 min-w-0 space-y-1">
              <p class="qs-type-body m-0 break-all">
                {{ detail.voucher.title }}
              </p><p class="qs-type-meta m-0">
                {{ detail.voucher.mimeType || '—' }}
              </p>
            </div>
          </div>
        </ReceiptDetailSection>
      </div>
      <ReceiptDetailSection :title="t('salesReceipt.reviewInfo')" icon="i-lucide:history">
        <dl class="m-0 gap-4 grid sm:grid-cols-2">
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('salesReceipt.submittedAt') }}
            </dt><dd class="m-0 min-w-0 space-y-2">
              <QsPersonDisplay :display-name="detail.submittedBy.name" size="sm" class="max-w-full" :avatar-url="detail.submittedBy.avatarUrl" /><div class="overflow-x-auto">
                <DateTimeDisplay :value="detail.submittedAt" />
              </div>
            </dd>
          </div>
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t(detail.status === 'CANCELLED' ? 'salesReceipt.cancelledAt' : 'salesReceipt.reviewedAt') }}
            </dt><dd class="m-0 min-w-0 space-y-2">
              <QsPersonDisplay
                v-if="detail.status === 'CANCELLED' ? detail.cancelledBy : detail.reviewedBy"
                :display-name="(detail.status === 'CANCELLED' ? detail.cancelledBy?.name : detail.reviewedBy?.name) ?? ''"
                size="sm"
                class="max-w-full"
                :avatar-url="detail.status === 'CANCELLED' ? detail.cancelledBy?.avatarUrl : detail.reviewedBy?.avatarUrl"
              />
              <span v-else class="qs-type-meta">—</span>
              <div v-if="detail.status === 'CANCELLED' ? detail.cancelledAt : detail.reviewedAt" class="overflow-x-auto">
                <DateTimeDisplay :value="detail.status === 'CANCELLED' ? detail.cancelledAt : detail.reviewedAt" />
              </div>
            </dd>
          </div>
          <div class="sm:col-span-2">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t(detail.status === 'REJECTED' ? 'salesReceipt.rejectedReason' : detail.status === 'CANCELLED' ? 'salesReceipt.cancelReason' : 'salesReceipt.reviewRemark') }}
            </dt><dd class="qs-type-body m-0 whitespace-pre-wrap break-words">
              {{ (detail.status === 'CANCELLED' ? detail.cancelReason : detail.reviewRemark) || '—' }}
            </dd>
          </div>
        </dl>
      </ReceiptDetailSection>
      <ReceiptDetailSection v-if="detail.approvedPayment" :title="t('salesReceipt.posted')" icon="i-lucide:wallet">
        <FaAlert v-if="detail.approvedPayment.origin === 'LEGACY'" :title="t('salesReceipt.legacy')" />
        <template v-else>
          <ReceiptPostingSummary v-if="detail.approvedPayment.posting" :snapshot="detail.approvedPayment.posting" :currencies="currencyCatalog.currencies.value" />
          <dl class="m-0 pt-4 border-t border-border gap-4 grid sm:grid-cols-2">
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.rate') }}
              </dt><dd class="qs-type-data m-0 break-all" :title="detail.approvedPayment.foreignUnitsPerCnySnapshot ?? undefined">
                {{ formatExchangeRate(detail.approvedPayment.foreignUnitsPerCnySnapshot) }} {{ detail.currencyCode }}/CNY
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('salesReceipt.rateCapturedAt') }}
              </dt><dd class="m-0 overflow-x-auto">
                <DateTimeDisplay :value="detail.approvedPayment.exchangeRateCapturedAt" />
              </dd>
            </div>
          </dl>
        </template>
      </ReceiptDetailSection>
      <ReceiptDetailSection v-if="detail.approvedPayment?.voidedAt" :title="t('salesReceipt.voided')" icon="i-lucide:circle-slash" class="border-destructive/25">
        <dl class="m-0 space-y-3">
          <div>
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('salesReceipt.voidedAt') }}
            </dt><dd class="m-0 overflow-x-auto">
              <DateTimeDisplay :value="detail.approvedPayment.voidedAt" />
            </dd>
          </div><div>
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('salesReceipt.voidReason') }}
            </dt><dd class="qs-type-body m-0 whitespace-pre-wrap break-words">
              {{ detail.approvedPayment.voidReason }}
            </dd>
          </div>
        </dl>
      </ReceiptDetailSection>
      <ReceiptDetailSection v-if="detail.approvedPayment?.reversal" :title="t('salesReceipt.reversal')" icon="i-lucide:undo-2">
        <ReceiptPostingSummary :snapshot="detail.approvedPayment.reversal" reversal :currencies="currencyCatalog.currencies.value" />
      </ReceiptDetailSection>
      <section v-if="action" ref="actionSection" tabindex="-1" class="p-4 border-2 border-primary/30 rounded-xl bg-background min-w-0 space-y-5 sm:p-5">
        <header class="flex gap-3 items-start">
          <span class="text-primary rounded-lg bg-primary/10 flex shrink-0 size-9 items-center justify-center"><FaIcon :name="actionIcon" class="size-5" aria-hidden="true" /></span>
          <div class="min-w-0 space-y-1">
            <h3 class="qs-type-component-title m-0">
              {{ actionSubmitLabel }}
            </h3><p class="qs-type-meta m-0">
              {{ actionIntro }}
            </p>
          </div>
        </header>
        <FaAlert v-if="contextError" variant="destructive" :title="contextError" role="alert" />
        <FaAlert v-if="action === 'skip'" variant="destructive" :title="t('salesReceipt.skipVoucherIrreversible')" />
        <FaAlert v-if="action === 'reopen'" variant="default" class="text-amber-800 border-amber-500/30 bg-amber-500/5" :title="t('salesReceipt.reopenVoucherWarning')" />
        <template v-if="action === 'approve' && context">
          <ReceiptPostingSummary :snapshot="context" :currencies="currencyCatalog.currencies.value" />
          <div class="p-3 border border-border rounded-lg bg-muted/15 space-y-2">
            <div class="qs-type-body flex flex-wrap gap-x-3 gap-y-1 justify-between">
              <span class="text-muted-foreground">{{ t('salesReceipt.rate') }}</span><span class="font-mono break-all" :title="context.foreignUnitsPerCny">{{ formatExchangeRate(context.foreignUnitsPerCny) }} {{ detail.currencyCode }}/CNY</span>
            </div>
            <p class="qs-type-meta m-0">
              {{ t('salesReceipt.previewHint') }}
            </p>
          </div>
        </template>
        <template v-if="action === 'void'">
          <FaAlert :title="t(detail.approvedPayment?.origin === 'LEGACY' ? 'salesReceipt.legacy' : 'salesReceipt.voidHint')" />
          <FaAlert v-if="detail.salesOrder.orderStatus === 'COMPLETED'" :title="t('salesReceipt.voidReopenHint')" />
          <ReceiptPostingSummary v-if="voidPreview" :snapshot="voidPreview" reversal :currencies="currencyCatalog.currencies.value" />
        </template>
        <FaForm v-if="actionShowsReason" :model="{ reason }" :disabled="busy" @submit="submit">
          <FaFormItem name="reason" :label="t(actionNeedsReason ? 'salesReceipt.reason' : 'salesReceipt.optionalReason')" :required="actionNeedsReason">
            <FaTextarea v-model="reason" :maxlength="500" :rows="3" :placeholder="t(actionNeedsReason ? 'salesReceipt.requiredReasonPlaceholder' : 'salesReceipt.optionalReasonPlaceholder')" :disabled="busy" :aria-label="t('salesReceipt.reason')" />
            <p class="qs-type-meta m-0 mt-1.5 text-right">
              {{ reason.length }} / 500
            </p>
          </FaFormItem>
        </FaForm>
      </section>
      <FaCollapsible class="border border-border rounded-xl bg-background overflow-hidden [&_[data-slot=collapsible-trigger]]:w-full">
        <template #trigger="{ open }">
          <span class="qs-type-compact-label p-4 flex gap-3 min-h-11 items-center justify-between"><span class="flex gap-2 items-center"><FaIcon name="i-lucide:scan-line" class="size-4" aria-hidden="true" />{{ t('salesReceipt.trace') }}</span><FaIcon name="i-lucide:chevron-down" class="size-4" :class="open ? 'rotate-180' : ''" /></span>
        </template>
        <dl class="m-0 p-4 border-t border-border gap-4 grid sm:grid-cols-2">
          <div v-for="row in traceRows" :key="row.id" class="min-w-0">
            <dt class="qs-type-compact-label mb-1">
              {{ row.label }}
            </dt>
            <dd class="m-0">
              <template v-if="row.person">
                <QsPersonDisplay :display-name="row.person.name" size="sm" :avatar-url="row.person.avatarUrl" />
                <code class="qs-type-meta font-mono mt-1 block select-all break-all">{{ row.person.id }}</code>
              </template>
              <span v-else class="qs-type-meta font-mono select-all break-all">{{ row.value }}</span>
            </dd>
          </div>
        </dl>
      </FaCollapsible>
    </div>
    <template #footer>
      <div class="flex flex-wrap gap-2 w-full items-center justify-end">
        <template v-if="detail && action">
          <FaButton variant="outline" :disabled="busy" @click="action = null">
            {{ t('salesReceipt.cancel') }}
          </FaButton>
          <FaButton v-if="contextError" variant="outline" :disabled="busy" @click="load">
            {{ t('salesReceipt.refresh') }}
          </FaButton>
          <FaButton v-if="action === 'approve' && !context" variant="outline" :loading="busy" @click="prepare('approve')">
            {{ t('salesReceipt.refreshPreview') }}
          </FaButton>
          <FaButton :loading="busy" :variant="action === 'reject' ? 'destructive' : 'default'" :disabled="busy || (action === 'approve' && !context)" @click="submit">
            {{ actionSubmitLabel }}
          </FaButton>
        </template>
        <template v-else>
          <FaButton variant="outline" :disabled="busy" @click="visible = false">
            {{ t('salesReceipt.close') }}
          </FaButton>
          <template v-if="detail?.status === 'PENDING_REVIEW' && canReview">
            <FaButton variant="destructive" :disabled="busy" @click="prepare('reject')">
              {{ t('salesReceipt.reject') }}
            </FaButton>
            <FaButton type="button" variant="outline" :disabled="busy" @click="prepare('skip')">
              {{ t('salesReceipt.skipVoucher') }}
            </FaButton>
            <FaButton v-if="canSendVoucher" :disabled="busy" @click="prepare('send')">
              {{ t('salesReceipt.sendVoucher') }}
            </FaButton>
          </template>
          <template v-else-if="detail?.status === 'PENDING_CONFIRM' && canReview">
            <FaButton variant="destructive" :disabled="busy" @click="prepare('reject')">
              {{ t('salesReceipt.reject') }}
            </FaButton>
            <FaButton type="button" variant="outline" :disabled="busy" @click="prepare('reopen')">
              {{ t('salesReceipt.reopenVoucher') }}
            </FaButton>
            <FaButton :disabled="busy" @click="prepare('confirmReceipt')">
              {{ t('salesReceipt.confirmReceipt') }}
            </FaButton>
          </template>
          <template v-else-if="detail?.status === 'PENDING_POSTING' && canReview">
            <FaButton variant="destructive" :disabled="busy" @click="prepare('reject')">
              {{ t('salesReceipt.reject') }}
            </FaButton>
            <FaButton :disabled="busy" @click="prepare('approve')">
              {{ t('salesReceipt.prepare') }}
            </FaButton>
          </template>
          <FaButton v-if="detail?.approvedPayment && !detail.approvedPayment.voidedAt && canVoid" variant="outline" :disabled="busy" @click="prepare('void')">
            {{ t('salesReceipt.void') }}
          </FaButton>
        </template>
      </div>
    </template>
  </QsGenericModal>
</template>
