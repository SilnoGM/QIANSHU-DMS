<script setup lang="ts">
import type { SlhReconciliationIssueListItemDto } from '@/api/generated/types.gen'
import type { SlhReconciliationIssueListQuery } from '@/api/modules/slh-reconciliation-batches'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsSearchInput from '@/components/business/QsSearchInput/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { withStatusSwitchCounts } from '@/components/business/QsStatusSwitchToolbar/logic'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'
import { containerFailure } from '../containers/use-container-resource'

/**
 * 海运对账挂起单：只读列表，按状态与归因筛选。
 * 挂起由对账详情页产生；本页用于跨批次跟踪，已解决的记录保留用于追溯。
 */
defineOptions({ name: 'QsFinanceBillReconciliationSlhReconciliationIssues' })

type IssueStatusFilter = 'ALL' | 'OPEN' | 'RESOLVED' | 'CANCELLED'
type IssueKindFilter = 'ALL' | 'LOADING_ITEM' | 'SALES_AMOUNT' | 'MATCHING' | 'EXPLAINED' | 'OTHER'

const { t } = useI18n()
const { auth } = useAppAuth()
const canRead = computed(() => auth('slh-bills:reconcile'))
const status = ref<IssueStatusFilter>('OPEN')
const kind = ref<IssueKindFilter>('ALL')
const keyword = ref('')
const page = ref(1)
const pageSize = ref(20)
const items = shallowRef<SlhReconciliationIssueListItemDto[]>([])
const total = ref(0)
/** 状态计数：与关键词、归因同口径，忽略状态筛选。 */
const counts = shallowRef<Partial<Record<'OPEN' | 'RESOLVED' | 'CANCELLED', number>>>({})
const loading = ref(false)
const error = ref('')
let controller: AbortController | null = null

const statusItems = computed(() => withStatusSwitchCounts(
  [
    { value: 'OPEN', label: t('slhReconciliation.issues.status.OPEN') },
    { value: 'RESOLVED', label: t('slhReconciliation.issues.status.RESOLVED') },
    { value: 'CANCELLED', label: t('slhReconciliation.issues.status.CANCELLED') },
    { value: 'ALL', label: t('slhReconciliation.issues.status.ALL') },
  ],
  [
    { value: 'OPEN', count: counts.value.OPEN ?? 0 },
    { value: 'RESOLVED', count: counts.value.RESOLVED ?? 0 },
    { value: 'CANCELLED', count: counts.value.CANCELLED ?? 0 },
    {
      value: 'ALL',
      count: (counts.value.OPEN ?? 0) + (counts.value.RESOLVED ?? 0) + (counts.value.CANCELLED ?? 0),
    },
  ],
  // 选中档用列表 total 校准，避免两次请求之间数字与行数打架。
  { selectedCount: loading.value ? undefined : total.value, selectedValue: status.value },
))
const kindOptions = computed(() => ([
  { value: 'ALL', label: t('slhReconciliation.issues.kind.ALL') },
  { value: 'LOADING_ITEM', label: t('slhReconciliation.issues.kind.LOADING_ITEM') },
  { value: 'SALES_AMOUNT', label: t('slhReconciliation.issues.kind.SALES_AMOUNT') },
  { value: 'MATCHING', label: t('slhReconciliation.issues.kind.MATCHING') },
  { value: 'EXPLAINED', label: t('slhReconciliation.issues.kind.EXPLAINED') },
  { value: 'OTHER', label: t('slhReconciliation.issues.kind.OTHER') },
]))
const columns = computed<QsGenericTableColumn<SlhReconciliationIssueListItemDto>[]>(() => [
  { id: 'createdAt', title: t('slhReconciliation.issues.column.createdAt'), accessorKey: 'createdAt', width: 190, minWidth: 190, fixed: 'left' },
  { id: 'batchNo', title: t('slhReconciliation.column.batchNo'), accessorKey: 'batchNo', width: 160, minWidth: 160, copyable: true, copyMode: 'text' },
  { id: 'slhBillNo', title: t('slhBill.column.slhBillNo'), accessorKey: 'slhBillNo', width: 215, minWidth: 215 },
  { id: 'lineNumber', title: t('slhReconciliation.issues.column.lineNumber'), accessorKey: 'lineNumber', width: 90, minWidth: 90, align: 'right' },
  { id: 'salesOrderNo', title: t('slhReconciliation.issues.column.salesOrderNo'), accessorFn: item => item.salesOrderNo ?? t('slhBill.valueMissing'), minWidth: 170 },
  { id: 'kind', title: t('slhReconciliation.issues.column.kind'), accessorKey: 'kind', minWidth: 130 },
  { id: 'status', title: t('slhReconciliation.issues.column.status'), accessorKey: 'status', minWidth: 120 },
  { id: 'description', title: t('slhReconciliation.issues.column.description'), accessorKey: 'description', minWidth: 260 },
  { id: 'createdBy', title: t('slhReconciliation.issues.column.createdBy'), accessorFn: item => item.createdByDisplayName, minWidth: 130 },
  { id: 'resolvedBy', title: t('slhReconciliation.issues.column.resolvedBy'), accessorFn: item => item.resolvedByDisplayName ?? t('slhBill.valueMissing'), minWidth: 130 },
  { id: 'resolvedAt', title: t('slhReconciliation.issues.column.resolvedAt'), accessorFn: item => item.resolvedAt ?? '', minWidth: 190 },
])

async function load(): Promise<void> {
  controller?.abort()
  if (!canRead.value) {
    items.value = []
    total.value = 0
    counts.value = {}
    return
  }
  const current = new AbortController()
  controller = current
  loading.value = true
  error.value = ''
  try {
    const trimmedKeyword = keyword.value.trim()
    const query: SlhReconciliationIssueListQuery = {
      page: page.value,
      pageSize: pageSize.value,
      ...(status.value === 'ALL' ? {} : { status: status.value }),
      ...(kind.value === 'ALL' ? {} : { kind: kind.value }),
      ...(trimmedKeyword === '' ? {} : { keyword: trimmedKeyword }),
    }
    const response = await slhReconciliationBatchesApi.issues(query, current.signal)
    if (current.signal.aborted || !canRead.value) {
      return
    }
    items.value = response.data.items
    total.value = response.data.total
    counts.value = Object.fromEntries(
      response.data.statusCounts.map(entry => [entry.status, entry.count]),
    )
  }
  catch (failure) {
    if (!current.signal.aborted) {
      items.value = []
      total.value = 0
      counts.value = {}
      error.value = containerFailure(failure).message
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}

function refresh(): void {
  void load()
}

function search(): void {
  page.value = 1
  refresh()
}

function selectStatus(value: string): void {
  status.value = (['OPEN', 'RESOLVED', 'CANCELLED', 'ALL'].includes(value) ? value : 'OPEN') as IssueStatusFilter
  page.value = 1
  refresh()
}

function selectKind(value: unknown): void {
  const next = typeof value === 'string' ? value : 'ALL'
  kind.value = (['LOADING_ITEM', 'SALES_AMOUNT', 'MATCHING', 'EXPLAINED', 'OTHER', 'ALL'].includes(next) ? next : 'ALL') as IssueKindFilter
  page.value = 1
  refresh()
}

function statusTone(value: SlhReconciliationIssueListItemDto['status']): QsStatusTagTone {
  if (value === 'OPEN') {
    return 'warning'
  }
  return value === 'RESOLVED' ? 'success' : 'neutral'
}

watch(canRead, () => {
  void load()
}, { immediate: true })
onBeforeUnmount(() => {
  controller?.abort()
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader
      :title="t('workbench.slhReconciliationIssues')"
      :description="t('slhReconciliation.issues.intro')"
    />
    <FaPageMain v-if="!canRead">
      <FaEmpty icon="i-lucide:shield-alert" :title="t('slhBill.noPermission')" class="py-12" />
    </FaPageMain>
    <FaPageMain v-else class="min-w-0">
      <div class="mb-4">
        <QsStatusSwitchToolbar
          :model-value="status"
          :items="statusItems"
          :aria-label="t('slhReconciliation.issues.statusFilterLabel')"
          stretch
          @update:model-value="selectStatus"
        />
      </div>
      <QsGenericTable
        v-model:page="page"
        v-model:page-size="pageSize"
        row-key="id"
        table-class="w-max min-w-full"
        :columns="columns"
        :data="items"
        :loading="loading"
        :error="error || undefined"
        :total="total"
        :addable="false"
        :searchable="false"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('slhReconciliation.issues.empty')"
        :empty-description="t('slhReconciliation.issues.emptyDescription')"
        @pagination-change="load"
        @retry="refresh"
      >
        <template #query-leading>
          <div class="flex flex-col gap-2 sm:flex-row sm:items-center">
            <QsSearchInput
              v-model="keyword"
              class="w-full sm:w-64"
              :placeholder="t('slhReconciliation.issues.searchPlaceholder')"
              @search="search"
            />
            <FaSelect
              :model-value="kind"
              :options="kindOptions"
              :aria-label="t('slhReconciliation.issues.kindFilter')"
              class="w-44"
              @update:model-value="selectKind"
            />
          </div>
        </template>
        <template #cell-createdAt="{ row }">
          <span class="qs-type-data whitespace-nowrap">
            <DateTimeDisplay :value="row.original.createdAt" />
          </span>
        </template>
        <template #cell-lineNumber="{ row }">
          <span class="qs-type-data tabular-nums">{{ t('slhBill.line.lineNumberValue', { line: row.original.lineNumber }) }}</span>
        </template>
        <template #cell-kind="{ row }">
          <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass('info')">
            {{ t(`slhReconciliation.issues.kind.${row.original.kind}`) }}
          </FaTag>
        </template>
        <template #cell-status="{ row }">
          <FaTag variant="outline" class="qs-type-status-tag" :class="resolveStatusTagToneClass(statusTone(row.original.status))">
            {{ t(`slhReconciliation.issues.status.${row.original.status}`) }}
          </FaTag>
        </template>
        <template #cell-description="{ row }">
          <span class="qs-type-data max-w-80 block whitespace-normal [overflow-wrap:anywhere]">
            {{ row.original.description }}
          </span>
        </template>
        <template #cell-resolvedAt="{ row }">
          <span class="qs-type-data whitespace-nowrap">
            <DateTimeDisplay v-if="row.original.resolvedAt" :value="row.original.resolvedAt" />
            <span v-else class="text-muted-foreground">{{ t('slhBill.valueMissing') }}</span>
          </span>
        </template>
      </QsGenericTable>
    </FaPageMain>
  </div>
</template>
