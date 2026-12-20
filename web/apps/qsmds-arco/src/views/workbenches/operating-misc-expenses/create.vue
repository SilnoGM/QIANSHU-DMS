<script setup lang="ts">
import type { OperatingMiscExpenseCategory, OperatingMiscExpenseSettlementMode } from './logic'
import type {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseOptionsDto,
  OperatingMiscExpenseUserCandidateDto,
} from '@/api/generated/types.gen'
import { getApiClientFailureMessage } from '@/api/errors'
import operatingMiscExpensesApi from '@/api/modules/operating-misc-expenses'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import ExpenseImageUpload from './expense-image-upload.vue'
import {
  filterOperatingMiscUserCandidates,
  findOperatingMiscCategoryMode,
  formatMoneyCents,
  moneyToCents,
  normalizePositiveMoney,
  operatingMiscExpenseCategoryLabelKey,
  operatingMiscExpenseSettlementModeLabelKey,
  splitOperatingMiscEvenly,
  summarizeOperatingMiscAllocation,
} from './logic'

defineOptions({ name: 'FinanceOperatingMiscExpenseCreate' })

/**
 * 新增运营杂费独立页：替代原新增弹窗，保存后立即入账并返回列表。
 * 页面不保活，每次进入都是新表单；幂等键与页面实例同生命周期，
 * 同一表单重试复用同一个键，成功后替换回列表并随组件卸载丢弃。
 */
const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const router = useRouter()
const toast = useQsToast()

const MODE_HINT_KEYS: Record<OperatingMiscExpenseSettlementMode, string> = {
  USER_COMPANY_SHARE: 'operatingMisc.modeHint.userCompanyShare',
  COMPANY_FULL: 'operatingMisc.modeHint.companyFull',
  USER_FULL: 'operatingMisc.modeHint.userFull',
}
const MODE_ICON_NAMES: Record<OperatingMiscExpenseSettlementMode, string> = {
  USER_COMPANY_SHARE: 'i-lucide:users',
  COMPANY_FULL: 'i-lucide:building-2',
  USER_FULL: 'i-lucide:user-round',
}

const canCreate = computed(() => auth('operating-misc-expenses:create'))
const options = ref<OperatingMiscExpenseOptionsDto | null>(null)
const optionsLoading = ref(false)
const optionsError = ref('')
const submitting = ref(false)
const createError = ref('')
// 幂等键在进入页面时生成一次：网络失败重试复用同一个键，避免服务端已入账时重复创建。
const createKey = crypto.randomUUID()
let optionsController: AbortController | null = null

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

const busy = computed(() => submitting.value || uploading.value)
const categoryOptions = computed(() => (options.value?.categories ?? []).map(option => ({
  value: option.value,
  label: t(operatingMiscExpenseCategoryLabelKey(option.value)),
})))
const modeOptions = computed(() => (options.value?.otherSettlementModes ?? []).map(mode => ({
  value: mode,
  label: t(operatingMiscExpenseSettlementModeLabelKey(mode)),
})))
const effectiveMode = computed<OperatingMiscExpenseSettlementMode | null>(() => {
  if (category.value === '' || options.value === null) {
    return null
  }
  if (category.value === 'OTHER') {
    return settlementMode.value === '' ? null : settlementMode.value
  }
  return findOperatingMiscCategoryMode(options.value, category.value)
})
const isCompanyFull = computed(() => effectiveMode.value === 'COMPANY_FULL')
const modeHint = computed(() => effectiveMode.value === null ? '' : t(MODE_HINT_KEYS[effectiveMode.value]))
const modeIcon = computed(() => effectiveMode.value === null ? 'i-lucide:info' : MODE_ICON_NAMES[effectiveMode.value])
const candidates = computed(() => options.value?.userCandidates ?? [])
const selectableCandidateCount = computed(() => candidates.value.filter(candidate => candidate.selectable).length)
const filteredCandidates = computed(() => filterOperatingMiscUserCandidates(candidates.value, searchKeyword.value))
const selectedCandidates = computed(() => selectedUserIds.value
  .map(id => candidates.value.find(candidate => candidate.id === id))
  .filter((candidate): candidate is OperatingMiscExpenseUserCandidateDto => candidate !== undefined))
const summary = computed(() => summarizeOperatingMiscAllocation(
  totalAmount.value,
  selectedUserIds.value.map(id => ({ amount: allocations.value[id] ?? '' })),
))
const totalCents = computed(() => {
  const cents = moneyToCents(totalAmount.value)
  return cents !== null && cents > 0n ? cents : null
})
const allocatedCents = computed(() => selectedUserIds.value.reduce<bigint>((sum, id) => {
  const cents = moneyToCents(allocations.value[id] ?? '')
  return cents !== null && cents > 0n ? sum + cents : sum
}, 0n))
const differenceCents = computed(() => totalCents.value === null ? null : totalCents.value - allocatedCents.value)
const totalDisplay = computed(() => totalCents.value === null ? '—' : formatMoneyCents(totalCents.value))
const allocatedDisplay = computed(() => formatMoneyCents(allocatedCents.value))
const differenceDisplay = computed(() => {
  if (differenceCents.value === null) {
    return '—'
  }
  const sign = differenceCents.value > 0n ? '+' : ''
  return `${sign}${formatMoneyCents(differenceCents.value)}`
})
const differenceTone = computed(() => {
  if (differenceCents.value === null) {
    return 'text-muted-foreground'
  }
  if (differenceCents.value === 0n) {
    return 'text-primary dark:text-emerald-300'
  }
  return allocatedCents.value > 0n ? 'text-destructive' : 'text-muted-foreground'
})
const canSplit = computed(() => (
  effectiveMode.value !== null
  && !isCompanyFull.value
  && selectedUserIds.value.length > 0
  && normalizePositiveMoney(totalAmount.value) !== null
))
const footerMessage = computed(() => formError.value || createError.value)

/**
 * 加载运营杂费选项；受身份纪元与当前请求控制器双重保护，避免旧身份响应写回页面。
 * 失败保留可重试错误，让用户无需离开页面即可恢复。
 */
async function loadOptions(): Promise<void> {
  optionsController?.abort()
  if (!canCreate.value) {
    optionsController = null
    optionsLoading.value = false
    options.value = null
    optionsError.value = ''
    return
  }
  const request = new AbortController()
  optionsController = request
  optionsLoading.value = true
  optionsError.value = ''
  const epoch = account.authEpoch
  try {
    const response = await operatingMiscExpensesApi.options(request.signal)
    if (!request.signal.aborted && optionsController === request && account.authEpoch === epoch) {
      options.value = response.data
    }
  }
  catch (failure) {
    if (!request.signal.aborted && optionsController === request && account.authEpoch === epoch) {
      options.value = null
      optionsError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.loadOptions'))
    }
  }
  finally {
    if (optionsController === request) {
      optionsLoading.value = false
      optionsController = null
    }
  }
}

watch(category, () => {
  settlementMode.value = ''
  formError.value = ''
  createError.value = ''
  splitError.value = ''
})

watch(effectiveMode, (mode) => {
  if (mode === 'COMPANY_FULL') {
    selectedUserIds.value = []
    allocations.value = {}
    splitError.value = ''
  }
})

watch(() => [canCreate.value, account.authEpoch] as const, ([allowed]) => {
  if (allowed) {
    void loadOptions()
  }
  else {
    optionsController?.abort()
    optionsController = null
    options.value = null
    optionsError.value = ''
    optionsLoading.value = false
  }
}, { immediate: true })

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

async function submit(): Promise<void> {
  formError.value = ''
  splitError.value = ''
  createError.value = ''
  if (submitting.value || uploading.value) {
    return
  }
  if (!canCreate.value) {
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
  submitting.value = true
  let succeeded = false
  try {
    await operatingMiscExpensesApi.create(payload, createKey)
    succeeded = true
  }
  catch (failure) {
    createError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.create'))
  }
  finally {
    submitting.value = false
  }
  if (!succeeded) {
    return
  }
  toast.success(t('operatingMisc.toast.created'))
  // 路由离开守卫把提交中视为硬阻止，必须先释放 submitting 再替换路由；
  // 提前跳转会被静默取消，服务端已入账但页面仍停在表单。
  await router.replace({ name: 'qsFinanceRealtimeOperatingMiscExpenses' })
}

function goBack(): void {
  if (busy.value) {
    return
  }
  void router.push({ name: 'qsFinanceRealtimeOperatingMiscExpenses' })
}

// 独立页没有弹窗遮罩阻止离开，提交或截图上传进行中必须拦截路由切换。
onBeforeRouteLeave(() => {
  if (submitting.value || uploading.value) {
    return false
  }
  return true
})

onBeforeUnmount(() => {
  optionsController?.abort()
  optionsController = null
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('operatingMisc.create.title')" :description="t('operatingMisc.create.description')">
      <FaButton
        type="button"
        variant="outline"
        class="min-h-11 sm:min-h-9"
        :disabled="busy"
        @click="goBack"
      >
        <FaIcon name="i-lucide:arrow-left" aria-hidden="true" />
        {{ t('operatingMisc.action.backToList') }}
      </FaButton>
    </FaPageHeader>

    <FaPageMain v-if="!canCreate" class="min-w-0">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('operatingMisc.error.noCreatePermission')" class="py-12" />
    </FaPageMain>

    <FaPageMain v-else class="min-w-0" :aria-busy="submitting || optionsLoading">
      <FaAlert v-if="optionsError" variant="destructive" :description="optionsError" class="mb-4" role="alert">
        <template #actions>
          <FaButton type="button" variant="outline" size="sm" @click="loadOptions">
            {{ t('operatingMisc.action.retry') }}
          </FaButton>
        </template>
      </FaAlert>

      <div class="gap-5 grid min-w-0">
        <section class="gap-3 grid min-w-0">
          <span class="qs-type-component-title">{{ t('operatingMisc.create.sectionBasic') }}</span>
          <div class="gap-4 grid grid-cols-1 sm:grid-cols-2">
            <label class="flex flex-col gap-1.5">
              <span class="text-sm font-medium">
                <span aria-hidden="true" class="text-destructive">*</span>
                {{ t('operatingMisc.field.category') }}
              </span>
              <FaSelect
                v-model="category"
                :options="categoryOptions"
                :disabled="busy || optionsLoading || !canCreate || options === null"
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
                :disabled="busy || optionsLoading || !canCreate || options === null"
                :placeholder="t('operatingMisc.field.settlementMode')"
                class="w-full"
                :aria-label="t('operatingMisc.field.settlementMode')"
              />
            </div>
            <div v-else class="flex flex-col gap-1.5">
              <span class="text-sm font-medium">{{ t('operatingMisc.field.settlementMode') }}</span>
              <div class="min-h-11 px-3 border border-border rounded-md bg-muted/30 flex gap-2 items-center sm:min-h-9">
                <FaIcon :name="modeIcon" class="text-muted-foreground shrink-0 size-4" aria-hidden="true" />
                <span v-if="effectiveMode" class="qs-type-body-medium">
                  {{ t(operatingMiscExpenseSettlementModeLabelKey(effectiveMode)) }}
                </span>
                <span v-else class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.field.noValue') }}</span>
              </div>
            </div>
          </div>
          <p v-if="modeHint" class="qs-type-meta text-muted-foreground m-0">
            {{ modeHint }}
          </p>

          <div class="gap-4 grid grid-cols-1 sm:grid-cols-2">
            <label class="flex flex-col gap-1.5">
              <span class="text-sm font-medium">
                <span aria-hidden="true" class="text-destructive">*</span>
                {{ t('operatingMisc.field.totalAmountCny') }}
              </span>
              <FaInput
                v-model="totalAmount"
                class="w-full"
                inputmode="decimal"
                autocomplete="off"
                placeholder="0.00"
                input-class="text-right font-mono tabular-nums"
                :disabled="busy || !canCreate"
                :aria-label="t('operatingMisc.field.totalAmountCny')"
              >
                <template #start>
                  <span class="qs-type-meta text-muted-foreground">¥</span>
                </template>
              </FaInput>
              <span v-if="!isCompanyFull && category !== ''" class="qs-type-meta text-muted-foreground">
                {{ t('operatingMisc.create.totalHint') }}
              </span>
            </label>
            <label class="flex flex-col gap-1.5">
              <span class="flex gap-2 items-center text-sm font-medium">
                {{ t('operatingMisc.field.remark') }}
                <span class="qs-type-meta px-1.5 py-0.5 border border-border rounded bg-muted/40 text-muted-foreground font-normal">
                  {{ t('operatingMisc.create.optional') }}
                </span>
              </span>
              <FaInput
                v-model="remark"
                class="w-full"
                maxlength="500"
                :placeholder="t('operatingMisc.create.remarkPlaceholder')"
                :disabled="busy || !canCreate"
                :aria-label="t('operatingMisc.field.remark')"
              />
            </label>
          </div>
        </section>

        <section v-if="category !== ''" class="gap-4 grid p-4 border border-border rounded-xl bg-muted/20 min-w-0">
          <template v-if="!isCompanyFull">
            <div class="flex flex-col gap-0.5 min-w-0">
              <span class="flex flex-wrap gap-2 items-center qs-type-component-title">
                {{ t('operatingMisc.create.sectionAllocation') }}
                <span class="qs-type-meta px-1.5 py-0.5 border border-border rounded bg-background text-muted-foreground font-normal">
                  {{ t('operatingMisc.create.selectedCount', { count: selectedCandidates.length }) }}
                </span>
              </span>
              <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.hint.allocation') }}</span>
            </div>

            <div class="gap-4 grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)] min-w-0">
              <div class="gap-2 grid content-start min-w-0">
                <div class="flex gap-2 items-center justify-between">
                  <span class="text-sm font-medium">
                    <span aria-hidden="true" class="text-destructive">*</span>
                    {{ t('operatingMisc.field.selectUsers') }}
                  </span>
                  <span class="qs-type-meta text-muted-foreground">
                    {{ t('operatingMisc.create.candidateCount', { count: selectableCandidateCount }) }}
                  </span>
                </div>
                <FaInput
                  v-model="searchKeyword"
                  clearable
                  :placeholder="t('operatingMisc.field.selectUsersPlaceholder')"
                  :disabled="busy || !canCreate"
                  class="w-full"
                  :aria-label="t('operatingMisc.field.selectUsersPlaceholder')"
                >
                  <template #start>
                    <FaIcon name="i-lucide:search" class="text-muted-foreground size-4" aria-hidden="true" />
                  </template>
                </FaInput>
                <div v-if="optionsLoading" class="qs-type-meta text-muted-foreground py-3">
                  {{ t('operatingMisc.loading') }}
                </div>
                <div v-else-if="selectableCandidateCount === 0" class="qs-type-meta text-muted-foreground py-3">
                  {{ t('operatingMisc.hint.noCandidates') }}
                </div>
                <div v-else-if="filteredCandidates.length === 0" class="qs-type-meta text-muted-foreground py-3">
                  {{ t('operatingMisc.create.noMatch') }}
                </div>
                <div v-else class="max-h-72 p-1.5 border border-border rounded-lg bg-background overflow-y-auto grid gap-1 content-start">
                  <label
                    v-for="candidate in filteredCandidates"
                    :key="candidate.id"
                    class="px-2.5 py-2 border rounded-lg flex gap-2.5 items-center transition-colors"
                    :class="selectedUserIds.includes(candidate.id)
                      ? 'border-primary/35 bg-primary/5 cursor-pointer'
                      : candidate.selectable
                        ? 'border-transparent hover:border-border hover:bg-muted/40 cursor-pointer'
                        : 'border-transparent bg-muted/30 opacity-65 cursor-not-allowed'"
                  >
                    <FaCheckbox
                      :model-value="selectedUserIds.includes(candidate.id)"
                      :disabled="busy || !canCreate || !candidate.selectable"
                      @update:model-value="toggleUser(candidate, Boolean($event))"
                    />
                    <span class="min-w-0 flex-1 flex flex-col gap-0.5">
                      <span class="flex gap-1.5 items-center min-w-0">
                        <QsPersonDisplay :display-name="candidate.displayName" :avatar-url="candidate.avatarUrl" size="sm" />
                        <span class="qs-type-meta text-muted-foreground truncate">
                          {{ candidate.username }}
                        </span>
                      </span>
                      <span v-if="!candidate.selectable" class="qs-type-meta text-destructive">
                        {{ unresolvedCandidateReason(candidate) }}
                      </span>
                    </span>
                  </label>
                </div>
              </div>

              <div class="gap-3 grid content-start min-w-0">
                <div class="flex gap-2 items-center justify-between">
                  <span class="text-sm font-medium">{{ t('operatingMisc.create.allocationTitle') }}</span>
                  <FaButton
                    type="button"
                    variant="outline"
                    size="sm"
                    :disabled="busy || !canCreate || !canSplit"
                    :title="t('operatingMisc.action.splitEvenlyHint')"
                    @click="splitEvenly"
                  >
                    <FaIcon name="i-lucide:calculator" class="size-4" aria-hidden="true" />
                    {{ t('operatingMisc.action.splitEvenly') }}
                  </FaButton>
                </div>

                <div v-if="selectedCandidates.length === 0" class="p-5 border border-border rounded-lg border-dashed bg-background flex flex-col gap-2 items-center justify-center text-center">
                  <FaIcon name="i-lucide:users" class="text-muted-foreground size-6" aria-hidden="true" />
                  <span class="qs-type-body-medium">{{ t('operatingMisc.create.allocationEmptyTitle') }}</span>
                  <span class="qs-type-meta text-muted-foreground max-w-72">
                    {{ t('operatingMisc.create.allocationEmptyDescription') }}
                  </span>
                </div>

                <template v-else>
                  <div class="p-3 border border-border rounded-lg bg-background grid grid-cols-3 gap-2" role="status" aria-live="polite">
                    <div class="min-w-0 flex flex-col gap-0.5">
                      <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.create.summaryTotal') }}</span>
                      <span class="qs-type-body-medium font-mono tabular-nums">{{ totalDisplay }}</span>
                    </div>
                    <div class="min-w-0 flex flex-col gap-0.5">
                      <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.create.summaryAllocated') }}</span>
                      <span class="qs-type-body-medium font-mono tabular-nums">{{ allocatedDisplay }}</span>
                    </div>
                    <div class="min-w-0 flex flex-col gap-0.5 items-end">
                      <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.create.summaryDifference') }}</span>
                      <span class="qs-type-body-medium font-mono tabular-nums" :class="differenceTone">{{ differenceDisplay }}</span>
                    </div>
                  </div>
                  <span v-if="splitError" role="alert" class="qs-type-meta text-destructive">{{ splitError }}</span>
                  <div class="max-h-72 gap-2 grid overflow-y-auto grid-cols-1 content-start">
                    <div v-for="candidate in selectedCandidates" :key="candidate.id" class="p-2.5 border border-border rounded-lg bg-background grid gap-2 grid-cols-[minmax(0,1fr)_160px_auto] items-center max-sm:grid-cols-[minmax(0,1fr)_125px_auto]">
                      <span class="min-w-0 flex flex-col gap-0.5">
                        <QsPersonDisplay :display-name="candidate.displayName" :avatar-url="candidate.avatarUrl" size="sm" />
                        <span class="qs-type-meta text-muted-foreground truncate">{{ candidate.username }}</span>
                      </span>
                      <FaInput
                        v-model="allocations[candidate.id]"
                        class="w-full min-w-0"
                        inputmode="decimal"
                        autocomplete="off"
                        placeholder="0.00"
                        input-class="text-right font-mono tabular-nums"
                        :disabled="busy || !canCreate"
                        :aria-label="`${candidate.displayName} ${t('operatingMisc.field.allocationAmount')}`"
                      >
                        <template #start>
                          <span class="qs-type-meta text-muted-foreground">¥</span>
                        </template>
                      </FaInput>
                      <FaButton type="button" variant="ghost" size="sm" class="min-h-11 sm:min-h-8" :disabled="busy || !canCreate" :aria-label="`${t('operatingMisc.action.removeUser')} ${candidate.displayName}`" @click="removeUser(candidate.id)">
                        <FaIcon name="i-lucide:trash-2" class="size-4" aria-hidden="true" />
                      </FaButton>
                    </div>
                  </div>
                </template>
              </div>
            </div>
          </template>

          <template v-else>
            <div class="p-4 border border-border rounded-xl bg-background flex flex-wrap gap-3 items-center">
              <span class="p-2.5 rounded-lg bg-primary/10 text-primary flex items-center justify-center shrink-0">
                <FaIcon name="i-lucide:building-2" class="size-5" aria-hidden="true" />
              </span>
              <div class="min-w-0 flex-1 flex flex-col gap-0.5">
                <span class="qs-type-body-medium">{{ t('operatingMisc.create.companyFullTitle') }}</span>
                <span class="qs-type-meta text-muted-foreground">{{ t('operatingMisc.create.companyFullDescription') }}</span>
              </div>
            </div>
          </template>
        </section>

        <section class="gap-2 grid min-w-0">
          <span class="text-sm font-medium">
            <span aria-hidden="true" class="text-destructive">*</span>
            {{ t('operatingMisc.field.paymentProof') }}
          </span>
          <ExpenseImageUpload
            v-model="proofMediaAssetId"
            class="w-full"
            :enabled="canCreate"
            :disabled="submitting"
            :upload="uploadProof"
            :label="t('operatingMisc.field.paymentProof')"
            :hint="t('operatingMisc.upload.hint')"
            @busy-change="uploading = $event"
          />
        </section>
      </div>
    </FaPageMain>

    <FaFixedBar v-if="canCreate" position="bottom" class="pb-[max(1rem,env(safe-area-inset-bottom))] border-t border-border">
      <div class="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <p v-if="footerMessage" role="alert" class="qs-type-meta text-destructive m-0 sm:max-w-[60%]">
          {{ footerMessage }}
        </p>
        <p v-else class="qs-type-meta text-muted-foreground m-0">
          {{ t('operatingMisc.create.submitHint') }}
        </p>
        <div class="flex flex-col gap-3 sm:flex-row sm:gap-2 sm:items-center">
          <FaButton type="button" variant="outline" class="min-h-11 w-full sm:min-h-9 sm:w-auto" :disabled="busy" @click="goBack">
            {{ t('operatingMisc.action.cancel') }}
          </FaButton>
          <FaButton
            type="button"
            class="min-h-11 w-full sm:min-h-9 sm:w-auto"
            :loading="submitting"
            :disabled="busy || !canCreate || optionsLoading || options === null"
            @click="submit"
          >
            {{ t('operatingMisc.action.submitCreate') }}
          </FaButton>
        </div>
      </div>
    </FaFixedBar>
  </div>
</template>
