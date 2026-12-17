<script setup lang="ts">
import type { OperatingMiscExpenseDto } from '@/api/generated/types.gen'
import { getApiClientFailureMessage } from '@/api/errors'
import operatingMiscExpensesApi from '@/api/modules/operating-misc-expenses'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import {
  operatingMiscExpenseCategoryLabelKey,
  operatingMiscExpenseProofUrl,
  operatingMiscExpenseSettlementModeLabelKey,
  operatingMiscExpenseStatusMeta,
} from './logic'

defineOptions({ name: 'FinanceOperatingMiscExpenseDetail' })

const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const route = useRoute()
const router = useRouter()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const active = ref(false)
const canRead = computed(() => auth('operating-misc-expenses:read'))
const canVoid = computed(() => auth('operating-misc-expenses:void'))
const enabled = computed(() => active.value && account.authState === 'authenticated' && canRead.value)
const id = computed(() => typeof route.params.id === 'string' ? route.params.id : '')
const expense = shallowRef<OperatingMiscExpenseDto | null>(null)
const loading = ref(false)
const loadError = ref('')
const voidOpen = ref(false)
const voidReason = ref('')
const voidSubmitting = ref(false)
const voidError = ref('')
let controller: AbortController | null = null

const statusMeta = computed(() => expense.value === null ? null : operatingMiscExpenseStatusMeta(expense.value.status))
const proofItems = computed(() => {
  const row = expense.value
  if (row === null) {
    return []
  }
  const src = operatingMiscExpenseProofUrl(row.id)
  return [{ alt: t('operatingMisc.field.paymentProof'), key: row.paymentProof.mediaAssetId, src, previewSrc: src, tooltip: row.paymentProof.fileName }]
})
const canOpenVoid = computed(() => expense.value?.status === 'POSTED' && canVoid.value && !voidSubmitting.value)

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
  const epoch = account.authEpoch
  try {
    const response = await operatingMiscExpensesApi.get(id.value, request.signal)
    if (!request.signal.aborted && controller === request && account.authEpoch === epoch) {
      expense.value = response.data
    }
  }
  catch (failure) {
    if (!request.signal.aborted && controller === request && account.authEpoch === epoch) {
      expense.value = null
      loadError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.loadDetail'))
    }
  }
  finally {
    if (controller === request) {
      loading.value = false
      controller = null
    }
  }
}

function openVoid(): void {
  if (!canOpenVoid.value) {
    return
  }
  voidReason.value = ''
  voidError.value = ''
  voidOpen.value = true
}

async function submitVoid(): Promise<void> {
  const row = expense.value
  const reason = voidReason.value.trim()
  if (row === null || voidSubmitting.value || reason.length === 0) {
    return
  }
  voidSubmitting.value = true
  voidError.value = ''
  const request = new AbortController()
  try {
    const response = await operatingMiscExpensesApi.void(row.id, {
      expectedVersion: row.version,
      reason,
    }, request.signal)
    expense.value = response.data
    voidOpen.value = false
    toast.success(t('operatingMisc.toast.voided'))
  }
  catch (failure) {
    voidError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.void'))
  }
  finally {
    voidSubmitting.value = false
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
    <FaPageHeader :title="t('operatingMisc.detail.title')" :description="t('operatingMisc.detail.description')">
      <div class="flex flex-wrap gap-2">
        <FaButton
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="voidSubmitting"
          @click="router.push({ name: 'qsFinanceRealtimeOperatingMiscExpenses' })"
        >
          <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />
          {{ t('operatingMisc.action.backToList') }}
        </FaButton>
        <FaButton variant="outline" class="min-h-11 sm:min-h-9" :disabled="voidSubmitting" :loading="loading" @click="load">
          <FaIcon name="i-lucide:refresh-cw" aria-hidden="true" />{{ t('operatingMisc.action.refresh') }}
        </FaButton>
      </div>
    </FaPageHeader>

    <FaPageMain class="min-w-0" :aria-busy="loading">
      <FaEmpty v-if="!canRead" icon="i-lucide:shield-alert" :title="t('operatingMisc.error.noPermission')" class="py-12" />
      <div v-else-if="loading && expense === null" role="status" class="text-muted-foreground py-12 flex gap-3 items-center justify-center">
        <FaIcon name="i-lucide:loader-circle" class="size-5 animate-spin" aria-hidden="true" />{{ t('operatingMisc.loading') }}
      </div>
      <FaEmpty v-else-if="loadError && expense === null" icon="i-lucide:triangle-alert" :title="t('operatingMisc.error.loadDetail')" :description="loadError" class="py-12">
        <FaButton variant="outline" @click="load">
          {{ t('operatingMisc.action.retry') }}
        </FaButton>
      </FaEmpty>

      <div v-else-if="expense" class="gap-5 grid min-w-0 xl:grid-cols-[minmax(0,3fr)_minmax(0,2fr)]">
        <section class="p-5 border border-border rounded-xl bg-muted/25 min-w-0 lg:p-6">
          <header class="mb-5 flex flex-wrap gap-3 items-start justify-between">
            <div class="min-w-0">
              <p class="qs-type-meta text-muted-foreground m-0">
                {{ t('operatingMisc.field.expenseNo') }}
              </p>
              <h2 class="text-xl qs-type-data-emphasis leading-7 m-0 mt-1 select-all break-all">
                {{ expense.expenseNo }}
              </h2>
            </div>
            <span v-if="statusMeta" class="qs-type-tag px-2 py-0.5 border rounded-md" :class="statusMeta.tagClass">
              {{ t(statusMeta.labelKey) }}
            </span>
          </header>

          <dl class="m-0 gap-x-6 gap-y-5 grid grid-cols-2 max-sm:grid-cols-1">
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.category') }}</dt>
              <dd class="qs-type-body-medium m-0">{{ t(operatingMiscExpenseCategoryLabelKey(expense.category)) }}</dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.settlementMode') }}</dt>
              <dd class="qs-type-body-medium m-0">{{ t(operatingMiscExpenseSettlementModeLabelKey(expense.settlementMode)) }}</dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.totalAmountCny') }}</dt>
              <dd class="m-0">
                <AmountDisplay :value="expense.totalAmountCny" currency="CNY" :currencies="currencyCatalog.currencies.value" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.submittedAt') }}</dt>
              <dd class="m-0"><DateTimeDisplay :value="expense.submittedAt" format="datetime" /></dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.submittedBy') }}</dt>
              <dd class="m-0">
                <QsPersonDisplay :display-name="expense.submittedBy.name" size="sm" :avatar-url="expense.submittedBy.avatarUrl" />
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.remark') }}</dt>
              <dd class="qs-type-body-medium m-0 break-words">{{ expense.remark ?? t('operatingMisc.field.noValue') }}</dd>
            </div>
          </dl>

          <section class="mt-6 pt-5 border-t border-border">
            <h3 class="qs-type-component-title m-0 mb-3">{{ t('operatingMisc.field.paymentProof') }}</h3>
            <ImageGroup :items="proofItems" :max-count="1" size="lg" />
          </section>
        </section>

        <section class="p-5 border border-border rounded-xl min-w-0 lg:p-6">
          <h2 class="qs-type-section-title m-0 mb-4">{{ t('operatingMisc.field.settlementObjects') }}</h2>
          <div v-if="expense.companyPosting" class="gap-3 grid">
            <p class="qs-type-meta text-muted-foreground m-0">{{ t('operatingMisc.field.companyFullHint') }}</p>
            <div class="p-3 border border-border rounded-lg flex flex-wrap gap-3 items-center justify-between">
              <span class="qs-type-body-medium">{{ t('operatingMisc.mode.companyFull') }}</span>
              <AmountDisplay :value="expense.companyPosting.amount" currency="CNY" :currencies="currencyCatalog.currencies.value" />
            </div>
            <p class="qs-type-meta text-muted-foreground m-0">
              {{ t('operatingMisc.field.fundBatchNo') }}：<span class="font-mono">{{ expense.companyPosting.fundPostingBatchNo }}</span>
            </p>
          </div>
          <div v-else class="gap-3 grid">
            <div v-for="item in expense.allocations" :key="item.id" class="p-3 border border-border rounded-lg flex flex-wrap gap-3 items-center justify-between">
              <div class="flex gap-2 items-center min-w-0">
                <QsPersonDisplay :display-name="item.user.name" size="sm" :avatar-url="item.user.avatarUrl" />
              </div>
              <div class="flex flex-col gap-1 items-end">
                <AmountDisplay :value="item.amount" currency="CNY" :currencies="currencyCatalog.currencies.value" />
                <span class="qs-type-meta text-muted-foreground font-mono">{{ item.fundPostingBatchNo }}</span>
              </div>
            </div>
          </div>

          <section v-if="expense.status === 'POSTED'" class="mt-6 pt-5 border-t border-border">
            <h3 class="qs-type-component-title m-0 mb-3">{{ t('operatingMisc.detail.voidSection') }}</h3>
            <FaAlert v-if="!canVoid" :description="t('operatingMisc.error.noVoidPermission')" class="mb-3" />
            <FaButton
              type="button"
              variant="destructive"
              class="min-h-11 sm:min-h-9"
              :disabled="!canOpenVoid"
              @click="openVoid"
            >
              {{ t('operatingMisc.action.void') }}
            </FaButton>
          </section>

          <section v-if="expense.void" class="mt-6 pt-5 border-t border-border">
            <h3 class="qs-type-component-title m-0 mb-3">{{ t('operatingMisc.detail.voidSection') }}</h3>
            <dl class="m-0 gap-x-6 gap-y-4 grid grid-cols-2 max-sm:grid-cols-1">
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.voidedAt') }}</dt>
                <dd class="m-0"><DateTimeDisplay :value="expense.void.voidedAt" format="datetime" /></dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.voidedBy') }}</dt>
                <dd class="m-0">
                  <QsPersonDisplay :display-name="expense.void.voidedBy.name" size="sm" :avatar-url="expense.void.voidedBy.avatarUrl" />
                </dd>
              </div>
              <div class="min-w-0 col-span-full">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.voidReason') }}</dt>
                <dd class="qs-type-body-medium m-0 break-words">{{ expense.void.reason }}</dd>
              </div>
              <div v-if="expense.void.reversalBatchNos.length > 0" class="min-w-0 col-span-full">
                <dt class="qs-type-meta text-muted-foreground mb-1.5">{{ t('operatingMisc.field.fundBatchNo') }}</dt>
                <dd class="qs-type-meta m-0 break-all font-mono">{{ expense.void.reversalBatchNos.join('、') }}</dd>
              </div>
            </dl>
          </section>
        </section>
      </div>
    </FaPageMain>

    <QsGenericModal
      v-model="voidOpen"
      :title="t('operatingMisc.detail.voidConfirmTitle')"
      :description="t('operatingMisc.detail.voidConfirmDescription')"
      size="sm"
      :submitting="voidSubmitting"
      :dismiss-on-escape="!voidSubmitting"
      :dismiss-on-overlay="!voidSubmitting"
    >
      <FaAlert v-if="voidError" :description="voidError" variant="destructive" class="mb-4" />
      <label class="flex flex-col gap-1.5">
        <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.detail.voidReasonLabel') }}</span>
        <FaTextarea
          v-model="voidReason"
          maxlength="500"
          :rows="4"
          :disabled="voidSubmitting"
          :placeholder="t('operatingMisc.detail.voidReasonPlaceholder')"
          :aria-label="t('operatingMisc.detail.voidReasonLabel')"
        />
      </label>
      <template #footer>
        <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :disabled="voidSubmitting" @click="voidOpen = false">
          {{ t('operatingMisc.action.cancel') }}
        </FaButton>
        <FaButton
          type="button"
          variant="destructive"
          class="min-h-11 w-full sm:min-h-9 sm:w-auto"
          :loading="voidSubmitting"
          :disabled="voidReason.trim().length === 0"
          @click="submitVoid"
        >
          {{ t('operatingMisc.action.confirmVoid') }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
</template>
