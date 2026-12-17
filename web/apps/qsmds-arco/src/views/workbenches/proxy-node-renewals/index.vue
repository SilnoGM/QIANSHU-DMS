<script setup lang="ts">
import type { ProxyNodeRenewalDto } from '@/api/generated/types.gen'
import type { ProxyNodeRenewalListQuery } from '@/api/modules/proxy-node-renewals'
import type { QsGenericTableColumn } from '@/components/business/QsGenericTable/logic'
import { getApiClientFailureMessage } from '@/api/errors'
import proxyNodeRenewalsApi from '@/api/modules/proxy-node-renewals'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import ImageGroup from '@/components/base/ImageGroup/index.vue'
import QsGenericTable from '@/components/business/QsGenericTable/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import {
  PROXY_NODE_RENEWAL_STATUS_FILTER_OPTIONS,
  proxyNodeRenewalNodeAddress,
  proxyNodeRenewalProofUrl,
  proxyNodeRenewalQrUrl,
  proxyNodeRenewalStatusMeta,
  resolveProxyNodeRenewalCountryLabel,
  resolveProxyNodeRenewalSourceKey,
  resolveProxyNodeRenewalSourceLabel,
  sumProxyNodeRenewalCounts,
} from '../network-ads/proxy-node-renewals/logic'

defineOptions({ name: 'FinanceProxyNodeRenewals' })

const { t } = useI18n()
const { auth } = useAppAuth()
const account = useAppAccountStore()
const router = useRouter()
const route = useRoute()
const currencyCatalog = useCurrencyCatalog()
const canRead = computed(() => auth('proxy-node-renewals:read'))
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
let controller: AbortController | null = null

const enabled = computed(() => active.value && canRead.value && route.name === 'qsFinanceRealtimeProxyNodeRenewals')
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
  { id: 'applicantSubmittedAt', accessorFn: row => row.applicant.name, title: t('proxyNodeRenewal.field.applicantAndSubmittedAt'), minWidth: 185 },
])

function qrCellItems(row: ProxyNodeRenewalDto) {
  const qr = row.paymentQr
  if (!qr) {
    return []
  }
  const src = proxyNodeRenewalQrUrl(row.id, 'finance')
  return [{ alt: t('proxyNodeRenewal.field.paymentQr'), key: qr.mediaAssetId, src, previewSrc: src, tooltip: qr.fileName }]
}

function proofCellItems(row: ProxyNodeRenewalDto) {
  const proof = row.payment?.proof ?? null
  if (!proof) {
    return []
  }
  const src = proxyNodeRenewalProofUrl(row.id, 'finance')
  return [{ alt: t('proxyNodeRenewal.field.paymentProof'), key: proof.mediaAssetId, src, previewSrc: src, tooltip: proof.fileName }]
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
    const query: ProxyNodeRenewalListQuery = {
      page: page.value,
      pageSize: pageSize.value,
      status: status.value,
      ...(keyword.value.trim().length === 0 ? {} : { keyword: keyword.value.trim() }),
    }
    const response = await proxyNodeRenewalsApi.list(query, request.signal)
    if (!request.signal.aborted && controller === request) {
      items.value = response.data.items
      total.value = response.data.total
      counts.value = sumProxyNodeRenewalCounts(response.data.statusCounts)
      if (!items.value.length && page.value > 1) {
        page.value = Math.max(1, Math.ceil(total.value / pageSize.value))
        void load()
      }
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

function openDetail(row: ProxyNodeRenewalDto): void {
  if (!enabled.value || loading.value) {
    return
  }
  void router.push({ name: 'qsFinanceRealtimeProxyNodeRenewalDetail', params: { id: row.id } })
}

watch(() => route.query.keyword, (value) => {
  keyword.value = typeof value === 'string' ? value : ''
}, { immediate: true })

watch([enabled, status, page, pageSize, () => account.authEpoch], () => {
  if (enabled.value) {
    void load()
  }
}, { immediate: true })

watch(status, () => {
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
  loading.value = false
})
onBeforeUnmount(() => {
  active.value = false
  controller?.abort()
  controller = null
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('proxyNodeRenewal.financePageTitle')" :description="t('proxyNodeRenewal.financePageDescription')" />

    <FaPageMain class="min-w-0">
      <QsStatusSwitchToolbar
        v-model="status"
        :items="toolbarItems"
        :aria-label="t('proxyNodeRenewal.financePageTitle')"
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
        :search-placeholder="t('proxyNodeRenewal.financeSearchPlaceholder')"
        :page-size-options="[20, 50, 100]"
        :empty-title="t('proxyNodeRenewal.empty.all')"
        :empty-description="t('proxyNodeRenewal.empty.allHint')"
        :action-column="{ fixed: 'right', minWidth: 84, width: 84, title: t('proxyNodeRenewal.field.action') }"
        table-class="w-max min-w-full"
        :aria-label="t('proxyNodeRenewal.financePageTitle')"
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

        <template #cell-applicantSubmittedAt="{ row }">
          <div class="flex flex-col gap-0.5">
            <QsPersonDisplay
              :display-name="row.original.applicant.name"
              size="sm"
              :avatar-url="row.original.applicant.avatarUrl"
            />
            <span class="qs-type-meta text-muted-foreground tabular-nums">
              <DateTimeDisplay :value="row.original.submittedAt" format="datetime" />
            </span>
          </div>
        </template>

        <template #actions="{ row }">
          <FaButton
            variant="ghost"
            size="sm"
            class="min-h-11 sm:min-h-8"
            :aria-label="`${row.renewalNo} · ${t('proxyNodeRenewal.action.view')}`"
            @click="openDetail(row)"
          >
            {{ t('proxyNodeRenewal.action.view') }}
          </FaButton>
        </template>
      </QsGenericTable>
    </FaPageMain>
  </div>
</template>
