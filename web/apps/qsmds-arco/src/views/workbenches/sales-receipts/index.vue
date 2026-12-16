<script setup lang="ts">
import type { SalesReceiptRequestDetailDto, SalesReceiptStatusCountsDto } from '@/api/generated/types.gen'
import type { QsGenericTableColumn, QsGenericTableFilterDefinition, QsGenericTableFilterValues } from '@/components/business/QsGenericTable/logic'
import salesReceiptsApi from '@/api/modules/sales-receipts'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsCopyableText from '@/components/business/QsGenericTable/QsCopyableText.vue'
import QsTableStackedCell from '@/components/business/QsGenericTable/QsTableStackedCell.vue'
import QsTableStackedLine from '@/components/business/QsGenericTable/QsTableStackedLine.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { getSalesOrderApiFailure } from '../../operations/sales-orders/sales-order-create.logic'
import ReceiptDetail from './receipt-detail.vue'
import { paymentMethodClass } from './receipt-display'
import ReceiptVoucher from './receipt-voucher.vue'

const { t } = useI18n()
const currencyCatalog = useCurrencyCatalog()
const { auth } = useAppAuth()
const accountStore = useAppAccountStore()
const toast = useQsToast()
const status = ref<SalesReceiptRequestDetailDto['status'] | 'VOIDED'>('PENDING_REVIEW')
const keyword = ref('')
const filters = ref<QsGenericTableFilterValues>({})
const page = ref(1)
const pageSize = ref(20)
const items = shallowRef<SalesReceiptRequestDetailDto[]>([])
const total = ref(0)
const counts = ref<SalesReceiptStatusCountsDto>({ PENDING_REVIEW: 0, PENDING_CONFIRM: 0, PENDING_POSTING: 0, APPROVED: 0, REJECTED: 0, CANCELLED: 0, VOIDED: 0 })
const loading = ref(false)
const error = ref('')
const selectedId = ref<string | null>(null)
let controller: AbortController | null = null
const canRead = computed(() => auth('sales-receipts:read'))
const canReview = computed(() => auth('sales-receipts:review'))
const tabs = computed(() => (['PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING', 'APPROVED', 'REJECTED', 'CANCELLED', 'VOIDED'] as const).map(value => ({ value, label: t(`salesReceipt.status.${value}`), count: counts.value[value] })))
const filterDefinitions = computed<QsGenericTableFilterDefinition[]>(() => [{
  key: 'currencyCode',
  label: t('salesReceipt.currency'),
  placeholder: t('salesReceipt.allCurrencies'),
  options: [{ label: 'TWD', value: 'TWD' }, { label: 'MYR', value: 'MYR' }],
}])
const columns = computed<QsGenericTableColumn<SalesReceiptRequestDetailDto>[]>(() => [
  { id: 'collectionNo', accessorKey: 'collectionNo', title: t('salesReceipt.collectionNo'), width: 168, minWidth: 168, fixed: 'left', copyable: true, copyMode: 'text' },
  { id: 'order', accessorFn: item => item.salesOrder.orderNo, title: t('salesReceipt.order'), minWidth: 168, copyable: true, copyMode: 'text' },
  { id: 'receipt', accessorKey: 'paymentType', title: t('salesReceipt.receiptInfo'), minWidth: 185 },
  { id: 'amount', accessorKey: 'amount', title: t('salesReceipt.amount'), minWidth: 205, align: 'right' },
  { id: 'method', accessorKey: 'paymentMethodNameSnapshot', title: t('salesReceipt.method'), minWidth: 140 },
  { id: 'voucher', accessorFn: item => item.voucher?.title, title: t('salesReceipt.voucherTitle'), minWidth: 180 },
  { id: 'owner', accessorFn: item => item.accountOwner.name, title: t('salesReceipt.owner'), minWidth: 155 },
  { id: 'submitted', accessorKey: 'submittedAt', title: t('salesReceipt.submittedAt'), minWidth: 185 },
  { id: 'reviewStatus', accessorKey: 'status', title: t('salesReceipt.reviewStatus'), minWidth: 140 },
  { id: 'review', accessorFn: item => item.reviewedAt, title: t('salesReceipt.reviewedAt'), minWidth: 200 },
  { id: 'notes', accessorKey: 'remark', title: t('salesReceipt.notes'), minWidth: 220 },
  ...(status.value === 'VOIDED'
    ? [
        { id: 'voidedAt', accessorFn: (item: SalesReceiptRequestDetailDto) => item.approvedPayment?.voidedAt, title: t('salesReceipt.voidedAt'), minWidth: 185 },
        { id: 'voidReason', accessorFn: (item: SalesReceiptRequestDetailDto) => item.approvedPayment?.voidReason, title: t('salesReceipt.voidReason'), minWidth: 220 },
        { id: 'reversal', title: t('salesReceipt.totalReversalCny'), minWidth: 205 },
      ]
    : []),
])
function actionLabel(item: SalesReceiptRequestDetailDto): string {
  if (item.status === 'APPROVED') {
    return t(item.approvedPayment?.voidedAt ? 'salesReceipt.viewDetails' : 'salesReceipt.voidAction')
  }
  return t(item.status === 'REJECTED' || item.status === 'CANCELLED' ? 'salesReceipt.viewDetails' : 'salesReceipt.view')
}

function actionShortLabel(item: SalesReceiptRequestDetailDto): string {
  if (item.status === 'APPROVED' && !item.approvedPayment?.voidedAt) {
    return '作废'
  }
  if (item.status === 'PENDING_REVIEW') {
    return '发群'
  }
  if (item.status === 'PENDING_CONFIRM') {
    return '确认'
  }
  if (item.status === 'PENDING_POSTING') {
    return '入账'
  }
  return '详情'
}
function statusClass(item: SalesReceiptRequestDetailDto): string {
  if (item.status === 'CANCELLED') {
    return 'border-border bg-muted/60 text-muted-foreground'
  }
  if (item.status === 'REJECTED') {
    return 'border-destructive/30 bg-destructive/10 text-destructive'
  }
  return item.status === 'APPROVED'
    ? 'border-primary/30 bg-primary/10 text-primary'
    : 'border-amber-500/30 bg-amber-500/8 text-amber-700 dark:text-amber-300'
}
function voucherUrl(item: SalesReceiptRequestDetailDto): string {
  return `/api/sales-receipt-requests/${encodeURIComponent(item.id)}/voucher`
}
type RowAction = 'skip' | 'reopen'
const rowAction = ref<RowAction | null>(null)
const rowActionTarget = shallowRef<SalesReceiptRequestDetailDto | null>(null)
const rowActionBusy = ref(false)
const rowActionError = ref('')
let rowActionController: AbortController | null = null
const rowActionTitle = computed(() => t(rowAction.value === 'reopen' ? 'salesReceipt.reopenVoucher' : 'salesReceipt.skipVoucher'))
const rowActionDescription = computed(() => t(rowAction.value === 'reopen' ? 'salesReceipt.reopenVoucherIntro' : 'salesReceipt.skipVoucherIntro'))
const rowActionWarning = computed(() => t(rowAction.value === 'reopen' ? 'salesReceipt.reopenVoucherWarning' : 'salesReceipt.skipVoucherIrreversible'))
const rowActionConfirmLabel = computed(() => t(rowAction.value === 'reopen' ? 'salesReceipt.reopenVoucherConfirm' : 'salesReceipt.skipVoucherConfirm'))
/** 过流程不可退回待发群；退回会清除本次处理证据。两者都先确认再提交。 */
function requestRowAction(action: RowAction, item: SalesReceiptRequestDetailDto): void {
  rowAction.value = action
  rowActionTarget.value = item
  rowActionError.value = ''
}
function setRowActionVisible(value: boolean): void {
  if (!value && rowActionBusy.value) {
    return
  }
  if (!value) {
    rowAction.value = null
    rowActionTarget.value = null
    rowActionError.value = ''
  }
}
async function submitRowAction(): Promise<void> {
  const item = rowActionTarget.value
  const action = rowAction.value
  if (!item || !action || rowActionBusy.value) {
    return
  }
  rowActionController?.abort()
  const current = new AbortController()
  rowActionController = current
  rowActionBusy.value = true
  rowActionError.value = ''
  try {
    const payload = { expectedVersion: item.version }
    if (action === 'reopen') {
      await salesReceiptsApi.reopenVoucher(item.id, payload, current.signal)
    }
    else {
      await salesReceiptsApi.skipVoucher(item.id, payload, current.signal)
    }
    if (current.signal.aborted) {
      return
    }
    // 先释放提交态再关窗：QsGenericModal 在 submitting 期间拒绝受控关闭。
    rowActionBusy.value = false
    setRowActionVisible(false)
    toast.success(t('salesReceipt.saved'))
    refreshAfterAction()
  }
  catch (failure) {
    if (!current.signal.aborted) {
      rowActionError.value = getSalesOrderApiFailure(failure).message
    }
  }
  finally {
    if (rowActionController === current) {
      rowActionController = null
      rowActionBusy.value = false
    }
  }
}
/** 过流程/退回后当前行会离开当前视图；最后一页只剩一行时回退一页，避免停在空页。 */
function refreshAfterAction(): void {
  if (items.value.length === 1 && page.value > 1) {
    page.value -= 1
  }
  void load()
}
async function load(): Promise<void> {
  controller?.abort()
  if (!canRead.value) {
    items.value = []
    total.value = 0
    return
  }
  const current = new AbortController()
  controller = current
  loading.value = true
  error.value = ''
  try {
    const response = await salesReceiptsApi.list({ page: page.value, pageSize: pageSize.value, view: status.value, keyword: keyword.value.trim() || undefined, currencyCode: filters.value.currencyCode === 'TWD' || filters.value.currencyCode === 'MYR' ? filters.value.currencyCode : undefined }, current.signal)
    if (current.signal.aborted || !canRead.value) {
      return
    }
    items.value = response.data.items
    total.value = response.data.total
    counts.value = response.data.statusCounts
  }
  catch (failure) {
    if (!current.signal.aborted) {
      error.value = getSalesOrderApiFailure(failure).message
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}
function selectTab(value: string | number): void {
  if (value === 'PENDING_REVIEW' || value === 'PENDING_CONFIRM' || value === 'PENDING_POSTING' || value === 'APPROVED' || value === 'REJECTED' || value === 'CANCELLED' || value === 'VOIDED') {
    status.value = value
    page.value = 1
    void load()
  }
}
function search(): void {
  page.value = 1
  void load()
}
watch(() => [canRead.value, accountStore.authEpoch], () => {
  items.value = []
  counts.value = { PENDING_REVIEW: 0, PENDING_CONFIRM: 0, PENDING_POSTING: 0, APPROVED: 0, REJECTED: 0, CANCELLED: 0, VOIDED: 0 }
  selectedId.value = null
  void load()
}, { immediate: true })
onBeforeUnmount(() => {
  controller?.abort()
  rowActionController?.abort()
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('workbench.salesReceipts')" :description="t('salesReceipt.intro')" />
    <FaPageMain v-if="!canRead">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('salesReceipt.noPermission')" class="py-12" />
    </FaPageMain>
    <FaPageMain v-else class="min-w-0">
      <QsStatusSwitchToolbar :model-value="status" :items="tabs" :aria-label="t('workbench.salesReceipts')" class="mb-4" @update:model-value="selectTab" />
      <QsGenericTable
        v-model:page="page"
        v-model:page-size="pageSize"
        v-model:search="keyword"
        v-model:filters="filters"
        row-key="id"
        table-class="min-w-[2300px]"
        :show-row-number="false"
        :columns="columns"
        :data="items"
        :loading="loading"
        :error="error || undefined"
        :total="total"
        :addable="false"
        :filter-definitions="filterDefinitions"
        :search-placeholder="t('salesReceipt.search')"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('salesReceipt.empty')"
        :action-column="{ fixed: 'right', minWidth: 200, width: 200 }"
        @search="search"
        @filter-change="search"
        @pagination-change="load"
        @retry="load"
      >
        <template #cell-collectionNo="{ row }">
          <QsCopyableText
            v-if="row.original.collectionNo"
            :label="t('salesReceipt.collectionNo')"
            :text="row.original.collectionNo"
          />
          <span v-else class="qs-type-meta">{{ t('salesReceipt.unnumbered') }}</span>
        </template>
        <template #cell-order="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="qs-type-data-emphasis break-all whitespace-normal">
              <QsCopyableText :label="t('salesReceipt.order')" :text="row.original.salesOrder.orderNo" />
            </QsTableStackedLine>
            <QsTableStackedLine tone="muted">
              {{ row.original.salesOrder.customerName }}
            </QsTableStackedLine>
            <QsTableStackedLine v-if="row.original.resubmittedFromId">
              <FaTag variant="outline" class="qs-type-status-tag">
                {{ t('salesReceipt.resubmitted') }}
              </FaTag>
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-receipt="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine weight="medium">
              {{ t(`salesReceipt.type.${row.original.paymentType}`) }}
            </QsTableStackedLine>
            <QsTableStackedLine tone="muted">
              <DateTimeDisplay :value="row.original.receivedAt" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-amount="{ row }">
          <QsTableStackedCell class="text-right justify-items-end">
            <QsTableStackedLine><AmountDisplay :value="row.original.amount" :currency="row.original.currencyCode" :currencies="currencyCatalog.currencies.value" /></QsTableStackedLine>
            <QsTableStackedLine v-if="row.original.approvedPayment?.posting" :label="t('salesReceipt.convertedAmountShort')">
              <AmountDisplay :value="row.original.approvedPayment.posting.businessAmount" currency="CNY" :currencies="currencyCatalog.currencies.value" />
            </QsTableStackedLine>
            <QsTableStackedLine v-else tone="muted">
              {{ t('salesReceipt.notPosted') }}
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-method="{ row }">
          <FaTag variant="outline" class="max-w-full whitespace-normal break-words" :class="paymentMethodClass(row.original.paymentMethod)">
            {{ row.original.paymentMethodNameSnapshot }}
          </FaTag>
        </template>
        <template #cell-voucher="{ row }">
          <ReceiptVoucher :voucher="row.original.voucher" :url="voucherUrl(row.original)" />
        </template>
        <template #cell-owner="{ row }">
          <QsPersonDisplay :display-name="row.original.accountOwner.name" size="md" :avatar-url="row.original.accountOwner.avatarUrl" />
        </template>
        <template #cell-submitted="{ row }">
          <QsTableStackedCell>
            <QsPersonDisplay :display-name="row.original.submittedBy.name" size="sm" :avatar-url="row.original.submittedBy.avatarUrl" />
            <QsTableStackedLine tone="muted">
              <DateTimeDisplay :value="row.original.submittedAt" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-reviewStatus="{ row }">
          <FaTag variant="outline" class="qs-type-status-tag" :class="statusClass(row.original)">
            {{ t(`salesReceipt.status.${row.original.status}`) }}
          </FaTag>
          <FaTag v-if="row.original.approvedPayment?.voidedAt" variant="outline" class="text-destructive qs-type-status-tag ml-1 border-destructive/30">
            {{ t('salesReceipt.voided') }}
          </FaTag>
        </template>
        <template #cell-review="{ row }">
          <QsTableStackedCell>
            <QsPersonDisplay v-if="row.original.reviewedBy" :display-name="row.original.reviewedBy.name" size="sm" :avatar-url="row.original.reviewedBy.avatarUrl" />
            <QsPersonDisplay v-else-if="row.original.cancelledBy" :display-name="row.original.cancelledBy.name" size="sm" :avatar-url="row.original.cancelledBy.avatarUrl" />
            <span v-else class="qs-type-meta">—</span>
            <QsTableStackedLine v-if="row.original.reviewedAt || row.original.cancelledAt" tone="muted">
              <DateTimeDisplay :value="row.original.reviewedAt || row.original.cancelledAt" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-notes="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine :label="t('salesReceipt.remark')" content-class="whitespace-pre-wrap break-words">
              {{ row.original.remark || '—' }}
            </QsTableStackedLine>
            <QsTableStackedLine v-if="row.original.reviewRemark" :label="t('salesReceipt.reviewRemark')" tone="muted" content-class="whitespace-pre-wrap break-words">
              {{ row.original.reviewRemark }}
            </QsTableStackedLine>
            <QsTableStackedLine v-if="row.original.cancelReason" :label="t('salesReceipt.cancelReason')" tone="muted" content-class="whitespace-pre-wrap break-words">
              {{ row.original.cancelReason }}
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #cell-voidedAt="{ row }">
          <DateTimeDisplay :value="row.original.approvedPayment?.voidedAt" />
        </template>
        <template #cell-voidReason="{ row }">
          <span class="whitespace-pre-wrap break-words">{{ row.original.approvedPayment?.voidReason || '—' }}</span>
        </template>
        <template #cell-reversal="{ row }">
          <AmountDisplay v-if="row.original.approvedPayment?.reversal" :value="row.original.approvedPayment.reversal.businessAmount" currency="CNY" :currencies="currencyCatalog.currencies.value" class="text-destructive" />
          <span v-else class="qs-type-meta">{{ t('salesReceipt.noReversal') }}</span>
        </template>
        <template #actions="{ row }">
          <FaButton variant="ghost" size="sm" class="min-h-11 sm:min-h-8" :aria-label="`${row.collectionNo || row.salesOrder.orderNo} · ${actionLabel(row)}`" @click="selectedId = row.id">
            {{ actionShortLabel(row) }}
          </FaButton>
          <FaButton
            v-if="row.status === 'PENDING_REVIEW' && canReview"
            type="button"
            variant="ghost"
            size="sm"
            class="min-h-11 whitespace-nowrap sm:min-h-8"
            :aria-label="`${row.collectionNo || row.salesOrder.orderNo} · ${t('salesReceipt.skipVoucher')}`"
            @click="requestRowAction('skip', row)"
          >
            {{ t('salesReceipt.skipVoucher') }}
          </FaButton>
          <FaButton
            v-else-if="row.status === 'PENDING_CONFIRM' && canReview"
            type="button"
            variant="ghost"
            size="sm"
            class="min-h-11 whitespace-nowrap sm:min-h-8"
            :aria-label="`${row.collectionNo || row.salesOrder.orderNo} · ${t('salesReceipt.reopenVoucher')}`"
            @click="requestRowAction('reopen', row)"
          >
            {{ t('salesReceipt.reopenVoucher') }}
          </FaButton>
        </template>
        <template #mobile-row="{ row }">
          <article class="min-w-0 space-y-4">
            <div class="flex flex-wrap gap-2 items-center justify-between">
              <span v-if="row.collectionNo" class="qs-type-data-emphasis break-all">
                <QsCopyableText :label="t('salesReceipt.collectionNo')" :text="row.collectionNo" />
              </span>
              <span v-else class="qs-type-data-emphasis break-all">{{ t('salesReceipt.unnumbered') }}</span>
              <FaTag variant="outline" class="qs-type-status-tag" :class="statusClass(row)">
                {{ t(`salesReceipt.status.${row.status}`) }}
              </FaTag>
              <FaTag v-if="row.approvedPayment?.voidedAt" variant="outline" class="text-destructive qs-type-status-tag">
                {{ t('salesReceipt.voided') }}
              </FaTag>
            </div>
            <p class="qs-type-body m-0">
              <span class="qs-type-data-emphasis">
                <QsCopyableText :label="t('salesReceipt.order')" :text="row.salesOrder.orderNo" />
              </span>
              <span> · {{ row.salesOrder.customerName }}</span>
            </p>
            <div class="p-3 rounded-lg bg-muted/30 flex flex-wrap gap-2 items-center justify-between">
              <span>{{ t(`salesReceipt.type.${row.paymentType}`) }}</span>
              <AmountDisplay :value="row.amount" :currency="row.currencyCode" :currencies="currencyCatalog.currencies.value" />
            </div>
            <dl class="m-0 gap-3 grid grid-cols-1">
              <div>
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.owner') }}
                </dt><dd class="m-0 mt-1">
                  <QsPersonDisplay :display-name="row.accountOwner.name" size="md" :avatar-url="row.accountOwner.avatarUrl" />
                </dd>
              </div>
              <div>
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.receivedAt') }}
                </dt><dd class="m-0">
                  <DateTimeDisplay :value="row.receivedAt" />
                </dd>
              </div>
              <div>
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.method') }}
                </dt><dd class="m-0">
                  <FaTag variant="outline" class="max-w-full whitespace-normal break-words" :class="paymentMethodClass(row.paymentMethod)">
                    {{ row.paymentMethodNameSnapshot }}
                  </FaTag>
                </dd>
              </div>
              <div>
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.submittedAt') }}
                </dt><dd class="m-0 flex flex-col gap-1 items-start">
                  <QsPersonDisplay :display-name="row.submittedBy.name" size="sm" :avatar-url="row.submittedBy.avatarUrl" />
                  <span class="text-muted-foreground block"><DateTimeDisplay :value="row.submittedAt" /></span>
                </dd>
              </div>
              <div v-if="row.reviewedAt">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.reviewedAt') }}
                </dt><dd class="m-0 flex flex-col gap-1 items-start">
                  <QsPersonDisplay v-if="row.reviewedBy" :display-name="row.reviewedBy.name" size="sm" :avatar-url="row.reviewedBy.avatarUrl" />
                  <span v-else class="qs-type-meta">—</span>
                  <span class="text-muted-foreground block"><DateTimeDisplay :value="row.reviewedAt" /></span>
                </dd>
              </div>
              <div v-if="row.approvedPayment?.posting">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.totalCny') }}
                </dt><dd class="m-0">
                  <AmountDisplay :value="row.approvedPayment.posting.businessAmount" currency="CNY" :currencies="currencyCatalog.currencies.value" />
                </dd>
              </div>
              <div v-if="row.remark">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.remark') }}
                </dt><dd class="m-0 whitespace-pre-wrap break-words">
                  {{ row.remark }}
                </dd>
              </div>
              <div v-if="row.reviewRemark">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.reviewRemark') }}
                </dt><dd class="m-0 whitespace-pre-wrap break-words">
                  {{ row.reviewRemark }}
                </dd>
              </div>
              <div v-if="row.cancelledAt">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.cancelledAt') }}
                </dt><dd class="m-0 flex flex-col gap-1 items-start">
                  <QsPersonDisplay v-if="row.cancelledBy" :display-name="row.cancelledBy.name" size="sm" :avatar-url="row.cancelledBy.avatarUrl" />
                  <span class="text-muted-foreground block"><DateTimeDisplay :value="row.cancelledAt" /></span>
                </dd>
              </div>
              <div v-if="row.cancelReason">
                <dt class="qs-type-meta">
                  {{ t('salesReceipt.cancelReason') }}
                </dt><dd class="m-0 whitespace-pre-wrap break-words">
                  {{ row.cancelReason }}
                </dd>
              </div>
              <template v-if="row.approvedPayment?.voidedAt">
                <div>
                  <dt class="qs-type-meta">
                    {{ t('salesReceipt.voidedAt') }}
                  </dt>
                  <dd class="m-0">
                    <DateTimeDisplay :value="row.approvedPayment.voidedAt" />
                  </dd>
                </div>
                <div>
                  <dt class="qs-type-meta">
                    {{ t('salesReceipt.voidReason') }}
                  </dt>
                  <dd class="m-0 whitespace-pre-wrap break-words">
                    {{ row.approvedPayment.voidReason || '—' }}
                  </dd>
                </div>
                <div>
                  <dt class="qs-type-meta">
                    {{ t('salesReceipt.totalReversalCny') }}
                  </dt>
                  <dd class="m-0">
                    <AmountDisplay v-if="row.approvedPayment.reversal" :value="row.approvedPayment.reversal.businessAmount" currency="CNY" :currencies="currencyCatalog.currencies.value" class="text-destructive" />
                    <span v-else class="qs-type-meta">{{ t('salesReceipt.noReversal') }}</span>
                  </dd>
                </div>
              </template>
            </dl>
            <div class="flex flex-wrap gap-2 items-center">
              <FaTag v-if="row.resubmittedFromId" variant="outline">
                {{ t('salesReceipt.resubmitted') }}
              </FaTag>
              <ReceiptVoucher :voucher="row.voucher" :url="voucherUrl(row)" />
            </div>
          </article>
        </template>
      </QsGenericTable>
    </FaPageMain>
    <ReceiptDetail :request-id="selectedId" @close="selectedId = null" @changed="search" />
    <QsGenericModal
      :model-value="rowAction !== null"
      :title="rowActionTitle"
      :description="rowActionDescription"
      size="sm"
      :submitting="rowActionBusy"
      @update:model-value="setRowActionVisible"
    >
      <div class="space-y-4">
        <p v-if="rowActionTarget" class="qs-type-body m-0">
          <span class="qs-type-data-emphasis break-all">{{ rowActionTarget.collectionNo || t('salesReceipt.unnumbered') }}</span>
          <span> · {{ rowActionTarget.salesOrder.orderNo }} · {{ rowActionTarget.salesOrder.customerName }}</span>
        </p>
        <FaAlert
          :variant="rowAction === 'reopen' ? 'default' : 'destructive'"
          :class="rowAction === 'reopen' ? 'text-amber-800 border-amber-500/30 bg-amber-500/5' : undefined"
          :title="rowActionWarning"
        />
        <FaAlert v-if="rowActionError" variant="destructive" :title="rowActionError" role="alert" />
      </div>
      <template #footer>
        <FaButton type="button" variant="outline" :disabled="rowActionBusy" @click="setRowActionVisible(false)">
          {{ t('salesReceipt.cancel') }}
        </FaButton>
        <FaButton type="button" :loading="rowActionBusy" :disabled="rowActionBusy" @click="submitRowAction">
          {{ rowActionConfirmLabel }}
        </FaButton>
      </template>
    </QsGenericModal>
  </div>
</template>
