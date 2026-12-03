<script setup lang="ts">
import type { CalendarDateRangeValue } from '@fantastic-admin/components'
import type { ShipmentListQuery } from './logic'
import type { PurchaseShipmentDetailDto, PurchaseShipmentListItemDto, PurchaseShipmentStorageDto } from '@/api/generated/types.gen'
import type { ActionMenuItem } from '@/components/business/QsGenericTable/action-column-width'
import type { QsGenericTableColumn, QsGenericTableFilterDefinition, QsGenericTableFilterValues } from '@/components/business/QsGenericTable/logic'
import { parseDate } from '@internationalized/date'
import { getApiClientFailureMessage } from '@/api/errors'
import purchaseShipmentsApi from '@/api/modules/purchase-shipments'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsDateRangeFilter from '@/components/business/QsDateRangeFilter/index.vue'
import { resolveActionColumnWidth } from '@/components/business/QsGenericTable/action-column-width'
import CopyCellButton from '@/components/business/QsGenericTable/CopyCellButton.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsCopyableText from '@/components/business/QsGenericTable/QsCopyableText.vue'
import QsTableStackedCell from '@/components/business/QsGenericTable/QsTableStackedCell.vue'
import QsTableStackedLine from '@/components/business/QsGenericTable/QsTableStackedLine.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsPurchaseOrderDrawer from '@/components/business/QsPurchaseOrderDrawer/index.vue'
import QsSalesOrderDrawer from '@/components/business/QsSalesOrderDrawer/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { useDictionaryCatalog } from '@/dictionary-catalog/use-dictionary-catalog'
import PurchaseWarehouseReceiptAction from '@/views/operations/purchase-orders/purchase-warehouse-receipt-action.vue'
import { buildWarehouseFilterOptions, warehouseFilterFromQuery, warehouseFilterToQuery } from '../../operations/warehouse-arrivals/logic'
import { useWarehouseArrivalData } from '../../operations/warehouse-arrivals/use-warehouse-arrival-data'
import SeaExpressDispatchModal from '../sea-express/dispatch-modal.vue'
import { isSeaExpressWarehouse } from '../sea-express/logic'
import { buildShipmentRouteQuery, canMoveShipmentWarehouse, canOpenStorage, formatDestinationWarehouse, formatShipmentNumber, parseShipmentQuery, SHIPMENT_VIEWS, shipmentRowAction, shipmentStatusClass, storageStatusClass, storageStatusLabel } from './logic'
import ShipmentDeliverModal from './shipment-deliver-modal.vue'
import ShipmentDetailDrawer from './shipment-detail-drawer.vue'
import { getShipmentSourceEmptyKey } from './shipment-detail.logic'
import ShipmentLoadGroupModal from './shipment-load-group-modal.vue'
import ShipmentProducts from './shipment-products.vue'
import ShipmentStorageReleaseModal from './shipment-storage-release-modal.vue'
import ShipmentWarehouseMoveModal from './shipment-warehouse-move-modal.vue'
import { useSalesOrderDetail } from './use-sales-order-detail'

defineOptions({ name: 'QsPurchaseTransportShipments' })
const route = useRoute()
const router = useRouter()
const { t } = useI18n()
const toast = useQsToast()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()
const supplierCatalog = useDictionaryCatalog('service_provider.supplier')
const warehouseCatalog = useDictionaryCatalog('mainland.warehouse')
const warehouseActionRef = useTemplateRef<InstanceType<typeof PurchaseWarehouseReceiptAction>>('warehouseActionRef')
const canReceive = computed(() => auth('purchase-orders:update'))
const canDispatchSeaExpress = computed(() => auth('sea-express:dispatch'))
const canMoveWarehouse = computed(() => auth('purchase-orders:warehouse-move'))
const canRead = computed(() => auth('purchase-orders:read'))
const canReadSalesDetail = computed(() => auth('sales-orders:read'))
const instancePath = route.fullPath
const activated = ref(false)
// Shell 按 fullPath 缓存页面。旧实例离开时立即停止读取，返回时再校验当前身份。
const enabled = computed(() => activated.value && canRead.value && route.name === 'qsPurchaseTransportShipments' && route.fullPath === instancePath)
const query = computed(() => parseShipmentQuery(route.query))
const activeView = computed(() => query.value.view ?? 'AWAITING_SHIPMENT')
const showWarehouseFilter = computed(() => activeView.value === 'WAREHOUSE_RECEIVED')
const activeWarehouse = computed(() => warehouseFilterFromQuery(query.value))
const warehouseOptions = computed(() => buildWarehouseFilterOptions(warehouseCatalog.catalog.value, query.value.destinationWarehouseValue, t))
const keyword = ref(query.value.keyword ?? '')
const filters = ref<QsGenericTableFilterValues>({
  supplierValue: query.value.supplierValue,
  supplierSource: query.value.supplierSource,
  createdByUserId: query.value.createdByUserId,
  purchaseType: query.value.purchaseType,
})
const dateRange = shallowRef<CalendarDateRangeValue>({
  start: query.value.orderDateFrom ? parseDate(query.value.orderDateFrom) : undefined,
  end: query.value.orderDateTo ? parseDate(query.value.orderDateTo) : undefined,
})
const page = ref(query.value.page ?? 1)
const pageSize = ref(query.value.pageSize ?? 20)

const {
  rows,
  total,
  loading,
  error,
  counts,
  countsError,
  warehouseCounts,
  warehouseCountsError,
  buyerOptions,
  detail,
  orderDetail,
  detailKind,
  detailLoading,
  detailError,
  refresh,
  loadCounts,
  loadDetail,
  openShipment,
  openOrder,
} = useWarehouseArrivalData(enabled, computed(() => account.authEpoch), query, value => navigate({ ...query.value, page: value }, true))
const deliverTarget = shallowRef<PurchaseShipmentListItemDto | null>(null)
const deliverVisible = computed({
  get: () => deliverTarget.value !== null,
  set: (value) => {
    if (!value) {
      deliverTarget.value = null
    }
  },
})
const warehouseMoveTarget = shallowRef<PurchaseShipmentListItemDto | null>(null)
const warehouseMoveVisible = computed({
  get: () => warehouseMoveTarget.value !== null,
  set: (value) => {
    if (!value) {
      warehouseMoveTarget.value = null
    }
  },
})
const seaExpressTarget = shallowRef<PurchaseShipmentListItemDto | null>(null)
const seaExpressVisible = computed({
  get: () => seaExpressTarget.value !== null,
  set: (value) => {
    if (!value) {
      seaExpressTarget.value = null
    }
  },
})
const salesOrderId = shallowRef<string | null>(null)
const salesOrderVisible = computed({
  get: () => salesOrderId.value !== null,
  set: (value) => {
    if (!value) {
      salesOrderId.value = null
    }
  },
})
const { detail: salesOrderDetail, loading: salesOrderLoading, error: salesOrderError, load: reloadSalesOrder } = useSalesOrderDetail(
  computed(() => enabled.value && canReadSalesDetail.value),
  salesOrderId,
)
function openSalesDetail(row: PurchaseShipmentListItemDto): void {
  if (canReadSalesDetail.value && row.salesSource !== null) {
    salesOrderId.value = row.salesSource.id
  }
}
const loadGroupTarget = shallowRef<PurchaseShipmentListItemDto | null>(null)
const loadGroupVisible = computed({
  get: () => loadGroupTarget.value !== null,
  set: (value) => {
    if (!value) {
      loadGroupTarget.value = null
    }
  },
})
const releaseGroupTarget = shallowRef<PurchaseShipmentListItemDto | null>(null)
const releaseGroupReason = ref('')
const releaseGroupSubmitting = ref(false)
const releaseGroupVisible = computed({
  get: () => releaseGroupTarget.value !== null,
  set: (value) => {
    if (!value) {
      releaseGroupTarget.value = null
    }
  },
})
const canReleaseStorage = computed(() => auth('shipment-storage:release'))
const storageReleaseVisible = ref(false)
const storageReleaseShipment = shallowRef<PurchaseShipmentDetailDto | null>(null)

function openStorageRelease(shipment: PurchaseShipmentDetailDto): void {
  storageReleaseShipment.value = shipment
  storageReleaseVisible.value = true
}

function storageReleased(): void {
  storageReleaseVisible.value = false
  refresh()
}
function navigate(next: ShipmentListQuery, replace = false): void {
  if (!enabled.value) {
    return
  }
  const location = { query: buildShipmentRouteQuery(next) }
  if (router.resolve(location).fullPath === route.fullPath) {
    refresh()
    return
  }
  if (replace) {
    void router.replace(location)
  }
  else {
    void router.push(location)
  }
}

const tabs = computed(() => SHIPMENT_VIEWS.map(value => ({
  value,
  label: t(`purchaseShipments.${value}`),
  count: countsError.value || counts.value.length === 0 ? undefined : counts.value.find(item => item.value === value)?.count ?? 0,
})))
const warehouseTabs = computed(() => warehouseOptions.value.map((item) => {
  const { destinationWarehouseValue } = warehouseFilterToQuery(item.value)
  const statusCounts = destinationWarehouseValue === undefined
    ? countsError.value || counts.value.length === 0 ? undefined : counts.value
    : warehouseCounts.value.find(warehouse => warehouse.value === destinationWarehouseValue)?.items
  // 请求失败或未完成时保持未知，不能以零冒充当前仓库数量。
  return { ...item, count: statusCounts === undefined ? undefined : statusCounts.find(status => status.value === 'WAREHOUSE_RECEIVED')?.count ?? 0 }
}))
const filterDefinitions = computed<QsGenericTableFilterDefinition[]>(() => [
  { key: 'supplierValue', label: t('purchaseShipments.supplier'), options: (supplierCatalog.catalog.value?.items ?? []).map(item => ({ value: item.value, label: item.effectiveEnabled ? item.label : `${item.label}（${t('purchaseShipments.disabled')}）` })) },
  { key: 'supplierSource', label: t('purchaseShipments.supplierSource'), options: [{ value: 'DICTIONARY', label: t('purchaseShipments.dictionarySupplier') }, { value: 'CUSTOM_TEXT', label: t('purchaseShipments.customSupplier') }] },
  { key: 'createdByUserId', label: t('purchaseShipments.buyer'), options: buyerOptions.value.map(user => ({ value: user.id, label: user.displayName })) },
  { key: 'purchaseType', label: t('purchaseShipments.purchaseType'), options: ['SALES_LINKED', 'STOCK'].map(value => ({ value, label: t(`purchaseShipments.${value}`) })) },
])
// 操作列直显业务动作（最多「发海快 + 合并装柜」），详情统一收进更多菜单。
const actionColumnWidth = resolveActionColumnWidth([
  { kind: 'text', chars: 4 },
  { kind: 'text', chars: 3 },
  { kind: 'text', chars: 2 },
  { kind: 'icon' },
])
const columns = computed<QsGenericTableColumn<PurchaseShipmentListItemDto>[]>(() => [
  { id: 'shipmentNo', title: t('purchaseShipments.shipmentNo'), accessorKey: 'shipmentNo', fixed: 'left', minWidth: 177 },
  { id: 'part', title: t('purchaseShipments.part'), accessorFn: row => `${row.purchaseOrder.orderNo} / ${formatShipmentNumber(row.partNumber)}`, minWidth: 260 },
  { id: 'mark', title: t('purchaseShipments.mark'), accessorKey: 'shippingMarkText', minWidth: 300 },
  { id: 'baseMark', title: t('purchaseShipments.baseMark'), accessorFn: row => row.purchaseOrder.shippingMarkText, minWidth: 245 },
  { id: 'status', title: t('purchaseShipments.status'), accessorFn: row => t(`purchaseShipments.${row.viewStatus}`), minWidth: 120 },
  { id: 'storageStatus', title: t('purchaseShipments.storageStatus'), accessorFn: row => row.storage === null ? '—' : storageStatusLabel(row.storage.status), minWidth: 110 },
  { id: 'supplier', title: t('purchaseShipments.supplier'), accessorFn: row => row.supplier.label, minWidth: 160 },
  { id: 'source', title: t('purchaseShipments.source'), accessorFn: row => row.salesSource?.orderNo ?? t(getShipmentSourceEmptyKey(row.purchaseOrder.purchaseType)), minWidth: 250 },
  { id: 'products', title: t('purchaseShipments.products'), accessorFn: row => row.lineSummary.previews.map(item => item.productName).join('、'), minWidth: 200 },
  { id: 'buyer', title: t('purchaseShipments.buyer'), accessorFn: row => row.purchaseOrder.createdBy.displayName, minWidth: 160 },
  { id: 'shipped', title: t('purchaseShipments.shipped'), accessorKey: 'shippedAt', minWidth: 200 },
  { id: 'destinationWarehouse', title: t('purchaseShipments.destinationWarehouse'), accessorFn: row => formatDestinationWarehouse(row, t), minWidth: 180 },
  { id: 'received', title: t('purchaseWarehouseReceipt.receivedAt'), accessorKey: 'warehouseReceivedAt', minWidth: 200 },
  { id: 'delivered', title: t('purchaseShipments.deliveredAt'), accessorKey: 'deliveredAt', minWidth: 200, defaultVisible: false },
  { id: 'loaded', title: t('purchaseShipments.loadedAt'), accessorKey: 'loadedAt', minWidth: 200, defaultVisible: false },
  { id: 'createdAt', title: t('purchaseShipments.createdAt'), accessorKey: 'createdAt', minWidth: 195, defaultVisible: false },
  { id: 'recordedAt', title: t('purchaseShipments.recordedAt'), accessorKey: 'shipmentRecordedAt', minWidth: 195, defaultVisible: false },
  { id: 'remark', title: t('purchaseShipments.remark'), accessorKey: 'shipmentRemark', minWidth: 220, defaultVisible: false },
])

function warehouseUpdated(): void {
  refresh()
  void loadDetail()
}

function openStorageRecord(storage: PurchaseShipmentStorageDto): void {
  if (!canOpenStorage(storage.status)) {
    return
  }
  void router.push({
    name: 'qsPurchaseTransportStorage',
    query: { storageId: storage.id, status: storage.status },
  })
}

function canSeaExpressShipment(row: PurchaseShipmentListItemDto): boolean {
  return canDispatchSeaExpress.value && showWarehouseFilter.value && row.viewStatus === 'WAREHOUSE_RECEIVED' && isSeaExpressWarehouse(row.destinationWarehouseValue)
}

function shipmentDirectActions(row: PurchaseShipmentListItemDto): ActionMenuItem[] {
  const actions: ActionMenuItem[] = []
  // 已到仓视图不再提供「装柜」入口；装柜统一走合并装柜/柜次管理。
  if (canReceive.value && shipmentRowAction(activeView.value, row.viewStatus) === 'sign') {
    actions.push({ label: '签收', icon: 'i-lucide:check-check', handle: () => handleTransportAction(row) })
  }
  if (canSeaExpressShipment(row)) {
    actions.push({ label: '发海快', icon: 'i-lucide:send', handle: () => handleTransportAction(row, 'seaExpress') })
  }
  if (canReceive.value && row.viewStatus === 'SHIPPED') {
    actions.push({ label: '入仓', icon: 'i-lucide:package-check', handle: () => warehouseActionRef.value?.open(row.purchaseOrder.id, [row.id]) })
  }
  if (canMoveShipmentWarehouse(row, canMoveWarehouse.value)) {
    actions.push({ label: '移仓', icon: 'i-lucide:warehouse', handle: () => openWarehouseMove(row) })
  }
  if (canReceive.value && row.viewStatus === 'WAREHOUSE_RECEIVED' && row.loadGroup === null) {
    actions.push({ label: '合并装柜', icon: 'i-lucide:merge', handle: () => openLoadGroup(row) })
  }
  if (canReceive.value && row.loadGroup !== null && row.loadedAt === null) {
    actions.push({ label: '撤销合并', icon: 'i-lucide:unlink', handle: () => openReleaseLoadGroup(row) })
  }
  return actions
}

function shipmentMenuItems(row: PurchaseShipmentListItemDto): ActionMenuItem[][] {
  const items: ActionMenuItem[] = [{ label: '货件详情', handle: () => openShipment(row.id) }]
  if (canReadSalesDetail.value && row.salesSource !== null) {
    items.push({ label: '销售详情', handle: () => openSalesDetail(row) })
  }
  items.push({ label: '采购详情', handle: () => openOrder(row.purchaseOrder.id) })
  return [items]
}

function handleTransportAction(row: PurchaseShipmentListItemDto, action: 'loadContainer' | 'seaExpress' | 'sign' | null = shipmentRowAction(activeView.value, row.viewStatus)): void {
  if (!enabled.value) {
    return
  }
  if (action === 'seaExpress') {
    if (canDispatchSeaExpress.value && isSeaExpressWarehouse(row.destinationWarehouseValue)) {
      seaExpressTarget.value = row
    }
    return
  }
  if (!canReceive.value) {
    return
  }
  const availableAction = shipmentRowAction(activeView.value, row.viewStatus)
  if (action === 'sign' && availableAction === 'sign') {
    deliverTarget.value = row
    return
  }
  if (action && action === availableAction) {
    toast.info(t(`purchaseShipments.${action}Unavailable`))
  }
}

function shipmentDelivered(): void {
  deliverTarget.value = null
  refresh()
  void loadDetail()
}

function seaExpressDispatched(): void {
  seaExpressTarget.value = null
  refresh()
  void loadDetail()
}

function openWarehouseMove(row: PurchaseShipmentListItemDto): void {
  warehouseMoveTarget.value = row
}

function warehouseMoved(): void {
  warehouseMoveTarget.value = null
  refresh()
  void loadDetail()
}

function openLoadGroup(row: PurchaseShipmentListItemDto): void {
  loadGroupTarget.value = row
}

function loadGroupSaved(): void {
  loadGroupTarget.value = null
  refresh()
  void loadDetail()
}

function openReleaseLoadGroup(row: PurchaseShipmentListItemDto): void {
  releaseGroupTarget.value = row
  releaseGroupReason.value = ''
}

async function releaseLoadGroup(): Promise<void> {
  const target = releaseGroupTarget.value
  if (target?.loadGroup === null || target?.loadGroup === undefined || releaseGroupSubmitting.value) {
    return
  }
  releaseGroupSubmitting.value = true
  try {
    await purchaseShipmentsApi.releaseLoadGroup(target.loadGroup.id, {
      expectedVersion: target.loadGroup.version,
      reason: releaseGroupReason.value.trim() || null,
    }, new AbortController().signal)
    toast.success('已撤销装柜合并组')
    releaseGroupTarget.value = null
    refresh()
    void loadDetail()
  }
  catch (failure) {
    toast.error(getApiClientFailureMessage(failure, '撤销合并失败'))
  }
  finally {
    releaseGroupSubmitting.value = false
  }
}

function selectTab(value: string | number): void {
  if (SHIPMENT_VIEWS.includes(value as typeof SHIPMENT_VIEWS[number])) {
    const { destinationWarehouseValue: _warehouse, ...current } = query.value
    navigate({ ...current, view: value as typeof SHIPMENT_VIEWS[number], page: 1 })
  }
}

function selectWarehouse(value: string): void {
  if (!showWarehouseFilter.value || !warehouseTabs.value.some(item => item.value === value)) {
    return
  }
  const { destinationWarehouseValue: _warehouse, ...current } = query.value
  navigate({ ...current, ...warehouseFilterToQuery(value), page: 1 })
}

function search(): void {
  // 自定义来源优先，避免筛选器保留的字典供应商与来源条件形成互斥请求。
  if (filters.value.supplierSource === 'CUSTOM_TEXT') {
    filters.value = { ...filters.value, supplierValue: undefined }
  }
  navigate({
    ...query.value,
    keyword: keyword.value.trim() || undefined,
    supplierValue: typeof filters.value.supplierValue === 'string' ? filters.value.supplierValue : undefined,
    supplierSource: filters.value.supplierSource as ShipmentListQuery['supplierSource'],
    createdByUserId: typeof filters.value.createdByUserId === 'string' ? filters.value.createdByUserId : undefined,
    purchaseType: filters.value.purchaseType as ShipmentListQuery['purchaseType'],
    orderDateFrom: dateRange.value.start?.toString(),
    orderDateTo: dateRange.value.end?.toString(),
    page: 1,
  })
}

function paginate(value: { page: number, pageSize: number }): void {
  navigate({ ...query.value, ...value })
}

const shipmentVisible = computed({ get: () => detailKind.value === 'shipment', set: (value) => {
  if (!value) {
    detailKind.value = null
  }
} })
const orderVisible = computed({ get: () => detailKind.value === 'order', set: (value) => {
  if (!value) {
    detailKind.value = null
  }
} })
let queuedOrderId: string | null = null
function viewOrderFromShipment(id: string): void {
  queuedOrderId = id
  detailKind.value = null
}
function shipmentClosed(): void {
  const id = queuedOrderId
  queuedOrderId = null
  if (id && enabled.value) {
    void openOrder(id)
  }
}
function emptyMark(row: PurchaseShipmentListItemDto): string {
  return t(row.status === 'PENDING_REVIEW' ? 'purchaseShipments.pendingMark' : 'purchaseShipments.missingMark')
}

// fullPath 缓存会保留导航前由 v-model 修改的草稿；返回时必须与 URL 查询重新对齐。
watch([enabled, query], ([isEnabled]) => {
  if (!isEnabled) {
    return
  }
  const current = query.value
  keyword.value = current.keyword ?? ''
  filters.value = {
    supplierValue: current.supplierValue,
    supplierSource: current.supplierSource,
    createdByUserId: current.createdByUserId,
    purchaseType: current.purchaseType,
  }
  dateRange.value = {
    start: current.orderDateFrom ? parseDate(current.orderDateFrom) : undefined,
    end: current.orderDateTo ? parseDate(current.orderDateTo) : undefined,
  }
  page.value = current.page ?? 1
  pageSize.value = current.pageSize ?? 20
}, { flush: 'sync' })

watch([enabled, () => account.authEpoch], () => {
  queuedOrderId = null
}, { flush: 'sync' })
onMounted(() => {
  activated.value = true
})
onActivated(() => {
  activated.value = true
})
onDeactivated(() => {
  activated.value = false
})
onBeforeUnmount(() => {
  activated.value = false
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('workbench.shipments')" :description="t('purchaseShipments.intro')" />
    <FaPageMain class="min-w-0">
      <FaEmpty v-if="!canRead" icon="i-lucide:shield-alert" :title="t('purchaseShipments.noPermission')" :description="t('purchaseShipments.noPermissionDescription')" class="py-12" />
      <template v-else>
        <FaAlert v-if="countsError" :title="t('purchaseShipments.countsError')" :description="t('purchaseShipments.countsErrorDescription')" variant="destructive" class="mb-4">
          <template #actions>
            <FaButton variant="outline" size="sm" @click="loadCounts">
              {{ t('purchaseShipments.retry') }}
            </FaButton>
          </template>
        </FaAlert>
        <FaAlert v-if="supplierCatalog.error.value" :title="t('purchaseShipments.supplierError')" :description="t('purchaseShipments.supplierErrorDescription')" variant="destructive" class="mb-4">
          <template #actions>
            <FaButton variant="outline" size="sm" @click="supplierCatalog.retry()">
              {{ t('purchaseShipments.retry') }}
            </FaButton>
          </template>
        </FaAlert>
        <QsStatusSwitchToolbar :model-value="activeView" :items="tabs" :aria-label="t('workbench.shipments')" class="mb-4" @update:model-value="selectTab" />
        <template v-if="showWarehouseFilter">
          <FaAlert v-if="warehouseCatalog.error.value" :title="t('warehouseArrivals.warehouseError')" variant="destructive" class="mb-4">
            <template #description>
              <div class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
                <span>{{ t('warehouseArrivals.warehouseErrorDescription') }}</span>
                <FaButton variant="outline" size="sm" class="shrink-0 min-h-11 sm:min-h-8" @click="warehouseCatalog.retry()">
                  {{ t('purchaseShipments.retry') }}
                </FaButton>
              </div>
            </template>
          </FaAlert>
          <FaAlert v-else-if="warehouseCatalog.missing.value" :title="t('warehouseArrivals.warehouseMissing')" :description="t('warehouseArrivals.warehouseMissingDescription')" class="mb-4" />
          <FaAlert v-if="warehouseCountsError" :title="t('warehouseArrivals.warehouseCountsError')" variant="destructive" class="mb-4">
            <template #description>
              <div class="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
                <span>{{ t('warehouseArrivals.warehouseCountsErrorDescription') }}</span>
                <FaButton variant="outline" size="sm" class="shrink-0 min-h-11 sm:min-h-8" @click="loadCounts">
                  {{ t('purchaseShipments.retry') }}
                </FaButton>
              </div>
            </template>
          </FaAlert>
          <QsStatusSwitchToolbar :model-value="activeWarehouse" :items="warehouseTabs" :aria-label="t('purchaseShipments.destinationWarehouse')" class="mb-4" @update:model-value="selectWarehouse" />
        </template>
        <QsGenericTable
          v-model:page="page" v-model:page-size="pageSize" v-model:search="keyword" v-model:filters="filters"
          row-key="id" :show-row-number="false" :columns="columns" :data="rows" :total="total"
          :loading="loading" :error="error" :addable="false" :page-size-options="[20, 50, 100]"
          :filter-definitions="filterDefinitions" :search-placeholder="t('purchaseShipments.search')"
          :empty-title="t('purchaseShipments.empty')" :empty-description="t('purchaseShipments.emptyDescription')"
          :action-column="{ fixed: 'right', minWidth: actionColumnWidth, width: actionColumnWidth }" table-class="w-max min-w-full"
          @search="search" @filter-change="search" @pagination-change="paginate" @retry="refresh"
        >
          <template #query-leading>
            <QsDateRangeFilter v-model="dateRange" :calendar-label="t('purchaseShipments.orderDate')" :placeholder="t('purchaseShipments.orderDate')" @complete="search" @clear="search" />
          </template>
          <template #cell-shipmentNo="{ row }">
            <div class="qs-type-data-emphasis flex gap-2 items-center">
              <QsCopyableText v-if="row.original.shipmentNo" :text="row.original.shipmentNo" :label="t('purchaseShipments.shipmentNo')" />
              <span v-else class="text-muted-foreground whitespace-nowrap">{{ t('purchaseShipments.unnumbered') }}</span>
              <FaTag v-if="row.original.loadGroup" variant="outline">
                同票 {{ row.original.loadGroup.members.length }} 件
              </FaTag>
            </div>
          </template>
          <template #cell-part="{ row }">
            <QsTableStackedCell class="group">
              <QsTableStackedLine content-class="qs-type-data-emphasis">
                {{ row.original.purchaseOrder.orderNo }}
                <template #suffix>
                  <CopyCellButton :text="row.original.purchaseOrder.orderNo" :label="t('purchaseShipments.orderNo')" />
                </template>
              </QsTableStackedLine>
              <QsTableStackedLine tone="muted">
                {{ formatShipmentNumber(row.original.partNumber) }}
              </QsTableStackedLine>
            </QsTableStackedCell>
          </template>
          <template v-for="markColumn in ['mark', 'baseMark']" :key="markColumn" #[`cell-${markColumn}`]="{ row }">
            <div class="group flex gap-2 max-w-80 items-center">
              <FaTooltip :text="(markColumn === 'mark' ? row.original.shippingMarkText : row.original.purchaseOrder.shippingMarkText) || emptyMark(row.original)">
                <span tabindex="0" class="qs-type-data min-w-0 block truncate">{{ (markColumn === 'mark' ? row.original.shippingMarkText : row.original.purchaseOrder.shippingMarkText) || emptyMark(row.original) }}</span>
              </FaTooltip>
              <CopyCellButton v-if="markColumn === 'mark' ? row.original.shippingMarkText : row.original.purchaseOrder.shippingMarkText" :text="(markColumn === 'mark' ? row.original.shippingMarkText : row.original.purchaseOrder.shippingMarkText)!" :label="t(`purchaseShipments.${markColumn}`)" />
            </div>
          </template>
          <template #cell-status="{ row }">
            <FaTag variant="outline" :class="shipmentStatusClass(row.original.viewStatus)">
              {{ t(`purchaseShipments.${row.original.viewStatus}`) }}
            </FaTag>
          </template>
          <template #cell-storageStatus="{ row }">
            <button
              v-if="row.original.storage && canOpenStorage(row.original.storage.status)"
              type="button"
              class="p-0 border-0 bg-transparent cursor-pointer"
              :aria-label="`查看寄仓记录：${storageStatusLabel(row.original.storage.status)}`"
              @click="openStorageRecord(row.original.storage)"
            >
              <FaTag variant="outline" :class="storageStatusClass(row.original.storage.status)" class="whitespace-nowrap">
                {{ storageStatusLabel(row.original.storage.status) }}
              </FaTag>
            </button>
            <span v-else class="text-muted-foreground">—</span>
          </template>
          <template #cell-source="{ row }">
            <QsTableStackedCell v-if="row.original.salesSource" class="group">
              <QsTableStackedLine content-class="qs-type-data-emphasis">
                {{ row.original.salesSource.orderNo }}<template #suffix>
                  <CopyCellButton :text="row.original.salesSource.orderNo" :label="t('purchaseShipments.source')" />
                </template>
              </QsTableStackedLine>
              <QsTableStackedLine tone="muted">
                {{ row.original.salesSource.customerName }}
              </QsTableStackedLine>
            </QsTableStackedCell>
            <span v-else class="qs-type-meta">{{ t(getShipmentSourceEmptyKey(row.original.purchaseOrder.purchaseType)) }}</span>
          </template>
          <template #cell-products="{ row }">
            <QsTableStackedCell>
              <ShipmentProducts :summary="row.original.lineSummary" />
              <QsTableStackedLine content-class="qs-type-meta" nowrap tone="muted">
                {{ t('purchaseShipments.quantitySummary', { count: row.original.lineSummary.lineCount, quantity: row.original.lineSummary.totalQuantity }) }}
              </QsTableStackedLine>
            </QsTableStackedCell>
          </template>
          <template #cell-buyer="{ row }">
            <QsPersonDisplay :display-name="row.original.purchaseOrder.createdBy.displayName" size="md" :avatar-url="row.original.purchaseOrder.createdBy.avatarUrl" />
          </template>
          <template #cell-shipped="{ row }">
            <QsTableStackedCell v-if="row.original.shippedAt">
              <QsPersonDisplay v-if="row.original.shippedBy" :display-name="row.original.shippedBy.displayName" size="sm" :avatar-url="row.original.shippedBy.avatarUrl" />
              <QsTableStackedLine tone="muted">
                <DateTimeDisplay :value="row.original.shippedAt" />
              </QsTableStackedLine>
            </QsTableStackedCell>
            <span v-else class="qs-type-meta">{{ t('purchaseShipments.notShipped') }}</span>
          </template>
          <template #cell-destinationWarehouse="{ row }">
            <span class="min-w-0 block [overflow-wrap:anywhere]" :class="row.original.destinationWarehouseValue === null && 'text-muted-foreground'">{{ formatDestinationWarehouse(row.original, t) }}</span>
          </template>
          <template #cell-received="{ row }">
            <QsTableStackedCell v-if="row.original.warehouseReceivedAt">
              <QsPersonDisplay v-if="row.original.warehouseReceivedBy" :display-name="row.original.warehouseReceivedBy.displayName" size="sm" :avatar-url="row.original.warehouseReceivedBy.avatarUrl" />
              <QsTableStackedLine tone="muted">
                <DateTimeDisplay :value="row.original.warehouseReceivedAt" />
              </QsTableStackedLine>
            </QsTableStackedCell><span v-else class="qs-type-meta text-muted-foreground">—</span>
          </template>
          <template #cell-delivered="{ row }">
            <QsTableStackedCell v-if="row.original.deliveredAt">
              <QsPersonDisplay v-if="row.original.deliveredBy" :display-name="row.original.deliveredBy.displayName" size="sm" :avatar-url="row.original.deliveredBy.avatarUrl" />
              <QsTableStackedLine tone="muted">
                <DateTimeDisplay :value="row.original.deliveredAt" />
              </QsTableStackedLine>
            </QsTableStackedCell>
            <span v-else class="qs-type-meta text-muted-foreground">—</span>
          </template>
          <template #cell-createdAt="{ row }">
            <DateTimeDisplay :value="row.original.createdAt" />
          </template>
          <template #cell-recordedAt="{ row }">
            <DateTimeDisplay :value="row.original.shipmentRecordedAt" />
          </template>
          <template #cell-remark="{ row }">
            <FaTooltip :text="row.original.shipmentRemark || '—'">
              <span tabindex="0" class="max-w-64 block truncate">{{ row.original.shipmentRemark || '—' }}</span>
            </FaTooltip>
          </template>
          <template #actions="{ row }">
            <div class="flex flex-wrap gap-1 items-center">
              <FaButton
                v-for="action in shipmentDirectActions(row)"
                :key="action.label"
                variant="ghost"
                size="sm"
                class="min-h-11 sm:min-h-8"
                :class="action.label === '发海快' ? 'text-primary' : undefined"
                :aria-label="`${row.purchaseOrder.orderNo} ${formatShipmentNumber(row.partNumber)}：${action.label}`"
                @click="action.handle()"
              >
                {{ action.label }}
              </FaButton>
              <FaDropdown :items="shipmentMenuItems(row)" align="end">
                <FaButton
                  variant="ghost"
                  size="icon-sm"
                  class="min-h-11 min-w-11 sm:min-h-8 sm:min-w-8"
                  :aria-label="`${row.purchaseOrder.orderNo}：更多操作`"
                >
                  <FaIcon name="i-lucide:ellipsis-vertical" class="size-4" aria-hidden="true" />
                </FaButton>
              </FaDropdown>
            </div>
          </template>
          <template #mobile-row="{ row }">
            <div class="min-w-0 space-y-3">
              <div class="flex gap-2 items-start justify-between">
                <QsTableStackedCell>
                  <QsTableStackedLine content-class="qs-type-data-emphasis [overflow-wrap:anywhere]" :tone="row.shipmentNo ? 'default' : 'muted'">
                    <QsCopyableText v-if="row.shipmentNo" :text="row.shipmentNo" :label="t('purchaseShipments.shipmentNo')" />
                    <template v-else>
                      {{ t('purchaseShipments.unnumbered') }}
                    </template>
                  </QsTableStackedLine>
                  <QsTableStackedLine content-class="qs-type-data-emphasis [overflow-wrap:anywhere]">
                    {{ row.purchaseOrder.orderNo }}
                    <template #suffix>
                      <CopyCellButton always-visible :text="row.purchaseOrder.orderNo" :label="t('purchaseShipments.orderNo')" />
                    </template>
                  </QsTableStackedLine>
                  <QsTableStackedLine tone="muted">
                    {{ formatShipmentNumber(row.partNumber) }}
                  </QsTableStackedLine>
                </QsTableStackedCell>
                <FaTag variant="outline" class="shrink-0" :class="shipmentStatusClass(row.viewStatus)">
                  {{ t(`purchaseShipments.${row.viewStatus}`) }}
                </FaTag>
              </div>
              <div v-for="mark in [{ label: 'mark', value: row.shippingMarkText }, { label: 'baseMark', value: row.purchaseOrder.shippingMarkText }]" :key="mark.label">
                <div class="qs-type-meta mb-1">
                  {{ t(`purchaseShipments.${mark.label}`) }}
                </div>
                <div class="flex gap-2 items-start">
                  <span class="qs-type-data min-w-0 [overflow-wrap:anywhere]">{{ mark.value || emptyMark(row) }}</span><CopyCellButton v-if="mark.value" always-visible :text="mark.value" :label="t(`purchaseShipments.${mark.label}`)" />
                </div>
              </div>
              <p class="m-0">
                {{ row.supplier.label }}
              </p>
              <div v-if="row.salesSource" class="qs-type-meta">
                {{ row.salesSource.orderNo }} · {{ row.salesSource.customerName }}
              </div>
              <div v-else class="qs-type-meta">
                {{ t('purchaseShipments.stockSource') }}
              </div>
              <QsTableStackedCell class="grid!">
                <ShipmentProducts :summary="row.lineSummary" />
                <QsTableStackedLine content-class="qs-type-meta" tone="muted">
                  {{ t('purchaseShipments.quantitySummary', { count: row.lineSummary.lineCount, quantity: row.lineSummary.totalQuantity }) }}
                </QsTableStackedLine>
              </QsTableStackedCell>
              <QsPersonDisplay :display-name="row.purchaseOrder.createdBy.displayName" size="md" :avatar-url="row.purchaseOrder.createdBy.avatarUrl" />
              <div class="qs-type-meta min-w-0">
                <span class="text-muted-foreground">{{ t('purchaseShipments.destinationWarehouse') }}：</span>
                <span class="[overflow-wrap:anywhere]">{{ formatDestinationWarehouse(row, t) }}</span>
              </div>
              <div v-if="row.warehouseReceivedAt" class="flex flex-col gap-1 items-start">
                <span class="qs-type-meta text-muted-foreground">{{ t('purchaseWarehouseReceipt.receivedAt') }}</span>
                <QsPersonDisplay v-if="row.warehouseReceivedBy" :display-name="row.warehouseReceivedBy.displayName" size="sm" :avatar-url="row.warehouseReceivedBy.avatarUrl" />
                <span class="text-muted-foreground"><DateTimeDisplay :value="row.warehouseReceivedAt" /></span>
              </div>
              <div v-if="row.shippedAt" class="flex flex-col gap-1 items-start">
                <QsPersonDisplay v-if="row.shippedBy" :display-name="row.shippedBy.displayName" size="sm" :avatar-url="row.shippedBy.avatarUrl" />
                <span class="text-muted-foreground"><DateTimeDisplay :value="row.shippedAt" /></span>
              </div>
              <div v-if="row.deliveredAt" class="flex flex-col gap-1 items-start">
                <span class="qs-type-meta text-muted-foreground">{{ t('purchaseShipments.deliveredAt') }}</span>
                <QsPersonDisplay v-if="row.deliveredBy" :display-name="row.deliveredBy.displayName" size="sm" :avatar-url="row.deliveredBy.avatarUrl" />
                <span class="text-muted-foreground"><DateTimeDisplay :value="row.deliveredAt" /></span>
              </div>
            </div>
          </template>
        </QsGenericTable>
      </template>
    </FaPageMain>
    <PurchaseWarehouseReceiptAction ref="warehouseActionRef" :active="enabled" @detail-updated="warehouseUpdated" />
    <ShipmentDeliverModal v-model="deliverVisible" :shipment="deliverTarget" :active="enabled" @delivered="shipmentDelivered" />
    <SeaExpressDispatchModal v-model="seaExpressVisible" :shipment="seaExpressTarget" :active="enabled && canDispatchSeaExpress" @dispatched="seaExpressDispatched" />
    <ShipmentLoadGroupModal v-model="loadGroupVisible" :shipment="loadGroupTarget" @saved="loadGroupSaved" />
    <ShipmentWarehouseMoveModal v-model="warehouseMoveVisible" :shipment="warehouseMoveTarget" @moved="warehouseMoved" />
    <FaModal v-model="releaseGroupVisible" title="撤销装柜合并" size="sm">
      <div class="flex flex-col gap-3">
        <p class="text-sm text-muted-foreground m-0">
          撤销后 {{ releaseGroupTarget?.loadGroup?.members.length ?? 0 }} 个货件恢复独立，可重新选择合并。已装柜的合并组不能在这里撤销。
        </p>
        <FaInput v-model="releaseGroupReason" maxlength="500" placeholder="撤销原因（可选）" />
      </div>
      <template #footer>
        <FaButton variant="outline" :disabled="releaseGroupSubmitting" @click="releaseGroupVisible = false">
          取消
        </FaButton>
        <FaButton :loading="releaseGroupSubmitting" @click="releaseLoadGroup">
          确认撤销
        </FaButton>
      </template>
    </FaModal>
    <ShipmentDetailDrawer v-model="shipmentVisible" :detail="detail" :loading="detailLoading" :error="detailError" :can-release="canReleaseStorage" @reload="loadDetail" @release="openStorageRelease" @view-order="viewOrderFromShipment" @closed="shipmentClosed" />
    <ShipmentStorageReleaseModal v-model="storageReleaseVisible" :shipment="storageReleaseShipment" @released="storageReleased" />
    <QsPurchaseOrderDrawer v-model="orderVisible" :order="null" :detail="orderDetail" :currencies="currencyCatalog.currencies.value" :loading="detailLoading" :error="detailError" action-error="" :busy="false" :can-attach-document="false" @reload="loadDetail" />
    <QsSalesOrderDrawer v-model="salesOrderVisible" :order="null" :detail="salesOrderDetail" :currencies="currencyCatalog.currencies.value" :loading="salesOrderLoading" :error="salesOrderError" @reload="reloadSalesOrder" />
  </div>
</template>
