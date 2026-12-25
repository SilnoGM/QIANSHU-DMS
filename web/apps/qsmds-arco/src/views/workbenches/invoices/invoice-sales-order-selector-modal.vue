<script setup lang="ts">
import type { InvoiceSalesOrderSelection } from './invoice-sales-order.logic'
import type { SalesOrderListItemDto } from '@/api/generated/types.gen'
import { computed, onBeforeUnmount, ref, watch } from 'vue'
import { useI18n } from 'vue-i18n'
import salesOrdersApi from '@/api/modules/sales-orders'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsSearchInput from '@/components/business/QsSearchInput/index.vue'
import { buildInvoiceSalesOrderQuery, toInvoiceSalesOrderSelection } from './invoice-sales-order.logic'

/**
 * 开票申请关联销售单选择器：按开票申请人过滤候选项，只负责选择与确认。
 * 不校验金额；服务端关联接口是唯一授权与归属判定点。
 */
defineOptions({ name: 'InvoiceSalesOrderSelectorModal' })

const props = withDefaults(defineProps<{
  modelValue: boolean
  ownerUserId: string | null
  selectedOrderId?: string | null
  allowClear?: boolean
  submitting?: boolean
  error?: string | null
}>(), {
  selectedOrderId: null,
  allowClear: false,
  submitting: false,
  error: null,
})

const emit = defineEmits<{
  'update:modelValue': [value: boolean]
  'confirm': [selection: InvoiceSalesOrderSelection]
  'clear': []
}>()

const { t } = useI18n()
const PAGE_SIZE = 10

const keyword = ref('')
const page = ref(1)
const total = ref(0)
const items = ref<SalesOrderListItemDto[]>([])
const loading = ref(false)
const loadError = ref<string | null>(null)
const selection = ref<InvoiceSalesOrderSelection | null>(null)
let controller: AbortController | null = null
let requestVersion = 0

const paginationVisible = computed(() => total.value > PAGE_SIZE)
const canConfirm = computed(() => selection.value !== null && !loading.value && !props.submitting)

function reset(): void {
  controller?.abort()
  controller = null
  requestVersion += 1
  keyword.value = ''
  page.value = 1
  total.value = 0
  items.value = []
  loading.value = false
  loadError.value = null
  selection.value = null
}

async function load(): Promise<void> {
  controller?.abort()
  const request = new AbortController()
  controller = request
  const version = ++requestVersion
  loading.value = true
  loadError.value = null
  try {
    const response = await salesOrdersApi.list(
      buildInvoiceSalesOrderQuery({
        keyword: keyword.value,
        page: page.value,
        pageSize: PAGE_SIZE,
        ownerUserId: props.ownerUserId,
      }) as Parameters<typeof salesOrdersApi.list>[0],
      request.signal,
    )
    if (request.signal.aborted || version !== requestVersion) {
      return
    }
    items.value = response.data.items
    total.value = response.data.total
  }
  catch {
    if (request.signal.aborted || version !== requestVersion) {
      return
    }
    items.value = []
    total.value = 0
    loadError.value = t('invoiceRequest.link.loadFailed')
  }
  finally {
    if (version === requestVersion) {
      loading.value = false
      if (controller === request) {
        controller = null
      }
    }
  }
}

function handleSearch(value: string): void {
  keyword.value = value
  page.value = 1
  void load()
}

function changePage(nextPage: number): void {
  page.value = nextPage
  void load()
}

function select(item: SalesOrderListItemDto): void {
  if (loading.value || props.submitting) {
    return
  }
  selection.value = toInvoiceSalesOrderSelection(item)
}

function confirm(): void {
  if (!canConfirm.value || selection.value === null) {
    return
  }
  emit('confirm', selection.value)
}

function close(): void {
  emit('update:modelValue', false)
}

watch(() => props.modelValue, (open) => {
  if (open) {
    reset()
    void load()
  }
  else {
    reset()
  }
}, { immediate: true })

onBeforeUnmount(reset)
</script>

<template>
  <QsGenericModal
    :model-value="modelValue"
    :title="t('invoiceRequest.link.title')"
    :description="t('invoiceRequest.link.description')"
    size="lg"
    :submitting="submitting"
    :error="error"
    @update:model-value="emit('update:modelValue', $event)"
  >
    <div class="space-y-3">
      <QsSearchInput
        :model-value="keyword"
        :disabled="loading || submitting"
        :loading="loading"
        :placeholder="t('invoiceRequest.link.searchPlaceholder')"
        :aria-label="t('invoiceRequest.link.searchPlaceholder')"
        @update:model-value="keyword = $event"
        @search="handleSearch"
      />

      <FaAlert v-if="loadError !== null" variant="destructive" :description="loadError" />

      <div v-if="loading && items.length === 0" class="space-y-2" aria-hidden="true">
        <div v-for="index in 3" :key="index" class="p-3 border border-border rounded-xl bg-muted/40 h-16 animate-pulse motion-reduce:animate-none" />
      </div>
      <div v-else-if="loadError === null && items.length === 0" class="text-muted-foreground px-4 py-10 text-center rounded-xl bg-muted/30 flex flex-col gap-2 items-center justify-center">
        <FaIcon name="i-lucide:search-x" class="size-6" aria-hidden="true" />
        <p class="qs-type-body-medium m-0">
          {{ t('invoiceRequest.link.empty') }}
        </p>
        <p class="qs-type-meta m-0">
          {{ t('invoiceRequest.link.emptyHint') }}
        </p>
      </div>
      <ul v-else class="m-0 p-0 list-none flex flex-col gap-2" :aria-busy="loading">
        <li v-for="item in items" :key="item.id">
          <button
            type="button"
            class="p-3 border rounded-xl bg-card flex gap-3 w-full text-left items-center justify-between transition-colors cursor-pointer hover:border-primary/40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:cursor-not-allowed disabled:opacity-60"
            :class="selection?.id === item.id ? 'border-primary bg-primary/5' : 'border-border'"
            :aria-pressed="selection?.id === item.id"
            :disabled="loading || submitting"
            @click="select(item)"
          >
            <span class="min-w-0 flex flex-col gap-1">
              <span class="flex flex-wrap gap-2 items-center">
                <span class="qs-type-data-emphasis break-all">{{ item.orderNo }}</span>
                <FaTag variant="outline" class="!text-[10px]">
                  {{ t(`invoiceRequest.salesOrderStatus.${item.orderStatus}`) }}
                </FaTag>
                <FaTag v-if="item.id === selectedOrderId" variant="outline" class="!text-[10px]">
                  {{ t('invoiceRequest.link.currentLink') }}
                </FaTag>
              </span>
              <span class="qs-type-description break-words">{{ item.customerName }}</span>
              <span class="qs-type-meta flex flex-wrap gap-x-2 items-center">
                <span>{{ item.orderDate }}</span>
                <span class="text-border">·</span>
                <span>{{ item.currencyCode }} {{ item.agreedTotalAmount }}</span>
              </span>
            </span>
            <span
              class="rounded-full border shrink-0 flex size-5 items-center justify-center"
              :class="selection?.id === item.id ? 'border-primary' : 'border-muted-foreground/50'"
              aria-hidden="true"
            >
              <span v-if="selection?.id === item.id" class="rounded-full bg-primary size-2.5" />
            </span>
          </button>
        </li>
      </ul>

      <div v-if="paginationVisible" class="flex justify-center">
        <FaPagination
          :page="page"
          :size="PAGE_SIZE"
          :total="total"
          layout="prev, pager, next"
          @update:page="changePage"
        />
      </div>
      <p v-if="selection !== null" class="qs-type-meta m-0">
        {{ t('invoiceRequest.link.selected') }}<span class="text-foreground font-medium">{{ selection.orderNo }}</span>
        <span v-if="selectedOrderId !== null && selection.id === selectedOrderId">{{ t('invoiceRequest.link.selectedCurrent') }}</span>
      </p>
      <p v-else-if="selectedOrderId !== null" class="qs-type-meta m-0">
        {{ t('invoiceRequest.link.replaceHint') }}
      </p>
    </div>

    <template #footer>
      <FaButton type="button" variant="outline" :disabled="submitting" @click="close">
        {{ t('invoiceRequest.common.cancel') }}
      </FaButton>
      <FaButton
        v-if="allowClear"
        type="button"
        variant="outline"
        :disabled="submitting"
        @click="emit('clear')"
      >
        {{ t('invoiceRequest.link.clear') }}
      </FaButton>
      <FaButton type="button" :loading="submitting" :disabled="!canConfirm" @click="confirm">
        {{ t('invoiceRequest.link.confirm') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
