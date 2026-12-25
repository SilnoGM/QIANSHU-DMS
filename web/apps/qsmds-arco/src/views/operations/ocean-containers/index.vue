<script setup lang="ts">
import type { OceanPackagingReportTarget } from './packaging-report.logic'
import type { OperationsOceanContainerLineDto } from '@/api/generated/types.gen'
import type { OperationsOceanContainerQuery } from '@/api/modules/operations-ocean-containers'
import type { OceanContainerChangeRequest, OceanContainerLine, OceanContainerSourceRequest } from '@/components/business/QsOceanContainerList/types'
import operationsOceanApi from '@/api/modules/operations-ocean-containers'
import purchaseApi from '@/api/modules/purchase-orders'
import salesApi from '@/api/modules/sales-orders'
import QsOceanContainerList from '@/components/business/QsOceanContainerList/index.vue'
import QsPurchaseOrderDrawer from '@/components/business/QsPurchaseOrderDrawer/index.vue'
import QsSalesOrderDrawer from '@/components/business/QsSalesOrderDrawer/index.vue'
import QsSearchInput from '@/components/business/QsSearchInput/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import PackagingCostAction from '../warehouse-arrivals/packaging-cost-action.vue'
import OceanContainerChangeModal from './change-modal.vue'
import OceanContainerLineDrawer from './ocean-container-line-drawer.vue'
import { buildOceanPackagingReportTarget } from './packaging-report.logic'
import { buildOceanContainerQuery, parseOceanContainerQuery } from './route-query'
import { useOceanContainerSource } from './use-ocean-container-source'
import { useOperationsOceanContainers } from './use-operations-ocean-containers'

defineOptions({ name: 'QsOperationsOceanContainers' })
const { t } = useI18n()
const route = useRoute()
const router = useRouter()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()
const active = ref(false)
const canRead = computed(() => account.isLogin && auth('sales-orders:read'))
const canViewPurchase = computed(() => account.isLogin && auth('purchase-orders:read'))
const canModify = computed(() => canRead.value && auth('sales-orders:update'))
const canReportPackaging = computed(() => canRead.value && auth('packaging-costs:create'))
const changeTarget = ref<(OceanContainerChangeRequest & { containerName: string }) | null>(null)
const packagingTarget = ref<OceanPackagingReportTarget | null>(null)
const instancePath = route.fullPath
// 布局按 fullPath 保活，旧查询实例一旦失活就清理个人数据，避免身份切换后的缓存复用。
const enabled = computed(() => active.value && canRead.value && route.name === 'qsOperationsOceanContainers' && route.fullPath === instancePath)
const query = computed(() => parseOceanContainerQuery(route.query))
const keyword = ref(query.value.search ?? '')
const state = useOperationsOceanContainers(enabled, computed(() => account.authEpoch), query, operationsOceanApi, page => navigate({ ...query.value, page }, true), {
  list: t('operationsOcean.listError'),
  items: t('operationsOcean.itemsError'),
  detail: t('operationsOcean.detailError'),
})
const { rows, total, loading, error, scope, expandedIds, details, selectedLine, selectedContainerName, detailLoading, detailError } = state
const drawerVisible = computed({ get: () => state.drawerOpen.value, set: value => !value && state.closeDrawer() })
const source = useOceanContainerSource(enabled, computed(() => account.authEpoch), canRead, canViewPurchase, {
  item: operationsOceanApi.item,
  sales: salesApi.getById,
  purchase: purchaseApi.getById,
}, t('operationsOcean.sourceError'))

function navigate(next: OperationsOceanContainerQuery, replace = false): void {
  if (!enabled.value) {
    return
  }
  const location = { query: buildOceanContainerQuery(next) }
  if (router.resolve(location).fullPath === route.fullPath) {
    void state.reload()
  }
  else if (replace) {
    void router.replace(location)
  }
  else {
    void router.push(location)
  }
}
function search(): void {
  navigate({ ...query.value, search: keyword.value.trim() || undefined, page: 1 })
}
function openAllContainers(): void {
  void router.push({ name: 'qsOperationsOceanContainersAll' })
}
function paginate(value: { page: number, pageSize: number }): void {
  navigate({ ...query.value, ...value })
}
function viewLine(value: { containerId: string, line: OceanContainerLine }): void {
  source.close()
  void state.openLine(value.containerId, value.line.id)
}
function viewSource(value: OceanContainerSourceRequest): void {
  const line = details.value[value.containerId]?.items.find(item => item.id === value.lineId)
  // ALL 范围会展示他人明细；来源入口只对本人行生效。
  if (scope.value === 'ALL' && line?.mine !== true) {
    return
  }
  state.closeDrawer()
  void source.open(value)
}
function changeLine(value: OceanContainerChangeRequest): void {
  const container = rows.value.find(row => row.id === value.containerId)
  const line = details.value[value.containerId]?.items.find(item => item.id === value.lineId)
  // 写接口只接受本人明细；ALL 范围下也必须拦住他人行。
  if (!enabled.value || !canModify.value || !container?.myItemCount || (scope.value === 'ALL' && line?.mine !== true)) {
    return
  }
  state.closeDrawer()
  source.close()
  changeTarget.value = { ...value, containerName: container.containerBatchName }
}
function changed(line: OperationsOceanContainerLineDto): void {
  changeTarget.value = null
  if (enabled.value && canModify.value) {
    void state.refreshItems(line.containerBatchId)
  }
}
function reportPackaging(value: { containerId: string, lineId: string }): void {
  const container = rows.value.find(row => row.id === value.containerId)
  const line = details.value[value.containerId]?.items.find(item => item.id === value.lineId)
  const target = buildOceanPackagingReportTarget({
    enabled: enabled.value,
    canReportPackaging: canReportPackaging.value,
    scope: scope.value,
    container,
    line,
    request: value,
  })
  if (!target) {
    return
  }
  state.closeDrawer()
  source.close()
  packagingTarget.value = target
}
// 页面保活不保留变更草稿；身份、权限或查询切换后销毁弹窗，终止旧请求和回调。
watch([enabled, canModify, () => account.authEpoch, query, loading], () => {
  changeTarget.value = null
}, { flush: 'sync' })
watch([enabled, canReportPackaging, () => account.authEpoch, query, loading], () => {
  packagingTarget.value = null
}, { flush: 'sync' })
// 查询或列表刷新后关闭来源抽屉，避免将上一组筛选的数据留在当前页面。
watch([query, loading], () => source.close(), { flush: 'sync' })

watch([enabled, query], ([isEnabled]) => {
  if (isEnabled) {
    keyword.value = query.value.search ?? ''
  }
}, { flush: 'sync' })
onMounted(() => active.value = true)
onActivated(() => active.value = true)
onDeactivated(() => active.value = false)
onBeforeUnmount(() => active.value = false)
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader main-class="min-w-0" default-class="w-full min-w-0 sm:w-auto" :title="t('operationsOcean.title')" :description="t('operationsOcean.description')">
      <FaButton v-if="canRead" variant="outline" class="w-full sm:w-auto" @click="openAllContainers">
        <FaIcon name="i-lucide:list" aria-hidden="true" />{{ t('operationsOcean.viewAllContainers') }}
      </FaButton>
    </FaPageHeader>
    <FaPageMain class="min-w-0">
      <FaEmpty v-if="!canRead" icon="i-lucide:shield-alert" :title="t('operationsOcean.noAccess')" :description="t('operationsOcean.noAccessDescription')" class="py-12" />
      <div v-else class="min-w-0 space-y-5">
        <div role="search" :aria-label="t('operationsOcean.search')" class="flex gap-2 items-center">
          <QsSearchInput
            v-model="keyword"
            class="min-w-0"
            :button-label="t('operationsOcean.search')"
            :disabled="!enabled"
            :maxlength="128"
            :placeholder="t('operationsOcean.searchPlaceholder')"
            @search="search"
          />
        </div>
        <FaAlert v-if="currencyCatalog.errorMessage.value" variant="destructive" :title="currencyCatalog.errorMessage.value">
          <template #description>
            <FaButton variant="outline" size="sm" :loading="currencyCatalog.loading.value" @click="currencyCatalog.reload">
              {{ t('operationsOcean.retry') }}
            </FaButton>
          </template>
        </FaAlert>
        <QsOceanContainerList
          v-model:expanded-ids="expandedIds"
          :items="rows" :details="details" :currencies="currencyCatalog.currencies.value"
          :can-view-sales="canRead" :can-view-purchase="canViewPurchase" :can-modify="canModify"
          :can-report-packaging="canReportPackaging"
          :detail-scope="scope === 'ALL' ? 'all' : 'mine'"
          :measure-scope="scope === 'ALL' ? 'all' : 'mine'"
          :restrict-line-actions="scope === 'ALL'"
          :total="total" :page="query.page" :page-size="query.pageSize" :loading="loading" :error="error"
          :empty-description="scope === 'SELF' ? t('operationsOcean.filteredEmptyHint') : undefined"
          @request-items="state.requestItems" @page-change="paginate" @retry="state.reload" @view-line="viewLine"
          @view-source="viewSource"
          @change-line="changeLine"
          @report-packaging="reportPackaging"
        >
          <template #empty-action>
            <FaButton v-if="canRead" variant="outline" @click="openAllContainers">
              {{ t('operationsOcean.viewAllContainers') }}
            </FaButton>
          </template>
        </QsOceanContainerList>
      </div>
    </FaPageMain>
    <OceanContainerLineDrawer
      v-model="drawerVisible" :line="selectedLine" :container-name="selectedContainerName"
      :currencies="currencyCatalog.currencies.value" :loading="detailLoading" :error="detailError"
      @retry="state.loadDetail"
    />
    <OceanContainerChangeModal
      v-if="changeTarget" :key="`${changeTarget.containerId}:${changeTarget.lineId}:${changeTarget.kind}`"
      :container-id="changeTarget.containerId" :line-id="changeTarget.lineId" :container-name="changeTarget.containerName"
      :kind="changeTarget.kind" :currencies="currencyCatalog.currencies.value"
      @close="changeTarget = null" @saved="changed"
    />
    <PackagingCostAction
      v-if="packagingTarget" :key="`${packagingTarget.containerId}:${packagingTarget.lineId}`"
      :shipment-id="packagingTarget.shipmentId" :shipment-no="packagingTarget.shipmentNo"
      :shipping-mark-text="packagingTarget.shippingMarkText" :purchase-order-no="packagingTarget.purchaseOrderNo"
      :sales-order-no="packagingTarget.salesOrderNo" :enabled="enabled && canReportPackaging"
      @close="packagingTarget = null"
    />
    <QsSalesOrderDrawer
      :model-value="source.target.value?.kind === 'sales'" :order="null" :detail="source.salesDetail.value"
      :currencies="currencyCatalog.currencies.value" :loading="source.loading.value" :error="source.error.value || null"
      @update:model-value="!$event && source.close()" @reload="source.reload"
    />
    <QsPurchaseOrderDrawer
      :model-value="source.target.value?.kind === 'purchase'" :order="null" :detail="source.purchaseDetail.value"
      :currencies="currencyCatalog.currencies.value" :loading="source.loading.value" :error="source.error.value || null"
      action-error="" :busy="false" :can-attach-document="false"
      @update:model-value="!$event && source.close()" @reload="source.reload"
    />
  </div>
</template>
