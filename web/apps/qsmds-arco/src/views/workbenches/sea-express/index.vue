<script setup lang="ts">
import type { SeaExpressBillImportResultDto, SeaExpressRowDto, SeaExpressRowUpdateDto, SeaExpressShipmentCandidateDto } from '@/api/generated/types.gen'
import type { SeaExpressVendorPath } from '@/api/modules/sea-express'
import type { ActionMenuItem } from '@/components/business/QsGenericTable/action-column-width'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import { getApiClientFailureMessage } from '@/api/errors'
import seaExpressApi from '@/api/modules/sea-express'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericDrawer from '@/components/business/QsGenericDrawer/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import { resolveActionColumnWidth } from '@/components/business/QsGenericTable/action-column-width'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { isSeaExpressRowVoidable, seaExpressStatusClass, seaExpressStatusLabelKey } from './logic'

defineOptions({ name: 'QsPurchaseTransportSeaExpress' })

const route = useRoute()
const { t } = useI18n()
const toast = useQsToast()
const { auth } = useAppAuth()
const isFinance = computed(() => route.name === 'qsFinanceSeaExpressSlh' || route.name === 'qsFinanceSeaExpressYouji')
const vendor = computed<SeaExpressVendorPath>(() => route.name === 'qsFinanceSeaExpressYouji' || route.name === 'qsPurchaseTransportYujiSeaExpress' ? 'youji' : 'slh')
const title = computed(() => isFinance.value
  ? t(vendor.value === 'slh' ? 'workbench.slhSeaExpressReconciliation' : 'workbench.yujiSeaExpressReconciliation')
  : t(vendor.value === 'slh' ? 'seaExpress.slhTitle' : 'seaExpress.youjiTitle'))
const description = computed(() => isFinance.value
  ? t('seaExpress.reconcileDescription')
  : t(vendor.value === 'slh' ? 'seaExpress.slhDescription' : 'seaExpress.youjiDescription'))
const canRead = computed(() => auth('sea-express:read'))
const canVoid = computed(() => auth('sea-express:void'))
const canReconcile = computed(() => auth('sea-express:reconcile'))

const page = ref(1)
const pageSize = ref(20)
const search = ref('')
const status = ref<'ALL' | SeaExpressRowDto['status']>('ALL')
const rows = ref<SeaExpressRowDto[]>([])
const total = ref(0)
const statusCounts = ref<{ value: SeaExpressRowDto['status'], count: number }[]>([])
const loading = ref(false)
const error = ref('')
let controller: AbortController | null = null

const STATUS_VALUES: SeaExpressRowDto['status'][] = ['DISPATCHED', 'BILL_ONLY', 'BILLED', 'SETTLED', 'VOID']

const statusTabs = computed(() => {
  const countByStatus = new Map(statusCounts.value.map(item => [item.value, item.count]))
  const all = statusCounts.value.reduce((sum, item) => sum + item.count, 0)
  return [
    { value: 'ALL', label: t('seaExpress.allStatus'), count: all },
    ...STATUS_VALUES.map(value => ({ value, label: t(seaExpressStatusLabelKey(value)), count: countByStatus.get(value) ?? 0 })),
  ]
})

function selectStatus(value: string): void {
  if (value === status.value) {
    return
  }
  status.value = value === 'ALL' ? 'ALL' : value as SeaExpressRowDto['status']
  page.value = 1
}

async function load(): Promise<void> {
  if (!canRead.value) {
    return
  }
  controller?.abort()
  const request = new AbortController()
  controller = request
  loading.value = true
  error.value = ''
  try {
    const response = await seaExpressApi.list(vendor.value, {
      page: page.value,
      pageSize: pageSize.value,
      ...(search.value.trim() === '' ? {} : { keyword: search.value.trim() }),
      ...(status.value === 'ALL' ? {} : { status: status.value }),
    }, request.signal)
    if (request.signal.aborted) {
      return
    }
    rows.value = response.data.items
    total.value = response.data.total
    statusCounts.value = response.data.statusCounts
  }
  catch (cause) {
    if (!request.signal.aborted) {
      error.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
    }
  }
  finally {
    if (!request.signal.aborted) {
      loading.value = false
    }
  }
}

watch([vendor, page, pageSize, status, search], () => {
  void load()
}, { immediate: true })

onBeforeUnmount(() => {
  controller?.abort()
})

const columns = computed<QsGenericTableColumn<SeaExpressRowDto>[]>(() => [
  { id: 'shipmentNo', title: t('seaExpress.shipmentNo'), accessorKey: 'shipmentNo', width: 170, minWidth: 150, fixed: 'left', cellClass: 'qs-type-data-emphasis whitespace-nowrap' },
  { id: 'status', title: t('seaExpress.statusFilterLabel'), accessorFn: row => t(seaExpressStatusLabelKey(row.status)), width: 120, minWidth: 110 },
  { id: 'warehouseLabel', title: t('seaExpress.warehouse'), accessorKey: 'warehouseLabel', width: 230, minWidth: 180 },
  { id: 'customerName', title: t('seaExpress.customer'), accessorKey: 'customerName', width: 140, minWidth: 120 },
  { id: 'recipientName', title: t('seaExpress.recipient'), accessorFn: row => row.recipientName ?? '', width: 140, minWidth: 120 },
  { id: 'dispatchedAt', title: t('seaExpress.dispatchedAt'), accessorKey: 'dispatchedAt', width: 170, minWidth: 160 },
  { id: 'warehouseReceiptReference', title: t('seaExpress.receipt'), accessorKey: 'warehouseReceiptReference', width: 140, minWidth: 130 },
  { id: 'carrierMarkText', title: t('seaExpress.carrierMark'), accessorKey: 'carrierMarkText', width: 160, minWidth: 140 },
  { id: 'goodsName', title: t('seaExpress.goodsName'), accessorKey: 'goodsName', width: 180, minWidth: 150 },
  { id: 'grossWeightKg', title: t('seaExpress.grossWeightKg'), accessorKey: 'grossWeightKg', width: 120, minWidth: 110, align: 'right' },
  { id: 'freightAmountCny', title: t('seaExpress.freight'), accessorKey: 'freightAmountCny', width: 120, minWidth: 110, align: 'right' },
  { id: 'payableNetAmountCny', title: t('seaExpress.payableNetAmountCny'), accessorKey: 'payableNetAmountCny', width: 150, minWidth: 140, align: 'right' },
  { id: 'salesOrderNo', title: t('seaExpress.salesOrderNo'), accessorKey: 'salesOrderNo', width: 170, minWidth: 150 },
])

// 操作列最多两个直显按钮，按「详情 + 最长 4 字主操作 + 更多图标」计算固定宽度。
const actionColumnWidth = Math.max(
  resolveActionColumnWidth([{ kind: 'text', chars: 2 }, { kind: 'icon' }]),
  resolveActionColumnWidth([{ kind: 'text', chars: 2 }, { kind: 'text', chars: 4 }, { kind: 'icon' }]),
)

const detail = shallowRef<SeaExpressRowDto | null>(null)
const detailVisible = computed({ get: () => detail.value !== null, set: (value) => {
  if (!value) {
    detail.value = null
  }
} })

const voidTarget = shallowRef<SeaExpressRowDto | null>(null)
const voidReason = ref('')
const voiding = ref(false)
const voidError = ref<string | null>(null)
const voidVisible = computed({ get: () => voidTarget.value !== null, set: (value) => {
  if (!value) {
    voidTarget.value = null
  }
} })

function openVoid(row: SeaExpressRowDto): void {
  voidTarget.value = row
  voidReason.value = ''
  voidError.value = null
}

async function submitVoid(): Promise<void> {
  if (voidTarget.value === null || voiding.value) {
    return
  }
  if (voidReason.value.trim() === '') {
    voidError.value = t('seaExpress.voidReasonPlaceholder')
    return
  }
  voiding.value = true
  voidError.value = null
  try {
    const target = voidTarget.value
    await seaExpressApi.voidRow(vendor.value, target.id, { reason: voidReason.value.trim(), version: target.version }, new AbortController().signal)
    toast.success(t('seaExpress.voidSuccess'))
    if (detail.value?.id === target.id) {
      detail.value = null
    }
    voidTarget.value = null
    void load()
  }
  catch (cause) {
    voidError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    voiding.value = false
  }
}

const importInput = ref<HTMLInputElement | null>(null)
const XLSX_ACCEPT = '.xlsx'
const importing = ref(false)
const importResult = shallowRef<SeaExpressBillImportResultDto | null>(null)
const importError = ref<string | null>(null)
const importVisible = computed({ get: () => importResult.value !== null, set: (value) => {
  if (!value) {
    importResult.value = null
  }
} })

function pickImportFile(): void {
  importInput.value?.click()
}

async function onImportFile(event: Event): Promise<void> {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (file === undefined) {
    return
  }
  importing.value = true
  importError.value = null
  try {
    const response = await seaExpressApi.importBill(vendor.value, file, new AbortController().signal)
    importResult.value = response.data
    toast.success(t('seaExpress.importSuccess', { count: response.data.lineCount }))
    void load()
  }
  catch (cause) {
    importError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    importing.value = false
  }
}

const EDIT_FIELDS = [
  ['loadingDate', 'date'],
  ['transportMode', 'text'],
  ['warehouseReceiptReference', 'text'],
  ['carrierMarkText', 'text'],
  ['goodsName', 'text'],
  ['packageCount', 'number'],
  ['grossWeightKg', 'text'],
  ['dimensionsRaw', 'text'],
  ['unitPriceAmount', 'text'],
  ['volumeCai', 'text'],
  ['freightAmountCny', 'text'],
  ['taxAmountTwd', 'text'],
  ['oversizeAmountTwd', 'text'],
  ['codAmountTwd', 'text'],
  ['codHandlingAmountTwd', 'text'],
  ['deliveryFeeCny', 'text'],
  ['payableNetAmountCny', 'text'],
  ['billEmbeddedRate', 'text'],
  ['recipientInfoRaw', 'text'],
] as const

const editTarget = shallowRef<SeaExpressRowDto | null>(null)
const editDraft = ref<Record<string, string>>({})
const editError = ref<string | null>(null)
const savingEdit = ref(false)
const editVisible = computed({ get: () => editTarget.value !== null, set: (value) => {
  if (!value) {
    editTarget.value = null
  }
} })

function openEdit(row: SeaExpressRowDto): void {
  editTarget.value = row
  editError.value = null
  editDraft.value = Object.fromEntries(EDIT_FIELDS.map(([key]) => {
    const value = row[key]
    return [key, value === null || value === undefined ? '' : String(value)]
  }))
}

async function saveEdit(): Promise<void> {
  if (editTarget.value === null || savingEdit.value) {
    return
  }
  savingEdit.value = true
  editError.value = null
  try {
    const payload = { version: editTarget.value.version } as Record<string, unknown>
    for (const [key, kind] of EDIT_FIELDS) {
      const value = editDraft.value[key]?.trim() ?? ''
      if (kind === 'number') {
        payload[key] = value === '' ? null : Number(value)
      }
      else {
        payload[key] = value === '' ? null : value
      }
    }
    payload.transportMode = payload.transportMode ?? '海快'
    const response = await seaExpressApi.updateRow(vendor.value, editTarget.value.id, payload as unknown as SeaExpressRowUpdateDto, new AbortController().signal)
    toast.success(t('seaExpress.editSuccess'))
    editTarget.value = null
    if (detail.value?.id === response.data.id) {
      detail.value = response.data
    }
    void load()
  }
  catch (cause) {
    editError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    savingEdit.value = false
  }
}

const linkTarget = shallowRef<SeaExpressRowDto | null>(null)
const linkKeyword = ref('')
const linkCandidates = shallowRef<SeaExpressShipmentCandidateDto[]>([])
const linkSearching = ref(false)
const linkSearched = ref(false)
const linkSearchError = ref<string | null>(null)
const linkSelectedId = ref<string | null>(null)
const linking = ref(false)
const linkError = ref<string | null>(null)
const linkVisible = computed({ get: () => linkTarget.value !== null, set: (value) => {
  if (!value) {
    linkTarget.value = null
  }
} })
const currentVendorValue = computed(() => vendor.value === 'slh' ? 'SLH' : 'YOUJI')

function openLink(row: SeaExpressRowDto): void {
  linkTarget.value = row
  linkKeyword.value = row.recipientPhone ?? row.shipmentNo ?? ''
  linkCandidates.value = []
  linkSearched.value = false
  linkSearchError.value = null
  linkSelectedId.value = null
  linkError.value = null
}

function isCandidateDisabled(candidate: SeaExpressShipmentCandidateDto): boolean {
  return candidate.seaExpressVendor !== null && candidate.seaExpressVendor !== currentVendorValue.value
}

async function searchLinkCandidates(): Promise<void> {
  const keyword = linkKeyword.value.trim()
  if (keyword === '' || linkSearching.value) {
    return
  }
  linkSearching.value = true
  linkSearchError.value = null
  linkSelectedId.value = null
  try {
    const response = await seaExpressApi.shipmentCandidates(keyword, new AbortController().signal)
    linkCandidates.value = response.data
    linkSearched.value = true
  }
  catch (cause) {
    linkSearchError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    linkSearching.value = false
  }
}

function selectLinkCandidate(candidate: SeaExpressShipmentCandidateDto): void {
  if (isCandidateDisabled(candidate)) {
    return
  }
  linkSelectedId.value = candidate.id
}

async function submitLink(): Promise<void> {
  if (linkTarget.value === null || linking.value) {
    return
  }
  if (linkSelectedId.value === null) {
    linkError.value = t('seaExpress.linkSelectRequired')
    return
  }
  linking.value = true
  linkError.value = null
  try {
    const target = linkTarget.value
    const response = await seaExpressApi.linkRow(vendor.value, target.id, {
      shipmentId: linkSelectedId.value,
      version: target.version,
    }, new AbortController().signal)
    toast.success(t('seaExpress.linkSuccess'))
    linkTarget.value = null
    if (detail.value?.id === target.id) {
      detail.value = response.data
    }
    void load()
  }
  catch (cause) {
    linkError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    linking.value = false
  }
}

const canSettle = computed(() => auth('sea-express:settle'))
const canReverseSettlement = computed(() => auth('sea-express:settle-reverse'))

const settleTarget = shallowRef<SeaExpressRowDto | null>(null)
const settleRateSource = ref<'EMBEDDED' | 'SYSTEM' | 'MANUAL'>('EMBEDDED')
const settleManualRate = ref('')
const settling = ref(false)
const settleError = ref<string | null>(null)
const settleVisible = computed({ get: () => settleTarget.value !== null, set: (value) => {
  if (!value) {
    settleTarget.value = null
  }
} })
const settleRateSourceOptions = computed(() => [
  { value: 'EMBEDDED', label: t('seaExpress.rateEmbedded') },
  { value: 'SYSTEM', label: t('seaExpress.rateSystem') },
  { value: 'MANUAL', label: t('seaExpress.rateManual') },
])

function openSettle(row: SeaExpressRowDto): void {
  settleTarget.value = row
  settleRateSource.value = row.billEmbeddedRate === null ? 'SYSTEM' : 'EMBEDDED'
  settleManualRate.value = ''
  settleError.value = null
}

async function submitSettle(): Promise<void> {
  if (settleTarget.value === null || settling.value) {
    return
  }
  if (settleRateSource.value === 'MANUAL' && settleManualRate.value.trim() === '') {
    settleError.value = t('seaExpress.manualRateRequired')
    return
  }
  settling.value = true
  settleError.value = null
  try {
    const target = settleTarget.value
    const response = await seaExpressApi.settle(vendor.value, target.id, {
      rateSource: settleRateSource.value,
      ...(settleRateSource.value === 'MANUAL' ? { rate: settleManualRate.value.trim() } : {}),
      requestKey: crypto.randomUUID(),
      version: target.version,
    }, new AbortController().signal)
    toast.success(t('seaExpress.settleSuccess', { amount: response.data.settlementAmountCny ?? '0.00' }))
    settleTarget.value = null
    if (detail.value?.id === target.id) {
      detail.value = response.data.row
    }
    void load()
  }
  catch (cause) {
    settleError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    settling.value = false
  }
}

const reverseTarget = shallowRef<SeaExpressRowDto | null>(null)
const reverseReason = ref('')
const reversing = ref(false)
const reverseError = ref<string | null>(null)
const reverseVisible = computed({ get: () => reverseTarget.value !== null, set: (value) => {
  if (!value) {
    reverseTarget.value = null
  }
} })

function openReverse(row: SeaExpressRowDto): void {
  reverseTarget.value = row
  reverseReason.value = ''
  reverseError.value = null
}

async function submitReverse(): Promise<void> {
  if (reverseTarget.value === null || reversing.value) {
    return
  }
  if (reverseReason.value.trim() === '') {
    reverseError.value = t('seaExpress.reverseReasonPlaceholder')
    return
  }
  reversing.value = true
  reverseError.value = null
  try {
    const target = reverseTarget.value
    const response = await seaExpressApi.reverseSettlement(vendor.value, target.id, {
      reason: reverseReason.value.trim(),
      requestKey: crypto.randomUUID(),
    }, new AbortController().signal)
    toast.success(t('seaExpress.reverseSuccess'))
    reverseTarget.value = null
    if (detail.value?.id === target.id) {
      detail.value = response.data
    }
    void load()
  }
  catch (cause) {
    reverseError.value = getApiClientFailureMessage(cause, t('seaExpress.requestFailed'))
  }
  finally {
    reversing.value = false
  }
}

/**
 * 详情固定直显，再按状态取一个主操作直显；其余动作（含作废）收进「更多」菜单，
 * 避免操作列在窄宽度下堆叠成多行。
 */
function rowActions(row: SeaExpressRowDto): { direct: ActionMenuItem[], overflow: ActionMenuItem[][] } {
  const candidates: ActionMenuItem[] = []
  if (canSettle.value && (row.status === 'BILLED' || row.status === 'BILL_ONLY')) {
    candidates.push({ label: t('seaExpress.settleAction'), icon: 'i-lucide:calculator', handle: () => openSettle(row) })
  }
  if (canReverseSettlement.value && row.status === 'SETTLED') {
    candidates.push({ label: t('seaExpress.reverseAction'), icon: 'i-lucide:undo-2', variant: 'destructive', handle: () => openReverse(row) })
  }
  if (canReconcile.value && row.status === 'BILL_ONLY') {
    candidates.push({ label: t('seaExpress.linkAction'), icon: 'i-lucide:link', handle: () => openLink(row) })
  }
  if (canReconcile.value && row.status !== 'SETTLED' && row.status !== 'VOID') {
    candidates.push({ label: t('seaExpress.editAction'), icon: 'i-lucide:pencil', handle: () => openEdit(row) })
  }
  const [primary, ...rest] = candidates
  if (canVoid.value && isSeaExpressRowVoidable(row.status)) {
    rest.push({ label: t('seaExpress.voidAction'), icon: 'i-lucide:circle-x', variant: 'destructive', handle: () => openVoid(row) })
  }
  return {
    direct: primary === undefined ? [] : [primary],
    overflow: rest.length === 0 ? [] : [rest],
  }
}

const detailFields = computed(() => detail.value === null
  ? []
  : [
      ['shipmentNo', detail.value.shipmentNo],
      ['statusLabel', t(seaExpressStatusLabelKey(detail.value.status))],
      ['warehouse', detail.value.warehouseLabel],
      ['customer', detail.value.customerName],
      ['recipient', detail.value.recipientName],
      ['recipientPhone', detail.value.recipientPhone],
      ['salesOrderNo', detail.value.salesOrderNo],
      ['issuer', detail.value.issuerDisplayName],
      ['dispatchedAt', detail.value.dispatchedAt],
      ['loadingDate', detail.value.loadingDate],
      ['transportMode', detail.value.transportMode],
      ['receipt', detail.value.warehouseReceiptReference],
      ['carrierMark', detail.value.carrierMarkText],
      ['goodsName', detail.value.goodsName],
      ['packageCount', detail.value.packageCount],
      ['grossWeightKg', detail.value.grossWeightKg],
      ['dimensions', detail.value.dimensionsRaw],
      ['unitPrice', detail.value.unitPriceAmount],
      ['volumeCai', detail.value.volumeCai],
      ['freight', detail.value.freightAmountCny],
      ['taxAmountTwd', detail.value.taxAmountTwd],
      ['oversizeAmountTwd', detail.value.oversizeAmountTwd],
      ['codAmountTwd', detail.value.codAmountTwd],
      ['codHandlingAmountTwd', detail.value.codHandlingAmountTwd],
      ['deliveryFeeCny', detail.value.deliveryFeeCny],
      ['payableNetAmountCny', detail.value.payableNetAmountCny],
      ['recipientInfo', detail.value.recipientInfoRaw],
      ['billEmbeddedRate', detail.value.billEmbeddedRate],
      ['billImportedAt', detail.value.billImportedAt],
      ['settledAt', detail.value.settledAt],
      ['voidedAt', detail.value.voidedAt],
      ['voidReasonLabel', detail.value.voidReason],
    ] as [string, string | number | null][])
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="title" :description="description">
      <div class="flex flex-wrap gap-2">
        <input ref="importInput" type="file" :accept="XLSX_ACCEPT" class="hidden" @change="onImportFile">
        <FaButton v-if="canReconcile" :disabled="importing" @click="pickImportFile">
          <FaIcon name="i-lucide:upload" aria-hidden="true" />{{ importing ? t('seaExpress.importing') : t('seaExpress.importBill') }}
        </FaButton>
      </div>
    </FaPageHeader>
    <FaAlert v-if="importError" variant="destructive" :title="t('seaExpress.importFailed')" :description="importError" class="mx-4 mt-4" role="alert" />
    <FaPageMain>
      <div class="mb-4 w-full">
        <QsStatusSwitchToolbar :model-value="status" :items="statusTabs" :aria-label="t('seaExpress.statusFilterLabel')" stretch class="w-full" @update:model-value="selectStatus" />
      </div>
      <QsGenericTable
        v-model:page="page" v-model:page-size="pageSize" v-model:search="search"
        row-key="id" :data="rows" :total="total" :columns="columns"
        :loading="loading" :error="error" :addable="false" :show-row-number="false"
        :page-size-options="[20, 50, 100]"
        :search-placeholder="t('seaExpress.search')" search-input-class="sm-max-w-xl" :empty-title="t('seaExpress.empty')"
        :empty-description="t('seaExpress.emptyDescription')" :action-column="{ width: actionColumnWidth, minWidth: actionColumnWidth, fixed: 'right' }"
        table-class="w-max min-w-full" @retry="load"
      >
        <template #cell-status="{ row }">
          <span :class="seaExpressStatusClass(row.original.status)">{{ t(seaExpressStatusLabelKey(row.original.status)) }}</span>
        </template>
        <template #cell-recipientName="{ row }">
          <span class="qs-type-data">{{ row.original.recipientName ?? '—' }}</span>
        </template>
        <template #cell-dispatchedAt="{ row }">
          <DateTimeDisplay :value="row.original.dispatchedAt" />
        </template>
        <template #cell-grossWeightKg="{ row }">
          <span class="qs-type-data">{{ row.original.grossWeightKg ?? '—' }}</span>
        </template>
        <template #cell-freightAmountCny="{ row }">
          <span class="qs-type-data">{{ row.original.freightAmountCny ?? '—' }}</span>
        </template>
        <template #cell-payableNetAmountCny="{ row }">
          <span class="qs-type-data">{{ row.original.payableNetAmountCny ?? '—' }}</span>
        </template>
        <template #actions="{ row }">
          <div class="flex gap-1 items-center">
            <FaButton variant="ghost" size="sm" class="min-h-11 sm:min-h-8" @click="detail = row">
              {{ t('seaExpress.detail') }}
            </FaButton>
            <FaButton
              v-for="action in rowActions(row).direct"
              :key="action.label"
              variant="ghost" size="sm"
              class="min-h-11 sm:min-h-8"
              :class="action.variant === 'destructive' ? 'text-destructive' : undefined"
              :aria-label="`${row.shipmentNo ?? ''}：${action.label}`"
              @click="action.handle()"
            >
              {{ action.label }}
            </FaButton>
            <FaDropdown v-if="rowActions(row).overflow.length > 0" :items="rowActions(row).overflow" align="end">
              <FaButton
                variant="ghost" size="icon-sm"
                class="min-h-11 min-w-11 sm:min-h-8 sm:min-w-8"
                :aria-label="`${row.shipmentNo ?? ''}：${t('seaExpress.moreActions')}`"
              >
                <FaIcon name="i-lucide:ellipsis-vertical" class="size-4" aria-hidden="true" />
              </FaButton>
            </FaDropdown>
          </div>
        </template>
      </QsGenericTable>
    </FaPageMain>
    <QsGenericDrawer v-model="detailVisible" :title="t('seaExpress.detailTitle')" :description="detail?.shipmentNo ?? undefined" size="md">
      <dl v-if="detail" class="m-0 gap-3 grid grid-cols-1 sm:grid-cols-2">
        <div v-for="[key, value] in detailFields" :key="key" class="min-w-0">
          <dt class="qs-type-meta text-muted-foreground">
            {{ t(`seaExpress.${key}`) }}
          </dt>
          <dd class="qs-type-data m-0 mt-1 [overflow-wrap:anywhere]">
            {{ value ?? '—' }}
          </dd>
        </div>
      </dl>
    </QsGenericDrawer>
    <QsGenericModal v-model="voidVisible" :title="t('seaExpress.voidTitle')" :description="t('seaExpress.voidHint')" size="sm" :submitting="voiding">
      <FaAlert v-if="voidError" variant="destructive" :title="t('seaExpress.operationFailed')" :description="voidError" class="mb-4" role="alert" />
      <label class="block space-y-1">
        <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.voidReason') }}</span>
        <FaInput v-model="voidReason" class="w-full" maxlength="500" :placeholder="t('seaExpress.voidReasonPlaceholder')" :disabled="voiding" />
      </label>
      <template #footer>
        <FaButton variant="outline" :disabled="voiding" @click="voidTarget = null">
          {{ t('seaExpress.cancel') }}
        </FaButton>
        <FaButton variant="destructive" :disabled="voiding" @click="submitVoid">
          {{ t('seaExpress.voidSubmit') }}
        </FaButton>
      </template>
    </QsGenericModal>
    <QsGenericModal v-model="importVisible" :title="t('seaExpress.importResultTitle')" size="md">
      <dl v-if="importResult" class="m-0 gap-3 grid grid-cols-2 sm:grid-cols-4">
        <div>
          <dt class="qs-type-meta text-muted-foreground">
            {{ t('seaExpress.importLineCount') }}
          </dt>
          <dd class="qs-type-data-emphasis m-0 mt-1">
            {{ importResult.lineCount }}
          </dd>
        </div>
        <div>
          <dt class="qs-type-meta text-muted-foreground">
            {{ t('seaExpress.importMatched') }}
          </dt>
          <dd class="qs-type-data-emphasis m-0 mt-1">
            {{ importResult.matched }}
          </dd>
        </div>
        <div>
          <dt class="qs-type-meta text-muted-foreground">
            {{ t('seaExpress.importOverwritten') }}
          </dt>
          <dd class="qs-type-data-emphasis m-0 mt-1">
            {{ importResult.overwritten }}
          </dd>
        </div>
        <div>
          <dt class="qs-type-meta text-muted-foreground">
            {{ t('seaExpress.importCreated') }}
          </dt>
          <dd class="qs-type-data-emphasis m-0 mt-1">
            {{ importResult.created }}
          </dd>
        </div>
      </dl>
      <div v-if="importResult && importResult.rejected.length > 0" class="mt-4 space-y-2">
        <p class="qs-type-body-medium text-destructive m-0">
          {{ t('seaExpress.importRejected', { count: importResult.rejected.length }) }}
        </p>
        <ul class="m-0 pl-5 space-y-1">
          <li v-for="item in importResult.rejected" :key="item.sourceRowNumber" class="qs-type-data">
            {{ t('seaExpress.importRejectedLine', { row: item.sourceRowNumber, reason: item.reason }) }}
          </li>
        </ul>
      </div>
      <template #footer>
        <FaButton @click="importResult = null">
          {{ t('seaExpress.close') }}
        </FaButton>
      </template>
    </QsGenericModal>
    <QsGenericDrawer v-model="editVisible" :title="t('seaExpress.editTitle')" :description="editTarget?.shipmentNo ?? undefined" size="lg" :submitting="savingEdit">
      <FaAlert v-if="editError" variant="destructive" :title="t('seaExpress.operationFailed')" :description="editError" class="mb-4" role="alert" />
      <div class="gap-3 grid grid-cols-1 sm:grid-cols-2">
        <label v-for="[key, kind] in EDIT_FIELDS" :key="key" class="block space-y-1" :class="key === 'recipientInfoRaw' ? 'sm:col-span-2' : ''">
          <span class="qs-type-meta text-muted-foreground">{{ t(`seaExpress.fields.${key}`) }}</span>
          <FaInput
            v-model="editDraft[key]" class="w-full"
            :type="kind === 'date' ? 'date' : kind === 'number' ? 'number' : 'text'"
            :disabled="savingEdit"
          />
        </label>
      </div>
      <template #footer>
        <FaButton variant="outline" :disabled="savingEdit" @click="editTarget = null">
          {{ t('seaExpress.cancel') }}
        </FaButton>
        <FaButton :disabled="savingEdit" @click="saveEdit">
          {{ t('seaExpress.save') }}
        </FaButton>
      </template>
    </QsGenericDrawer>
    <QsGenericModal v-model="linkVisible" :title="t('seaExpress.linkTitle')" :description="t('seaExpress.linkHint')" size="md" :submitting="linking">
      <FaAlert v-if="linkError" variant="destructive" :title="t('seaExpress.operationFailed')" :description="linkError" class="mb-4" role="alert" />
      <div class="space-y-2">
        <div class="flex gap-2 items-center">
          <FaInput
            v-model="linkKeyword" class="flex-1 min-w-0" :placeholder="t('seaExpress.linkSearchPlaceholder')"
            :disabled="linking || linkSearching" @keyup.enter="searchLinkCandidates"
          />
          <FaButton variant="outline" :disabled="linking || linkSearching || linkKeyword.trim() === ''" @click="searchLinkCandidates">
            {{ linkSearching ? t('seaExpress.linkSearching') : t('seaExpress.linkSearch') }}
          </FaButton>
        </div>
        <FaAlert v-if="linkSearchError" variant="destructive" :title="t('seaExpress.linkSearchFailed')" :description="linkSearchError" role="alert" />
        <p v-if="linkSearched && linkCandidates.length === 0" class="qs-type-meta text-muted-foreground m-0">
          {{ t('seaExpress.linkEmpty') }}
        </p>
        <div v-if="linkCandidates.length > 0" class="max-h-72 overflow-auto space-y-1">
          <button
            v-for="candidate in linkCandidates" :key="candidate.id"
            type="button"
            class="px-3 py-2 text-left border border-border rounded-md w-full transition-colors"
            :class="[
              linkSelectedId === candidate.id ? 'border-primary bg-primary/5' : 'hover:bg-muted/50',
              isCandidateDisabled(candidate) ? 'cursor-not-allowed opacity-60' : '',
            ]"
            :aria-pressed="linkSelectedId === candidate.id"
            :disabled="isCandidateDisabled(candidate) || linking"
            @click="selectLinkCandidate(candidate)"
          >
            <div class="flex flex-wrap gap-2 items-baseline justify-between">
              <span class="qs-type-data-emphasis">{{ candidate.shipmentNo ?? t('purchaseShipments.unnumbered') }}</span>
              <span class="qs-type-meta text-muted-foreground">{{ candidate.warehouseLabel ?? candidate.warehouseValue ?? '—' }}</span>
            </div>
            <div class="qs-type-meta text-muted-foreground mt-1">
              {{ candidate.customerName ?? '—' }} · {{ candidate.recipientPhone ?? '—' }} · {{ candidate.salesOrderNo ?? '—' }}
            </div>
            <div v-if="candidate.seaExpressVendor === currentVendorValue" class="qs-type-meta text-primary mt-1">
              {{ t('seaExpress.linkWillMerge') }}
            </div>
            <div v-else-if="isCandidateDisabled(candidate)" class="qs-type-meta text-destructive mt-1">
              {{ t('seaExpress.linkOtherVendor') }}
            </div>
            <div v-if="candidate.deliveredAt" class="qs-type-meta text-muted-foreground mt-1">
              {{ t('seaExpress.linkDelivered') }}
            </div>
          </button>
        </div>
      </div>
      <template #footer>
        <FaButton variant="outline" :disabled="linking" @click="linkTarget = null">
          {{ t('seaExpress.cancel') }}
        </FaButton>
        <FaButton :disabled="linking || linkSelectedId === null" @click="submitLink">
          {{ t('seaExpress.linkSubmit') }}
        </FaButton>
      </template>
    </QsGenericModal>
    <QsGenericModal v-model="settleVisible" :title="t('seaExpress.settleTitle')" :description="t('seaExpress.settleHint')" size="md" :submitting="settling">
      <FaAlert v-if="settleError" variant="destructive" :title="t('seaExpress.operationFailed')" :description="settleError" class="mb-4" role="alert" />
      <div class="space-y-3">
        <label class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.rateSource') }}</span>
          <FaSelect v-model="settleRateSource" :options="settleRateSourceOptions" :disabled="settling" />
        </label>
        <label v-if="settleRateSource === 'MANUAL'" class="block space-y-1">
          <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.manualRate') }}</span>
          <FaInput v-model="settleManualRate" class="w-full" inputmode="decimal" :placeholder="t('seaExpress.manualRatePlaceholder')" :disabled="settling" />
        </label>
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ t('seaExpress.settleFormulaHint') }}
        </p>
      </div>
      <template #footer>
        <FaButton variant="outline" :disabled="settling" @click="settleTarget = null">
          {{ t('seaExpress.cancel') }}
        </FaButton>
        <FaButton :disabled="settling" @click="submitSettle">
          {{ t('seaExpress.settleSubmit') }}
        </FaButton>
      </template>
    </QsGenericModal>
    <QsGenericModal v-model="reverseVisible" :title="t('seaExpress.reverseTitle')" :description="t('seaExpress.reverseHint')" size="sm" :submitting="reversing">
      <FaAlert v-if="reverseError" variant="destructive" :title="t('seaExpress.operationFailed')" :description="reverseError" class="mb-4" role="alert" />
      <label class="block space-y-1">
        <span class="qs-type-meta text-muted-foreground">{{ t('seaExpress.reverseReason') }}</span>
        <FaInput v-model="reverseReason" class="w-full" maxlength="500" :placeholder="t('seaExpress.reverseReasonPlaceholder')" :disabled="reversing" />
      </label>
      <template #footer>
        <FaButton variant="outline" :disabled="reversing" @click="reverseTarget = null">
          {{ t('seaExpress.cancel') }}
        </FaButton>
        <FaButton variant="destructive" :disabled="reversing" @click="submitReverse">
          {{ t('seaExpress.reverseSubmit') }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
</template>
