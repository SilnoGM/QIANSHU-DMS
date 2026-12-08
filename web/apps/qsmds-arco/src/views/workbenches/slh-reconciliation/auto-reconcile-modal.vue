<script setup lang="ts">
import type {
  SlhReconciliationAutoGroupDto,
  SlhReconciliationAutoReconcileResultDto,
} from '@/api/generated/types.gen'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'
import { containerFailure } from '../containers/use-container-resource'

/**
 * 自动对账弹窗：打开时先 dryRun 预检，确认后按订单组整组生成结算。
 * 弹窗不完成批次；核对成功的行回到详情页会显示为绿色，完成批次仍由用户手动点。
 */
defineOptions({ name: 'SlhReconciliationAutoReconcileModal' })

const props = defineProps<{
  readonly modelValue: boolean
  readonly batchId: string
}>()
const emit = defineEmits<{
  'completed': []
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const toast = useQsToast()
const currencyCatalog = useCurrencyCatalog()

const visible = computed({
  get: () => props.modelValue,
  set: value => emit('update:modelValue', value),
})
const loading = ref(false)
const submitting = ref(false)
const error = ref('')
const executed = ref(false)
const result = shallowRef<SlhReconciliationAutoReconcileResultDto | null>(null)
const manualRate = ref('')
const manualRateError = ref('')
let controller: AbortController | null = null

const ratePattern = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,4})?$/u
const manualRateInvalid = computed(() => {
  const value = manualRate.value.trim()
  return value === '' || !ratePattern.test(value) || Number(value) <= 0
})
const readyGroups = computed(() => (result.value?.groups ?? []).filter(group => group.status === 'READY'))
const readyMemberCount = computed(() => readyGroups.value.reduce((sum, group) => sum + group.memberCount, 0))
const hasReady = computed(() => readyGroups.value.length > 0)
const canExecute = computed(() => (
  !loading.value
  && !submitting.value
  && hasReady.value
  && (!result.value?.rateRequired || !manualRateInvalid.value)
))
const rateSourceLabel = computed(() => {
  const source = result.value?.rateSource
  if (source === null || source === undefined) {
    return ''
  }
  return t(`slhReconciliation.autoReconcile.rateSource.${source}`)
})

async function preview(): Promise<void> {
  controller?.abort()
  const current = new AbortController()
  controller = current
  loading.value = true
  error.value = ''
  result.value = null
  executed.value = false
  manualRateError.value = ''
  try {
    const response = await slhReconciliationBatchesApi.autoReconcile(
      props.batchId,
      { dryRun: true },
      current.signal,
    )
    if (!current.signal.aborted) {
      result.value = response.data
    }
  }
  catch (failure) {
    if (!current.signal.aborted) {
      error.value = containerFailure(failure).message || t('slhReconciliation.autoReconcile.previewFailed')
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}

async function execute(): Promise<void> {
  if (!canExecute.value) {
    return
  }
  if (result.value?.rateRequired && manualRateInvalid.value) {
    manualRateError.value = t('slhReconciliation.autoReconcile.manualRateInvalid')
    return
  }
  manualRateError.value = ''
  submitting.value = true
  error.value = ''
  try {
    const response = await slhReconciliationBatchesApi.autoReconcile(
      props.batchId,
      {
        dryRun: false,
        ...(result.value?.rateRequired ? { manualRate: manualRate.value.trim() } : {}),
      },
      new AbortController().signal,
    )
    result.value = response.data
    executed.value = true
    emit('completed')
    toast.success(t('slhReconciliation.autoReconcile.executedToast', {
      groups: response.data.settledGroupCount,
      members: response.data.settledMemberCount,
      skipped: response.data.skippedGroupCount,
    }))
    // QsGenericModal 在 submitting 期间拒绝受控关闭；先释放 busy，全部核对成功才自动关窗。
    submitting.value = false
    if (response.data.skippedGroupCount === 0) {
      await nextTick()
      visible.value = false
    }
  }
  catch (failure) {
    error.value = containerFailure(failure).message || t('slhReconciliation.autoReconcile.executeFailed')
    submitting.value = false
  }
}

function groupTone(group: SlhReconciliationAutoGroupDto): QsStatusTagTone {
  if (group.status === 'SETTLED') {
    return 'success'
  }
  return group.status === 'READY' ? 'info' : 'neutral'
}

function groupStatusLabel(group: SlhReconciliationAutoGroupDto): string {
  return t(`slhReconciliation.autoReconcile.status.${group.status}`)
}

function groupReasonLabel(group: SlhReconciliationAutoGroupDto): string {
  return group.reason === null || group.reason === undefined
    ? ''
    : t(`slhReconciliation.autoReconcile.reason.${group.reason}`)
}

watch(() => props.modelValue, (open) => {
  if (open) {
    manualRate.value = ''
    manualRateError.value = ''
    void preview()
  }
  else {
    controller?.abort()
  }
})

onBeforeUnmount(() => {
  controller?.abort()
})
</script>

<template>
  <QsGenericModal
    v-model="visible"
    :title="t('slhReconciliation.autoReconcile.title')"
    :description="t('slhReconciliation.autoReconcile.description')"
    :submitting="submitting"
    size="2xl"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:sparkles" class="size-5" aria-hidden="true" />
    </template>

    <div v-if="loading" class="py-4 gap-4 grid" role="status" aria-live="polite">
      <div class="rounded-md bg-muted h-5 w-2/5 animate-pulse" />
      <div class="rounded-md bg-muted h-24 w-full animate-pulse" />
      <span class="sr-only">{{ t('slhReconciliation.autoReconcile.previewing') }}</span>
    </div>

    <div v-else-if="error !== ''" class="gap-3 grid">
      <FaAlert variant="destructive" role="alert" :title="error" />
      <FaButton variant="outline" @click="preview">
        {{ t('slhBill.retry') }}
      </FaButton>
    </div>

    <div v-else-if="result" class="min-w-0 space-y-5">
      <section class="p-4 border border-border rounded-xl bg-muted/25">
        <p class="text-sm m-0">
          {{
            executed
              ? t('slhReconciliation.autoReconcile.resultSummary', {
                groups: result.settledGroupCount,
                members: result.settledMemberCount,
                skipped: result.skippedGroupCount,
              })
              : t('slhReconciliation.autoReconcile.previewSummary', {
                groups: readyGroups.length,
                members: readyMemberCount,
                skipped: result.groups.length - readyGroups.length,
              })
          }}
        </p>
        <p v-if="!executed && result.rateSource" class="qs-type-meta text-muted-foreground m-0 mt-1">
          {{ t('slhReconciliation.autoReconcile.rateInfo', { source: rateSourceLabel, rate: result.rate ?? t('slhBill.valueMissing') }) }}
        </p>
      </section>

      <section v-if="result.rateRequired && !executed" class="p-4 border border-amber-500/40 rounded-xl bg-amber-500/10">
        <p class="text-sm font-medium m-0">
          {{ t('slhReconciliation.autoReconcile.manualRateTitle') }}
        </p>
        <p class="qs-type-meta text-muted-foreground m-0 mt-1">
          {{ t('slhReconciliation.autoReconcile.manualRateHint') }}
        </p>
        <div class="mt-3 flex flex-col gap-1 max-w-64">
          <FaInput
            v-model="manualRate"
            inputmode="decimal"
            :placeholder="t('slhReconciliation.autoReconcile.manualRatePlaceholder')"
            :aria-label="t('slhReconciliation.autoReconcile.manualRateTitle')"
          />
          <span v-if="manualRateError !== ''" class="text-xs text-destructive">{{ manualRateError }}</span>
        </div>
      </section>

      <section v-if="result.groups.length === 0" class="py-8 text-center">
        <FaEmpty icon="i-lucide:list-checks" :title="t('slhReconciliation.autoReconcile.empty')" />
      </section>

      <section v-else class="min-w-0">
        <h3 class="qs-type-body-medium m-0">
          {{ t('slhReconciliation.autoReconcile.groupsTitle') }}
        </h3>
        <ul class="m-0 mt-3 p-0 list-none gap-2 grid">
          <li
            v-for="group in result.groups"
            :key="group.salesOrderId ?? `missing-${group.memberIds[0] ?? 'unknown'}`"
            class="p-3 border border-border rounded-lg bg-card min-w-0"
          >
            <div class="flex flex-wrap gap-2 min-w-0 items-center">
              <span class="text-sm font-medium font-mono">
                {{ group.salesOrderNo ?? t('slhReconciliation.autoReconcile.sourceMissing') }}
              </span>
              <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass(groupTone(group))">
                {{ groupStatusLabel(group) }}
              </FaTag>
              <span class="qs-type-meta text-muted-foreground">
                {{ t('slhReconciliation.autoReconcile.memberCount', { count: group.memberCount }) }}
              </span>
            </div>
            <div class="qs-type-meta text-muted-foreground mt-2 flex flex-wrap gap-x-4 gap-y-1 items-center">
              <span>
                {{ t('slhReconciliation.autoReconcile.shippingMarks', {
                  marks: group.shippingMarkTexts.length > 0
                    ? group.shippingMarkTexts.join('、')
                    : t('slhBill.valueMissing'),
                }) }}
              </span>
              <span class="inline-flex gap-1 items-center">
                {{ t('slhReconciliation.autoReconcile.billCod') }}
                <AmountDisplay
                  v-if="group.billCodAmountTwd !== null && group.billCodAmountTwd !== undefined"
                  :value="group.billCodAmountTwd"
                  currency="TWD"
                  :currencies="currencyCatalog.currencies.value"
                  class="!text-xs !font-medium"
                />
                <span v-else>{{ t('slhBill.valueMissing') }}</span>
              </span>
              <span class="inline-flex gap-1 items-center">
                {{ t('slhReconciliation.autoReconcile.expectedOutstanding') }}
                <AmountDisplay
                  v-if="group.expectedOutstandingAmount !== null && group.expectedOutstandingAmount !== undefined"
                  :value="group.expectedOutstandingAmount"
                  currency="TWD"
                  :currencies="currencyCatalog.currencies.value"
                  class="!text-xs !font-medium"
                />
                <span v-else>{{ t('slhBill.valueMissing') }}</span>
              </span>
            </div>
            <p v-if="group.reason" class="qs-type-meta text-muted-foreground m-0 mt-2">
              {{ groupReasonLabel(group) }}
            </p>
            <p v-if="group.settlementIds.length > 0" class="qs-type-meta text-muted-foreground m-0 mt-2">
              {{ t('slhReconciliation.autoReconcile.settlementCount', { count: group.settlementIds.length }) }}
            </p>
          </li>
        </ul>
      </section>
    </div>

    <template #footer>
      <FaButton v-if="executed" type="button" class="px-7 min-h-11" @click="visible = false">
        {{ t('slhReconciliation.autoReconcile.close') }}
      </FaButton>
      <template v-else>
        <FaButton type="button" variant="outline" class="px-7 min-h-11" @click="visible = false">
          {{ t('slhReconciliation.autoReconcile.cancel') }}
        </FaButton>
        <FaButton
          type="button"
          class="px-7 min-h-11"
          :disabled="!canExecute"
          @click="execute"
        >
          {{ t('slhReconciliation.autoReconcile.execute') }}
        </FaButton>
      </template>
    </template>
  </QsGenericModal>
</template>
