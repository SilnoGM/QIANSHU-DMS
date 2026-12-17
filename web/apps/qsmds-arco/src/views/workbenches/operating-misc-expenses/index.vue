<script setup lang="ts">
import type { OperatingMiscExpenseCategory, OperatingMiscExpenseStatus } from './logic'
import type {
  CreateOperatingMiscExpenseDto,
  OperatingMiscExpenseDto,
  OperatingMiscExpenseOptionsDto,
} from '@/api/generated/types.gen'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import { getApiClientFailureMessage } from '@/api/errors'
import operatingMiscExpensesApi from '@/api/modules/operating-misc-expenses'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import CreateModal from './create-modal.vue'
import {
  OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS,
  OPERATING_MISC_EXPENSE_STATUS_FILTER_OPTIONS,
  operatingMiscExpenseCategoryLabelKey,
  operatingMiscExpenseProofUrl,
  operatingMiscExpenseSettlementModeLabelKey,
  operatingMiscExpenseStatusMeta,
  sumOperatingMiscExpenseCounts,
} from './logic'

defineOptions({ name: 'FinanceOperatingMiscExpenses' })

const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const router = useRouter()
const route = useRoute()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const canRead = computed(() => auth('operating-misc-expenses:read'))
const canCreate = computed(() => auth('operating-misc-expenses:create'))
const active = ref(false)
const status = ref<'ALL' | OperatingMiscExpenseStatus>('ALL')
const category = ref<'ALL' | OperatingMiscExpenseCategory>('ALL')
const keyword = ref('')
const page = ref(1)
const pageSize = ref(20)
const total = ref(0)
const items = ref<OperatingMiscExpenseDto[]>([])
const counts = ref<Record<string, number>>({})
const loading = ref(false)
const loadError = ref('')
const createOpen = ref(false)
const createKey = ref('')
const creating = ref(false)
const createError = ref('')
const options = ref<OperatingMiscExpenseOptionsDto | null>(null)
const optionsLoading = ref(false)
const optionsError = ref('')
let controller: AbortController | null = null
let optionsController: AbortController | null = null

const enabled = computed(() => active.value && canRead.value)
const categoryValues = Object.keys(OPERATING_MISC_EXPENSE_CATEGORY_LABEL_KEYS) as OperatingMiscExpenseCategory[]
const categoryFilterOptions = computed(() => [
  { value: 'ALL', label: t('operatingMisc.status.all') },
  ...categoryValues.map(value => ({ value, label: t(operatingMiscExpenseCategoryLabelKey(value)) })),
])
const toolbarItems = computed(() => OPERATING_MISC_EXPENSE_STATUS_FILTER_OPTIONS.map(option => ({
  value: option.value,
  label: t(option.labelKey),
  count: counts.value[option.value] ?? 0,
})))
const columns = computed<QsGenericTableColumn<OperatingMiscExpenseDto>[]>(() => [
  { id: 'expenseNo', accessorKey: 'expenseNo', title: t('operatingMisc.field.expenseNo'), minWidth: 170, fixed: 'left', cellClass: 'qs-type-data-emphasis', mobileCellClass: 'qs-type-data-emphasis' },
  { id: 'category', accessorFn: row => t(operatingMiscExpenseCategoryLabelKey(row.category)), title: t('operatingMisc.field.category'), minWidth: 150 },
  { id: 'settlementMode', accessorFn: row => t(operatingMiscExpenseSettlementModeLabelKey(row.settlementMode)), title: t('operatingMisc.field.settlementMode'), minWidth: 140 },
  { id: 'totalAmountCny', accessorFn: row => row.totalAmountCny, title: t('operatingMisc.field.totalAmountCny'), minWidth: 170, align: 'right' },
  { id: 'settlementSummary', title: t('operatingMisc.field.settlementSummary'), minWidth: 220 },
  { id: 'paymentProof', title: t('operatingMisc.field.paymentProof'), minWidth: 104 },
  { id: 'remark', accessorFn: row => row.remark ?? '', title: t('operatingMisc.field.remark'), minWidth: 180 },
  { id: 'submittedByAt', accessorFn: row => `${row.submittedBy.name} ${row.submittedAt}`, title: t('operatingMisc.field.submittedByAt'), minWidth: 185 },
  { id: 'status', accessorKey: 'status', title: t('operatingMisc.field.status'), minWidth: 104 },
])

function proofCellItems(row: OperatingMiscExpenseDto) {
  const src = operatingMiscExpenseProofUrl(row.id)
  return [{ alt: t('operatingMisc.field.paymentProof'), key: row.paymentProof.mediaAssetId, src, previewSrc: src, tooltip: row.paymentProof.fileName }]
}

function settlementSummary(row: OperatingMiscExpenseDto): string {
  if (row.companyPosting !== null) {
    return t('operatingMisc.mode.companyFull')
  }
  if (row.allocations.length === 0) {
    return t('operatingMisc.field.noValue')
  }
  return row.allocations.map(item => `${item.user.name} ${item.amount}`).join('、')
}

async function load(): Promise<void> {
  controller?.abort()
  if (!enabled.value) {
    loading.value = false
    return
  }
  const request = new AbortController()
  controller = request
  loading.value = true
  loadError.value = ''
  try {
    const response = await operatingMiscExpensesApi.list({
      page: page.value,
      pageSize: pageSize.value,
      status: status.value,
      ...(category.value === 'ALL' ? {} : { category: category.value }),
      ...(keyword.value.trim().length === 0 ? {} : { keyword: keyword.value.trim() }),
    }, request.signal)
    if (!request.signal.aborted && controller === request) {
      items.value = response.data.items
      total.value = response.data.total
      counts.value = sumOperatingMiscExpenseCounts(response.data.statusCounts)
      if (!items.value.length && page.value > 1) {
        page.value = Math.max(1, Math.ceil(total.value / pageSize.value))
        void load()
      }
    }
  }
  catch (failure) {
    if (!request.signal.aborted && controller === request) {
      loadError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.load'))
    }
  }
  finally {
    if (controller === request) {
      loading.value = false
      controller = null
    }
  }
}

function search(value: string): void {
  keyword.value = value
  page.value = 1
  void load()
}

async function loadOptions(): Promise<void> {
  optionsController?.abort()
  const request = new AbortController()
  optionsController = request
  optionsLoading.value = true
  optionsError.value = ''
  try {
    const response = await operatingMiscExpensesApi.options(request.signal)
    if (!request.signal.aborted && optionsController === request) {
      options.value = response.data
    }
  }
  catch (failure) {
    if (!request.signal.aborted && optionsController === request) {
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

function openCreate(): void {
  if (!canCreate.value) {
    return
  }
  createKey.value = crypto.randomUUID()
  creating.value = false
  createError.value = ''
  createOpen.value = true
  void loadOptions()
}

async function submitCreate(payload: CreateOperatingMiscExpenseDto): Promise<void> {
  if (creating.value) {
    return
  }
  creating.value = true
  createError.value = ''
  try {
    await operatingMiscExpensesApi.create(payload, createKey.value)
    createOpen.value = false
    toast.success(t('operatingMisc.toast.created'))
    page.value = 1
    void load()
  }
  catch (failure) {
    createError.value = getApiClientFailureMessage(failure, t('operatingMisc.error.create'))
  }
  finally {
    creating.value = false
  }
}

function openDetail(row: OperatingMiscExpenseDto): void {
  if (!enabled.value || loading.value) {
    return
  }
  void router.push({ name: 'qsFinanceRealtimeOperatingMiscExpenseDetail', params: { id: row.id } })
}

watch(() => route.query.keyword, (value) => {
  keyword.value = typeof value === 'string' ? value : ''
}, { immediate: true })

watch([enabled, status, category, page, pageSize, () => account.authEpoch], () => {
  if (enabled.value) {
    void load()
  }
}, { immediate: true })

watch([status, category], () => {
  page.value = 1
})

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
  optionsController?.abort()
  optionsController = null
  loading.value = false
})
onBeforeUnmount(() => {
  active.value = false
  controller?.abort()
  controller = null
  optionsController?.abort()
  optionsController = null
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('operatingMisc.financePageTitle')" :description="t('operatingMisc.financePageDescription')">
      <FaButton v-if="canCreate" class="min-h-11 sm:min-h-9" @click="openCreate">
        <FaIcon name="i-lucide:plus" aria-hidden="true" />
        {{ t('operatingMisc.action.create') }}
      </FaButton>
    </FaPageHeader>

    <FaPageMain class="min-w-0">
      <QsStatusSwitchToolbar
        v-model="status"
        :items="toolbarItems"
        :aria-label="t('operatingMisc.financePageTitle')"
        stretch
        class="mb-4 w-full"
      />
      <QsGenericTable
        v-model:page="page"
        v-model:page-size="pageSize"
        row-key="id"
        :columns="columns"
        :data="items"
        :total="total"
        :loading="loading"
        :error="loadError || undefined"
        :addable="false"
        searchable
        :search-placeholder="t('operatingMisc.searchPlaceholder')"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('operatingMisc.empty.all')"
        :empty-description="t('operatingMisc.empty.allHint')"
        :action-column="{ fixed: 'right', minWidth: 84, width: 84, title: t('operatingMisc.field.action') }"
        table-class="w-max min-w-full"
        :aria-label="t('operatingMisc.financePageTitle')"
        @search="search"
        @pagination-change="load"
        @retry="load"
      >
        <template #query-trailing>
          <FaSelect
            v-model="category"
            :options="categoryFilterOptions"
            :aria-label="t('operatingMisc.field.category')"
            class="w-full sm:w-44"
          />
        </template>

        <template #cell-category="{ row }">
          {{ t(operatingMiscExpenseCategoryLabelKey(row.original.category)) }}
        </template>

        <template #cell-settlementMode="{ row }">
          {{ t(operatingMiscExpenseSettlementModeLabelKey(row.original.settlementMode)) }}
        </template>

        <template #cell-totalAmountCny="{ row }">
          <AmountDisplay :value="row.original.totalAmountCny" currency="CNY" :currencies="currencyCatalog.currencies.value" />
        </template>

        <template #cell-settlementSummary="{ row }">
          <span class="qs-type-body-medium break-words">{{ settlementSummary(row.original) }}</span>
        </template>

        <template #cell-paymentProof="{ row }">
          <ImageGroup
            :items="proofCellItems(row.original)"
            :max-count="1"
            size="sm"
            tooltip-mode="native"
          />
        </template>

        <template #cell-remark="{ row }">
          <span v-if="row.original.remark" class="qs-type-body-medium break-words">{{ row.original.remark }}</span>
          <span v-else class="text-muted-foreground">{{ t('operatingMisc.field.noValue') }}</span>
        </template>

        <template #cell-submittedByAt="{ row }">
          <div class="flex flex-col gap-0.5">
            <QsPersonDisplay
              :display-name="row.original.submittedBy.name"
              size="sm"
              :avatar-url="row.original.submittedBy.avatarUrl"
            />
            <span class="qs-type-meta text-muted-foreground tabular-nums">
              <DateTimeDisplay :value="row.original.submittedAt" format="datetime" />
            </span>
          </div>
        </template>

        <template #cell-status="{ row }">
          <span class="qs-type-tag px-2 py-0.5 border rounded-md" :class="operatingMiscExpenseStatusMeta(row.original.status).tagClass">
            {{ t(operatingMiscExpenseStatusMeta(row.original.status).labelKey) }}
          </span>
        </template>

        <template #actions="{ row }">
          <FaButton
            variant="ghost"
            size="sm"
            class="min-h-11 sm:min-h-8"
            :aria-label="`${row.expenseNo} · ${t('operatingMisc.action.view')}`"
            @click="openDetail(row)"
          >
            {{ t('operatingMisc.action.view') }}
          </FaButton>
        </template>
      </QsGenericTable>
    </FaPageMain>

    <CreateModal
      v-model="createOpen"
      :enabled="canCreate"
      :error="createError || null"
      :options="options"
      :options-loading="optionsLoading"
      :options-error="optionsError || null"
      :submitting="creating"
      @retry-options="loadOptions"
      @submit="submitCreate"
    />
  </div>
</template>
