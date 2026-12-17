<script setup lang="ts">
import type { EligibleProxyNodeDto, ProxyNodeRenewalDto } from '@/api/generated/types.gen'
import type { ProxyNodeRenewalListSelfQuery } from '@/api/modules/proxy-node-renewals'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import { getApiClientFailureMessage } from '@/api/errors'
import proxyNodeRenewalsApi from '@/api/modules/proxy-node-renewals'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import CreateModal from './create-modal.vue'
import DetailDrawer from './detail-drawer.vue'
import {
  buildProxyNodeRenewalCopyText,
  buildProxyNodeRenewalDetailLink,
  PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS,
  proxyNodeRenewalNodeAddress,
  proxyNodeRenewalProofUrl,
  proxyNodeRenewalQrUrl,
  proxyNodeRenewalStatusMeta,
  resolveProxyNodeRenewalCountryLabel,
  resolveProxyNodeRenewalSourceKey,
  resolveProxyNodeRenewalSourceLabel,
  sumProxyNodeRenewalCounts,
} from './logic'
import { takePendingProxyNodeRenewal } from './renewal-handoff'

defineOptions({ name: 'NetworkAdsProxyNodeRenewals' })

const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const currencyCatalog = useCurrencyCatalog()
const toast = useQsToast()
const router = useRouter()
const canRead = computed(() => auth('proxy-node-renewals:read-self'))
const canCreate = computed(() => auth('proxy-node-renewals:create'))
const active = ref(false)
const status = ref<'ALL' | ProxyNodeRenewalDto['status']>('ALL')
const keyword = ref('')
const page = ref(1)
const pageSize = ref(20)
const total = ref(0)
const items = ref<ProxyNodeRenewalDto[]>([])
const counts = ref<Record<string, number>>({})
const loading = ref(false)
const loadError = ref('')
const createOpen = ref(false)
const createKey = ref('')
const creating = ref(false)
const createError = ref('')
const createInitialNodeId = ref('')
const eligibleNodes = ref<EligibleProxyNodeDto[]>([])
const eligibleLoading = ref(false)
const eligibleError = ref('')
const detailOpen = ref(false)
const detail = ref<ProxyNodeRenewalDto | null>(null)
let controller: AbortController | null = null
let nodesController: AbortController | null = null

const enabled = computed(() => active.value && canRead.value)
const toolbarItems = computed(() => PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS.map(option => ({
  value: option.value,
  label: t(option.labelKey),
  count: counts.value[option.value] ?? 0,
})))
const columns = computed<QsGenericTableColumn<ProxyNodeRenewalDto>[]>(() => [
  { id: 'renewalNo', accessorKey: 'renewalNo', title: t('proxyNodeRenewal.field.renewalNo'), minWidth: 170, fixed: 'left', cellClass: 'qs-type-data-emphasis', mobileCellClass: 'qs-type-data-emphasis' },
  { id: 'nodeHost', accessorFn: row => proxyNodeRenewalNodeAddress(row.node), title: t('proxyNodeRenewal.field.nodeHost'), minWidth: 190 },
  { id: 'nodeSource', accessorFn: row => resolveProxyNodeRenewalSourceLabel(row.node.source), title: t('proxyNodeRenewal.field.nodeSource'), minWidth: 110 },
  { id: 'countryName', accessorFn: row => resolveProxyNodeRenewalCountryLabel(row.node), title: t('proxyNodeRenewal.field.countryName'), minWidth: 130 },
  { id: 'paymentQr', title: t('proxyNodeRenewal.field.paymentQr'), minWidth: 104 },
  { id: 'paymentProof', title: t('proxyNodeRenewal.field.paymentProof'), minWidth: 104 },
  { id: 'renewalCostCny', accessorFn: row => row.payment?.renewalCostCny ?? '', title: t('proxyNodeRenewal.field.renewalCostCny'), minWidth: 170, align: 'right' },
  { id: 'status', accessorKey: 'status', title: t('proxyNodeRenewal.field.status'), minWidth: 110 },
  { id: 'submittedAt', accessorKey: 'submittedAt', title: t('proxyNodeRenewal.field.submittedAt'), minWidth: 185 },
])

function qrCellItems(row: ProxyNodeRenewalDto) {
  const qr = row.paymentQr
  if (!qr) {
    return []
  }
  const src = proxyNodeRenewalQrUrl(row.id, 'self')
  return [{ alt: t('proxyNodeRenewal.field.paymentQr'), key: qr.mediaAssetId, src, previewSrc: src, tooltip: qr.fileName }]
}

function proofCellItems(row: ProxyNodeRenewalDto) {
  const proof = row.payment?.proof ?? null
  if (!proof) {
    return []
  }
  const src = proxyNodeRenewalProofUrl(row.id, 'self')
  return [{ alt: t('proxyNodeRenewal.field.paymentProof'), key: proof.mediaAssetId, src, previewSrc: src, tooltip: proof.fileName }]
}

async function load(): Promise<void> {
  controller?.abort()
  if (!enabled.value) {
    return
  }
  const request = new AbortController()
  controller = request
  loading.value = true
  loadError.value = ''
  try {
    const query: ProxyNodeRenewalListSelfQuery = {
      page: page.value,
      pageSize: pageSize.value,
      status: status.value,
      ...(keyword.value.trim().length === 0 ? {} : { keyword: keyword.value.trim() }),
    }
    const response = await proxyNodeRenewalsApi.listSelf(query, request.signal)
    if (!request.signal.aborted && controller === request) {
      items.value = response.data.items
      total.value = response.data.total
      counts.value = sumProxyNodeRenewalCounts(response.data.statusCounts)
    }
  }
  catch (failure) {
    if (!request.signal.aborted && controller === request) {
      loadError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.load'))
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

async function loadEligibleNodes(): Promise<void> {
  nodesController?.abort()
  const request = new AbortController()
  nodesController = request
  eligibleLoading.value = true
  eligibleError.value = ''
  try {
    const response = await proxyNodeRenewalsApi.eligibleNodes(request.signal)
    if (!request.signal.aborted && nodesController === request) {
      eligibleNodes.value = response.data
    }
  }
  catch (failure) {
    if (!request.signal.aborted && nodesController === request) {
      eligibleError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.loadNodes'))
    }
  }
  finally {
    if (nodesController === request) {
      eligibleLoading.value = false
      nodesController = null
    }
  }
}

function openCreate(initialNodeId = ''): void {
  if (!canCreate.value) {
    return
  }
  createKey.value = crypto.randomUUID()
  creating.value = false
  createError.value = ''
  createInitialNodeId.value = initialNodeId
  createOpen.value = true
  void loadEligibleNodes()
}

/**
 * 静态代理卡片「续费」跳转时留下的一次性交接：取出即清空，所以只会触发一次。
 * 不走路由 query——布局的 RouterView 按 fullPath 做 key，清 query 会重建整页。
 */
function consumePendingCreate(): void {
  const pending = takePendingProxyNodeRenewal()
  if (pending === null || !canCreate.value) {
    return
  }
  openCreate(pending.nodeId)
}

async function submitCreate(payload: { proxyNodeId: string }): Promise<void> {
  if (creating.value) {
    return
  }
  creating.value = true
  createError.value = ''
  try {
    const response = await proxyNodeRenewalsApi.create({ proxyNodeId: payload.proxyNodeId }, createKey.value)
    createOpen.value = false
    toast.success(t(response.data.status === 'PENDING_PAYMENT_CODE'
      ? 'proxyNodeRenewal.create.submittedPaymentCode'
      : 'proxyNodeRenewal.create.submitted'))
    if (status.value !== 'ALL' || page.value !== 1) {
      status.value = 'ALL'
      page.value = 1
    }
    else {
      void load()
    }
  }
  catch (failure) {
    createError.value = getApiClientFailureMessage(failure, t('proxyNodeRenewal.error.submit'))
  }
  finally {
    creating.value = false
  }
}

function openDetail(row: ProxyNodeRenewalDto): void {
  detail.value = row
  detailOpen.value = true
}

async function copyRenewalInfo(row: ProxyNodeRenewalDto): Promise<void> {
  const href = router.resolve({
    name: 'qsFinanceRealtimeProxyNodeRenewalDetail',
    params: { id: row.id },
  }).href
  const text = buildProxyNodeRenewalCopyText({
    renewalNo: row.renewalNo,
    nodeHost: row.node.host,
    nodePort: row.node.port,
    countryLabel: resolveProxyNodeRenewalCountryLabel(row.node),
    sourceLabel: resolveProxyNodeRenewalSourceLabel(row.node.source),
    link: buildProxyNodeRenewalDetailLink(window.location.origin, href),
  })
  try {
    await navigator.clipboard.writeText(text)
    toast.success(t('proxyNodeRenewal.create.copied'))
  }
  catch {
    toast.error(t('proxyNodeRenewal.create.copyFailed'))
  }
}

function applyChanged(updated: ProxyNodeRenewalDto): void {
  detail.value = updated
  const index = items.value.findIndex(item => item.id === updated.id)
  if (index >= 0) {
    items.value = items.value.map(item => item.id === updated.id ? updated : item)
  }
  void load()
}

watch(() => account.authEpoch, () => {
  controller?.abort()
  nodesController?.abort()
  controller = null
  nodesController = null
  loading.value = false
  eligibleLoading.value = false
  items.value = []
  counts.value = {}
  total.value = 0
  eligibleNodes.value = []
  createOpen.value = false
  detailOpen.value = false
  detail.value = null
})

watch([enabled, status, page, pageSize, () => account.authEpoch], () => {
  if (enabled.value) {
    void load()
  }
}, { immediate: true })

watch(status, () => {
  page.value = 1
})

watch(createOpen, (open) => {
  if (!open) {
    createError.value = ''
    createInitialNodeId.value = ''
  }
})

onMounted(() => {
  active.value = true
  consumePendingCreate()
})
onActivated(() => {
  active.value = true
  consumePendingCreate()
})
onDeactivated(() => {
  active.value = false
  createOpen.value = false
  controller?.abort()
  controller = null
  loading.value = false
})
onBeforeUnmount(() => {
  active.value = false
  controller?.abort()
  nodesController?.abort()
  controller = null
  nodesController = null
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('proxyNodeRenewal.pageTitle')" :description="t('proxyNodeRenewal.pageDescription')">
      <FaButton v-if="canCreate" @click="openCreate()">
        <FaIcon name="i-lucide:plus" aria-hidden="true" />
        {{ t('proxyNodeRenewal.action.create') }}
      </FaButton>
    </FaPageHeader>

    <FaPageMain class="min-w-0">
      <QsStatusSwitchToolbar
        v-model="status"
        :items="toolbarItems"
        :aria-label="t('proxyNodeRenewal.pageTitle')"
        class="mb-4"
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
        :search-placeholder="t('proxyNodeRenewal.searchPlaceholder')"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('proxyNodeRenewal.empty.own')"
        :empty-description="t('proxyNodeRenewal.empty.ownHint')"
        :action-column="{ fixed: 'right', minWidth: 176, width: 176, title: t('proxyNodeRenewal.field.action') }"
        table-class="w-max min-w-full"
        :aria-label="t('proxyNodeRenewal.pageTitle')"
        @search="search"
        @pagination-change="load"
        @retry="load"
      >
        <template #cell-nodeHost="{ row }">
          <span class="font-mono break-all">{{ proxyNodeRenewalNodeAddress(row.original.node) }}</span>
        </template>

        <template #cell-nodeSource="{ row }">
          {{ t(resolveProxyNodeRenewalSourceKey(row.original.node.source)) }}
        </template>

        <template #cell-countryName="{ row }">
          {{ resolveProxyNodeRenewalCountryLabel(row.original.node) }}
        </template>

        <template #cell-paymentQr="{ row }">
          <ImageGroup
            v-if="row.original.paymentQr"
            :items="qrCellItems(row.original)"
            :max-count="1"
            size="sm"
            tooltip-mode="native"
          />
          <span v-else class="text-muted-foreground">—</span>
        </template>

        <template #cell-paymentProof="{ row }">
          <ImageGroup
            v-if="row.original.payment?.proof"
            :items="proofCellItems(row.original)"
            :max-count="1"
            size="sm"
            tooltip-mode="native"
          />
          <span v-else class="text-muted-foreground">—</span>
        </template>

        <template #cell-renewalCostCny="{ row }">
          <AmountDisplay
            v-if="row.original.payment"
            :value="row.original.payment.renewalCostCny"
            currency="CNY"
            :currencies="currencyCatalog.currencies.value"
          />
          <span v-else class="text-muted-foreground">—</span>
        </template>

        <template #cell-status="{ row }">
          <span class="qs-type-tag px-2 py-0.5 border rounded-md" :class="proxyNodeRenewalStatusMeta(row.original.status).tagClass">
            {{ t(proxyNodeRenewalStatusMeta(row.original.status).labelKey) }}
          </span>
        </template>

        <template #cell-submittedAt="{ row }">
          <DateTimeDisplay :value="row.original.submittedAt" format="datetime" />
        </template>

        <template #actions="{ row }">
          <div class="flex flex-nowrap gap-1 items-center">
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8"
              :aria-label="`${row.renewalNo} · ${t('proxyNodeRenewal.action.copyInfo')}`"
              @click="copyRenewalInfo(row)"
            >
              {{ t('proxyNodeRenewal.action.copyInfo') }}
            </FaButton>
            <FaButton
              variant="ghost"
              size="sm"
              class="min-h-11 sm:min-h-8"
              :aria-label="`${row.renewalNo} · ${t('proxyNodeRenewal.action.view')}`"
              @click="openDetail(row)"
            >
              {{ t('proxyNodeRenewal.action.view') }}
            </FaButton>
          </div>
        </template>
      </QsGenericTable>
    </FaPageMain>

    <CreateModal
      v-model="createOpen"
      :enabled="canCreate"
      :submitting="creating"
      :error="createError || null"
      :initial-node-id="createInitialNodeId"
      :nodes="eligibleNodes"
      :nodes-loading="eligibleLoading"
      :nodes-error="eligibleError || null"
      @submit="submitCreate"
    />

    <DetailDrawer
      v-model="detailOpen"
      :renewal="detail"
      @changed="applyChanged"
    />
  </div>
</template>
