<script setup lang="ts">
import type { InvoiceRequestDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRoute, useRouter } from 'vue-router'
import invoiceRequestsApi from '@/api/modules/invoice-requests'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { resolveInvoiceFailureKey } from '../invoice-failure.logic'
import InvoiceRequestInfo from '../invoice-request-info.vue'
import { statusTagClass } from '../invoice-status.logic'

/**
 * 开票审核独立页：通知消息里的「千树DMS链接」直达这里。
 *
 * 页面保留「审核 / 退回 / 取消」三个动作，全部复用既有开票接口与乐观锁；
 * 不再展示复制文案或发群提示。任何动作成功后都显式回到审批列表，
 * 因为从企业微信直达时没有应用内返回历史。
 */
type ReasonMode = 'return' | 'cancel'

const route = useRoute()
const router = useRouter()
const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const toast = useQsToast()

const id = computed(() => typeof route.params.id === 'string' ? route.params.id : '')
const detail = ref<InvoiceRequestDto | null>(null)
const loading = ref(false)
const loadError = ref<string | null>(null)
let loadController: AbortController | null = null

const reviewBusy = ref(false)
const reviewError = ref<string | null>(null)
const reasonMode = ref<ReasonMode | null>(null)
const reason = ref('')
const actionBusy = ref(false)
const actionError = ref<string | null>(null)

const busy = computed(() => reviewBusy.value || actionBusy.value)
const isImported = computed(() => (detail.value?.submittedOnBehalfByUserId ?? null) !== null)
const canReviewAction = computed(() => detail.value?.status === 'PENDING_REVIEW' && auth('invoice-requests:review'))
const canReturnAction = computed(() => detail.value?.status === 'PENDING_REVIEW' && auth('invoice-requests:return') && !isImported.value)
const canCancelAction = computed(() => detail.value !== null
  && !['SETTLED', 'CANCELLED'].includes(detail.value.status)
  && auth('invoice-requests:cancel'))

const reasonTitle = computed(() => reasonMode.value === 'cancel'
  ? t('invoiceRequest.action.cancel')
  : t('invoiceRequest.action.return'))
const reasonBody = computed(() => {
  if (reasonMode.value !== 'cancel') {
    return t('invoiceRequest.approval.returnBody')
  }
  return t(detail.value?.documentMediaAssetId === null
    ? 'invoiceRequest.approval.cancelBody'
    : 'invoiceRequest.approval.cancelBodyIssued')
})

async function load(): Promise<void> {
  const requestId = id.value
  if (requestId === '') {
    loadError.value = t('invoiceRequest.error.notFound')
    return
  }
  loadController?.abort()
  const current = new AbortController()
  loadController = current
  const epoch = account.authEpoch
  loading.value = true
  loadError.value = null
  try {
    const { data } = await invoiceRequestsApi.get(requestId, current.signal)
    // 身份切换后到达的旧响应必须丢弃，避免把上一个身份可见的数据留在页面上。
    if (current.signal.aborted || epoch !== account.authEpoch) {
      return
    }
    detail.value = data
  }
  catch (error) {
    if (!current.signal.aborted) {
      loadError.value = t(resolveInvoiceFailureKey(error))
    }
  }
  finally {
    if (loadController === current) {
      loadController = null
      loading.value = false
    }
  }
}

function goBack(): void {
  void router.push({ name: 'qsFinanceInvoicesApproval' })
}

async function approve(): Promise<void> {
  const request = detail.value
  if (request === null || !canReviewAction.value || reviewBusy.value) {
    return
  }
  reviewBusy.value = true
  reviewError.value = null
  let succeeded = false
  try {
    await invoiceRequestsApi.notify(request.id, { expectedVersion: request.version }, new AbortController().signal)
    succeeded = true
  }
  catch (error) {
    reviewError.value = t(resolveInvoiceFailureKey(error))
  }
  finally {
    reviewBusy.value = false
  }
  if (succeeded) {
    toast.success(t('invoiceRequest.approval.reviewDone'))
    goBack()
  }
}

function openReason(mode: ReasonMode): void {
  if (busy.value) {
    return
  }
  reasonMode.value = mode
  reason.value = ''
  actionError.value = null
}

function setReasonOpen(open: boolean): void {
  if (!open && !actionBusy.value) {
    reasonMode.value = null
  }
}

async function submitReason(): Promise<void> {
  const request = detail.value
  const mode = reasonMode.value
  if (request === null || mode === null || actionBusy.value || reason.value.trim() === '') {
    return
  }
  actionBusy.value = true
  actionError.value = null
  let succeeded = false
  try {
    const signal = new AbortController().signal
    if (mode === 'return') {
      await invoiceRequestsApi.requestReturn(request.id, { reason: reason.value.trim(), expectedVersion: request.version }, signal)
    }
    else {
      await invoiceRequestsApi.cancel(request.id, { reason: reason.value.trim(), expectedVersion: request.version }, signal)
    }
    succeeded = true
  }
  catch (error) {
    actionError.value = t(resolveInvoiceFailureKey(error))
  }
  finally {
    actionBusy.value = false
  }
  if (succeeded) {
    toast.success(t(mode === 'return' ? 'invoiceRequest.approval.returnDone' : 'invoiceRequest.approval.cancelDone'))
    reasonMode.value = null
    goBack()
  }
}

watch(id, () => {
  detail.value = null
  reviewError.value = null
  reasonMode.value = null
  void load()
})

onMounted(() => {
  void load()
})

onBeforeUnmount(() => {
  loadController?.abort()
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader
      :title="t('invoiceRequest.reviewPage.title')"
      :description="detail === null ? t('invoiceRequest.reviewPage.description') : `${detail.invoiceNo} · ${detail.buyerName}`"
    >
      <div class="flex flex-wrap gap-2">
        <FaButton
          type="button"
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="busy"
          @click="goBack"
        >
          <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />
          {{ t('invoiceRequest.reviewPage.backToList') }}
        </FaButton>
        <FaButton
          type="button"
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="busy"
          :loading="loading"
          @click="load"
        >
          <FaIcon name="i-lucide:refresh-cw" aria-hidden="true" />{{ t('invoiceRequest.reviewPage.refresh') }}
        </FaButton>
        <FaButton
          v-if="detail !== null && canReviewAction"
          type="button"
          class="min-h-11 sm:min-h-9"
          :loading="reviewBusy"
          :disabled="busy && !reviewBusy"
          data-testid="invoice-review-approve"
          @click="approve"
        >
          {{ t('invoiceRequest.action.approve') }}
        </FaButton>
        <FaButton
          v-if="detail !== null && canReturnAction"
          type="button"
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="busy"
          data-testid="invoice-review-return"
          @click="openReason('return')"
        >
          {{ t('invoiceRequest.action.return') }}
        </FaButton>
        <FaButton
          v-if="detail !== null && canCancelAction"
          type="button"
          variant="outline"
          class="text-destructive min-h-11 sm:min-h-9"
          :disabled="busy"
          data-testid="invoice-review-cancel"
          @click="openReason('cancel')"
        >
          {{ t('invoiceRequest.action.cancel') }}
        </FaButton>
      </div>
    </FaPageHeader>

    <FaPageMain class="min-w-0" :aria-busy="loading">
      <div v-if="loading && detail === null" role="status" class="text-muted-foreground py-12 flex gap-3 items-center justify-center">
        <FaIcon name="i-lucide:loader-circle" class="size-5 animate-spin" aria-hidden="true" />{{ t('invoiceRequest.reviewPage.loading') }}
      </div>
      <FaEmpty v-else-if="loadError !== null && detail === null" icon="i-lucide:triangle-alert" :title="t('invoiceRequest.detail.loadFailed')" :description="loadError" class="py-12">
        <FaButton type="button" variant="outline" @click="load">
          {{ t('invoiceRequest.detail.retry') }}
        </FaButton>
      </FaEmpty>

      <div v-else-if="detail !== null" class="space-y-5">
        <FaAlert v-if="reviewError !== null" variant="destructive" icon="i-lucide:circle-alert" :title="reviewError" role="alert" />

        <section class="p-4 border border-border rounded-xl bg-muted/15 flex flex-wrap gap-x-6 gap-y-3 min-w-0 items-center justify-between sm:p-5">
          <div class="flex flex-wrap gap-3 min-w-0 items-center">
            <span class="qs-type-data-emphasis break-all">{{ detail.invoiceNo }}</span>
            <FaTag variant="outline" class="qs-type-status-tag" :class="statusTagClass(detail.status)">
              {{ t(`invoiceRequest.status.${detail.status}`) }}
            </FaTag>
          </div>
          <div class="text-sm text-muted-foreground flex flex-wrap gap-x-5 gap-y-2 items-center">
            <span class="flex gap-1.5 items-center">
              {{ t('invoiceRequest.column.submitter') }}：
              <QsPersonDisplay :display-name="detail.creatorName" size="sm" :avatar-url="detail.creatorAvatarUrl" />
            </span>
            <span class="flex gap-1.5 items-center">
              {{ t('invoiceRequest.column.submittedAt') }}：<DateTimeDisplay :value="detail.submittedAt" />
            </span>
          </div>
        </section>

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

        <InvoiceRequestInfo :detail="detail" />
      </div>
    </FaPageMain>

    <QsGenericModal
      :model-value="reasonMode !== null"
      :title="reasonTitle"
      :description="reasonBody"
      size="md"
      :submitting="actionBusy"
      :dismiss-on-escape="!actionBusy"
      :dismiss-on-overlay="!actionBusy"
      @update:model-value="setReasonOpen"
    >
      <FaAlert v-if="actionError !== null" variant="destructive" icon="i-lucide:circle-alert" :title="actionError" role="alert" class="mb-4" />
      <label class="flex flex-col gap-1.5">
        <span class="qs-type-meta text-muted-foreground">{{ t('invoiceRequest.action.reasonLabel') }}</span>
        <FaTextarea
          v-model="reason"
          maxlength="500"
          :rows="4"
          :disabled="actionBusy"
          :placeholder="t('invoiceRequest.action.reasonPlaceholder')"
          :aria-label="t('invoiceRequest.action.reasonLabel')"
        />
        <span class="qs-type-meta text-muted-foreground text-right">{{ reason.length }} / 500</span>
      </label>
      <template #footer>
        <FaButton type="button" variant="outline" :disabled="actionBusy" @click="setReasonOpen(false)">
          {{ t('invoiceRequest.common.cancel') }}
        </FaButton>
        <FaButton
          type="button"
          :variant="reasonMode === 'cancel' ? 'destructive' : 'default'"
          :loading="actionBusy"
          :disabled="actionBusy || reason.trim() === ''"
          @click="submitReason"
        >
          {{ t('invoiceRequest.common.confirm') }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
</template>
