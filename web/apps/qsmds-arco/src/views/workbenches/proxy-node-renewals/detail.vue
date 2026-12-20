<script setup lang="ts">
import type { RenewalImageUploadFile } from '../network-ads/proxy-node-renewals/use-renewal-image-upload'
import type { ProxyNodeRenewalDto } from '@/api/generated/types.gen'
import type { MoneyAmount } from '@/components/base/MoneyInput/logic'
import { getApiClientFailureMessage } from '@/api/errors'
import proxyNodeRenewalsApi from '@/api/modules/proxy-node-renewals'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import MoneyInput from '@/components/base/MoneyInput/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import {
  formatProxyNodeRenewalExpiry,
  proxyNodeRenewalNodeAddress,
  proxyNodeRenewalProofUrl,
  proxyNodeRenewalQrUrl,
  proxyNodeRenewalStatusMeta,
  resolveProxyNodeRenewalCountryLabel,
  resolveProxyNodeRenewalSourceKey,
  resolveProxyNodeRenewalTypeLabel,
} from '../network-ads/proxy-node-renewals/logic'
import RenewalImageUpload from '../network-ads/proxy-node-renewals/renewal-image-upload.vue'
import ReasonModal from './reason-modal.vue'

defineOptions({ name: 'FinanceProxyNodeRenewalDetail' })

const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const route = useRoute()
const router = useRouter()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const active = ref(false)
const canRead = computed(() => auth('proxy-node-renewals:read'))
const canPay = computed(() => auth('proxy-node-renewals:pay'))
const enabled = computed(() => active.value && account.authState === 'authenticated' && canRead.value)
const id = computed(() => typeof route.params.id === 'string' ? route.params.id : '')
const renewal = shallowRef<ProxyNodeRenewalDto | null>(null)
const loading = ref(false)
const loadError = ref('')
const renewalCost = ref<MoneyAmount>(null)
const renewalCostCurrency = ref<string | null>('CNY')
const proofMediaAssetId = ref<string | null>(null)
const uploading = ref(false)
const paying = ref(false)
const payError = ref('')
const rejectOpen = ref(false)
const rejectReasonError = ref('')
const rejecting = ref(false)
const voidOpen = ref(false)
const voidReasonError = ref('')
const voiding = ref(false)
const paymentCodeMediaAssetId = ref<string | null>(null)
const paymentCodeError = ref('')
const supplementing = ref(false)
const uploadingCode = ref(false)
let controller: AbortController | null = null

const locked = computed(() => (
  uploading.value
  || uploadingCode.value
  || paying.value
  || supplementing.value
  || rejecting.value
  || voiding.value
))

const renewalCostCurrencies = computed(() => {
  const descriptor = currencyCatalog.currencies.value.find(currency => currency.code === 'CNY')
  return [{
    code: 'CNY',
    enabled: true,
    minorUnit: descriptor?.minorUnit ?? 2,
    name: descriptor?.name ?? 'CNY',
    symbol: descriptor?.symbol ?? null,
  }]
})
const statusMeta = computed(() => renewal.value === null ? null : proxyNodeRenewalStatusMeta(renewal.value.status))
const qrItems = computed(() => {
  const row = renewal.value
  const qr = row?.paymentQr
  if (row == null || qr == null) {
    return []
  }
  const src = proxyNodeRenewalQrUrl(row.id, 'finance')
  return [{ alt: t('proxyNodeRenewal.field.paymentQr'), key: qr.mediaAssetId, src, previewSrc: src, tooltip: qr.fileName }]
})
const proofItems = computed(() => renewal.value?.payment?.proof == null
  ? []
  : [{
      alt: t('proxyNodeRenewal.detail.paymentProof'),
      key: renewal.value.payment.proof.mediaAssetId,
      src: proxyNodeRenewalProofUrl(renewal.value.id, 'finance'),
      previewSrc: proxyNodeRenewalProofUrl(renewal.value.id, 'finance'),
      tooltip: renewal.value.payment.proof.fileName,
    }])

const canSubmitPayment = computed(() => (
  canPay.value
  && renewal.value?.status === 'PENDING'
  && !paying.value
  && !uploading.value
  && renewalCost.value !== null
  && renewalCost.value.trim().length > 0
  && proofMediaAssetId.value !== null
))
const canSubmitPaymentCode = computed(() => (
  canPay.value
  && renewal.value?.status === 'PENDING_PAYMENT_CODE'
  && !supplementing.value
  && !uploadingCode.value
  && paymentCodeMediaAssetId.value !== null
))

const uploadProof: RenewalImageUploadFile = async (file, signal) => {
  const response = await proxyNodeRenewalsApi.uploadProof(id.value, file, signal)
  return { mediaAssetId: response.data.mediaAssetId }
}
const uploadPaymentCode: RenewalImageUploadFile = async (file, signal) => {
  const response = await proxyNodeRenewalsApi.uploadPaymentCode(file, signal)
  return { mediaAssetId: response.data.mediaAssetId }
}

async function submitPaymentCode(): Promise<void> {
  const row = renewal.value
  if (!canSubmitPaymentCode.value || row === null || paymentCodeMediaAssetId.value === null) {
    return
  }
  supplementing.value = true
  paymentCodeError.value = ''
  const request = new AbortController()
  try {
    const response = await proxyNodeRenewalsApi.supplementPaymentCode(
      row.id,
      { paymentQrMediaAssetId: paymentCodeMediaAssetId.value, expectedVersion: row.version },
      request.signal,
    )
    renewal.value = response.data
    paymentCodeMediaAssetId.value = null
    toast.success(t('proxyNodeRenewal.toast.paymentCodeSubmitted'))
  }
  catch (failure) {
    paymentCodeError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.paymentCode'))
  }
  finally {
    supplementing.value = false
  }
}

async function load(): Promise<void> {
  controller?.abort()
  if (!enabled.value || id.value.length === 0) {
    loading.value = false
    return
  }
  const request = new AbortController()
  controller = request
  loading.value = true
  loadError.value = ''
  payError.value = ''
  const requestEpoch = account.authEpoch
  try {
    const response = await proxyNodeRenewalsApi.get(id.value, request.signal)
    if (current(request, requestEpoch)) {
      renewal.value = response.data
      renewalCost.value = response.data.payment?.renewalCostCny ?? null
    }
  }
  catch (failure) {
    if (current(request, requestEpoch)) {
      renewal.value = null
      loadError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.loadDetail'))
    }
  }
  finally {
    if (controller === request) {
      loading.value = false
      controller = null
    }
  }
}

function current(request: AbortController, requestEpoch: number): boolean {
  return !request.signal.aborted && controller === request && enabled.value && account.authEpoch === requestEpoch
}

async function submitPayment(): Promise<void> {
  const row = renewal.value
  if (!canSubmitPayment.value || row === null) {
    return
  }
  paying.value = true
  payError.value = ''
  const request = new AbortController()
  try {
    const response = await proxyNodeRenewalsApi.pay(row.id, {
      renewalCostCny: renewalCost.value!,
      paymentProofMediaAssetId: proofMediaAssetId.value!,
      expectedVersion: row.version,
    }, request.signal)
    renewal.value = response.data
    renewalCost.value = response.data.payment?.renewalCostCny ?? null
    toast.success(t('proxyNodeRenewal.toast.paid'))
  }
  catch (failure) {
    payError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.pay'))
  }
  finally {
    paying.value = false
  }
}

async function submitReject(reason: string): Promise<void> {
  const row = renewal.value
  if (row === null || rejecting.value) {
    return
  }
  rejecting.value = true
  rejectReasonError.value = ''
  const request = new AbortController()
  try {
    const response = await proxyNodeRenewalsApi.reject(row.id, { expectedVersion: row.version, reason }, request.signal)
    renewal.value = response.data
    rejectOpen.value = false
    toast.success(t('proxyNodeRenewal.toast.rejected'))
  }
  catch (failure) {
    rejectReasonError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.reject'))
  }
  finally {
    rejecting.value = false
  }
}

async function submitVoid(reason: string): Promise<void> {
  const row = renewal.value
  if (row === null || voiding.value) {
    return
  }
  voiding.value = true
  voidReasonError.value = ''
  const request = new AbortController()
  try {
    const response = await proxyNodeRenewalsApi.void(row.id, { expectedVersion: row.version, reason }, request.signal)
    renewal.value = response.data
    voidOpen.value = false
    toast.success(t('proxyNodeRenewal.toast.voided'))
  }
  catch (failure) {
    voidReasonError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.void'))
  }
  finally {
    voiding.value = false
  }
}

watch(() => [enabled.value, id.value, account.authEpoch] as const, () => {
  void load()
}, { immediate: true })

onMounted(() => {
  active.value = true
})
onActivated(() => {
  active.value = true
})
onDeactivated(() => {
  active.value = false
  controller?.abort()
  controller = null
})
onBeforeUnmount(() => {
  active.value = false
  controller?.abort()
  controller = null
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('proxyNodeRenewal.detail.financeTitle')" :description="t('proxyNodeRenewal.detail.financeDescription')">
      <div class="flex flex-wrap gap-2">
        <FaButton
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="locked"
          @click="router.push({ name: 'qsFinanceRealtimeProxyNodeRenewals' })"
        >
          <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />
          {{ t('proxyNodeRenewal.action.backToList') }}
        </FaButton>
        <FaButton variant="outline" class="min-h-11 sm:min-h-9" :disabled="locked" :loading="loading" @click="load">
          <FaIcon name="i-lucide:refresh-cw" aria-hidden="true" />{{ t('proxyNodeRenewal.action.refresh') }}
        </FaButton>
      </div>
    </FaPageHeader>

    <FaPageMain class="min-w-0" :aria-busy="loading">
      <FaEmpty v-if="!canRead" icon="i-lucide:shield-alert" :title="t('proxyNodeRenewal.error.noPermission')" class="py-12" />
      <div v-else-if="loading && renewal === null" role="status" class="text-muted-foreground py-12 flex gap-3 items-center justify-center">
        <FaIcon name="i-lucide:loader-circle" class="size-5 animate-spin" aria-hidden="true" />{{ t('proxyNodeRenewal.loading') }}
      </div>
      <FaEmpty v-else-if="loadError && renewal === null" icon="i-lucide:triangle-alert" :title="t('proxyNodeRenewal.error.loadDetail')" :description="loadError" class="py-12">
        <FaButton variant="outline" @click="load">
          {{ t('proxyNodeRenewal.action.retry') }}
        </FaButton>
      </FaEmpty>

      <div v-else-if="renewal" class="gap-5 grid min-w-0 xl:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <section class="p-5 border border-border rounded-xl bg-muted/25 min-w-0 lg:p-6">
          <header class="mb-5 flex flex-wrap gap-3 items-start justify-between">
            <div class="min-w-0">
              <p class="qs-type-meta text-muted-foreground m-0">
                {{ t('proxyNodeRenewal.field.renewalNo') }}
              </p>
              <h2 class="text-xl qs-type-data-emphasis leading-7 m-0 mt-1 select-all break-all">
                {{ renewal.renewalNo }}
              </h2>
            </div>
            <span v-if="statusMeta" class="qs-type-tag px-2 py-0.5 border rounded-md" :class="statusMeta.tagClass">
              {{ t(statusMeta.labelKey) }}
            </span>
          </header>

          <dl class="m-0 gap-x-6 gap-y-5 grid grid-cols-2 max-sm:grid-cols-1">
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.nodeHost') }}
              </dt>
              <dd class="qs-type-data m-0 break-all">
                {{ proxyNodeRenewalNodeAddress(renewal.node) }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.nodeSource') }}
              </dt>
              <dd class="qs-type-body-medium m-0">
                {{ t(resolveProxyNodeRenewalSourceKey(renewal.node.source)) }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.countryName') }}
              </dt>
              <dd class="qs-type-body-medium m-0">
                {{ resolveProxyNodeRenewalCountryLabel(renewal.node) }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.nodeType') }}
              </dt>
              <dd class="qs-type-body-medium m-0">
                {{ resolveProxyNodeRenewalTypeLabel(renewal.node.ipType) }} · {{ renewal.node.ipVersion }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.nodeExpiresAt') }}
              </dt>
              <dd class="qs-type-body-medium m-0 tabular-nums">
                {{ formatProxyNodeRenewalExpiry(renewal.node.expiresAt) }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.applicant') }}
              </dt>
              <dd class="m-0">
                <QsPersonDisplay :display-name="renewal.applicant.name" size="sm" :avatar-url="renewal.applicant.avatarUrl" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">
                {{ t('proxyNodeRenewal.field.submittedAt') }}
              </dt>
              <dd class="m-0">
                <DateTimeDisplay :value="renewal.submittedAt" format="datetime" />
              </dd>
            </div>
          </dl>

          <section v-if="renewal.paymentQr" class="mt-6 pt-5 border-t border-border">
            <h3 class="qs-type-component-title m-0 mb-3">
              {{ t('proxyNodeRenewal.field.paymentQr') }}
            </h3>
            <ImageGroup :items="qrItems" :max-count="1" size="lg" />
          </section>

          <section v-if="renewal.payment" class="mt-6 pt-5 border-t border-border">
            <h3 class="qs-type-component-title m-0 mb-3">
              {{ t('proxyNodeRenewal.detail.payment') }}
            </h3>
            <dl class="m-0 gap-x-6 gap-y-4 grid grid-cols-2 max-sm:grid-cols-1">
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">
                  {{ t('proxyNodeRenewal.field.renewalCostCny') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="renewal.payment.renewalCostCny" currency="CNY" :currencies="currencyCatalog.currencies.value" />
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">
                  {{ t('proxyNodeRenewal.field.paidAt') }}
                </dt>
                <dd class="m-0">
                  <DateTimeDisplay :value="renewal.payment.paidAt" format="datetime" />
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">
                  {{ t('proxyNodeRenewal.field.paidBy') }}
                </dt>
                <dd class="m-0">
                  <QsPersonDisplay :display-name="renewal.payment.paidBy.name" size="sm" :avatar-url="renewal.payment.paidBy.avatarUrl" />
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">
                  {{ t('proxyNodeRenewal.field.fundBatchNo') }}
                </dt>
                <dd class="qs-type-data-mono m-0 break-all">
                  {{ renewal.payment.fundPostingBatchNo ?? t('proxyNodeRenewal.detail.noValue') }}
                </dd>
              </div>
            </dl>
            <div class="mt-4">
              <ImageGroup :items="proofItems" :max-count="1" size="lg" />
            </div>
          </section>
        </section>

        <section class="p-5 border border-border rounded-xl min-w-0 lg:p-6">
          <template v-if="renewal.status === 'PENDING_PAYMENT_CODE'">
            <h2 class="qs-type-section-title m-0 mb-4">
              {{ t('proxyNodeRenewal.detail.paymentCodeTitle') }}
            </h2>
            <FaAlert :description="t('proxyNodeRenewal.detail.paymentCodeDescription')" class="mb-4" />
            <FaAlert v-if="!canPay" :description="t('proxyNodeRenewal.error.noPayPermission')" class="mb-4" />
            <FaAlert v-if="paymentCodeError" :description="paymentCodeError" variant="destructive" class="mb-4" role="alert" />
            <div class="flex flex-col gap-1.5">
              <span class="qs-type-meta text-muted-foreground">{{ t('proxyNodeRenewal.detail.paymentCode') }}</span>
              <RenewalImageUpload
                :key="`${renewal.id}-payment-code`"
                v-model="paymentCodeMediaAssetId"
                :enabled="canPay && renewal.status === 'PENDING_PAYMENT_CODE'"
                :disabled="supplementing"
                :upload="uploadPaymentCode"
                :label="t('proxyNodeRenewal.detail.paymentCode')"
                :hint="t('proxyNodeRenewal.detail.paymentCodeHint')"
                @busy-change="uploadingCode = $event"
              />
            </div>
            <div class="mt-5 flex justify-end">
              <FaButton
                type="button"
                class="min-h-11 sm:min-h-9"
                :loading="supplementing"
                :disabled="!canSubmitPaymentCode"
                @click="submitPaymentCode"
              >
                {{ t('proxyNodeRenewal.action.submitPaymentCode') }}
              </FaButton>
            </div>
          </template>

          <template v-if="renewal.status === 'PENDING'">
            <h2 class="qs-type-section-title m-0 mb-4">
              {{ t('proxyNodeRenewal.detail.paySectionTitle') }}
            </h2>
            <FaAlert v-if="!canPay" :description="t('proxyNodeRenewal.error.noPayPermission')" class="mb-4" />
            <FaAlert v-if="payError" :description="payError" variant="destructive" class="mb-4" role="alert" />
            <div class="gap-4 grid">
              <div class="flex flex-col gap-1.5">
                <span class="qs-type-meta text-muted-foreground">{{ t('proxyNodeRenewal.field.renewalCostCny') }}</span>
                <MoneyInput
                  v-model="renewalCost"
                  v-model:currency="renewalCostCurrency"
                  :currencies="renewalCostCurrencies"
                  :currency-selectable="false"
                  :disabled="!canPay || paying"
                  min="0.01"
                  autocomplete="off"
                  :aria-label="t('proxyNodeRenewal.field.renewalCostCny')"
                />
                <span class="qs-type-meta text-muted-foreground">{{ t('proxyNodeRenewal.financePageDescription') }}</span>
              </div>

              <div class="flex flex-col gap-1.5">
                <span class="qs-type-meta text-muted-foreground">{{ t('proxyNodeRenewal.detail.paymentProof') }}</span>
                <RenewalImageUpload
                  :key="renewal.id"
                  v-model="proofMediaAssetId"
                  :enabled="canPay && renewal.status === 'PENDING'"
                  :disabled="paying"
                  :upload="uploadProof"
                  :label="t('proxyNodeRenewal.detail.paymentProof')"
                  :hint="t('proxyNodeRenewal.detail.paymentProofHint')"
                  @busy-change="uploading = $event"
                />
              </div>
            </div>

            <div class="mt-5 flex flex-wrap gap-2 justify-end">
              <FaButton
                type="button"
                variant="outline"
                class="min-h-11 sm:min-h-9"
                :disabled="!canPay || paying"
                @click="rejectOpen = true"
              >
                {{ t('proxyNodeRenewal.action.reject') }}
              </FaButton>
              <FaButton
                type="button"
                class="min-h-11 sm:min-h-9"
                :loading="paying"
                :disabled="!canSubmitPayment"
                @click="submitPayment"
              >
                {{ t('proxyNodeRenewal.action.submitPayment') }}
              </FaButton>
            </div>
          </template>

          <template v-else-if="renewal.status !== 'PENDING_PAYMENT_CODE'">
            <h2 class="qs-type-section-title m-0 mb-4">
              {{ t('proxyNodeRenewal.detail.resultTitle') }}
            </h2>
            <FaAlert v-if="renewal.reject" variant="destructive" :title="t('proxyNodeRenewal.detail.rejected')" :description="renewal.reject.reason" />
            <FaAlert v-else-if="renewal.void" :title="t('proxyNodeRenewal.detail.voided')" :description="renewal.void.reason" />
            <FaAlert v-else-if="renewal.withdrawnAt" :title="t('proxyNodeRenewal.detail.withdrawn')" />
            <template v-else-if="renewal.payment">
              <p class="qs-type-body text-muted-foreground m-0 mb-4">
                {{ t('proxyNodeRenewal.detail.paidHint') }}
              </p>
              <div class="mb-4 flex flex-wrap gap-2 justify-end">
                <FaButton
                  type="button"
                  variant="destructive"
                  class="min-h-11 sm:min-h-9"
                  :disabled="!canPay || voiding"
                  @click="voidOpen = true"
                >
                  {{ t('proxyNodeRenewal.action.void') }}
                </FaButton>
              </div>
            </template>
          </template>
        </section>
      </div>
    </FaPageMain>

    <ReasonModal
      v-model="rejectOpen"
      :title="t('proxyNodeRenewal.action.reject')"
      :description="t('proxyNodeRenewal.detail.rejectDescription')"
      :label="t('proxyNodeRenewal.field.rejectReason')"
      :confirm-label="t('proxyNodeRenewal.action.reject')"
      :submitting="rejecting"
      :error="rejectReasonError || null"
      @confirm="submitReject"
    />
    <ReasonModal
      v-model="voidOpen"
      :title="t('proxyNodeRenewal.action.void')"
      :description="t('proxyNodeRenewal.detail.voidDescription')"
      :label="t('proxyNodeRenewal.field.voidReason')"
      :confirm-label="t('proxyNodeRenewal.action.void')"
      :submitting="voiding"
      :error="voidReasonError || null"
      @confirm="submitVoid"
    />
  </div>
</template>
