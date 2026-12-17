<script setup lang="ts">
import type { OperatingMiscExpenseCategory, OperatingMiscExpenseSettlementMode } from './logic'
import type {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpenseUserCandidateDto,
} from '@/api/generated/types.gen'
import operatingMiscExpensesApi from '@/api/modules/operating-misc-expenses'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import ExpenseImageUpload from './expense-image-upload.vue'
import {
  filterOperatingMiscUserCandidates,
  findOperatingMiscCategoryMode,
  normalizePositiveMoney,
  operatingMiscExpenseCategoryLabelKey,
  operatingMiscExpenseSettlementModeLabelKey,
  splitOperatingMiscEvenly,
  summarizeOperatingMiscAllocation,
} from './logic'

const props = withDefaults(defineProps<{
  enabled: boolean
  error?: null | string
  modelValue: boolean
  options: OperatingMiscExpenseOptionsDto | null
  optionsError?: null | string
  optionsLoading?: boolean
  submitting?: boolean
}>(), {
  error: null,
  optionsError: null,
  optionsLoading: false,
  submitting: false,
})

const emit = defineEmits<{
  'retryOptions': []
  'submit': [payload: CreateOperatingMiscExpenseDto]
  'update:modelValue': [value: boolean]
}>()

const { t } = useI18n()
const category = ref<OperatingMiscExpenseCategory | ''>('')
const settlementMode = ref<OperatingMiscExpenseSettlementMode | ''>('')
const totalAmount = ref('')
const remark = ref('')
const selectedUserIds = ref<string[]>([])
const allocations = ref<Record<string, string>>({})
const searchKeyword = ref('')
const proofMediaAssetId = ref<string | null>(null)
const uploading = ref(false)
const formError = ref('')
const splitError = ref('')

const busy = computed(() => props.submitting || uploading.value)
const categoryOptions = computed(() => (props.options?.categories ?? []).map(option => ({
  value: option.value,
  label: t(operatingMiscExpenseCategoryLabelKey(option.value)),
})))
const modeOptions = computed(() => (props.options?.otherSettlementModes ?? []).map(mode => ({
  value: mode,
  label: t(operatingMiscExpenseSettlementModeLabelKey(mode)),
})))
const effectiveMode = computed<OperatingMiscExpenseSettlementMode | null>(() => {
  if (category.value === '' || props.options === null) {
    return null
  }
  if (category.value === 'OTHER') {
    return settlementMode.value === '' ? null : settlementMode.value
  }
  return findOperatingMiscCategoryMode(props.options, category.value)
})
const isCompanyFull = computed(() => effectiveMode.value === 'COMPANY_FULL')
const candidates = computed(() => props.options?.userCandidates ?? [])
const filteredCandidates = computed(() => filterOperatingMiscUserCandidates(candidates.value, searchKeyword.value))
const selectedCandidates = computed(() => selectedUserIds.value
  .map(id => candidates.value.find(candidate => candidate.id === id))
  .filter((candidate): candidate is OperatingMiscExpenseUserCandidateDto => candidate !== undefined))
const summary = computed(() => summarizeOperatingMiscAllocation(
  totalAmount.value,
  selectedUserIds.value.map(id => ({ amount: allocations.value[id] ?? '' })),
))
const canSplit = computed(() => (
  effectiveMode.value !== null
  && !isCompanyFull.value
  && selectedUserIds.value.length > 0
  && normalizePositiveMoney(totalAmount.value) !== null
))
const footerMessage = computed(() => formError.value || props.error || '')

function reset(): void {
  category.value = ''
  settlementMode.value = ''
  totalAmount.value = ''
  remark.value = ''
  selectedUserIds.value = []
  allocations.value = {}
  searchKeyword.value = ''
  proofMediaAssetId.value = null
  uploading.value = false
  formError.value = ''
  splitError.value = ''
}

watch(() => props.modelValue, (visible) => {
  if (visible) {
    reset()
  }
})

watch(category, () => {
  settlementMode.value = ''
  formError.value = ''
  splitError.value = ''
})

watch(effectiveMode, (mode) => {
  if (mode === 'COMPANY_FULL') {
    selectedUserIds.value = []
    allocations.value = {}
    splitError.value = ''
  }
})

function toggleUser(candidate: OperatingMiscExpenseUserCandidateDto, checked: boolean): void {
  if (!candidate.selectable) {
    return
  }
  if (checked) {
    if (!selectedUserIds.value.includes(candidate.id)) {
      selectedUserIds.value.push(candidate.id)
      allocations.value[candidate.id] = allocations.value[candidate.id] ?? ''
    }
    return
  }
  selectedUserIds.value = selectedUserIds.value.filter(id => id !== candidate.id)
  delete allocations.value[candidate.id]
}

function removeUser(id: string): void {
  selectedUserIds.value = selectedUserIds.value.filter(value => value !== id)
  delete allocations.value[id]
}

async function uploadProof(file: File, signal: AbortSignal) {
  const response = await operatingMiscExpensesApi.uploadProof(file, signal)
  return { mediaAssetId: response.data.mediaAssetId }
}

function splitEvenly(): void {
  splitError.value = ''
  const amounts = splitOperatingMiscEvenly(totalAmount.value, selectedUserIds.value.length)
  if (amounts === null) {
    splitError.value = t('operatingMisc.hint.splitFailed')
    return
  }
  selectedUserIds.value.forEach((id, index) => {
    allocations.value[id] = amounts[index] ?? ''
  })
}

function unresolvedCandidateReason(candidate: OperatingMiscExpenseUserCandidateDto): string {
  return candidate.unavailableReason === 'SHARE_RATE_MISSING'
    ? t('operatingMisc.field.noShareRate')
    : t('operatingMisc.field.noFundAccount')
}

function fail(messageKey: string): void {
  formError.value = t(messageKey)
}

function submit(): void {
  formError.value = ''
  splitError.value = ''
  if (!props.enabled) {
    fail('operatingMisc.error.noCreatePermission')
    return
  }
  if (category.value === '') {
    fail('operatingMisc.error.missingCategory')
    return
  }
  if (category.value === 'OTHER' && settlementMode.value === '') {
    fail('operatingMisc.error.missingMode')
    return
  }
  const normalizedTotal = normalizePositiveMoney(totalAmount.value)
  if (normalizedTotal === null) {
    fail('operatingMisc.error.missingTotal')
    return
  }
  if (proofMediaAssetId.value === null) {
    fail('operatingMisc.error.missingProof')
    return
  }
  const payload: CreateOperatingMiscExpenseDto = {
    category: category.value,
    ...(category.value === 'OTHER' ? { settlementMode: settlementMode.value as OperatingMiscExpenseSettlementMode } : {}),
    totalAmountCny: normalizedTotal,
    paymentProofMediaAssetId: proofMediaAssetId.value,
    ...(remark.value.trim().length === 0 ? {} : { remark: remark.value.trim() }),
  }
  if (!isCompanyFull.value) {
    if (selectedUserIds.value.length === 0) {
      fail('operatingMisc.error.missingUsers')
      return
    }
    const items: { userId: string, amount: string }[] = []
    for (const id of selectedUserIds.value) {
      const normalized = normalizePositiveMoney(allocations.value[id] ?? '')
      if (normalized === null) {
        fail('operatingMisc.error.invalidAmount')
        return
      }
      items.push({ userId: id, amount: normalized })
    }
    if (!summary.value.valid || !summary.value.balanced) {
      fail('operatingMisc.error.unbalanced')
      return
    }
    payload.items = items
  }
  emit('submit', payload)
}

function close(): void {
  if (!busy.value) {
    emit('update:modelValue', false)
  }
}

function updateVisible(value: boolean): void {
  if (value) {
    emit('update:modelValue', true)
    return
  }
  close()
}
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="t('operatingMisc.create.title')"
    :description="t('operatingMisc.create.description')"
    size="xl"
    :submitting="busy"
    :dismiss-on-escape="!busy"
    :dismiss-on-overlay="!busy"
    @update:model-value="updateVisible"
  >
    <FaAlert v-if="!enabled" :description="t('operatingMisc.error.noCreatePermission')" class="mb-4" />
    <FaAlert v-if="props.optionsError" variant="destructive" :description="props.optionsError" class="mb-4" role="alert">
      <template #actions>
        <FaButton type="button" variant="outline" size="sm" @click="emit('retryOptions')">
          {{ t('operatingMisc.action.retry') }}
        </FaButton>
      </template>
    </FaAlert>

    <div class="gap-4 grid min-w-0">
      <div class="gap-4 grid grid-cols-[minmax(0,1fr)_minmax(0,1fr)] max-sm:grid-cols-1">
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-medium">
            <span aria-hidden="true" class="text-destructive">*</span>
            {{ t('operatingMisc.field.category') }}
          </span>
          <FaSelect
            v-model="category"
            :options="categoryOptions"
            :disabled="busy || optionsLoading || !enabled || options === null"
            :placeholder="t('operatingMisc.field.category')"
            class="w-full"
            :aria-label="t('operatingMisc.field.category')"
          />
        </label>

        <div v-if="category === 'OTHER'" class="flex flex-col gap-1.5">
          <span class="text-sm font-medium">
            <span aria-hidden="true" class="text-destructive">*</span>
            {{ t('operatingMisc.field.settlementMode') }}
          </span>
          <FaSelect
            v-model="settlementMode"
            :options="modeOptions"
            :disabled="busy || optionsLoading || !enabled || options === null"
            :placeholder="t('operatingMisc.field.settlementMode')"
            class="w-full"
            :aria-label="t('operatingMisc.field.settlementMode')"
          />
        </div>
        <div v-else class="flex flex-col gap-1.5">
          <span class="text-sm font-medium">{{ t('operatingMisc.field.settlementMode') }}</span>
          <div class="min-h-11 px-3 border border-border rounded-md bg-muted/25 flex items-center sm:min-h-9">
            <span v-if="effectiveMode" class="qs-type-body-medium">
              {{ t(operatingMiscExpenseSettlementModeLabelKey(effectiveMode)) }}
            </span>
            <span v-else class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.field.noValue') }}</span>
          </div>
        </div>
      </div>

      <p v-if="isCompanyFull" class="qs-type-meta text-muted-foreground m-0">
        {{ t('operatingMisc.field.companyFullHint') }}
      </p>

      <div class="gap-4 grid grid-cols-[minmax(0,1fr)_minmax(0,1fr)] max-sm:grid-cols-1">
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-medium">
            <span aria-hidden="true" class="text-destructive">*</span>
            {{ t('operatingMisc.field.totalAmountCny') }}
          </span>
          <FaInput
            v-model="totalAmount"
            inputmode="decimal"
            autocomplete="off"
            placeholder="0.00"
            :disabled="busy || !enabled"
            :aria-label="t('operatingMisc.field.totalAmountCny')"
          />
        </label>
        <label class="flex flex-col gap-1.5">
          <span class="text-sm font-medium">{{ t('operatingMisc.field.remark') }}</span>
          <FaInput
            v-model="remark"
            maxlength="500"
            :disabled="busy || !enabled"
            :aria-label="t('operatingMisc.field.remark')"
          />
        </label>
      </div>

      <section v-if="!isCompanyFull && category !== ''" class="gap-4 grid p-4 border border-border rounded-xl min-w-0">
        <div class="flex flex-col gap-2 min-w-0">
          <div class="flex flex-wrap gap-2 items-center justify-between">
            <span class="text-sm font-medium">
              <span aria-hidden="true" class="text-destructive">*</span>
              {{ t('operatingMisc.field.selectUsers') }}
            </span>
            <FaInput
              v-model="searchKeyword"
              :placeholder="t('operatingMisc.field.selectUsersPlaceholder')"
              :disabled="busy || !enabled"
              class="w-56 max-sm:w-full"
              :aria-label="t('operatingMisc.field.selectUsersPlaceholder')"
            />
          </div>
          <p class="qs-type-meta text-muted-foreground m-0">
            {{ t('operatingMisc.hint.allocation') }}
          </p>
          <div v-if="optionsLoading" class="qs-type-meta text-muted-foreground py-3">
            {{ t('operatingMisc.loading') }}
          </div>
          <div v-else-if="filteredCandidates.length === 0" class="qs-type-meta text-muted-foreground py-3">
            {{ t('operatingMisc.hint.noCandidates') }}
          </div>
          <div v-else class="max-h-56 p-2 border border-border rounded-lg overflow-y-auto grid gap-1 sm:grid-cols-2">
            <label
              v-for="candidate in filteredCandidates"
              :key="candidate.id"
              class="px-2 py-1.5 rounded-md flex gap-2 items-center"
              :class="candidate.selectable ? 'cursor-pointer hover:bg-muted/50' : 'opacity-60 cursor-not-allowed'"
            >
              <FaCheckbox
                :model-value="selectedUserIds.includes(candidate.id)"
                :disabled="busy || !enabled || !candidate.selectable"
                @update:model-value="toggleUser(candidate, Boolean($event))"
              />
              <span class="min-w-0 flex flex-col">
                <span class="qs-type-body-medium truncate">{{ candidate.displayName }}</span>
                <span class="qs-type-meta text-muted-foreground truncate">
                  <template v-if="candidate.selectable">
                    {{ candidate.username }} · {{ t('operatingMisc.field.userShareRate') }} {{ candidate.userShareRate }}%
                  </template>
                  <template v-else>
                    {{ unresolvedCandidateReason(candidate) }}
                  </template>
                </span>
              </span>
            </label>
          </div>
        </div>

        <div v-if="selectedCandidates.length > 0" class="gap-3 grid min-w-0">
          <div class="flex flex-wrap gap-2 items-center justify-between">
            <div class="flex flex-col gap-0.5">
              <span class="text-sm font-medium">{{ t('operatingMisc.field.settlementSummary') }}</span>
              <span v-if="summary.valid" class="qs-type-meta" :class="summary.balanced ? 'text-primary dark:text-emerald-300' : 'text-destructive'">
                {{ summary.balanced
                  ? t('operatingMisc.hint.allocationBalanced')
                  : t('operatingMisc.hint.allocationBalance', { allocated: summary.allocated, difference: summary.difference }) }}
              </span>
            </div>
            <div class="flex flex-col gap-1 items-end">
              <FaButton type="button" variant="outline" size="sm" :disabled="busy || !enabled || !canSplit" :title="t('operatingMisc.action.splitEvenlyHint')" @click="splitEvenly">
                {{ t('operatingMisc.action.splitEvenly') }}
              </FaButton>
              <span v-if="splitError" role="alert" class="qs-type-meta text-destructive">{{ splitError }}</span>
            </div>
          </div>

          <div class="gap-2 grid">
            <div v-for="candidate in selectedCandidates" :key="candidate.id" class="gap-2 grid grid-cols-[minmax(0,1fr)_140px_auto] items-center max-sm:grid-cols-[minmax(0,1fr)_110px_auto]">
              <span class="min-w-0 flex flex-col">
                <span class="qs-type-body-medium truncate">{{ candidate.displayName }}</span>
                <span class="qs-type-meta text-muted-foreground tabular-nums">{{ candidate.username }} · {{ candidate.userShareRate ?? '—' }}%</span>
              </span>
              <FaInput
                v-model="allocations[candidate.id]"
                inputmode="decimal"
                autocomplete="off"
                placeholder="0.00"
                :disabled="busy || !enabled"
                :aria-label="`${candidate.displayName} ${t('operatingMisc.field.allocationAmount')}`"
              />
              <FaButton type="button" variant="ghost" size="sm" class="min-h-11 sm:min-h-8" :disabled="busy || !enabled" :aria-label="`${t('operatingMisc.action.removeUser')} ${candidate.displayName}`" @click="removeUser(candidate.id)">
                <FaIcon name="i-lucide:trash-2" class="size-4" aria-hidden="true" />
              </FaButton>
            </div>
          </div>
        </div>
      </section>

      <div class="flex flex-col gap-1.5">
        <span class="text-sm font-medium">
          <span aria-hidden="true" class="text-destructive">*</span>
          {{ t('operatingMisc.field.paymentProof') }}
        </span>
        <ExpenseImageUpload
          v-model="proofMediaAssetId"
          :enabled="enabled && !busy"
          :disabled="submitting"
          :upload="uploadProof"
          :label="t('operatingMisc.field.paymentProof')"
          :hint="t('operatingMisc.upload.hint')"
          :reset-key="modelValue ? 'open' : 'closed'"
          @busy-change="uploading = $event"
        />
      </div>
    </div>

    <template #footer>
      <p v-if="footerMessage" role="alert" class="qs-type-meta text-destructive m-0 sm:mr-auto sm:max-w-[60%]">
        {{ footerMessage }}
      </p>
      <p v-else class="qs-type-meta text-muted-foreground m-0 sm:mr-auto">
        {{ t('operatingMisc.create.submitHint') }}
      </p>
      <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :disabled="busy" @click="close">
        {{ t('operatingMisc.action.cancel') }}
      </FaButton>
      <FaButton
        type="button"
        class="min-h-11 w-full sm:min-h-9 sm:w-auto"
        :loading="submitting"
        :disabled="busy || !enabled || optionsLoading || options === null"
        @click="submit"
      >
        {{ t('operatingMisc.action.submitCreate') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
