<script setup lang="ts">
import type { InvoiceRequestDto, InvoiceRequestHistoryDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import invoiceRequestsApi from '@/api/modules/invoice-requests'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericDrawer from '@/components/business/QsGenericDrawer/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { formatExchangeRate } from '@/utils/exchange-rate'
import { resolveInvoiceFailureKey } from './invoice-failure.logic'
import InvoiceRequestInfo from './invoice-request-info.vue'
import InvoiceSalesOrderSelectorModal from './invoice-sales-order-selector-modal.vue'
import { statusTagClass } from './invoice-status.logic'

/**
 * 开票申请只读详情抽屉：运营（开票记录）与财务（开票审批）共用。
 *
 * 只读展示申请内容；仅关联销售单提供受权限与状态约束的写入动作（审批/结算等仍走列表页弹窗）。
 * 发票照片是私有内容：走 Blob + objectURL，并在身份切换、关闭与卸载时释放。
 */
const props = defineProps<{
  readonly id: string | null
  readonly modelValue: boolean
}>()
const emit = defineEmits<{
  'closed': []
  'update:modelValue': [value: boolean]
  'updated': []
}>()

const { t } = useI18n()
const { auth } = useAppAuth()
const toast = useQsToast()
const accountStore = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()

const detail = ref<InvoiceRequestDto | null>(null)
const loading = ref(false)
const error = ref<string | null>(null)
const photoUrl = ref<string | null>(null)
const linkOpen = ref(false)
const linkSubmitting = ref(false)
const linkError = ref<string | null>(null)
const clearConfirmOpen = ref(false)
let abortController: AbortController | null = null

const canLinkSalesOrder = computed(() => detail.value !== null
  && detail.value.status !== 'CANCELLED'
  && auth('sales-orders:read')
  && (auth('invoice-requests:create') || auth('invoice-requests:read-all')))
const canClearSalesOrder = computed(() => canLinkSalesOrder.value && detail.value?.salesOrderId != null)

function releasePhoto(): void {
  if (photoUrl.value !== null) {
    URL.revokeObjectURL(photoUrl.value)
    photoUrl.value = null
  }
}

function reset(): void {
  abortController?.abort()
  abortController = null
  releasePhoto()
  detail.value = null
  error.value = null
  loading.value = false
  linkOpen.value = false
  linkSubmitting.value = false
  linkError.value = null
  clearConfirmOpen.value = false
}

async function load(): Promise<void> {
  if (props.id === null) {
    return
  }
  reset()
  const id = props.id
  const controller = new AbortController()
  abortController = controller
  const epoch = accountStore.authEpoch
  loading.value = true
  try {
    const { data } = await invoiceRequestsApi.get(id, controller.signal)
    // 身份切换后到达的旧响应必须丢弃，否则会把上一个身份的可见数据留在抽屉里。
    if (controller.signal.aborted || epoch !== accountStore.authEpoch) {
      return
    }
    detail.value = data
    if (data.documentMediaAssetId !== null) {
      const blob = await invoiceRequestsApi.documentBlob(id, controller.signal)
      if (controller.signal.aborted || epoch !== accountStore.authEpoch) {
        return
      }
      releasePhoto()
      photoUrl.value = URL.createObjectURL(blob.data)
    }
  }
  catch (failure) {
    if (controller.signal.aborted) {
      return
    }
    error.value = t(resolveInvoiceFailureKey(failure))
  }
  finally {
    if (!controller.signal.aborted) {
      loading.value = false
    }
  }
}

watch(() => [props.modelValue, props.id], ([open]) => {
  if (open) {
    void load()
  }
  else {
    reset()
  }
})

onBeforeUnmount(reset)

function close(): void {
  emit('update:modelValue', false)
}

function openLink(): void {
  linkError.value = null
  linkOpen.value = true
}

function closeLink(open: boolean): void {
  linkOpen.value = open
  if (!open) {
    linkError.value = null
  }
}

async function updateSalesOrder(salesOrderId: string | null): Promise<void> {
  const current = detail.value
  if (current === null || linkSubmitting.value) {
    return
  }
  if (salesOrderId === current.salesOrderId) {
    linkOpen.value = false
    clearConfirmOpen.value = false
    return
  }
  linkSubmitting.value = true
  linkError.value = null
  let succeeded = false
  try {
    const { data } = await invoiceRequestsApi.linkSalesOrder(current.id, {
      salesOrderId,
      expectedVersion: current.version,
    }, new AbortController().signal)
    detail.value = data
    succeeded = true
  }
  catch (failure) {
    linkError.value = t(resolveInvoiceFailureKey(failure))
  }
  finally {
    linkSubmitting.value = false
  }
  // 成功收尾必须在释放 submitting 之后关闭弹窗：弹窗的程序化关闭守卫会拒绝提交中的关闭请求。
  if (succeeded) {
    linkOpen.value = false
    clearConfirmOpen.value = false
    toast.success(t(salesOrderId === null ? 'invoiceRequest.link.cleared' : 'invoiceRequest.link.done'))
    emit('updated')
  }
  else if (salesOrderId === null) {
    toast.error(linkError.value ?? t('invoiceRequest.link.failed'))
  }
}

/** 流程行的状态流转：提交没有前置状态，只显示目标状态。 */
function statusTransition(entry: InvoiceRequestHistoryDto): string {
  const target = t(`invoiceRequest.status.${entry.toStatus}`)
  return entry.fromStatus === null ? target : `${t(`invoiceRequest.status.${entry.fromStatus}`)} → ${target}`
}

/** 节点操作人：取流程历史里最近一次该动作的 actor（退回可多次，取最新；未发生则为 null）。 */
const nodes = computed(() => {
  const history = detail.value?.history ?? []
  const actor = (action: InvoiceRequestHistoryDto['action']): { name: string, avatarUrl: string | null } | null => {
    const entry = history.filter(item => item.action === action).at(-1)
    return entry === undefined ? null : { name: entry.actorName, avatarUrl: entry.actorAvatarUrl ?? null }
  }
  return {
    applicant: detail.value === null
      ? null
      : { name: detail.value.creatorName, avatarUrl: detail.value.creatorAvatarUrl ?? null },
    notifier: actor('NOTIFY'),
    uploader: actor('UPLOAD_DOCUMENT'),
    settler: actor('SETTLE'),
  }
})
</script>

<template>
  <QsGenericDrawer
    :model-value="modelValue"
    :title="t('invoiceRequest.detailTitle')"
    :description="detail === null ? undefined : `${detail.invoiceNo} · ${detail.buyerName}`"
    size="xl"
    :loading="loading"
    :error="error"
    @update:model-value="emit('update:modelValue', $event)"
    @closed="emit('closed')"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:receipt-text" class="size-5" aria-hidden="true" />
    </template>
    <template v-if="detail !== null && !loading && error === null" #header-extra>
      <FaTag variant="outline" class="qs-type-status-tag whitespace-nowrap" :class="statusTagClass(detail.status)">
        {{ t(`invoiceRequest.status.${detail.status}`) }}
      </FaTag>
    </template>
    <template #error-actions>
      <FaButton variant="outline" size="sm" @click="load">
        <FaIcon name="i-lucide:refresh-cw" class="size-4" aria-hidden="true" />
        {{ t('invoiceRequest.detail.retry') }}
      </FaButton>
    </template>

    <div v-if="detail !== null && error === null" class="space-y-5">
      <FaAlert
        v-if="detail.duplicateSuspected === true"
        icon="i-lucide:triangle-alert"
        :title="t('invoiceRequest.duplicate.title')"
        class="text-amber-700 border-amber-500/30 bg-amber-500/5 dark:text-amber-300"
      >
        <template #description>
          <p class="m-0">
            {{ t('invoiceRequest.duplicate.description') }}
          </p>
          <ul v-if="detail.duplicateSuspects?.length" class="m-0 mt-2 pl-4 space-y-1">
            <li v-for="suspect in detail.duplicateSuspects" :key="suspect.invoiceNo">
              {{ t('invoiceRequest.duplicate.item', {
                invoiceNo: suspect.invoiceNo,
                status: t(`invoiceRequest.status.${suspect.status}`),
                date: suspect.createdAt.slice(0, 10),
              }) }}
            </li>
          </ul>
        </template>
      </FaAlert>
      <section class="p-4 border border-border rounded-xl bg-background min-w-0 space-y-4 sm:p-5">
        <header class="flex gap-2.5 items-center">
          <span class="text-muted-foreground rounded-lg bg-muted/60 flex shrink-0 size-8 items-center justify-center">
            <FaIcon name="i-lucide:clipboard-list" class="size-4" aria-hidden="true" />
          </span>
          <h3 class="qs-type-component-title m-0">
            {{ t('invoiceRequest.detail.sectionBasic') }}
          </h3>
        </header>
        <dl class="m-0 gap-x-6 gap-y-4 grid sm:grid-cols-2">
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('invoiceRequest.detail.node.applicant') }}
            </dt>
            <dd class="m-0 flex flex-col gap-1 items-start">
              <QsPersonDisplay v-if="nodes.applicant !== null" :display-name="nodes.applicant.name" :avatar-url="nodes.applicant.avatarUrl" size="sm" />
              <span v-else class="qs-type-body">—</span>
              <DateTimeDisplay :value="detail.submittedAt" class="text-muted-foreground" />
            </dd>
          </div>
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('invoiceRequest.detail.node.notifier') }}
            </dt>
            <dd class="m-0 flex flex-col gap-1 items-start">
              <QsPersonDisplay v-if="nodes.notifier !== null" :display-name="nodes.notifier.name" :avatar-url="nodes.notifier.avatarUrl" size="sm" />
              <span v-else class="qs-type-body">—</span>
              <DateTimeDisplay :value="detail.notifiedAt" class="text-muted-foreground" />
            </dd>
          </div>
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('invoiceRequest.detail.node.uploader') }}
            </dt>
            <dd class="m-0 flex flex-col gap-1 items-start">
              <QsPersonDisplay v-if="nodes.uploader !== null" :display-name="nodes.uploader.name" :avatar-url="nodes.uploader.avatarUrl" size="sm" />
              <span v-else class="qs-type-body">—</span>
              <DateTimeDisplay :value="detail.documentUploadedAt" class="text-muted-foreground" />
            </dd>
          </div>
          <div class="min-w-0">
            <dt class="qs-type-compact-label mb-1.5">
              {{ t('invoiceRequest.detail.node.settler') }}
            </dt>
            <dd class="m-0 flex flex-col gap-1 items-start">
              <QsPersonDisplay v-if="nodes.settler !== null" :display-name="nodes.settler.name" :avatar-url="nodes.settler.avatarUrl" size="sm" />
              <span v-else class="qs-type-body">—</span>
              <DateTimeDisplay :value="detail.settledAt" class="text-muted-foreground" />
            </dd>
          </div>
        </dl>
      </section>

      <InvoiceRequestInfo :detail="detail">
        <template #salesOrderActions>
          <FaButton
            v-if="canLinkSalesOrder"
            type="button"
            variant="outline"
            size="sm"
            class="min-h-11 sm:min-h-8"
            :disabled="linkSubmitting"
            @click="openLink"
          >
            <FaIcon name="i-lucide:link-2" aria-hidden="true" />
            {{ detail.salesOrderId == null ? t('invoiceRequest.form.salesOrderSelect') : t('invoiceRequest.detail.salesOrderChangeAction') }}
          </FaButton>
          <FaButton
            v-if="canClearSalesOrder"
            type="button"
            variant="outline"
            size="sm"
            class="min-h-11 sm:min-h-8"
            :disabled="linkSubmitting"
            @click="clearConfirmOpen = true"
          >
            {{ t('invoiceRequest.detail.salesOrderClearAction') }}
          </FaButton>
        </template>
      </InvoiceRequestInfo>

      <div class="gap-5 grid min-w-0 lg:grid-cols-2">
        <section class="p-4 border border-border rounded-xl bg-background min-w-0 space-y-4 sm:p-5">
          <header class="flex gap-2.5 items-center">
            <span class="text-muted-foreground rounded-lg bg-muted/60 flex shrink-0 size-8 items-center justify-center">
              <FaIcon name="i-lucide:image" class="size-4" aria-hidden="true" />
            </span>
            <h3 class="qs-type-component-title m-0">
              {{ t('invoiceRequest.detail.document') }}
            </h3>
          </header>
          <FaImagePreview
            v-if="photoUrl !== null"
            :src="photoUrl"
            class="h-80 w-auto"
            :aria-label="t('invoiceRequest.detail.document')"
          />
          <div v-else class="text-muted-foreground px-4 py-10 text-center rounded-xl bg-muted/30 flex flex-col gap-2 items-center justify-center">
            <span class="rounded-full bg-muted flex size-12 items-center justify-center">
              <FaIcon name="i-lucide:camera" class="size-6" aria-hidden="true" />
            </span>
            <p class="qs-type-body-medium m-0">
              {{ t('invoiceRequest.detail.documentNone') }}
            </p>
            <p class="qs-type-meta m-0">
              {{ t('invoiceRequest.detail.documentNoneDescription') }}
            </p>
          </div>
        </section>

        <section class="p-4 border border-border rounded-xl bg-background min-w-0 space-y-4 sm:p-5">
          <header class="flex gap-2.5 items-center">
            <span class="text-muted-foreground rounded-lg bg-muted/60 flex shrink-0 size-8 items-center justify-center">
              <FaIcon name="i-lucide:landmark" class="size-4" aria-hidden="true" />
            </span>
            <h3 class="qs-type-component-title m-0">
              {{ t('invoiceRequest.detail.sectionSettle') }}
            </h3>
          </header>
          <dl v-if="detail.settleAmountCny !== null" class="m-0 gap-x-6 gap-y-4 grid sm:grid-cols-2">
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.approval.settleRate') }}
              </dt>
              <dd class="qs-type-data m-0">
                {{ formatExchangeRate(detail.foreignUnitsPerCnySnapshot) ?? '—' }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.approval.settleAmount') }}
              </dt>
              <dd class="m-0">
                <AmountDisplay :value="detail.settleAmountCny" currency="CNY" :currencies="currencyCatalog.currencies.value" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.detail.settledAt') }}
              </dt>
              <dd class="m-0">
                <DateTimeDisplay :value="detail.settledAt" />
              </dd>
            </div>
          </dl>
          <div v-else class="text-muted-foreground px-4 py-10 text-center rounded-xl bg-muted/30 flex flex-col gap-2 items-center justify-center">
            <span class="rounded-full bg-muted flex size-12 items-center justify-center">
              <FaIcon name="i-lucide:landmark" class="size-6" aria-hidden="true" />
            </span>
            <p class="qs-type-body-medium m-0">
              {{ t('invoiceRequest.detail.settleNone') }}
            </p>
            <p class="qs-type-meta m-0">
              {{ t('invoiceRequest.detail.settleNoneDescription') }}
            </p>
          </div>
        </section>
      </div>

      <section class="p-4 border border-border rounded-xl bg-background min-w-0 space-y-4 sm:p-5">
        <header class="flex gap-2.5 items-center">
          <span class="text-muted-foreground rounded-lg bg-muted/60 flex shrink-0 size-8 items-center justify-center">
            <FaIcon name="i-lucide:history" class="size-4" aria-hidden="true" />
          </span>
          <h3 class="qs-type-component-title m-0">
            {{ t('invoiceRequest.detail.sectionFlow') }}
          </h3>
        </header>
        <ol class="m-0 p-0 list-none divide-border divide-y">
          <li
            v-for="entry in detail.history"
            :key="entry.occurredAt + entry.action"
            class="py-3 flex flex-wrap gap-x-6 gap-y-2 items-baseline justify-between first:pt-0 last:pb-0"
          >
            <div class="flex flex-wrap gap-x-4 gap-y-1 min-w-0 items-baseline">
              <QsPersonDisplay :display-name="entry.actorName" size="sm" :avatar-url="entry.actorAvatarUrl" />
              <span class="qs-type-body text-muted-foreground">{{ t('invoiceRequest.detail.actionVerb') }}</span>
              <span class="qs-type-body-medium">【{{ t(`invoiceRequest.detail.action.${entry.action}`) }}】</span>
              <span class="qs-type-meta px-1.5 py-0.5 rounded bg-muted/60 whitespace-nowrap">{{ statusTransition(entry) }}</span>
            </div>
            <DateTimeDisplay :value="entry.occurredAt" class="text-muted-foreground" />
            <span v-if="entry.reason !== null" class="qs-type-meta basis-full">{{ t('invoiceRequest.action.reasonLabel') }}：{{ entry.reason }}</span>
          </li>
        </ol>
        <p v-if="detail.documentUploadedAt !== null" class="qs-type-meta m-0 flex flex-wrap gap-x-2 gap-y-1 items-baseline">
          <span>{{ t('invoiceRequest.detail.settleableAt') }}</span>
          <DateTimeDisplay :value="detail.settleableAt" class="text-muted-foreground" />
        </p>
      </section>
    </div>

    <template #footer>
      <FaButton variant="outline" class="w-full md:w-auto" @click="close">
        {{ t('invoiceRequest.detail.close') }}
      </FaButton>
    </template>
  </QsGenericDrawer>

  <InvoiceSalesOrderSelectorModal
    :model-value="linkOpen"
    :owner-user-id="detail?.creatorUserId ?? null"
    :selected-order-id="detail?.salesOrderId ?? null"
    :submitting="linkSubmitting"
    :error="linkError"
    @update:model-value="closeLink"
    @confirm="updateSalesOrder($event.id)"
  />

  <QsGenericModal
    v-model="clearConfirmOpen"
    :title="t('invoiceRequest.link.clear')"
    :description="t('invoiceRequest.link.clearConfirm')"
    :submitting="linkSubmitting"
    :error="linkError"
    size="sm"
    @update:model-value="$event ? (clearConfirmOpen = true) : (clearConfirmOpen = false)"
  >
    <template #footer>
      <FaButton type="button" variant="outline" :disabled="linkSubmitting" @click="clearConfirmOpen = false">
        {{ t('invoiceRequest.common.cancel') }}
      </FaButton>
      <FaButton type="button" variant="destructive" :loading="linkSubmitting" :disabled="linkSubmitting" @click="updateSalesOrder(null)">
        {{ t('invoiceRequest.link.clear') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
