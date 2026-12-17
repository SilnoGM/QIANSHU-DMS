<script setup lang="ts">
import type { ProxyNodeRenewalDto } from '@/api/generated/types.gen'
import { getApiClientFailureMessage } from '@/api/errors'
import proxyNodeRenewalsApi from '@/api/modules/proxy-node-renewals'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericDrawer from '@/components/business/QsGenericDrawer/index.vue'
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
} from './logic'

defineOptions({ name: 'ProxyNodeRenewalDetailDrawer' })

const props = defineProps<{
  modelValue: boolean
  renewal: ProxyNodeRenewalDto | null
}>()

const emit = defineEmits<{
  'changed': [renewal: ProxyNodeRenewalDto]
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const withdrawing = ref(false)
const withdrawError = ref('')

const statusMeta = computed(() => props.renewal === null ? null : proxyNodeRenewalStatusMeta(props.renewal.status))
const canWithdraw = computed(() => props.renewal?.status === 'PENDING_PAYMENT_CODE' || props.renewal?.status === 'PENDING')
const qrItems = computed(() => {
  const renewal = props.renewal
  const qr = renewal?.paymentQr
  if (renewal == null || qr == null) {
    return []
  }
  const src = proxyNodeRenewalQrUrl(renewal.id, 'self')
  return [{ alt: t('proxyNodeRenewal.field.paymentQr'), key: qr.mediaAssetId, src, previewSrc: src, tooltip: qr.fileName }]
})
const proofItems = computed(() => props.renewal?.payment?.proof == null
  ? []
  : [{
      alt: t('proxyNodeRenewal.detail.paymentProof'),
      key: props.renewal.payment.proof.mediaAssetId,
      src: proxyNodeRenewalProofUrl(props.renewal.id, 'self'),
      previewSrc: proxyNodeRenewalProofUrl(props.renewal.id, 'self'),
      tooltip: props.renewal.payment.proof.fileName,
    }])

watch(() => props.modelValue, (open) => {
  if (open) {
    withdrawError.value = ''
  }
})

async function withdraw(): Promise<void> {
  const renewal = props.renewal
  if (renewal === null || withdrawing.value || !canWithdraw.value) {
    return
  }
  withdrawing.value = true
  withdrawError.value = ''
  const controller = new AbortController()
  try {
    const response = await proxyNodeRenewalsApi.withdraw(
      renewal.id,
      { expectedVersion: renewal.version },
      controller.signal,
    )
    emit('changed', response.data)
    toast.success(t('proxyNodeRenewal.toast.withdrawn'))
  }
  catch (failure) {
    withdrawError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.withdraw'))
  }
  finally {
    withdrawing.value = false
  }
}

function close(): void {
  emit('update:modelValue', false)
}
</script>

<template>
  <QsGenericDrawer
    :model-value="modelValue"
    :title="t('proxyNodeRenewal.detail.title')"
    :description="renewal?.renewalNo ?? undefined"
    size="lg"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div v-if="renewal !== null" class="gap-5 grid">
      <section class="p-4 border border-border rounded-xl bg-muted/25">
        <div class="mb-3 flex flex-wrap gap-2 items-center justify-between">
          <span v-if="statusMeta" class="qs-type-tag px-2 py-0.5 border rounded-md" :class="statusMeta.tagClass">
            {{ t(statusMeta.labelKey) }}
          </span>
          <span class="font-qs-data-mono qs-type-meta">{{ renewal.renewalNo }}</span>
        </div>
        <dl class="m-0 gap-x-6 gap-y-3 grid grid-cols-2 max-sm:grid-cols-1">
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.nodeHost') }}
            </dt>
            <dd class="qs-type-data m-0 break-all">
              {{ proxyNodeRenewalNodeAddress(renewal.node) }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.nodeSource') }}
            </dt>
            <dd class="qs-type-body-medium m-0">
              {{ t(resolveProxyNodeRenewalSourceKey(renewal.node.source)) }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.countryName') }}
            </dt>
            <dd class="qs-type-body-medium m-0">
              {{ resolveProxyNodeRenewalCountryLabel(renewal.node) }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.nodeType') }}
            </dt>
            <dd class="qs-type-body-medium m-0">
              {{ resolveProxyNodeRenewalTypeLabel(renewal.node.ipType) }} · {{ renewal.node.ipVersion }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.nodeExpiresAt') }}
            </dt>
            <dd class="qs-type-body-medium m-0 tabular-nums">
              {{ formatProxyNodeRenewalExpiry(renewal.node.expiresAt) }}
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.applicant') }}
            </dt>
            <dd class="m-0">
              <QsPersonDisplay :display-name="renewal.applicant.name" size="sm" :avatar-url="renewal.applicant.avatarUrl" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.submittedAt') }}
            </dt>
            <dd class="m-0">
              <DateTimeDisplay :value="renewal.submittedAt" format="datetime" />
            </dd>
          </div>
        </dl>
      </section>

      <section v-if="renewal.paymentQr">
        <h3 class="qs-type-component-title m-0 mb-3">
          {{ t('proxyNodeRenewal.field.paymentQr') }}
        </h3>
        <ImageGroup :items="qrItems" :max-count="1" size="lg" />
      </section>

      <section v-if="renewal.payment">
        <h3 class="qs-type-component-title m-0 mb-3">
          {{ t('proxyNodeRenewal.detail.payment') }}
        </h3>
        <dl class="m-0 mb-3 gap-x-6 gap-y-3 grid grid-cols-2 max-sm:grid-cols-1">
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.renewalCostCny') }}
            </dt>
            <dd class="m-0">
              <AmountDisplay :value="renewal.payment.renewalCostCny" currency="CNY" :currencies="currencyCatalog.currencies.value" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.paidAt') }}
            </dt>
            <dd class="m-0">
              <DateTimeDisplay :value="renewal.payment.paidAt" format="datetime" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.paidBy') }}
            </dt>
            <dd class="m-0">
              <QsPersonDisplay :display-name="renewal.payment.paidBy.name" size="sm" :avatar-url="renewal.payment.paidBy.avatarUrl" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-compact-label">
              {{ t('proxyNodeRenewal.field.fundBatchNo') }}
            </dt>
            <dd class="qs-type-data-mono m-0">
              {{ renewal.payment.fundPostingBatchNo ?? t('proxyNodeRenewal.detail.noValue') }}
            </dd>
          </div>
        </dl>
        <ImageGroup :items="proofItems" :max-count="1" size="lg" />
      </section>

      <FaAlert v-if="renewal.reject" variant="destructive" :title="t('proxyNodeRenewal.detail.rejected')" :description="renewal.reject.reason" />
      <FaAlert v-if="renewal.void" variant="destructive" :title="t('proxyNodeRenewal.detail.voided')" :description="renewal.void.reason" />
      <FaAlert v-if="renewal.withdrawnAt" :title="t('proxyNodeRenewal.detail.withdrawn')" />
      <FaAlert v-if="withdrawError" variant="destructive" :description="withdrawError" role="alert" />
    </div>

    <template #footer>
      <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" @click="close">
        {{ t('proxyNodeRenewal.action.close') }}
      </FaButton>
      <FaButton
        v-if="canWithdraw"
        type="button"
        variant="outline"
        class="min-h-11 w-full sm:min-h-9 sm:w-auto"
        :loading="withdrawing"
        @click="withdraw"
      >
        {{ t('proxyNodeRenewal.action.withdraw') }}
      </FaButton>
    </template>
  </QsGenericDrawer>
</template>
