<script setup lang="ts">
import type { FundChangeCategoryFilter } from './sales-order-fund-change.logic'
import type {
  SalesOrderFundChangeItemDto,
  SalesOrderFundChangePageDto,
} from '@/api/generated/types.gen'
import type { CurrencyDescriptor } from '@/components/base/currency'
import type { QsStatusSwitchItem } from '@/components/business/QsStatusSwitchToolbar/types'

import salesOrdersApi from '@/api/modules/sales-orders'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { getSalesOrderApiFailure, isSalesOrderAbortError } from './sales-order-create.logic'
import {
  buildFundChangeQuery,
  buildHiddenCategoryMessage,
  describeFundChangeAccountSummary,
  describeFundChangeCategory,
  describeFundChangeDirection,
  describeFundChangeReversal,
  describeFundChangeSourceRole,
  FUND_CHANGE_CATEGORY_OPTIONS,
  resolveFundChangeAmountTone,
  resolveFundChangeTone,
} from './sales-order-fund-change.logic'

defineOptions({ name: 'SalesOrderFundChangeTab' })

const props = defineProps<{
  active: boolean
  currencies: readonly CurrencyDescriptor[]
  issuerDisplayName?: string
  orderId: string
}>()

const PAGE_SIZE = 20
const data = shallowRef<SalesOrderFundChangePageDto | null>(null)
const items = shallowRef<readonly SalesOrderFundChangeItemDto[]>([])
const page = ref(1)
const total = ref(0)
const loading = ref(false)
const loadingMore = ref(false)
const loaded = ref(false)
const loadError = ref('')
const category = ref<FundChangeCategoryFilter>('ALL')
const expanded = ref<ReadonlySet<string>>(new Set())
let controller: AbortController | null = null

const hiddenMessage = computed(() => data.value === null
  ? null
  : buildHiddenCategoryMessage(data.value.hiddenCategories))
const personalTone = computed(() => data.value === null
  ? 'neutral'
  : resolveFundChangeAmountTone(data.value.totals.personal.netCny))
const businessTone = computed(() => data.value === null
  ? 'neutral'
  : resolveFundChangeAmountTone(data.value.totals.business.netCny))
const showLoadMore = computed(() => items.value.length < total.value)
const totalCategoryCount = computed(() => {
  const counts = data.value?.categoryCounts
  return counts === undefined
    ? 0
    : Object.values(counts).reduce((sum, value) => sum + value, 0)
})

function categoryCount(value: FundChangeCategoryFilter): number {
  if (value === 'ALL') {
    return totalCategoryCount.value
  }
  return data.value?.categoryCounts[value] ?? 0
}

function categoryDisabled(value: FundChangeCategoryFilter): boolean {
  if (value === 'ALL') {
    return false
  }
  return data.value?.hiddenCategories.includes(value) ?? false
}

const categoryItems = computed<QsStatusSwitchItem[]>(() => FUND_CHANGE_CATEGORY_OPTIONS.map((option) => {
  const count = categoryCount(option.value)
  return {
    value: option.value,
    label: option.label,
    ...(count > 0 ? { count } : {}),
    disabled: categoryDisabled(option.value),
  }
}))

const categoryModel = computed({
  get: () => category.value,
  set: (value: string) => {
    setCategory(value as FundChangeCategoryFilter)
  },
})

function toneClass(tone: 'positive' | 'negative' | 'neutral'): string {
  return tone === 'positive' ? '!text-primary' : tone === 'negative' ? '!text-destructive' : ''
}

function entryTone(entry: SalesOrderFundChangeItemDto['entries'][number]): 'positive' | 'negative' {
  return entry.direction === 'CREDIT' ? 'positive' : 'negative'
}

function directionAccent(direction: SalesOrderFundChangeItemDto['direction']): string {
  return direction === 'IN'
    ? 'bg-primary/70'
    : direction === 'OUT' ? 'bg-destructive/70' : 'bg-border'
}

function sourceText(item: SalesOrderFundChangeItemDto): string {
  return item.source?.headline ?? item.businessNo ?? item.batchNo
}

function batchText(item: SalesOrderFundChangeItemDto): string {
  return item.businessNo === null
    ? `批次 ${item.batchNo}`
    : `批次 ${item.batchNo} · ${item.businessNo}`
}

function reset(): void {
  controller?.abort()
  controller = null
  data.value = null
  items.value = []
  page.value = 1
  total.value = 0
  loading.value = false
  loadingMore.value = false
  loaded.value = false
  loadError.value = ''
  expanded.value = new Set()
}

async function load(resetPage: boolean, targetPage: number = page.value): Promise<void> {
  if (props.orderId === '') {
    return
  }
  const requestPage = resetPage ? 1 : targetPage
  controller?.abort()
  const request = new AbortController()
  controller = request
  if (resetPage) {
    page.value = 1
    items.value = []
    data.value = null
    loaded.value = false
    loading.value = true
    loadingMore.value = false
  }
  else {
    loadingMore.value = true
  }
  loadError.value = ''
  try {
    const response = await salesOrdersApi.fundChanges(
      props.orderId,
      buildFundChangeQuery(category.value, requestPage, PAGE_SIZE),
      request.signal,
    )
    if (request.signal.aborted) {
      return
    }
    data.value = response.data
    total.value = response.data.total
    items.value = resetPage
      ? response.data.items
      : [...items.value, ...response.data.items]
    page.value = requestPage
    loaded.value = true
  }
  catch (failure) {
    if (request.signal.aborted || isSalesOrderAbortError(failure)) {
      return
    }
    const parsed = getSalesOrderApiFailure(failure)
    loadError.value = parsed.requestId === undefined
      ? parsed.message
      : `${parsed.message}（requestId: ${parsed.requestId}）`
  }
  finally {
    if (controller === request) {
      controller = null
      loading.value = false
      loadingMore.value = false
    }
  }
}

function loadMore(): void {
  if (!showLoadMore.value || loading.value || loadingMore.value) {
    return
  }
  // 页码只在请求成功后推进；失败重试不会跳过当前页。
  void load(false, page.value + 1)
}

function setCategory(value: FundChangeCategoryFilter): void {
  if (category.value === value) {
    return
  }
  category.value = value
  if (props.active) {
    void load(true)
  }
}

function isExpanded(batchId: string): boolean {
  return expanded.value.has(batchId)
}

function toggle(batchId: string): void {
  const next = new Set(expanded.value)
  if (next.has(batchId)) {
    next.delete(batchId)
  }
  else {
    next.add(batchId)
  }
  expanded.value = next
}

watch(() => props.active, (active) => {
  if (active && !loaded.value && !loading.value) {
    void load(true)
  }
  if (!active && controller !== null) {
    controller.abort()
    controller = null
    loading.value = false
    loadingMore.value = false
  }
}, { immediate: true })

watch(() => props.orderId, () => {
  reset()
  if (props.active) {
    void load(true)
  }
})

onBeforeUnmount(reset)
</script>

<template>
  <div class="space-y-4">
    <FaAlert v-if="loadError" variant="destructive" :description="loadError" />

    <div v-if="loading" class="space-y-3" aria-hidden="true">
      <div class="rounded-xl bg-muted h-28 motion-safe:animate-pulse motion-reduce:animate-none" />
      <div class="rounded-xl bg-muted h-20 motion-safe:animate-pulse motion-reduce:animate-none" />
      <div class="rounded-xl bg-muted h-32 motion-safe:animate-pulse motion-reduce:animate-none" />
    </div>

    <template v-else-if="data">
      <div class="gap-3 grid sm:grid-cols-2">
        <section class="px-4 py-4 border border-primary/25 rounded-xl bg-primary/5 space-y-2">
          <p class="qs-type-compact-label">
            本单出单人个人账户净额
          </p>
          <AmountDisplay
            :value="data.totals.personal.netCny"
            currency="CNY"
            :currencies="currencies"
            :show-code="false"
            class="!text-2xl !font-semibold"
            :class="toneClass(personalTone)"
          />
          <p class="qs-type-meta flex flex-wrap gap-x-1.5 items-baseline">
            <span>入账</span>
            <AmountDisplay :value="data.totals.personal.inflowCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
            <span class="text-border">·</span>
            <span>出账</span>
            <AmountDisplay :value="data.totals.personal.outflowCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
          </p>
          <p class="qs-type-meta leading-relaxed">
            仅统计{{ issuerDisplayName ?? '本单出单人' }}本人账户；不含公司账户、备货采购整单付款、原单转出参考。
            <template v-if="!data.totals.personal.hasEntries">
              本单暂无出单人本人账户分录。
            </template>
          </p>
        </section>

        <section class="px-4 py-4 rounded-xl bg-muted/40 space-y-2">
          <p class="qs-type-compact-label">
            业务资金净额
          </p>
          <AmountDisplay
            :value="data.totals.business.netCny"
            currency="CNY"
            :currencies="currencies"
            :show-code="false"
            class="!text-2xl !font-semibold"
            :class="toneClass(businessTone)"
          />
          <p class="qs-type-meta flex flex-wrap gap-x-1.5 items-baseline">
            <span>入账</span>
            <AmountDisplay :value="data.totals.business.inflowCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
            <span class="text-border">·</span>
            <span>出账</span>
            <AmountDisplay :value="data.totals.business.outflowCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-xs" />
          </p>
          <p class="qs-type-meta leading-relaxed">
            含公司账户及其他账户；不含备货采购整单付款、原单转出参考。资金口径不等同于毛利。
          </p>
        </section>
      </div>

      <FaAlert
        v-if="hiddenMessage"
        variant="default"
        icon="i-lucide:triangle-alert"
        :description="hiddenMessage"
      />

      <QsStatusSwitchToolbar
        v-model="categoryModel"
        :items="categoryItems"
        aria-label="业务类别筛选"
      />

      <div class="space-y-3">
        <article
          v-for="item in items"
          :key="item.batchId"
          class="border border-border rounded-xl bg-card transition-colors relative overflow-hidden"
          :class="isExpanded(item.batchId) ? 'border-primary/30' : ''"
        >
          <span
            aria-hidden="true"
            class="w-1 inset-y-0 left-0 absolute"
            :class="directionAccent(item.direction)"
          />
          <div class="px-4 py-3.5 space-y-2">
            <div class="flex flex-wrap gap-3 items-start justify-between">
              <div class="min-w-0 space-y-1">
                <div class="flex flex-wrap gap-1.5 items-center">
                  <DateTimeDisplay :value="item.postedAt" class="!text-xs !text-muted-foreground" />
                  <FaTag variant="outline" class="!text-[10px]">
                    {{ describeFundChangeCategory(item.category) }}
                  </FaTag>
                  <FaTag v-if="item.sourceRole !== 'GENERAL'" variant="outline" class="!text-[10px]">
                    {{ describeFundChangeSourceRole(item.sourceRole) }}
                  </FaTag>
                  <FaTag
                    v-if="describeFundChangeReversal(item.reversalStatus)"
                    variant="outline"
                    class="text-amber-700 border-amber-500/30 bg-amber-500/10 !text-[10px] dark:text-amber-300"
                  >
                    {{ describeFundChangeReversal(item.reversalStatus) }}
                  </FaTag>
                </div>
                <p class="qs-type-body-medium break-words">
                  {{ item.summary }}
                </p>
                <p class="qs-type-meta min-w-0 truncate" :title="sourceText(item)">
                  {{ sourceText(item) }}
                </p>
                <p class="qs-type-meta min-w-0 truncate" :title="batchText(item)">
                  {{ batchText(item) }}
                </p>
              </div>
              <div class="text-right space-y-1">
                <AmountDisplay
                  :value="item.signedAmountCny"
                  currency="CNY"
                  :currencies="currencies"
                  :show-code="false"
                  class="!text-base !font-semibold"
                  :class="toneClass(resolveFundChangeTone(item.direction))"
                />
                <p class="qs-type-meta">
                  {{ describeFundChangeDirection(item.direction) }} · {{ describeFundChangeAccountSummary(item.accountSummary) }}
                </p>
                <FaButton
                  v-if="item.entries.length > 0"
                  type="button"
                  variant="ghost"
                  size="sm"
                  class="!text-xs !px-2 !h-7"
                  :aria-expanded="isExpanded(item.batchId)"
                  @click="toggle(item.batchId)"
                >
                  <FaIcon
                    :name="isExpanded(item.batchId) ? 'i-lucide:chevron-up' : 'i-lucide:chevron-down'"
                    class="size-3.5"
                    aria-hidden="true"
                  />
                  {{ isExpanded(item.batchId) ? '收起' : `展开（${item.entries.length}）` }}
                </FaButton>
              </div>
            </div>

            <div v-if="isExpanded(item.batchId)" class="p-3 rounded-lg bg-muted/25 space-y-3">
              <section class="space-y-2">
                <div class="flex items-center justify-between">
                  <p class="qs-type-compact-label">
                    账户分录
                  </p>
                  <span class="qs-type-meta">{{ item.entries.length }} 条</span>
                </div>
                <div class="border border-border/70 rounded-lg bg-background/70 overflow-hidden divide-border/60 divide-y">
                  <div class="px-3 py-2 border-b border-border/60 bg-muted/30 gap-3 grid-cols-[minmax(0,1fr)_4.5rem_7.5rem] hidden items-center sm:grid">
                    <span class="qs-type-meta">账户</span>
                    <span class="qs-type-meta">方向</span>
                    <span class="qs-type-meta text-right">金额</span>
                  </div>
                  <div
                    v-for="entry in item.entries"
                    :key="entry.entryId"
                    class="px-3 py-2 flex flex-wrap gap-2 items-center justify-between sm:gap-3 sm:grid sm:grid-cols-[minmax(0,1fr)_4.5rem_7.5rem]"
                  >
                    <QsPersonDisplay
                      v-if="entry.accountTarget === 'USER'"
                      :display-name="entry.accountDisplayName ?? '未知用户'"
                      :avatar-url="entry.accountAvatarUrl"
                      size="sm"
                    />
                    <span v-else class="qs-type-description">公司账户</span>
                    <span class="qs-type-meta">
                      {{ entry.direction === 'CREDIT' ? '入账' : '出账' }}
                    </span>
                    <AmountDisplay
                      :value="entry.amount"
                      currency="CNY"
                      :currencies="currencies"
                      :show-code="false"
                      class="!text-sm sm:justify-self-end"
                      :class="toneClass(entryTone(entry))"
                    />
                  </div>
                </div>
              </section>

              <section v-if="item.source?.details.length" class="space-y-2">
                <p class="qs-type-compact-label">
                  来源信息
                </p>
                <dl class="gap-x-6 gap-y-1.5 grid sm:grid-cols-2">
                  <div
                    v-for="detail in item.source.details"
                    :key="detail.label"
                    class="flex gap-2 min-w-0 items-baseline"
                  >
                    <dt class="qs-type-meta shrink-0">
                      {{ detail.label }}
                    </dt>
                    <dd class="qs-type-description min-w-0 break-words">
                      {{ detail.value }}
                    </dd>
                  </div>
                </dl>
              </section>

              <div v-if="item.note" class="px-3 py-2 rounded-md bg-muted/60 flex gap-2 items-start">
                <FaIcon name="i-lucide:info" class="text-muted-foreground mt-0.5 shrink-0 size-3.5" aria-hidden="true" />
                <span class="qs-type-meta">{{ item.note }}</span>
              </div>
              <div
                v-if="item.reversalStatus !== 'NONE' && item.reversalReason"
                class="text-amber-700 px-3 py-2 rounded-md bg-amber-500/10 flex gap-2 items-start dark:text-amber-300"
              >
                <FaIcon name="i-lucide:triangle-alert" class="mt-0.5 shrink-0 size-3.5" aria-hidden="true" />
                <span class="qs-type-meta">冲正原因：{{ item.reversalReason }}</span>
              </div>
            </div>
          </div>
        </article>

        <p v-if="items.length === 0" class="qs-type-description px-4 py-6 text-center rounded-xl bg-muted/40">
          本单暂无资金账户变动。
        </p>

        <div v-if="showLoadMore" class="flex justify-center">
          <FaButton type="button" variant="outline" size="sm" :loading="loadingMore" @click="loadMore">
            加载更多
          </FaButton>
        </div>
      </div>

      <section
        v-if="data.references.sharedPurchases.length > 0 || data.references.originTransfers.length > 0"
        class="border border-border rounded-xl bg-card divide-border divide-y"
      >
        <div v-if="data.references.sharedPurchases.length > 0" class="px-4 py-3.5 space-y-2">
          <h4 class="qs-type-compact-title">
            备货采购整单付款（不计入本单净额）
          </h4>
          <div
            v-for="reference in data.references.sharedPurchases"
            :key="reference.purchaseOrderNo"
            class="flex flex-wrap gap-2 items-baseline justify-between"
          >
            <span class="qs-type-description min-w-0 truncate">
              {{ reference.purchaseOrderNo }}
              <span class="qs-type-meta">· {{ reference.paymentCount }} 笔 · 最近 </span>
              <DateTimeDisplay :value="reference.latestPaidAt" class="!text-xs !text-muted-foreground" />
            </span>
            <AmountDisplay :value="reference.paidAmountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
          </div>
          <p class="qs-type-meta">
            备货采购单可能跨多个销售单共用，金额仅作参考，不计入本单任何净额。
          </p>
        </div>

        <div v-if="data.references.originTransfers.length > 0" class="px-4 py-3.5 space-y-2">
          <h4 class="qs-type-compact-title">
            原单转出参考（不计入本单账户）
          </h4>
          <div
            v-for="reference in data.references.originTransfers"
            :key="reference.issuerDisplayName"
            class="flex flex-wrap gap-2 items-baseline justify-between"
          >
            <span class="qs-type-description min-w-0 truncate">
              {{ reference.issuerDisplayName }}
              <span class="qs-type-meta">· {{ reference.count }} 笔</span>
            </span>
            <AmountDisplay :value="reference.amountCny" currency="CNY" :currencies="currencies" :show-code="false" class="!text-sm" />
          </div>
          <p class="qs-type-meta">
            来自本单结算的分摊结果，仅展示原单出单人姓名与金额，不展示其账户流水。
          </p>
        </div>
      </section>
    </template>

    <p v-else-if="!loading && !loadError" class="qs-type-description px-4 py-6 text-center rounded-xl bg-muted/40">
      本单暂无资金账户变动。
    </p>
  </div>
</template>
