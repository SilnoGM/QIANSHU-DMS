<script setup lang="ts">
import type { InvoiceBatchSettleRow } from '../invoice-batch-settle.logic'
import type { InvoiceIssuedSettleView, InvoiceRequestStatusValue } from '../invoice-status.logic'
import type { InvoiceAutoReviewSettingDto, InvoiceRequestListItemDto } from '@/api/generated/types.gen'
import type { ActionMenuItem } from '@/components/business/QsGenericTable/action-column-width'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import { computed, onBeforeUnmount, onMounted, ref, shallowRef, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRouter } from 'vue-router'
import exchangeRatesApi from '@/api/modules/exchange-rates'
import invoiceRequestsApi from '@/api/modules/invoice-requests'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import CopyCellButton from '@/components/business/QsGenericTable/CopyCellButton.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsTableStackedCell from '@/components/business/QsGenericTable/QsTableStackedCell.vue'
import QsTableStackedLine from '@/components/business/QsGenericTable/QsTableStackedLine.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useAppAuth } from '@/composables/app/auth'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { formatExchangeRate } from '@/utils/exchange-rate'
import { IMAGE_ONLY_ACCEPT, UPLOAD_POLICIES, validateUploadFile } from '@/utils/upload-policy'
import { canBatchSettleRow, INVOICE_BATCH_SETTLE_LIMIT, isBatchSettleSelectionDisabled, reconcileBatchSettleSelection, resolveBatchSettlePageSelection, resolveBatchSettleSelectedPageIds } from '../invoice-batch-settle.logic'
import { buildCompanyLookupUrl, isCompanyLookupTaxId } from '../invoice-company-lookup.logic'
import { calculateEstimatedCostCny } from '../invoice-cost.logic'
import { buildInvoiceDocumentFilename, buildInvoiceDocumentItems, formatInvoiceDocumentFileSize } from '../invoice-document.logic'
import { resolveInvoiceFailureKey } from '../invoice-failure.logic'
import InvoiceRequestDetailDrawer from '../invoice-request-detail-drawer.vue'
import { isSettleable, issuedSettleSwitchItems, resolveListIssuedView, resolveSettleRemaining, statusSwitchItems, statusTagClass } from '../invoice-status.logic'
import BatchSettleModal from './batch-settle-modal.vue'
import InvoiceAutoReviewSettingModal from './invoice-auto-review-setting-modal.vue'

/**
 * 开票审批（财务）：一个页面 + 六态筛选（始终带计数）+ 按状态给动作 + 只读详情抽屉。
 *
 * 发票审核走独立页面（approval/:id，含审核/退回/取消）；退回、取消（原因必填）、上传发票照片、
 * 结算入账在本页仍是聚焦式弹窗；页面顶部展示自动托管状态与设置入口。
 */
type ActionMode = 'return' | 'cancel' | 'document' | 'settle'

const { t } = useI18n()
const router = useRouter()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const canReview = computed(() => auth('invoice-requests:review'))
const canSettle = computed(() => auth('invoice-requests:settle'))
const canManageAutoReview = computed(() => auth('invoice-requests:auto-review'))
const autoReviewSetting = shallowRef<InvoiceAutoReviewSettingDto | null>(null)
const autoReviewError = ref('')
const autoReviewSettingVisible = ref(false)
let autoReviewController: AbortController | null = null
const autoReviewStale = computed(() => {
  const setting = autoReviewSetting.value
  if (setting?.enabled !== true) {
    return false
  }
  return setting.lastScanAt === null
    || Date.now() - new Date(setting.lastScanAt).getTime() > 5 * 60_000
})

const status = ref<'ALL' | InvoiceRequestStatusValue>('PENDING_REVIEW')
/** 「已开出邮寄」下的二级视图；第一层其他状态不展示也不传参。 */
const issuedView = ref<InvoiceIssuedSettleView>('WAITING')
const issuedCounts = ref({ waiting: 0, settleable: 0 })
const search = ref('')
const items = ref<InvoiceRequestListItemDto[]>([])
const counts = ref<Record<string, number>>({})
const total = ref(0)
const page = ref(1)
const pageSize = ref(20)
const loading = ref(false)
const loadError = ref<string | null>(null)
const now = ref(new Date())

const detailOpen = ref(false)
const detailId = ref<string | null>(null)
const target = ref<InvoiceRequestListItemDto | null>(null)
const actionOpen = ref(false)
const mode = ref<ActionMode>('return')
const reason = ref('')
const busy = ref(false)
const actionError = ref<string | null>(null)
const pickedFile = ref<File | null>(null)
const images = ref<string[]>([])
const uploadError = ref<string | null>(null)
/** 上传到云端的目标文件名（抬头-统编-上传时间）：卡片展示与实际上传必须是同一个名称。 */
const pickedUploadName = ref<string | null>(null)
const pickedPreviewUrl = ref<string | null>(null)
const pickedFileMeta = computed(() => pickedFile.value === null ? '' : formatInvoiceDocumentFileSize(pickedFile.value.size))
const rate = ref<{ id: string, version: number, foreignUnitsPerCny: string } | null>(null)

/** 批量结算：跨页选择存整行快照，上限与服务端一致；弹窗打开时单独取一次汇率。 */
const tableRef = ref<{
  clearSelection: () => void
  deselectRows: (ids: readonly string[]) => void
  selectRows: (ids: readonly string[], limit?: number) => void
} | null>(null)
const batchSelected = shallowRef<ReadonlyMap<string, InvoiceBatchSettleRow>>(new Map())
const batchSettleOpen = ref(false)
const batchRate = ref<{ id: string, version: number, foreignUnitsPerCny: string } | null>(null)
const batchRateLoading = ref(false)
const selectedCount = computed(() => batchSelected.value.size)
const batchSettleRows = computed(() => [...batchSelected.value.values()].slice(0, INVOICE_BATCH_SETTLE_LIMIT))

const ACTION_TITLE_KEYS: Readonly<Record<ActionMode, string>> = {
  return: 'invoiceRequest.action.return',
  cancel: 'invoiceRequest.action.cancel',
  document: 'invoiceRequest.action.document',
  settle: 'invoiceRequest.action.settle',
}

const toolbarItems = computed(() => statusSwitchItems().map(item => ({
  value: item.value,
  label: t(item.labelKey),
  count: counts.value[item.value] ?? 0,
})))

/** 二级切换只在「已开出邮寄」出现；计数与第一层 ISSUED 共用同一分母。 */
const issuedViewItems = computed(() => issuedSettleSwitchItems().map(item => ({
  value: item.value,
  label: t(item.labelKey),
  count: item.value === 'WAITING' ? issuedCounts.value.waiting : issuedCounts.value.settleable,
})))

function settleHint(row: InvoiceRequestListItemDto): string {
  if (row.documentUploadedAt === null || row.documentUploadedAt === undefined) {
    return t('invoiceRequest.detail.documentNone')
  }
  if (isSettleable(row.documentUploadedAt, now.value)) {
    return t('invoiceRequest.detail.settleable')
  }
  const remaining = resolveSettleRemaining(row.documentUploadedAt, now.value)
  return remaining === null ? '' : t('invoiceRequest.detail.settleWait', remaining)
}

/** 行内「结算入账」按钮的可用性：与结算弹窗同口径，未满 120 小时禁用并用 tooltip 展示等待时间。 */
function canSettleRow(row: InvoiceRequestListItemDto): boolean {
  return row.documentUploadedAt !== null && isSettleable(row.documentUploadedAt, now.value)
}

const batchSelectionDisabled = computed(() => (row: InvoiceRequestListItemDto) =>
  isBatchSettleSelectionDisabled(batchSelected.value, row, now.value))
const batchPagePlan = computed(() => resolveBatchSettlePageSelection(items.value, batchSelected.value, now.value))
const batchPageSelectableCount = computed(() => batchPagePlan.value.count)
const batchPageSelectedIds = computed(() => resolveBatchSettleSelectedPageIds(items.value, batchSelected.value))
const batchPageSelectedCount = computed(() => batchPageSelectedIds.value.length)

function clearBatchSelection(): void {
  batchSelected.value = new Map()
  tableRef.value?.clearSelection()
}

function selectBatchPage(): void {
  if (batchPageSelectableCount.value === 0) {
    return
  }
  tableRef.value?.selectRows(batchPagePlan.value.ids, INVOICE_BATCH_SETTLE_LIMIT)
}

function deselectBatchPage(): void {
  if (batchPageSelectedCount.value === 0) {
    return
  }
  tableRef.value?.deselectRows(batchPageSelectedIds.value)
}

function handleBatchSelectionChange(
  _rows: InvoiceRequestListItemDto[],
  rowSelection: Record<string, boolean>,
): void {
  const result = reconcileBatchSettleSelection(batchSelected.value, items.value, rowSelection)
  if (result.limited) {
    toast.warning(t('invoiceRequest.batch.limitReached', { limit: INVOICE_BATCH_SETTLE_LIMIT }))
    clearBatchSelection()
    return
  }
  batchSelected.value = result.selected
}

async function loadBatchRate(): Promise<void> {
  batchRate.value = null
  batchRateLoading.value = true
  try {
    const response = await exchangeRatesApi.list(new AbortController().signal)
    const current = response.data.items.find(entry => entry.currency.code === 'TWD')?.currentRate
    if (current !== undefined && current !== null) {
      batchRate.value = { id: current.id, version: current.version, foreignUnitsPerCny: current.foreignUnitsPerCny }
    }
  }
  catch {
    batchRate.value = null
  }
  finally {
    batchRateLoading.value = false
  }
}

/**
 * 打开批量结算：先剔除已不再可结算的已选行（例如别处已上传换状态或未满 120 小时），
 * 有不合法项就清空重选，避免带着过期快照进入确认弹窗。
 */
async function openBatchSettle(): Promise<void> {
  const eligible = [...batchSelected.value.values()].filter(row => canBatchSettleRow(row, now.value))
  const removed = batchSelected.value.size - eligible.length
  if (removed > 0) {
    clearBatchSelection()
    toast.warning(t('invoiceRequest.batch.filtered', { count: removed }))
    return
  }
  if (eligible.length === 0) {
    return
  }
  await loadBatchRate()
  batchSettleOpen.value = true
}

function handleBatchCompleted(): void {
  clearBatchSelection()
  void load()
}

const columns = computed<QsGenericTableColumn<InvoiceRequestListItemDto>[]>(() => [
  { id: 'invoiceNo', accessorKey: 'invoiceNo', title: t('invoiceRequest.column.invoiceNo'), minWidth: 168, fixed: 'left' },
  { id: 'document', accessorFn: row => row.documentMediaAssetId, title: t('invoiceRequest.column.document'), minWidth: 96 },
  { id: 'status', accessorFn: row => row.status, title: t('invoiceRequest.column.status'), minWidth: 130 },
  { id: 'salesOrder', accessorFn: row => row.salesOrderNo ?? '—', title: t('invoiceRequest.column.salesOrder'), minWidth: 190 },
  { id: 'buyer', accessorFn: row => row.buyerName, title: t('invoiceRequest.column.buyer'), minWidth: 190 },
  { id: 'salesAmount', accessorKey: 'salesAmount', title: t('invoiceRequest.field.salesAmount'), minWidth: 190, align: 'right' },
  { id: 'taxAmount', accessorKey: 'taxAmount', title: t('invoiceRequest.field.taxAmount'), minWidth: 190, align: 'right' },
  { id: 'totalAmount', accessorKey: 'totalAmount', title: t('invoiceRequest.field.totalAmount'), minWidth: 190, align: 'right' },
  { id: 'invoiceRemark', accessorFn: row => row.invoiceRemark ?? '—', title: t('invoiceRequest.field.invoiceRemark'), minWidth: 200, cellClass: 'whitespace-normal break-words' },
  { id: 'recipient', accessorFn: row => row.recipientName, title: t('invoiceRequest.column.recipient'), minWidth: 220 },
  { id: 'internalRemark', accessorFn: row => row.internalRemark ?? '—', title: t('invoiceRequest.field.internalRemark'), minWidth: 200, cellClass: 'whitespace-normal break-words' },
  { id: 'submittedAt', accessorFn: row => row.submittedAt, title: t('invoiceRequest.column.submittedAt'), minWidth: 190 },
])

/** 申请单号点击复制：剪贴板不可用或权限被拒时只提示当前用户，不写日志。 */
async function copyInvoiceNo(value: string): Promise<void> {
  try {
    if (!navigator.clipboard?.writeText) {
      throw new Error('Clipboard API is unavailable')
    }
    await navigator.clipboard.writeText(value)
    toast.success(t('invoiceRequest.records.copyInvoiceNoSuccess'))
  }
  catch {
    toast.error(t('invoiceRequest.records.copyInvoiceNoFailed'))
  }
}

async function load(): Promise<void> {
  if (!canReview.value) {
    return
  }
  loading.value = true
  loadError.value = null
  now.value = new Date()
  try {
    const signal = new AbortController().signal
    const issuedViewFilter = resolveListIssuedView(status.value, issuedView.value)
    const [list, statusCounts] = await Promise.all([
      invoiceRequestsApi.list({
        page: page.value,
        pageSize: pageSize.value,
        status: status.value,
        ...(issuedViewFilter === undefined ? {} : { issuedView: issuedViewFilter }),
        ...(search.value === '' ? {} : { keyword: search.value }),
      }, signal),
      invoiceRequestsApi.statusCounts(search.value === '' ? {} : { keyword: search.value }, signal),
    ])
    items.value = list.data.items
    total.value = list.data.total
    counts.value = Object.fromEntries(statusCounts.data.statuses.map(entry => [entry.value, entry.count]))
    issuedCounts.value = {
      waiting: statusCounts.data.issuedWaiting,
      settleable: statusCounts.data.issuedSettleable,
    }
  }
  catch {
    loadError.value = t('invoiceRequest.list.loadFailed')
  }
  finally {
    loading.value = false
  }
}

function changeStatus(): void {
  page.value = 1
  // 进入「已开出邮寄」默认看等待中；离开该视图时二级选择不保留。
  issuedView.value = 'WAITING'
  clearBatchSelection()
  void load()
}

function changeIssuedView(value: string): void {
  if (value !== 'WAITING' && value !== 'SETTLEABLE') {
    return
  }
  if (issuedView.value === value) {
    return
  }
  issuedView.value = value
  page.value = 1
  // 两个视图互斥，停留在旧视图的勾选不能跨视图带入批量结算。
  clearBatchSelection()
  void load()
}

function openDetail(row: InvoiceRequestListItemDto): void {
  detailId.value = row.id
  detailOpen.value = true
}

function approvalMenuItems(row: InvoiceRequestListItemDto): ActionMenuItem[][] {
  if (row.status === 'PENDING_REVIEW') {
    return [[
      { label: '取消', variant: 'destructive', handle: () => void openAction(row, 'cancel') },
      { label: '详情', handle: () => openDetail(row) },
    ]]
  }
  if (row.status === 'NOTIFIED' || row.status === 'ISSUED') {
    return [[{ label: '详情', handle: () => openDetail(row) }]]
  }
  return []
}

/** 审核动作打开独立页，通知消息里的链接与列表入口共用同一路由。 */
function openReview(row: InvoiceRequestListItemDto): void {
  void router.push({ name: 'qsFinanceInvoicesApprovalDetail', params: { id: row.id } })
}

function closeDetail(): void {
  detailOpen.value = false
  detailId.value = null
}

async function openAction(row: InvoiceRequestListItemDto, next: ActionMode): Promise<void> {
  target.value = row
  mode.value = next
  reason.value = ''
  actionError.value = null
  clearPick()
  images.value = []
  rate.value = null
  actionOpen.value = true
  if (next === 'settle') {
    await loadRate()
  }
}

async function loadRate(): Promise<void> {
  rate.value = null
  try {
    const response = await exchangeRatesApi.list(new AbortController().signal)
    const current = response.data.items.find(entry => entry.currency.code === 'TWD')?.currentRate
    if (current !== undefined && current !== null) {
      rate.value = { id: current.id, version: current.version, foreignUnitsPerCny: current.foreignUnitsPerCny }
    }
  }
  catch {
    rate.value = null
  }
}

/** 结算预览：与申请页预估、后端入账共用 invoice-cost.logic 的同一公式与常量。 */
const settlePreview = computed(() => {
  const row = target.value
  if (row === null || rate.value === null) {
    return null
  }
  const cost = calculateEstimatedCostCny(Number(row.totalAmount), Number(rate.value.foreignUnitsPerCny))
  return cost === null ? null : String(cost)
})

/** 暂存照片的本地预览：object URL 跟随 pickedFile 生命周期，替换或关闭弹窗时立即回收。 */
watch(pickedFile, (file) => {
  if (pickedPreviewUrl.value !== null) {
    URL.revokeObjectURL(pickedPreviewUrl.value)
    pickedPreviewUrl.value = null
  }
  pickedPreviewUrl.value = file === null ? null : URL.createObjectURL(file)
})

onBeforeUnmount(() => {
  if (pickedPreviewUrl.value !== null) {
    URL.revokeObjectURL(pickedPreviewUrl.value)
  }
  autoReviewController?.abort()
})

async function loadAutoReviewSetting(): Promise<void> {
  autoReviewController?.abort()
  if (!canReview.value) {
    autoReviewSetting.value = null
    return
  }
  const current = new AbortController()
  autoReviewController = current
  const epoch = account.authEpoch
  try {
    const response = await invoiceRequestsApi.autoReviewSetting(current.signal)
    if (!current.signal.aborted && epoch === account.authEpoch && canReview.value) {
      autoReviewSetting.value = response.data
      autoReviewError.value = ''
    }
  }
  catch {
    if (!current.signal.aborted && epoch === account.authEpoch && canReview.value) {
      autoReviewError.value = t('invoiceRequest.autoReview.loadFailed')
    }
  }
  finally {
    if (autoReviewController === current) {
      autoReviewController = null
    }
  }
}

function openAutoReviewSetting(): void {
  if (!canManageAutoReview.value) {
    return
  }
  autoReviewSettingVisible.value = true
  void loadAutoReviewSetting()
}

function handleAutoReviewUpdated(setting: InvoiceAutoReviewSettingDto): void {
  autoReviewSetting.value = setting
  autoReviewError.value = ''
}

function clearPick(): void {
  pickedFile.value = null
  pickedUploadName.value = null
  uploadError.value = null
}

/**
 * FaImageUpload 只负责选文件：本地先校验格式与体积，真正的上传在确认动作里。
 * 文件名按「抬头-统编-上传时间」在选到时生成并沿用上传，卡片显示与云端名称一致。
 */
function selectFile({ file }: { file: File }): null {
  uploadError.value = null
  const failure = validateUploadFile(file, UPLOAD_POLICIES.IMAGE_ONLY)
  if (failure !== null) {
    uploadError.value = t(
      failure === 'too-large'
        ? 'invoiceRequest.upload.imageTooLarge'
        : failure === 'empty'
          ? 'invoiceRequest.upload.imageEmpty'
          : 'invoiceRequest.upload.imageOnly',
    )
    return null
  }
  pickedFile.value = file
  pickedUploadName.value = buildInvoiceDocumentFilename({
    buyerName: target.value?.buyerName ?? '',
    buyerTaxId: target.value?.buyerTaxId ?? '',
    uploadedAt: new Date(),
    originalName: file.name,
    mimeType: file.type,
  })
  return null
}

function canConfirm(): boolean {
  if (busy.value || target.value === null) {
    return false
  }
  if (mode.value === 'return' || mode.value === 'cancel') {
    return reason.value.trim() !== ''
  }
  if (mode.value === 'document') {
    return pickedFile.value !== null
  }
  if (mode.value === 'settle') {
    return rate.value !== null && isSettleable(target.value.documentUploadedAt, now.value)
  }
  return true
}

async function submitAction(): Promise<void> {
  const row = target.value
  if (row === null) {
    return
  }
  busy.value = true
  actionError.value = null
  let succeeded = false
  try {
    const signal = new AbortController().signal
    if (mode.value === 'return') {
      await invoiceRequestsApi.requestReturn(row.id, { reason: reason.value.trim(), expectedVersion: row.version }, signal)
    }
    else if (mode.value === 'cancel') {
      await invoiceRequestsApi.cancel(row.id, { reason: reason.value.trim(), expectedVersion: row.version }, signal)
    }
    else if (mode.value === 'document') {
      const file = pickedFile.value
      if (file === null) {
        throw new Error('missing file')
      }
      // 上传到云端前改名：抬头-统编-上传时间；名称与暂存卡片展示的完全一致。
      const renamed = new File([file], pickedUploadName.value ?? file.name, { type: file.type })
      await invoiceRequestsApi.uploadDocument(row.id, renamed, signal)
    }
    else {
      if (rate.value === null) {
        throw new Error('missing rate')
      }
      await invoiceRequestsApi.settle(row.id, { expectedVersion: row.version, exchangeRateId: rate.value.id, exchangeRateVersion: rate.value.version }, signal)
    }
    succeeded = true
  }
  catch (error) {
    actionError.value = t(resolveInvoiceFailureKey(error))
  }
  finally {
    busy.value = false
  }
  /*
   * 关闭与刷新必须晚于 finally 释放 busy：QsGenericModal 在 submitting 期间拒绝受控关闭
   * 并回写 true，提前置 actionOpen=false 会先触发关闭守卫、等 target 清空后留下空壳弹窗
   * （退回/取消/上传/结算四个模式共用这条路径）。load() 里的 await 会让守卫恰好在 busy
   * 仍未释放时执行，所以顺序不能再调回来。
   */
  if (succeeded) {
    actionOpen.value = false
    target.value = null
    await load()
  }
}

const cancelBodyKey = computed(() => target.value?.documentMediaAssetId === null
  ? 'invoiceRequest.approval.cancelBody'
  : 'invoiceRequest.approval.cancelBodyIssued')

onMounted(() => {
  void load()
  void loadAutoReviewSetting()
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('invoiceRequest.approval.title')" :description="t('invoiceRequest.approval.description')">
      <span v-if="canSettle" class="gap-2 hidden md:inline-flex">
        <FaButton
          type="button"
          variant="outline"
          class="min-h-11 sm:min-h-9"
          :disabled="selectedCount === 0 || batchRateLoading"
          :loading="batchRateLoading"
          :aria-label="t('invoiceRequest.batch.action')"
          @click="openBatchSettle"
        >
          <FaIcon name="i-lucide:list-checks" aria-hidden="true" />
          {{ t('invoiceRequest.batch.action') }}<span v-if="selectedCount > 0">（{{ selectedCount }}/{{ INVOICE_BATCH_SETTLE_LIMIT }}）</span>
        </FaButton>
        <FaButton
          v-if="selectedCount > 0"
          type="button"
          variant="ghost"
          size="sm"
          class="min-h-11 sm:min-h-9"
          @click="clearBatchSelection"
        >
          {{ t('invoiceRequest.batch.clearSelection') }}
        </FaButton>
      </span>
    </FaPageHeader>

    <FaPageMain v-if="!canReview">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('invoiceRequest.list.noPermission')" class="py-12" />
    </FaPageMain>
    <FaPageMain v-else class="min-w-0">
      <div
        v-if="canReview && (autoReviewSetting || autoReviewError)"
        data-testid="invoice-auto-review-banner"
        class="mb-4 px-3 py-2 border border-border/70 rounded-xl flex flex-wrap gap-x-4 gap-y-2 items-center"
      >
        <div class="flex gap-2 items-center">
          <span
            class="rounded-full size-2"
            :class="autoReviewSetting?.enabled ? 'bg-emerald-500' : 'bg-muted-foreground/50'"
            aria-hidden="true"
          />
          <span class="font-medium">{{ t('invoiceRequest.autoReview.title') }}</span>
          <FaTag
            v-if="autoReviewSetting"
            variant="outline"
            class="qs-type-status-tag shrink-0"
            :class="autoReviewSetting.enabled
              ? 'border-emerald-500/30 bg-emerald-500/8 text-emerald-700 dark:text-emerald-300'
              : 'text-muted-foreground'"
          >
            {{ autoReviewSetting.enabled ? t('invoiceRequest.autoReview.badgeOn') : t('invoiceRequest.autoReview.badgeOff') }}
          </FaTag>
        </div>
        <p v-if="autoReviewError" class="text-sm text-destructive">
          {{ autoReviewError }}
        </p>
        <template v-else-if="autoReviewSetting">
          <p class="text-sm text-muted-foreground">
            {{ autoReviewSetting.enabled ? t('invoiceRequest.autoReview.bannerOn') : t('invoiceRequest.autoReview.bannerOff') }}
          </p>
          <p v-if="autoReviewSetting.enabled" class="text-xs text-muted-foreground">
            <template v-if="autoReviewSetting.lastScanAt">
              {{ t('invoiceRequest.autoReview.lastScan') }}<DateTimeDisplay :value="autoReviewSetting.lastScanAt" />
            </template>
            <template v-else>
              {{ t('invoiceRequest.autoReview.neverScanned') }}
            </template>
            <span v-if="autoReviewStale" class="text-amber-700 dark:text-amber-300">
              · {{ t('invoiceRequest.autoReview.stale') }}
            </span>
          </p>
          <p
            v-if="autoReviewSetting.pendingJobCount + autoReviewSetting.failedJobCount > 0"
            class="text-xs text-muted-foreground"
          >
            {{ t('invoiceRequest.autoReview.jobs', { pending: autoReviewSetting.pendingJobCount, failed: autoReviewSetting.failedJobCount }) }}
          </p>
        </template>
        <span class="grow" />
        <FaButton
          v-if="canManageAutoReview"
          type="button"
          variant="outline"
          size="sm"
          class="min-h-11 sm:min-h-9"
          data-testid="invoice-auto-review-setting-open"
          @click="openAutoReviewSetting"
        >
          {{ t('invoiceRequest.autoReview.settingAction') }}
        </FaButton>
      </div>
      <QsStatusSwitchToolbar v-model="status" :items="toolbarItems" :aria-label="t('invoiceRequest.approval.title')" class="mb-4" @update:model-value="changeStatus" />
      <QsStatusSwitchToolbar
        v-if="status === 'ISSUED'"
        :model-value="issuedView"
        :items="issuedViewItems"
        :aria-label="t('invoiceRequest.issuedView.ariaLabel')"
        stretch
        class="mb-4"
        @update:model-value="changeIssuedView"
      />
      <QsGenericTable
        ref="tableRef"
        v-model:page="page"
        v-model:page-size="pageSize"
        v-model:search="search"
        row-key="id"
        :addable="false"
        :page-size-options="[20, 50, 100]"
        :columns="columns"
        :data="items"
        :loading="loading"
        :total="total"
        :error="loadError || undefined"
        :search-placeholder="t('invoiceRequest.list.searchPlaceholder')"
        :empty-title="t('invoiceRequest.list.empty')"
        :empty-description="t('invoiceRequest.list.emptyDescription')"
        :action-column="{ fixed: 'right', minWidth: 176, width: 176 }"
        :selectable="canSettle"
        :selection-disabled="batchSelectionDisabled"
        @pagination-change="load"
        @search="load"
        @retry="load"
        @selection-change="handleBatchSelectionChange"
      >
        <template #query-leading>
          <span v-if="canSettle" class="gap-2 hidden md:inline-flex">
            <FaButton
              type="button"
              variant="outline"
              size="sm"
              class="min-h-11 sm:min-h-9"
              :disabled="loading || batchPageSelectableCount === 0"
              :title="t('invoiceRequest.batch.selectPageHint')"
              @click="selectBatchPage"
            >
              <FaIcon name="i-lucide:list-checks" aria-hidden="true" />
              {{ t('invoiceRequest.batch.selectPage', { count: batchPageSelectableCount }) }}
            </FaButton>
            <FaButton
              v-if="batchPageSelectedCount > 0"
              type="button"
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-9"
              :disabled="loading"
              :title="t('invoiceRequest.batch.deselectPageHint')"
              @click="deselectBatchPage"
            >
              <FaIcon name="i-lucide:x" aria-hidden="true" />
              {{ t('invoiceRequest.batch.deselectPage', { count: batchPageSelectedCount }) }}
            </FaButton>
          </span>
        </template>
        <template #cell-invoiceNo="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="qs-type-data-emphasis break-all whitespace-normal">
              <FaTooltip :text="t('invoiceRequest.records.copyInvoiceNo')" :delay="300">
                <button
                  type="button"
                  class="text-left whitespace-normal break-all focus-visible:underline hover:underline"
                  @click="copyInvoiceNo(row.original.invoiceNo)"
                >
                  {{ row.original.invoiceNo }}
                </button>
              </FaTooltip>
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-document="{ row }">
          <ImageGroup :items="buildInvoiceDocumentItems(row.original, t('invoiceRequest.column.document'))" :max-count="1" radius="lg" size="sm" />
        </template>
        <template #cell-salesOrder="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="qs-type-data-emphasis break-all whitespace-normal">
              {{ row.original.salesOrderNo ?? '—' }}
            </QsTableStackedLine>
            <QsTableStackedLine v-if="row.original.salesOrderCustomerName != null" tone="muted" content-class="whitespace-normal">
              {{ row.original.salesOrderCustomerName }}
              <template v-if="row.original.salesOrderStatus != null">
                · {{ t(`invoiceRequest.salesOrderStatus.${row.original.salesOrderStatus}`) }}
              </template>
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-buyer="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="whitespace-normal break-words">
              <FaTooltip v-if="isCompanyLookupTaxId(row.original.buyerTaxId)" :text="t('invoiceRequest.records.companyLookup')" :delay="300">
                <a
                  :href="buildCompanyLookupUrl(row.original.buyerTaxId)"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="focus-visible:underline hover:underline"
                >{{ row.original.buyerName }}</a>
              </FaTooltip>
              <span v-else>{{ row.original.buyerName }}</span>
            </QsTableStackedLine>
            <QsTableStackedLine tone="muted" content-class="qs-type-data">
              <FaTooltip v-if="isCompanyLookupTaxId(row.original.buyerTaxId)" :text="t('invoiceRequest.records.companyLookup')" :delay="300">
                <a
                  :href="buildCompanyLookupUrl(row.original.buyerTaxId)"
                  target="_blank"
                  rel="noopener noreferrer"
                  class="focus-visible:underline hover:underline"
                >{{ row.original.buyerTaxId }}</a>
              </FaTooltip>
              <span v-else>{{ row.original.buyerTaxId }}</span>
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-salesAmount="{ row }">
          <QsTableStackedCell class="text-right justify-items-end">
            <QsTableStackedLine>
              <AmountDisplay :value="row.original.salesAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-taxAmount="{ row }">
          <QsTableStackedCell class="text-right justify-items-end">
            <QsTableStackedLine>
              <AmountDisplay :value="row.original.taxAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-recipient="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="whitespace-normal">
              {{ `${row.original.recipientName} · ${row.original.recipientPhone}` }}
            </QsTableStackedLine>
            <QsTableStackedLine tone="muted" content-class="whitespace-normal">
              {{ row.original.recipientAddress }}
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-totalAmount="{ row }">
          <QsTableStackedCell class="text-right justify-items-end">
            <QsTableStackedLine>
              <AmountDisplay :value="row.original.totalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-submittedAt="{ row }">
          <QsTableStackedCell>
            <QsPersonDisplay :display-name="row.original.creatorName" size="sm" :avatar-url="row.original.creatorAvatarUrl" />
            <QsTableStackedLine tone="muted">
              <DateTimeDisplay :value="row.original.submittedAt" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-status="{ row }">
          <FaTag variant="outline" class="qs-type-status-tag" :class="statusTagClass(row.original.status)">
            {{ t(`invoiceRequest.status.${row.original.status}`) }}
          </FaTag>
        </template>

        <template #mobile-row="{ row }">
          <div class="space-y-2">
            <div class="flex gap-3 items-start justify-between">
              <span class="qs-type-data-emphasis break-all">{{ row.invoiceNo }}</span>
              <FaTag variant="outline" class="qs-type-status-tag whitespace-nowrap" :class="statusTagClass(row.status)">
                {{ t(`invoiceRequest.status.${row.status}`) }}
              </FaTag>
            </div>
            <ImageGroup
              v-if="row.documentMediaAssetId !== null"
              :items="buildInvoiceDocumentItems(row, t('invoiceRequest.column.document'))"
              :max-count="1"
              radius="lg"
              size="sm"
            />
            <dl class="m-0 gap-x-4 gap-y-2 grid grid-cols-2">
              <div class="min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.column.buyer') }}
                </dt>
                <dd class="text-sm m-0 break-words">
                  {{ row.buyerName }}
                  <span class="qs-type-data block">{{ row.buyerTaxId }}</span>
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.column.submittedAt') }}
                </dt>
                <dd class="text-sm m-0">
                  <QsPersonDisplay :display-name="row.creatorName" size="sm" :avatar-url="row.creatorAvatarUrl" />
                  <span class="text-muted-foreground block">{{ row.submittedAt.slice(0, 19).replace('T', ' ') }}</span>
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.field.salesOrder') }}
                </dt>
                <dd class="text-sm m-0 break-words">
                  <template v-if="row.salesOrderNo != null">
                    <span class="qs-type-data block">{{ row.salesOrderNo }}</span>
                    <span class="text-muted-foreground">{{ row.salesOrderCustomerName ?? '—' }}</span>
                  </template>
                  <span v-else class="text-muted-foreground">—</span>
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.field.totalAmount') }}
                </dt>
                <dd class="m-0">
                  <AmountDisplay :value="row.totalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
                </dd>
              </div>
              <div class="min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.field.salesAmount') }} / {{ t('invoiceRequest.field.taxAmount') }}
                </dt>
                <dd class="m-0 flex flex-col gap-1 items-start">
                  <AmountDisplay :value="row.salesAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
                  <AmountDisplay :value="row.taxAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
                </dd>
              </div>
              <div class="col-span-2 min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.column.recipient') }}
                </dt>
                <dd class="text-sm m-0 break-words">
                  {{ `${row.recipientName} · ${row.recipientPhone}` }}
                  <span class="text-muted-foreground block">{{ row.recipientAddress }}</span>
                </dd>
              </div>
              <div v-if="row.invoiceRemark !== null" class="col-span-2 min-w-0">
                <dt class="qs-type-meta mb-1">
                  {{ t('invoiceRequest.field.invoiceRemark') }}
                </dt>
                <dd class="text-sm m-0 break-words">
                  {{ row.invoiceRemark }}
                </dd>
              </div>
            </dl>
          </div>
        </template>

        <template #actions="{ row }">
          <template v-if="row.status === 'PENDING_REVIEW'">
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.review')}`"
              @click="openReview(row)"
            >
              审核
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.return')}`"
              @click="openAction(row, 'return')"
            >
              退回
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="text-destructive min-h-11 sm:min-h-8 md:hidden"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.cancel')}`"
              @click="openAction(row, 'cancel')"
            >
              取消
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8 md:hidden"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.viewDetail')}`"
              @click="openDetail(row)"
            >
              详情
            </FaButton>
            <FaDropdown :items="approvalMenuItems(row)" align="end">
              <FaButton variant="ghost" size="icon-sm" class="min-h-11 min-w-11 hidden md:inline-flex sm:min-h-8 sm:min-w-8" :aria-label="`${row.invoiceNo}：更多操作`">
                <FaIcon name="i-lucide:ellipsis-vertical" class="size-4" aria-hidden="true" />
              </FaButton>
            </FaDropdown>
          </template>
          <template v-else-if="row.status === 'NOTIFIED'">
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.document')}`"
              @click="openAction(row, 'document')"
            >
              上传
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="text-destructive min-h-11 sm:min-h-8"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.cancel')}`"
              @click="openAction(row, 'cancel')"
            >
              取消
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8 md:hidden"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.viewDetail')}`"
              @click="openDetail(row)"
            >
              详情
            </FaButton>
            <FaDropdown :items="approvalMenuItems(row)" align="end">
              <FaButton variant="ghost" size="icon-sm" class="min-h-11 min-w-11 hidden md:inline-flex sm:min-h-8 sm:min-w-8" :aria-label="`${row.invoiceNo}：更多操作`">
                <FaIcon name="i-lucide:ellipsis-vertical" class="size-4" aria-hidden="true" />
              </FaButton>
            </FaDropdown>
          </template>
          <template v-else-if="row.status === 'ISSUED'">
            <FaTooltip :text="settleHint(row)">
              <span class="inline-flex">
                <FaButton
                  variant="ghost"
                  size="sm"
                  class="min-h-11 sm:min-h-8"
                  :disabled="!canSettleRow(row)"
                  :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.settle')}`"
                  @click="openAction(row, 'settle')"
                >
                  结算
                </FaButton>
              </span>
            </FaTooltip>
            <FaButton
              variant="ghost"
              size="sm"
              class="text-destructive min-h-11 sm:min-h-8"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.cancel')}`"
              @click="openAction(row, 'cancel')"
            >
              取消
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8 md:hidden"
              :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.viewDetail')}`"
              @click="openDetail(row)"
            >
              详情
            </FaButton>
            <FaDropdown :items="approvalMenuItems(row)" align="end">
              <FaButton variant="ghost" size="icon-sm" class="min-h-11 min-w-11 hidden md:inline-flex sm:min-h-8 sm:min-w-8" :aria-label="`${row.invoiceNo}：更多操作`">
                <FaIcon name="i-lucide:ellipsis-vertical" class="size-4" aria-hidden="true" />
              </FaButton>
            </FaDropdown>
          </template>
          <FaButton
            v-else
            variant="ghost"
            size="sm"
            class="min-h-11 sm:min-h-8"
            :aria-label="`${row.invoiceNo} · ${t('invoiceRequest.action.viewDetail')}`"
            @click="openDetail(row)"
          >
            详情
          </FaButton>
        </template>
      </QsGenericTable>
    </FaPageMain>

    <InvoiceRequestDetailDrawer :id="detailId" v-model="detailOpen" @closed="closeDetail" @updated="load" />
    <InvoiceAutoReviewSettingModal
      v-model="autoReviewSettingVisible"
      :setting="autoReviewSetting"
      @updated="handleAutoReviewUpdated"
    />
    <BatchSettleModal v-model="batchSettleOpen" :rows="batchSettleRows" :rate="batchRate" @completed="handleBatchCompleted" />

    <QsGenericModal
      v-model="actionOpen"
      :title="t(ACTION_TITLE_KEYS[mode])"
      :description="target === null ? undefined : `${target.invoiceNo} · ${target.buyerName}`"
      size="xl"
      :submitting="busy"
      :dismiss-on-escape="!busy"
      :dismiss-on-overlay="!busy"
    >
      <template #header-leading>
        <FaIcon name="i-lucide:stamp" class="size-5" aria-hidden="true" />
      </template>

      <div v-if="target !== null" class="space-y-5">
        <!-- 段间距用显式 mt-6：UnoCSS 的 space-y 走 margin-bottom，会被子元素的 m-0（dl/段落）反压掉。 -->
        <section class="p-4 border border-border rounded-xl bg-muted/15 min-w-0 sm:p-5">
          <dl class="m-0 gap-x-6 gap-y-4 grid sm:grid-cols-2">
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.column.invoiceNo') }}
              </dt>
              <dd class="qs-type-data-emphasis m-0 break-all">
                {{ target.invoiceNo }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.column.submitter') }}
              </dt>
              <dd class="m-0">
                <QsPersonDisplay :display-name="target.creatorName" size="sm" :avatar-url="target.creatorAvatarUrl" />
              </dd>
            </div>
          </dl>
          <div class="mt-6 gap-4 grid min-w-0 sm:grid-cols-2">
            <div class="p-4 border border-border rounded-xl bg-muted/40 flex flex-col gap-2 min-w-0">
              <p class="qs-type-compact-label m-0">
                {{ t('invoiceRequest.field.buyerName') }}
              </p>
              <div class="flex gap-3 min-w-0 items-center justify-between">
                <span class="qs-type-section-title min-w-0 break-words">{{ target.buyerName }}</span>
                <CopyCellButton :always-visible="true" :label="t('invoiceRequest.field.buyerName')" :text="target.buyerName" />
              </div>
            </div>
            <div class="p-4 border border-border rounded-xl bg-muted/40 flex flex-col gap-2 min-w-0">
              <p class="qs-type-compact-label m-0">
                {{ t('invoiceRequest.field.buyerTaxId') }}
              </p>
              <div class="flex gap-3 min-w-0 items-center justify-between">
                <span class="text-lg qs-type-data-emphasis font-semibold min-w-0 break-words">{{ target.buyerTaxId }}</span>
                <CopyCellButton :always-visible="true" :label="t('invoiceRequest.field.buyerTaxId')" :text="target.buyerTaxId" />
              </div>
            </div>
          </div>
          <div class="mt-6 p-4 border border-border rounded-xl bg-background flex gap-4 items-center justify-between">
            <p class="qs-type-compact-label m-0">
              {{ t('invoiceRequest.field.totalAmount') }}
            </p>
            <!-- 窄屏兜底横向滚动；overflow-y-hidden 必须显式声明，否则 36px 字号的行内盒会被 auto 出竖向滚动条。 -->
            <div tabindex="0" class="flex max-w-full overflow-x-auto overflow-y-hidden [&_[data-currency]]:text-4xl [&_[data-currency]]:font-bold">
              <AmountDisplay :value="target.totalAmount" currency="TWD" :currencies="currencyCatalog.currencies.value" :minor-unit="0" />
            </div>
          </div>
        </section>

        <section class="p-4 border-2 border-primary/30 rounded-xl bg-background min-w-0 space-y-4 sm:p-5">
          <header class="flex gap-2.5 items-center">
            <span class="text-primary rounded-lg bg-primary/10 flex shrink-0 size-8 items-center justify-center">
              <FaIcon name="i-lucide:clipboard-check" class="size-4" aria-hidden="true" />
            </span>
            <h3 class="qs-type-component-title m-0">
              {{ t(ACTION_TITLE_KEYS[mode]) }}
            </h3>
          </header>

          <p v-if="mode === 'return'" class="qs-type-meta m-0">
            {{ t('invoiceRequest.approval.returnBody') }}
          </p>
          <p v-if="mode === 'cancel'" class="qs-type-meta m-0">
            {{ t(cancelBodyKey) }}
          </p>

          <FaForm v-if="mode === 'return' || mode === 'cancel'" :disabled="busy" class="min-w-0">
            <!-- 只保留输入框：必填由占位符与底部按钮禁用共同表达，不再单设「原因 *」标签行。 -->
            <FaFormItem name="reason" :auto-bind="false">
              <FaTextarea
                v-model="reason"
                :rows="3"
                maxlength="500"
                input-class="min-h-24"
                :placeholder="t('invoiceRequest.action.reasonPlaceholder')"
                :disabled="busy"
                :aria-label="t('invoiceRequest.action.reasonLabel')"
              />
              <p class="qs-type-meta m-0 mt-1.5 text-right">
                {{ reason.length }} / 500
              </p>
            </FaFormItem>
          </FaForm>

          <div v-if="mode === 'document'" class="space-y-4">
            <p class="qs-type-meta m-0 text-center">
              {{ t('invoiceRequest.approval.documentBody') }}
            </p>
            <!-- 上传区与上方说明拉开 32px：说明段带 m-0 会压掉 space-y，所以间距全放在这里的 pt-8 上。 -->
            <div class="pt-8 space-y-4">
              <template v-if="pickedFile === null">
                <div class="flex justify-center">
                  <FaImageUpload
                    v-model="images"
                    :accept="IMAGE_ONLY_ACCEPT"
                    :max="1"
                    :width="144"
                    :height="104"
                    :disabled="busy"
                    :http-request="selectFile"
                    :aria-label="t('invoiceRequest.action.document')"
                  >
                    <span class="text-muted-foreground border border-border rounded-lg border-dashed flex flex-col gap-2 size-full items-center justify-center">
                      <FaIcon name="i-lucide:image-plus" class="size-6" aria-hidden="true" />
                      <span class="qs-type-meta">{{ t('invoiceRequest.upload.pick') }}</span>
                    </span>
                  </FaImageUpload>
                </div>
                <p class="qs-type-meta m-0 text-center">
                  {{ t('invoiceRequest.approval.documentHint') }}
                </p>
              </template>
              <div v-else class="p-3 border border-border rounded-xl bg-background flex gap-3 items-center">
                <img :src="pickedPreviewUrl ?? ''" alt="" class="border border-border rounded-lg h-14 w-14 object-contain">
                <div class="flex-1 min-w-0 space-y-0.5">
                  <p class="qs-type-data-emphasis m-0 break-all">
                    {{ pickedUploadName }}
                  </p>
                  <p class="qs-type-meta text-muted-foreground m-0">
                    {{ pickedFileMeta }}
                  </p>
                </div>
                <FaButton
                  type="button"
                  variant="ghost"
                  size="sm"
                  class="text-destructive"
                  :disabled="busy"
                  :aria-label="t('invoiceRequest.upload.remove')"
                  @click="clearPick"
                >
                  <FaIcon name="i-lucide:trash-2" aria-hidden="true" />
                </FaButton>
              </div>
            </div>
            <p v-if="uploadError !== null" role="alert" class="qs-type-meta text-destructive m-0 text-center">
              {{ uploadError }}
            </p>
          </div>

          <dl v-if="mode === 'settle'" class="m-0 gap-x-6 gap-y-4 grid sm:grid-cols-2">
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.approval.settleRate') }}
              </dt>
              <dd class="qs-type-data m-0">
                {{ rate === null ? '—' : formatExchangeRate(rate.foreignUnitsPerCny) }}
              </dd>
            </div>
            <div class="min-w-0">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.approval.settleAmount') }}
              </dt>
              <dd class="m-0">
                <AmountDisplay :value="settlePreview" currency="CNY" :currencies="currencyCatalog.currencies.value" />
              </dd>
            </div>
            <div class="min-w-0 sm:col-span-2">
              <dt class="qs-type-compact-label mb-1.5">
                {{ t('invoiceRequest.detail.settleableAt') }}
              </dt>
              <dd class="qs-type-meta m-0">
                {{ settleHint(target) }}
              </dd>
            </div>
            <p class="qs-type-meta m-0 sm:col-span-2">
              {{ t('invoiceRequest.approval.settleFormula') }}
            </p>
          </dl>

          <FaAlert v-if="actionError !== null" variant="destructive" icon="i-lucide:circle-alert" :title="actionError" role="alert" />
        </section>
      </div>

      <template #footer>
        <FaButton type="button" variant="outline" :disabled="busy" @click="actionOpen = false">
          {{ t('invoiceRequest.common.cancel') }}
        </FaButton>
        <FaButton
          type="button"
          :variant="mode === 'cancel' ? 'destructive' : 'default'"
          :loading="busy"
          :disabled="!canConfirm()"
          @click="submitAction"
        >
          {{ t('invoiceRequest.common.confirm') }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
</template>
