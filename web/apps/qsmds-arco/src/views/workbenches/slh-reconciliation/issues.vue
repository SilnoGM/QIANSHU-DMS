<script setup lang="ts">
import type { SlhReconciliationIssueListItemDto } from '@/api/generated/types.gen'
import type { SlhReconciliationIssueListQuery } from '@/api/modules/slh-reconciliation-batches'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import type { QsStatusTagTone } from '@/utils/status-tag-tone'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsTableStackedCell from '@/components/business/QsGenericTable/QsTableStackedCell.vue'
import QsTableStackedLine from '@/components/business/QsGenericTable/QsTableStackedLine.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsSearchInput from '@/components/business/QsSearchInput/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { withStatusSwitchCounts } from '@/components/business/QsStatusSwitchToolbar/logic'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'
import { containerFailure } from '../containers/use-container-resource'
import IssueDetailDrawer from './issue-detail-drawer.vue'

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
const detailOpen = ref(false)
const detailIssue = shallowRef<SlhReconciliationIssueListItemDto | null>(null)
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
  // 批次编号是最左身份列并固定；差异归属不再固定，右侧只保留操作列。
  { id: 'batchNo', title: t('slhReconciliation.column.batchNo'), accessorKey: 'batchNo', width: 170, minWidth: 170, fixed: 'left', copyable: true, copyMode: 'text' },
  { id: 'containerBatch', title: t('slhReconciliation.issues.column.containerBatch'), accessorFn: item => item.containerBatchName ?? t('slhBill.valueMissing'), width: 210, minWidth: 210 },
  { id: 'bill', title: t('slhReconciliation.issues.column.bill'), accessorFn: item => `${item.slhBillNo} ${item.billName}`, width: 300, minWidth: 300 },
  { id: 'salesOrderNo', title: t('slhReconciliation.issues.column.salesOrderNo'), accessorFn: item => item.salesOrderNo ?? t('slhBill.valueMissing'), minWidth: 170 },
  { id: 'status', title: t('slhReconciliation.issues.column.status'), accessorKey: 'status', minWidth: 110 },
  { id: 'description', title: t('slhReconciliation.issues.column.description'), accessorKey: 'description', minWidth: 260 },
  // 人员与时间合并成两行：第一行人员、第二行时间，扫读时按人归组。
  { id: 'createdBy', title: t('slhReconciliation.issues.column.createdBy'), accessorFn: item => item.createdByDisplayName, width: 200, minWidth: 200 },
  { id: 'resolvedBy', title: t('slhReconciliation.issues.column.resolvedBy'), accessorFn: item => item.resolvedByDisplayName ?? t('slhBill.valueMissing'), width: 200, minWidth: 200 },
  { id: 'kind', title: t('slhReconciliation.issues.column.kind'), accessorKey: 'kind', width: 140, minWidth: 140 },
])

function openDetail(row: SlhReconciliationIssueListItemDto): void {
  detailIssue.value = row
  detailOpen.value = true
}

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
        :action-column="{ width: 96, minWidth: 96, fixed: 'right', title: t('slhReconciliation.issues.column.actions') }"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('slhReconciliation.issues.empty')"
        :empty-description="t('slhReconciliation.issues.emptyDescription')"
        @pagination-change="load"
        @retry="refresh"
      >
        <template #query-leading>
          <div class="flex flex-col gap-2 sm:flex-row sm:items-center">
            <FaSelect
              :model-value="kind"
              :options="kindOptions"
              :aria-label="t('slhReconciliation.issues.kindFilter')"
              class="shrink-0 w-44"
              @update:model-value="selectKind"
            />
            <QsSearchInput
              v-model="keyword"
              class="w-full sm:w-96"
              :placeholder="t('slhReconciliation.issues.searchPlaceholder')"
              @search="search"
            />
          </div>
        </template>
        <!-- 所属柜次：第一行柜次名称、第二行装柜唛头。 -->
        <template #cell-containerBatch="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="block truncate qs-type-data-emphasis">
              {{ row.original.containerBatchName ?? t('slhBill.valueMissing') }}
            </QsTableStackedLine>
            <QsTableStackedLine content-class="block truncate qs-type-meta text-muted-foreground">
              {{ row.original.shippingMarkText ?? t('slhBill.valueMissing') }}
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <!-- 所属账单：第一行账单编号、第二行账单名称 · 账单行号。 -->
        <template #cell-bill="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine content-class="block truncate qs-type-data-emphasis">
              {{ row.original.slhBillNo }}
            </QsTableStackedLine>
            <QsTableStackedLine content-class="block truncate qs-type-meta text-muted-foreground">
              {{ row.original.billName }} · {{ t('slhBill.line.lineNumberValue', { line: row.original.lineNumber }) }}
            </QsTableStackedLine>
          </QsTableStackedCell>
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
        <!-- 挂起人：第一行人员、第二行挂起时间。 -->
        <template #cell-createdBy="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine>
              <QsPersonDisplay
                :display-name="row.original.createdByDisplayName"
                :avatar-url="row.original.createdByAvatarUrl"
                size="md"
              />
            </QsTableStackedLine>
            <QsTableStackedLine content-class="qs-type-meta text-muted-foreground">
              <DateTimeDisplay :value="row.original.createdAt" />
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <!-- 解决人：第一行人员、第二行解决时间；未解决时两行都显示占位符。 -->
        <template #cell-resolvedBy="{ row }">
          <QsTableStackedCell>
            <QsTableStackedLine>
              <QsPersonDisplay
                v-if="row.original.resolvedByDisplayName"
                :display-name="row.original.resolvedByDisplayName"
                :avatar-url="row.original.resolvedByAvatarUrl"
                size="md"
              />
              <span v-else class="text-muted-foreground">{{ t('slhBill.valueMissing') }}</span>
            </QsTableStackedLine>
            <QsTableStackedLine content-class="qs-type-meta text-muted-foreground">
              <DateTimeDisplay v-if="row.original.resolvedAt" :value="row.original.resolvedAt" />
              <span v-else>{{ t('slhBill.valueMissing') }}</span>
            </QsTableStackedLine>
          </QsTableStackedCell>
        </template>
        <template #actions="{ row }">
          <FaButton
            variant="link"
            size="sm"
            class="px-0 min-h-11 sm:min-h-8"
            :aria-label="`${row.batchNo}：${t('slhReconciliation.issues.actionDetail')}`"
            @click="openDetail(row)"
          >
            {{ t('slhReconciliation.issues.actionDetail') }}
          </FaButton>
        </template>
      </QsGenericTable>
    </FaPageMain>
    <IssueDetailDrawer v-model="detailOpen" :issue="detailIssue" />
  </div>
</template>
