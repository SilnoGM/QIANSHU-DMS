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
import { buildSlhSalesAmountDraft, buildSlhSalesAmountPreview } from './detail.logic'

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
/** 手动拆分：每行的目标单价由财务输入，空值表示尚未填写。 */
const salesDraftPrices = ref<Record<string, string>>({})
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
  {
    value: 'LOADING' as const,
    icon: 'i-lucide:ship',
    labelKey: 'slhReconciliation.exception.modeLoading',
    hintKey: 'slhReconciliation.exception.modeLoadingHint',
    enabled: props.canFixLoading,
  },
  {
    value: 'SALES' as const,
    icon: 'i-lucide:calculator',
    labelKey: 'slhReconciliation.exception.modeSales',
    hintKey: 'slhReconciliation.exception.modeSalesHint',
    enabled: props.canAdjustSales,
  },
  {
    value: 'EXPLAINED' as const,
    icon: 'i-lucide:message-square-text',
    labelKey: 'slhReconciliation.exception.modeExplained',
    hintKey: 'slhReconciliation.exception.modeExplainedHint',
    enabled: true,
  },
  {
    value: 'HOLD' as const,
    icon: 'i-lucide:circle-pause',
    labelKey: 'slhReconciliation.exception.modeHold',
    hintKey: 'slhReconciliation.exception.modeHoldHint',
    enabled: true,
  },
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
/** 手动拆分的实时结果：合计与目标对齐、每行单价合法才允许提交。 */
const salesDraft = computed(() => {
  const preview = salesPreview.value
  if (preview === null) {
    return null
  }
  return buildSlhSalesAmountDraft(
    preview.targetTotalAmount,
    preview.lines,
    salesDraftPrices.value,
  )
})
const salesSubmittable = computed(() => {
  const draft = salesDraft.value
  return draft !== null && draft.valid && draft.changedCount > 0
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
  initializeSalesDraft()
  selectedMode.value = props.canFixLoading ? 'LOADING' : props.canAdjustSales ? 'SALES' : 'HOLD'
}

/** 自动分配：优先用自动建议值，没有建议时回到当前单价，由财务手动改。 */
function initializeSalesDraft(): void {
  const preview = salesPreview.value
  if (preview === null) {
    salesDraftPrices.value = {}
    return
  }
  salesDraftPrices.value = Object.fromEntries(
    preview.lines.map(line => [line.lineId, line.targetUnitPriceAmount]),
  )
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
  let succeeded = false
  try {
    await slhReconciliationBatchesApi.fixLoadingItem(batch.id, member.id, {
      expectedVersion: member.matchedLoadingItem.version,
      codAmountTwd: loadingForm.value.codAmountTwd.trim() === '' ? null : loadingForm.value.codAmountTwd.trim(),
      recipientName: loadingForm.value.recipientName,
      recipientPhone: loadingForm.value.recipientPhone,
      recipientAddress: loadingForm.value.recipientAddress,
      reason: loadingForm.value.reason.trim(),
    }, controller.signal)
    succeeded = true
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
  if (succeeded) {
    toast.success(t('slhReconciliation.exception.updatedToast'))
    emit('changed')
    visible.value = false
  }
}

async function submitSales(): Promise<void> {
  const batch = props.batch
  const member = props.member
  const preview = salesPreview.value
  const draft = salesDraft.value
  if (batch === null || member === null || preview === null || draft === null || !salesSubmittable.value || submitting.value) {
    return
  }
  const adjustments = draft.lines
    .filter(line => line.changed)
    .map(line => ({ lineId: line.lineId, targetUnitPriceAmount: line.unitPriceAmount }))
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
  let succeeded = false
  try {
    await slhReconciliationBatchesApi.adjustSalesAmount(batch.id, member.id, payload, controller.signal)
    succeeded = true
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
  if (succeeded) {
    toast.success(t('slhReconciliation.exception.salesUpdatedToast'))
    emit('changed')
    visible.value = false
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
  let succeeded = false
  try {
    await slhReconciliationBatchesApi.holdIssue(batch.id, member.id, {
      kind: holdForm.value.kind,
      description: holdForm.value.description.trim(),
    }, crypto.randomUUID(), controller.signal)
    succeeded = true
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
  finally {
    submitting.value = false
  }
  if (succeeded) {
    toast.success(t('slhReconciliation.exception.heldToast'))
    emit('changed')
    visible.value = false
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
    :description="t('slhReconciliation.exception.description')"
    :submitting="submitting"
    size="2xl"
  >
    <template #header-leading>
      <FaIcon name="i-lucide:triangle-alert" class="size-5" aria-hidden="true" />
    </template>

    <div v-if="member" class="flex flex-col gap-5">
      <!-- 已挂起摘要：保留取消入口，避免误挂起无法恢复。 -->
      <article
        v-if="issue"
        class="p-4 border border-amber-500/40 rounded-xl bg-amber-500/10 flex flex-col gap-3 sm:flex-row sm:items-start"
      >
        <FaIcon
          name="i-lucide:circle-pause"
          class="text-amber-700 mt-0.5 shrink-0 size-5 dark:text-amber-300"
          aria-hidden="true"
        />
        <div class="flex-1 min-w-0">
          <p class="font-medium m-0">
            {{ t('slhReconciliation.exception.issueHeldTitle') }}
          </p>
          <p class="qs-type-meta text-muted-foreground m-0 mt-1">
            {{ issue.description }}
          </p>
        </div>
        <FaButton size="sm" variant="outline" class="shrink-0" :disabled="submitting" @click="cancelHold">
          {{ t('slhReconciliation.exception.cancelHold') }}
        </FaButton>
      </article>

      <!-- 处置方式：与对账信息的汇率卡同款选项卡片。 -->
      <fieldset class="m-0 p-0 border-0 min-w-0 w-full">
        <legend class="sr-only">
          {{ t('slhReconciliation.exception.title') }}
        </legend>
        <div class="gap-3 grid grid-cols-1 sm:grid-cols-2">
          <label
            v-for="mode in modes"
            :key="mode.value"
            class="min-w-0 relative"
            :class="mode.enabled ? 'cursor-pointer' : 'cursor-not-allowed'"
          >
            <input
              type="radio"
              name="slh-reconciliation-exception-mode"
              :value="mode.value"
              :checked="selectedMode === mode.value"
              :disabled="!mode.enabled"
              class="peer sr-only"
              @change="selectMode(mode.value, mode.enabled)"
            >
            <span
              class="p-3 border rounded-xl bg-background flex gap-2.5 transition-[border-color,background-color,box-shadow] duration-200 ease-out items-center relative peer-focus-visible:ring-2 peer-focus-visible:ring-primary/40 peer-focus-visible:ring-offset-2 peer-focus-visible:ring-offset-background"
              :class="!mode.enabled
                ? 'border-border bg-muted/30 opacity-60'
                : selectedMode === mode.value
                  ? 'border-primary bg-primary/[0.035] shadow-md ring-1 ring-primary/20'
                  : 'border-border shadow-sm hover:border-primary/40 hover:bg-muted/20 hover:shadow-md'"
            >
              <span
                class="rounded-lg flex shrink-0 size-9 ring-1 items-center justify-center"
                :class="selectedMode === mode.value && mode.enabled
                  ? 'text-primary bg-primary/10 ring-primary/20'
                  : 'text-muted-foreground bg-muted/50 ring-border'"
                aria-hidden="true"
              >
                <FaIcon :name="mode.icon" class="size-5" />
              </span>
              <span class="flex-1 min-w-0">
                <strong class="text-sm font-semibold block">{{ t(mode.labelKey) }}</strong>
                <span class="qs-type-meta text-muted-foreground mt-0.5 block">{{ t(mode.hintKey) }}</span>
              </span>
              <FaIcon
                v-if="selectedMode === mode.value && mode.enabled"
                name="i-lucide:circle-check-big"
                class="text-primary shrink-0 size-5"
                aria-hidden="true"
              />
              <FaIcon
                v-else-if="!mode.enabled"
                name="i-lucide:circle-slash-2"
                class="text-muted-foreground shrink-0 size-5"
                aria-hidden="true"
              />
            </span>
          </label>
        </div>
      </fieldset>

      <!-- 修正装柜 -->
      <section v-if="selectedMode === 'LOADING'" class="flex flex-col gap-3 min-w-0">
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ t('slhReconciliation.exception.loadingHint') }}
        </p>
        <article class="p-4 border border-border rounded-xl flex flex-col gap-4">
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.codAmountTwd') }}</span>
            <MoneyInput
              v-model="loadingForm.codAmountTwd"
              currency="TWD"
              :currencies="currencyCatalog.currencies.value"
              :currency-selectable="false"
              min="0"
            />
          </div>
          <div class="gap-4 grid sm:grid-cols-2">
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
        </article>
      </section>

      <!-- 修正销售金额 -->
      <section v-else-if="selectedMode === 'SALES'" class="flex flex-col gap-4 min-w-0">
        <template v-if="salesPreview">
          <article class="p-4 border border-border rounded-xl flex flex-col gap-3 min-w-0">
            <header class="flex flex-wrap gap-x-3 gap-y-1 items-baseline justify-between">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ t('slhReconciliation.exception.amountBasisTitle') }}
              </h3>
              <p class="qs-type-meta text-muted-foreground m-0">
                {{ t('slhReconciliation.exception.amountFormula') }}
              </p>
            </header>
            <div class="gap-4 grid sm:grid-cols-3">
              <div class="flex flex-col gap-0.5 min-w-0">
                <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.receivedAmount') }}</span>
                <AmountDisplay :value="salesPreview.receivedAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" class="!justify-start" />
              </div>
              <div class="flex flex-col gap-0.5 min-w-0">
                <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.inFlightAmount') }}</span>
                <AmountDisplay :value="salesPreview.inFlightReceiptAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" class="!justify-start" />
              </div>
              <div class="flex flex-col gap-0.5 min-w-0">
                <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.billCodAmount') }}</span>
                <AmountDisplay :value="salesPreview.billCodAmountTwd" currency="TWD" :currencies="currencyCatalog.currencies.value" class="!justify-start" />
              </div>
            </div>
          </article>

          <article class="p-4 border border-border rounded-xl flex flex-col gap-3 min-w-0">
            <header class="flex flex-wrap gap-x-3 gap-y-2 items-center justify-between">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ t('slhReconciliation.exception.splitTitle') }}
              </h3>
              <FaButton size="sm" variant="outline" type="button" :disabled="submitting" @click="initializeSalesDraft">
                {{ t('slhReconciliation.exception.autoAllocate') }}
              </FaButton>
            </header>
            <dl class="m-0 flex flex-col gap-2">
              <div class="flex gap-2 items-center justify-between">
                <dt class="qs-type-compact-label text-muted-foreground">
                  {{ t('slhReconciliation.exception.currentTotal') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="salesPreview.currentTotalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
                </dd>
              </div>
              <div class="flex gap-2 items-center justify-between">
                <dt class="qs-type-compact-label text-muted-foreground">
                  {{ t('slhReconciliation.exception.targetTotal') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="salesPreview.targetTotalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" class="!font-semibold" />
                </dd>
              </div>
              <div class="flex gap-2 items-center justify-between">
                <dt class="qs-type-compact-label text-muted-foreground">
                  {{ t('slhReconciliation.exception.depositAmount') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="salesPreview.depositDueAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" />
                </dd>
              </div>
              <div class="flex gap-2 items-center justify-between">
                <dt class="qs-type-compact-label text-muted-foreground">
                  {{ t('slhReconciliation.exception.balanceAmount') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="salesBalance ?? '0.00'" currency="TWD" :currencies="currencyCatalog.currencies.value" />
                </dd>
              </div>
            </dl>
            <div class="pt-3 border-t border-border border-dashed flex flex-col gap-2">
              <div class="flex gap-2 items-center justify-between">
                <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.allocatedTotal') }}</span>
                <AmountDisplay :value="salesDraft?.totalAmount ?? '0.00'" currency="TWD" :currencies="currencyCatalog.currencies.value" />
              </div>
              <div class="flex flex-wrap gap-2 items-center justify-between">
                <span class="qs-type-compact-label text-muted-foreground">{{ t('slhReconciliation.exception.pendingDifference') }}</span>
                <div class="flex gap-2 items-center">
                  <AmountDisplay
                    :value="salesDraft?.differenceAmount ?? '0.00'"
                    currency="TWD"
                    :currencies="currencyCatalog.currencies.value"
                    :class="salesDraft?.valid ? 'text-emerald-700 dark:text-emerald-300' : 'text-amber-700 dark:text-amber-300'"
                  />
                  <span v-if="salesDraft?.valid" class="qs-type-meta text-emerald-700 dark:text-emerald-300">
                    {{ t('slhReconciliation.exception.differenceAligned') }}
                  </span>
                </div>
              </div>
            </div>
          </article>

          <article class="p-4 border border-border rounded-xl flex flex-col gap-3 min-w-0">
            <header class="flex flex-wrap gap-x-3 items-baseline justify-between">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ t('slhReconciliation.exception.lineProduct') }}
              </h3>
              <p class="qs-type-meta text-muted-foreground m-0">
                {{ t('slhReconciliation.exception.manualHint') }}
              </p>
            </header>
            <div class="qs-type-compact-label text-muted-foreground gap-2 hidden sm:grid sm:grid-cols-[minmax(0,1fr)_13rem_8rem]">
              <span>{{ t('slhReconciliation.exception.lineProduct') }}</span>
              <span class="text-right">{{ t('slhReconciliation.exception.lineUnitPrice') }}</span>
              <span class="text-right">{{ t('slhReconciliation.exception.lineTargetTotal') }}</span>
            </div>
            <div class="flex flex-col divide-border divide-y">
              <div
                v-for="line in salesDraft?.lines ?? []"
                :key="line.lineId"
                class="py-3 gap-2 grid first:pt-0 last:pb-0 sm:grid-cols-[minmax(0,1fr)_13rem_8rem] sm:items-center"
              >
                <div class="min-w-0">
                  <p class="text-sm m-0 truncate">
                    {{ line.lineNumber }} · {{ line.productName }} × {{ line.quantity }}
                  </p>
                  <p class="qs-type-meta text-muted-foreground m-0">
                    {{ t('slhReconciliation.exception.currentLineTotal') }}
                    {{ line.currentLineTotalAmount }}
                  </p>
                </div>
                <MoneyInput
                  v-model="salesDraftPrices[line.lineId]"
                  currency="TWD"
                  :currencies="currencyCatalog.currencies.value"
                  :currency-selectable="false"
                  min="0"
                  :aria-label="t('slhReconciliation.exception.lineUnitPrice')"
                />
                <span
                  class="qs-type-data text-right"
                  :class="line.changed ? 'font-semibold text-amber-700 dark:text-amber-300' : 'text-muted-foreground'"
                >
                  {{ line.lineTotalAmount }}
                </span>
              </div>
            </div>
            <p
              v-if="salesDraft !== null && salesDraft.lines.some(line => !line.valid)"
              class="qs-type-meta text-amber-700 m-0 dark:text-amber-300"
            >
              {{ t('slhReconciliation.exception.invalidUnitPrice') }}
            </p>
          </article>

          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.reason') }}</span>
            <FaTextarea v-model="salesReason" maxlength="500" :rows="2" :placeholder="t('slhReconciliation.exception.reasonPlaceholder')" />
          </div>
        </template>
      </section>

      <!-- 挂起 -->
      <section v-else-if="selectedMode === 'HOLD'" class="flex flex-col gap-3 min-w-0">
        <article class="p-4 border border-border rounded-xl flex flex-col gap-4">
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.holdKind') }}</span>
            <FaSelect v-model="holdForm.kind" :options="holdKindOptions" class="w-full" />
          </div>
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.holdDescription') }}</span>
            <FaTextarea v-model="holdForm.description" maxlength="1000" :rows="3" :placeholder="t('slhReconciliation.exception.holdDescriptionPlaceholder')" />
          </div>
        </article>
      </section>

      <!-- 可解释放行 -->
      <section v-else class="flex flex-col gap-3 min-w-0">
        <article class="p-4 border border-border rounded-xl flex flex-col gap-3">
          <div class="flex flex-col gap-1">
            <span class="qs-type-compact-label">{{ t('slhReconciliation.exception.explainedNote') }}</span>
            <FaTextarea v-model="explainedNote" maxlength="500" :rows="3" :placeholder="t('slhReconciliation.exception.explainedNotePlaceholder')" />
          </div>
          <p class="qs-type-meta text-muted-foreground m-0">
            {{ t('slhReconciliation.exception.explainedHint') }}
          </p>
        </article>
      </section>
    </div>

    <template #footer>
      <FaButton
        type="button"
        variant="outline"
        class="px-7 min-h-11 w-full sm:w-auto"
        @click="visible = false"
      >
        {{ t('slhBill.cancel') }}
      </FaButton>
      <FaButton
        v-if="selectedMode === 'LOADING'"
        type="button"
        class="px-7 min-h-11 w-full sm:w-auto"
        :loading="submitting"
        :disabled="submitting"
        @click="submitLoading"
      >
        {{ t('slhReconciliation.exception.submit') }}
      </FaButton>
      <FaButton
        v-else-if="selectedMode === 'SALES'"
        type="button"
        class="px-7 min-h-11 w-full sm:w-auto"
        :loading="submitting"
        :disabled="!salesSubmittable || submitting"
        @click="submitSales"
      >
        {{ t('slhReconciliation.exception.submitSales') }}
      </FaButton>
      <FaButton
        v-else-if="selectedMode === 'HOLD'"
        type="button"
        class="px-7 min-h-11 w-full sm:w-auto"
        :loading="submitting"
        :disabled="submitting"
        @click="submitHold"
      >
        {{ t('slhReconciliation.exception.holdSubmit') }}
      </FaButton>
      <FaButton
        v-else
        type="button"
        class="px-7 min-h-11 w-full sm:w-auto"
        :disabled="submitting"
        @click="submitExplained"
      >
        {{ t('slhReconciliation.exception.explainedSubmit') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
