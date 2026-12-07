<script setup lang="ts">
import type {
  SlhReconciliationBatchDetailDto,
  SlhReconciliationBatchMemberDto,
  SlhReconciliationIssueCreateDto,
  SlhReconciliationSalesAmountAdjustDto,
} from '@/api/generated/types.gen'
import Decimal from 'decimal.js'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import MoneyInput from '@/components/base/MoneyInput/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { containerFailure } from '../containers/use-container-resource'
import { buildSlhSalesAmountPreview } from './detail.logic'

/**
 * 差异处置弹窗：账单不可修改，财务只能在「修正装柜 / 修正销售金额 / 可解释放行 / 挂起」之间选择。
 * 修正走各自接口并刷新页面；可解释把备注交回父组件，由现有结算弹窗完成核对；挂起后批次允许跳过本行。
 */
defineOptions({ name: 'SlhReconciliationExceptionModal' })

const props = defineProps<{
  readonly modelValue: boolean
  readonly batch: SlhReconciliationBatchDetailDto | null
  readonly member: SlhReconciliationBatchMemberDto | null
  readonly members: readonly SlhReconciliationBatchMemberDto[]
  readonly canFixLoading: boolean
  readonly canAdjustSales: boolean
}>()
const emit = defineEmits<{
  'changed': []
  'explain': [note: string]
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const toast = useQsToast()
const currencyCatalog = useCurrencyCatalog()

type ExceptionMode = 'LOADING' | 'SALES' | 'HOLD' | 'EXPLAINED'
const selectedMode = ref<ExceptionMode>('HOLD')
const submitting = ref(false)
const loadingForm = ref({
  codAmountTwd: '',
  recipientName: '',
  recipientPhone: '',
  recipientAddress: '',
  reason: '',
})
const holdForm = ref<{ kind: SlhReconciliationIssueCreateDto['kind'], description: string }>({
  kind: 'OTHER',
  description: '',
})
const salesReason = ref('')
const explainedNote = ref('')

const visible = computed({
  get: () => props.modelValue,
  set: value => emit('update:modelValue', value),
})
const salesPreview = computed(() => (
  props.member === null ? null : buildSlhSalesAmountPreview(props.member, props.members)
))
const issue = computed(() => props.member?.issue ?? null)
const modes = computed(() => [
  { value: 'LOADING' as const, labelKey: 'slhReconciliation.exception.modeLoading', enabled: props.canFixLoading },
  { value: 'SALES' as const, labelKey: 'slhReconciliation.exception.modeSales', enabled: props.canAdjustSales },
  { value: 'EXPLAINED' as const, labelKey: 'slhReconciliation.exception.modeExplained', enabled: true },
  { value: 'HOLD' as const, labelKey: 'slhReconciliation.exception.modeHold', enabled: true },
])
const holdKindOptions = computed(() => [
  { value: 'LOADING_ITEM', label: t('slhReconciliation.exception.holdKindLoading') },
  { value: 'SALES_AMOUNT', label: t('slhReconciliation.exception.holdKindSales') },
  { value: 'MATCHING', label: t('slhReconciliation.exception.holdKindMatching') },
  { value: 'OTHER', label: t('slhReconciliation.exception.holdKindOther') },
])
const salesBalance = computed(() => {
  const preview = salesPreview.value
  if (preview === null) {
    return null
  }
  return new Decimal(preview.targetTotalAmount).minus(preview.depositDueAmount).toFixed(2)
})
const salesSubmittable = computed(() => {
  const preview = salesPreview.value
  return preview !== null && preview.splittable && preview.lines.some(line => line.changed)
    && salesBalance.value !== null && !new Decimal(salesBalance.value).isNegative()
})

watch(() => props.modelValue, (open) => {
  if (open) {
    reset()
  }
})

function reset(): void {
  const member = props.member
  loadingForm.value = {
    codAmountTwd: member?.matchedLoadingItem.codAmountTwd ?? '',
    recipientName: member?.matchedLoadingItem.recipientName ?? '',
    recipientPhone: member?.matchedLoadingItem.recipientPhone ?? '',
    recipientAddress: member?.matchedLoadingItem.recipientAddress ?? '',
    reason: '',
  }
  holdForm.value = { kind: 'OTHER', description: '' }
  salesReason.value = ''
  explainedNote.value = ''
  selectedMode.value = props.canFixLoading ? 'LOADING' : props.canAdjustSales ? 'SALES' : 'HOLD'
}

function selectMode(mode: ExceptionMode, enabled: boolean): void {
  if (enabled) {
    selectedMode.value = mode
  }
}

async function submitLoading(): Promise<void> {
  const batch = props.batch
  const member = props.member
  if (batch === null || member === null || submitting.value) {
    return
  }
  if (loadingForm.value.reason.trim() === '') {
    toast.error(t('slhReconciliation.exception.reason'))
    return
  }
  const controller = new AbortController()
  submitting.value = true
  try {
    await slhReconciliationBatchesApi.fixLoadingItem(batch.id, member.id, {
      expectedVersion: member.matchedLoadingItem.version,
      codAmountTwd: loadingForm.value.codAmountTwd.trim() === '' ? null : loadingForm.value.codAmountTwd.trim(),
      recipientName: loadingForm.value.recipientName,
      recipientPhone: loadingForm.value.recipientPhone,
      recipientAddress: loadingForm.value.recipientAddress,
      reason: loadingForm.value.reason.trim(),
    }, controller.signal)
    toast.success(t('slhReconciliation.exception.updatedToast'))
    visible.value = false
    emit('changed')
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
}

async function submitSales(): Promise<void> {
  const batch = props.batch
  const member = props.member
  const preview = salesPreview.value
  if (batch === null || member === null || preview === null || !salesSubmittable.value || submitting.value) {
    return
  }
  const adjustments = preview.lines
    .filter(line => line.changed)
    .map(line => ({ lineId: line.lineId, targetUnitPriceAmount: line.targetUnitPriceAmount }))
  if (salesReason.value.trim() === '') {
    toast.error(t('slhReconciliation.exception.reason'))
    return
  }
  const payload: SlhReconciliationSalesAmountAdjustDto = {
    salesOrderExpectedVersion: preview.orderVersion,
    targetLineAdjustments: adjustments,
    depositDueAmount: preview.depositDueAmount,
    balanceDueAmount: salesBalance.value ?? '0.00',
    reason: salesReason.value.trim(),
  }
  const controller = new AbortController()
  submitting.value = true
  try {
    await slhReconciliationBatchesApi.adjustSalesAmount(batch.id, member.id, payload, controller.signal)
    toast.success(t('slhReconciliation.exception.salesUpdatedToast'))
    visible.value = false
    emit('changed')
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
}

async function submitHold(): Promise<void> {
  const batch = props.batch
  const member = props.member
  if (batch === null || member === null || holdForm.value.description.trim() === '' || submitting.value) {
    return
  }
  const controller = new AbortController()
  submitting.value = true
  try {
    await slhReconciliationBatchesApi.holdIssue(batch.id, member.id, {
      kind: holdForm.value.kind,
      description: holdForm.value.description.trim(),
    }, crypto.randomUUID(), controller.signal)
    toast.success(t('slhReconciliation.exception.heldToast'))
    visible.value = false
    emit('changed')
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
}

async function cancelHold(): Promise<void> {
  const batch = props.batch
  const member = props.member
  const current = issue.value
  if (batch === null || member === null || current === null || submitting.value) {
    return
  }
  const controller = new AbortController()
  submitting.value = true
  try {
    await slhReconciliationBatchesApi.cancelIssue(batch.id, member.id, current.id, { reason: '人工取消挂起' }, controller.signal)
    toast.success(t('slhReconciliation.exception.cancelledToast'))
    emit('changed')
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
}

function submitExplained(): void {
  const note = explainedNote.value.trim()
  if (note === '') {
    toast.error(t('slhReconciliation.exception.explainedNote'))
    return
  }
  visible.value = false
  emit('explain', note)
}
</script>

<template>
  <QsGenericModal
    v-model="visible"
    :title="t('slhReconciliation.exception.title')"
    size="lg"
  >
    <div v-if="member" class="flex flex-col gap-4">
      <p class="qs-type-description text-muted-foreground m-0">
        {{ t('slhReconciliation.exception.description') }}
      </p>

      <!-- 已挂起摘要：保留取消入口，避免误挂起无法恢复。 -->
      <div v-if="issue" class="p-3 border border-amber-500/40 rounded-lg bg-amber-500/10 flex flex-col gap-2">
        <p class="font-medium m-0">
          {{ t('slhReconciliation.exception.issueHeldTitle') }}
        </p>
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ issue.description }}
        </p>
        <FaButton size="sm" variant="outline" class="self-start" :loading="submitting" @click="cancelHold">
          {{ t('slhReconciliation.exception.cancelHold') }}
        </FaButton>
      </div>

      <div class="gap-2 grid sm:grid-cols-2">
        <FaButton
          v-for="mode in modes"
          :key="mode.value"
          type="button"
          :variant="selectedMode === mode.value ? 'default' : 'outline'"
          :disabled="!mode.enabled"
          class="justify-start"
          @click="selectMode(mode.value, mode.enabled)"
        >
          {{ t(mode.labelKey) }}
        </FaButton>
      </div>

      <!-- 修正装柜 -->
      <div v-if="selectedMode === 'LOADING'" class="flex flex-col gap-3">
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ t('slhReconciliation.exception.loadingHint') }}
        </p>
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.codAmountTwd') }}</span>
          <MoneyInput v-model="loadingForm.codAmountTwd" currency="TWD" :currencies="currencyCatalog.currencies.value" :currency-selectable="false" min="0" />
        </div>
        <div class="gap-3 grid sm:grid-cols-2">
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.recipientName') }}</span>
            <FaInput v-model="loadingForm.recipientName" maxlength="128" />
          </div>
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.recipientPhone') }}</span>
            <FaInput v-model="loadingForm.recipientPhone" maxlength="128" />
          </div>
        </div>
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.recipientAddress') }}</span>
          <FaTextarea v-model="loadingForm.recipientAddress" maxlength="2000" :rows="2" />
        </div>
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.reason') }}</span>
          <FaTextarea v-model="loadingForm.reason" maxlength="500" :rows="2" :placeholder="t('slhReconciliation.exception.reasonPlaceholder')" />
        </div>
        <FaButton class="self-end" :loading="submitting" :disabled="submitting" @click="submitLoading">
          {{ t('slhReconciliation.exception.submit') }}
        </FaButton>
      </div>

      <!-- 修正销售金额 -->
      <div v-else-if="selectedMode === 'SALES'" class="flex flex-col gap-3">
        <template v-if="salesPreview">
          <div class="p-3 rounded-lg bg-muted/40 gap-2 grid sm:grid-cols-3">
            <div class="flex flex-col gap-0.5">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.receivedAmount') }}</span>
              <AmountDisplay :value="salesPreview.receivedAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
            <div class="flex flex-col gap-0.5">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.inFlightAmount') }}</span>
              <AmountDisplay :value="salesPreview.inFlightReceiptAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
            <div class="flex flex-col gap-0.5">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.billCodAmount') }}</span>
              <AmountDisplay :value="salesPreview.billCodAmountTwd" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
          </div>
          <div class="p-3 border border-border rounded-lg flex flex-col gap-2">
            <div class="flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.currentTotal') }}</span>
              <AmountDisplay :value="salesPreview.currentTotalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
            <div class="flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.targetTotal') }}</span>
              <AmountDisplay :value="salesPreview.targetTotalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" class="!font-semibold" />
            </div>
            <div class="flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.differenceAmount') }}</span>
              <AmountDisplay :value="salesPreview.differenceAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
            <div class="flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.depositAmount') }}</span>
              <AmountDisplay :value="salesPreview.depositDueAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
            <div class="flex gap-2 items-center justify-between">
              <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.balanceAmount') }}</span>
              <AmountDisplay :value="salesBalance ?? '0.00'" currency="TWD" :currencies="currencyCatalog.currencies.value" />
            </div>
          </div>
          <div class="flex flex-col gap-1">
            <div
              v-for="line in salesPreview.lines"
              :key="line.lineId"
              class="text-sm gap-2 grid grid-cols-[minmax(0,1fr)_auto_auto] items-center"
            >
              <span class="truncate">{{ line.lineNumber }} · {{ line.productName }} × {{ line.quantity }}</span>
              <span class="qs-type-meta text-muted-foreground line-through">{{ line.lineTotalAmount }}</span>
              <span :class="line.changed ? 'font-semibold text-amber-700 dark:text-amber-300' : 'text-muted-foreground'">
                {{ line.targetUnitPriceAmount }} / 件
              </span>
            </div>
          </div>
          <p class="qs-type-meta text-muted-foreground m-0">
            {{ t('slhReconciliation.exception.splittableHint') }}
          </p>
          <p v-if="!salesPreview.splittable" class="qs-type-meta text-amber-700 m-0 dark:text-amber-300">
            {{ t('slhReconciliation.exception.notSplittable') }}
          </p>
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.reason') }}</span>
            <FaTextarea v-model="salesReason" maxlength="500" :rows="2" :placeholder="t('slhReconciliation.exception.reasonPlaceholder')" />
          </div>
          <FaButton class="self-end" :loading="submitting" :disabled="!salesSubmittable || submitting" @click="submitSales">
            {{ t('slhReconciliation.exception.submitSales') }}
          </FaButton>
        </template>
      </div>

      <!-- 挂起 -->
      <div v-else-if="selectedMode === 'HOLD'" class="flex flex-col gap-3">
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.holdKind') }}</span>
          <FaSelect v-model="holdForm.kind" :options="holdKindOptions" class="w-full" />
        </div>
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.holdDescription') }}</span>
          <FaTextarea v-model="holdForm.description" maxlength="1000" :rows="3" :placeholder="t('slhReconciliation.exception.holdDescriptionPlaceholder')" />
        </div>
        <FaButton class="self-end" :loading="submitting" :disabled="submitting" @click="submitHold">
          {{ t('slhReconciliation.exception.holdSubmit') }}
        </FaButton>
      </div>

      <!-- 可解释放行 -->
      <div v-else class="flex flex-col gap-3">
        <div class="flex flex-col gap-1">
          <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.explainedNote') }}</span>
          <FaTextarea v-model="explainedNote" maxlength="500" :rows="3" :placeholder="t('slhReconciliation.exception.explainedNotePlaceholder')" />
        </div>
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ t('slhReconciliation.exception.explainedHint') }}
        </p>
        <FaButton class="self-end" @click="submitExplained">
          {{ t('slhReconciliation.exception.explainedSubmit') }}
        </FaButton>
      </div>
    </div>
  </QsGenericModal>
</template>
