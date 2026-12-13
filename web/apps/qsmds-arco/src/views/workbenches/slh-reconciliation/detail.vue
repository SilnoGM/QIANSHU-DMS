<script setup lang="ts">
import type {
  SlhReconciliationBillAmountRow,
} from './detail.logic'
import type { SlhReconciliationBatchDetailDto } from '@/api/generated/types.gen'
import type { SalesOrderRecordsOrderRef } from '@/views/operations/sales-orders/sales-order-records-modal.logic'
import exchangeRatesApi from '@/api/modules/exchange-rates'
import slhBillsApi from '@/api/modules/slh-bills'
import slhReconciliationBatchesApi from '@/api/modules/slh-reconciliation-batches'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsReconciliationLineSwitcher from '@/components/business/QsReconciliationLineSwitcher/index.vue'
import { useCurrencyCatalog } from '@/currency-catalog/use-currency-catalog'
import { resolveStatusTagToneClass } from '@/utils/status-tag-tone'
import SalesOrderRecordsModal from '@/views/operations/sales-orders/sales-order-records-modal.vue'
import { containerFailure } from '../containers/use-container-resource'
import SlhReconciliationAutoReconcileModal from './auto-reconcile-modal.vue'
import {
  buildSlhReconciliationBillLinePanel,
  buildSlhReconciliationCompleteSteps,
  buildSlhReconciliationCompletionPreview,
  buildSlhReconciliationFocusValues,
  buildSlhReconciliationInFlightNotice,
  buildSlhReconciliationInquiryText,
  buildSlhReconciliationLineItems,
  buildSlhReconciliationLoadingItemPanel,
  buildSlhReconciliationOrderSections,
  isSlhReconciliationMemberReconciled,
  resolveSlhReconciliationSelectedMember,
  SLH_RECONCILIATION_LINE_TONES,
} from './detail.logic'
import SlhReconciliationExceptionModal from './exception-modal.vue'
import SlhReconciliationOverflowText from './overflow-text.vue'
import SlhReconciliationPostReconciledModal from './post-reconciled-modal.vue'
import SlhReconciliationRecordsModal from './records-modal.vue'
import SlhReconciliationSettleModal from './settle-modal.vue'
import SlhOrderFlipCard from './slh-order-flip-card.vue'
import SlhOrderSection from './slh-order-section.vue'
import {
  resolveSlhReconciliationBatchLabelKey,
  resolveSlhReconciliationBatchTone,
  resolveSlhReconciliationCompleteBlockLabelKey,
  resolveSlhReconciliationCompleteBlockReason,
  resolveSlhReconciliationSettleBlockLabelKey,
  resolveSlhReconciliationSettleBlockReason,
} from './status.logic'

/**
 * 批次详情页：切换器自带面板，用来浏览创建时冻结的明细行；切换器下方是「核对焦点」——
 * 三个跨域金额（实际待收款 / 装柜代收货款 / 账单代收货款）并列展示供人工比对，只展示不判定；
 * 再往下三块面板横向排布，分别展示选中行的销售/采购信息、装柜明细行信息与账单明细行信息。
 * 头部辅助文字给出批次状态、批次编号与账单基础信息；底部承接「完成批次对账」动作。
 */
defineOptions({ name: 'QsFinanceBillReconciliationSlhReconciliationDetail' })
const { t } = useI18n()
const route = useRoute()
const toast = useQsToast()
const currencyCatalog = useCurrencyCatalog()
const batchId = computed(() => String(route.params.id ?? ''))
const batch = shallowRef<SlhReconciliationBatchDetailDto | null>(null)
const loading = ref(false)
const loadError = ref('')
const completeOpen = ref(false)
/** 批次含「已入账代收冲正」时，服务端要求显式确认作废原 COD 收款；错误驱动重开确认弹窗。 */
const postedCorrectionAckRequired = ref(false)
const postedCorrectionAck = ref(false)
/** 自动对账弹窗：打开后先预检，确认才写结算；不自动完成批次。 */
const autoReconcileOpen = ref(false)
const canAutoReconcile = computed(() => batch.value?.status === 'IN_PROGRESS')
/** 入账已核对项：把已核对且未入账的订单组提前入账，并同步刷新详情。 */
const postReconciledOpen = ref(false)
const canPostReconciled = computed(() => (
  batch.value?.status === 'IN_PROGRESS'
  && (batch.value?.members ?? []).some(member => member.reconciledAt !== null && member.fundPostedAt === null)
))
/** 完成进行中：既驱动头部按钮的加载态，也用于挡住重入。 */
const completeLoading = ref(false)
/** 「对账信息」弹窗：开关与打开时取到的两个汇率（系统当前 / 账单内置）。 */
const settleOpen = ref(false)
const settleSystemRate = ref<string | null>(null)
const settleBillRate = ref<string | null>(null)
/** 完成失败的错误提示比默认提示停得久一点：失败原因常常要读几行，别还没看清就消失。 */
const ACTION_ERROR_TOAST_DURATION = 8_000
/** 选中行由页面持有：切换器只发 update:modelValue，行数据与后续核对动作都跟着它走。 */
const selectedLineId = ref<string | null>(null)
let controller: AbortController | null = null
/** 完成批次的请求控制器与批次读取分开：刷新不能中断一次在途的入账，反之亦然。 */
let completeController: AbortController | null = null

/** 纯函数只要求最小翻译签名；带参数时显式展开，与弹窗里的既有写法一致。 */
function translate(key: string, params?: Record<string, unknown>) {
  return params === undefined ? t(key) : t(key, params)
}

/** 三步叙事，只有最后一步真正发出请求（口径见 detail.logic 的 buildSlhReconciliationCompleteSteps）。 */
const completeSteps = computed(() => buildSlhReconciliationCompleteSteps(translate, runCompletion))

/**
 * 完成批次的门禁：批次已结束、或还有未核对的明细行时都不让完成。
 * 未通过时按钮看起来不可用，但仍可点击——点了给一句轻提示说明原因，而不是无声无息。
 * 批次还没读到时是例外：按钮真禁用（页面上已有错误与重试，不必再解释）。
 */
const completeBlockReason = computed(() => (
  batch.value === null ? null : resolveSlhReconciliationCompleteBlockReason(batch.value)
))
const canComplete = computed(() => batch.value !== null && completeBlockReason.value === null)
const allMembers = computed(() => batch.value?.members ?? [])
/** 已入账行默认隐藏；打开「显示已入账」后进入切换器与焦点面板，但只读。 */
const showPostedMembers = ref(false)
const members = computed(() => showPostedMembers.value ? allMembers.value : allMembers.value.filter(member => member.fundPostedAt === null))
/** 已入账行数量：决定「显示已入账」开关是否出现。 */
const postedMemberCount = computed(() => allMembers.value.filter(member => (member.fundPostedAt ?? null) !== null).length)
/** 图标开关的无障碍名称与悬浮提示：图标本身不进无障碍树。 */
const togglePostedLinesLabel = computed(() => t(showPostedMembers.value
  ? 'slhReconciliation.detail.hidePostedLines'
  : 'slhReconciliation.detail.showPostedLines'))
/** 未入账行：完成预检与入账入口只看这一集合，不受「显示已入账」开关影响。 */
const unpostedMembers = computed(() => allMembers.value.filter(member => member.fundPostedAt === null))
/** 完成前的只读金额预检：按订单汇总三分量与完成后预计待收，不参与门禁；已入账行不再重复计入。 */
const completionPreview = computed(() => (
  batch.value === null ? null : buildSlhReconciliationCompletionPreview(unpostedMembers.value)
))
const membersEmptyMessageKey = computed(() => {
  if (allMembers.value.length === 0) {
    return 'slhReconciliation.detail.membersEmpty'
  }
  return batch.value?.status === 'COMPLETED'
    ? 'slhReconciliation.detail.membersAllPostedCompleted'
    : 'slhReconciliation.detail.membersAllPosted'
})
const lineSwitcherItems = computed(() => buildSlhReconciliationLineItems(members.value, translate))
const selectedMember = computed(() => resolveSlhReconciliationSelectedMember(members.value, selectedLineId.value))
/** 当前行是否已入账：已入账行只能查看核对记录，不能再核对、修正或撤销挂起。 */
const selectedMemberPosted = computed(() => (selectedMember.value?.fundPostedAt ?? null) !== null)
/** 关闭「显示已入账」时，若当前选中的正是已入账行，切回第一条未入账行。 */
watch(showPostedMembers, (visible) => {
  if (visible) {
    return
  }
  const current = allMembers.value.find(member => member.lineId === selectedLineId.value)
  if (current !== undefined && (current.fundPostedAt ?? null) !== null) {
    selectedLineId.value = members.value.at(0)?.lineId ?? null
  }
})
/** 核对焦点与三块面板的字段清单都跟着选中行走；均为纯函数结果，不额外请求数据。 */
const focusValues = computed(() => (
  selectedMember.value === null ? [] : buildSlhReconciliationFocusValues(selectedMember.value, translate)
))
/** 焦点三卡之外的在途收款提示：不改卡片口径，只解释实际待收为什么偏高。 */
const inFlightNotice = computed(() => (
  selectedMember.value === null ? null : buildSlhReconciliationInFlightNotice(selectedMember.value)
))
const orderSections = computed(() => (
  selectedMember.value === null ? [] : buildSlhReconciliationOrderSections(selectedMember.value, translate)
))
/**
 * 调货行：当前乙销售区块单独构建，原甲销售/采购沿用 orderSections。
 * 只有甲 ≠ 乙且乙存在时才进入翻转卡；普通行继续走原有双区块卡片。
 */
const currentSalesSections = computed(() => {
  const member = selectedMember.value
  const current = member?.currentSalesOrder ?? null
  if (member === null || current === null || member.salesOrder === null || member.salesOrder === undefined
    || member.salesOrder.id === current.id) {
    return []
  }
  return buildSlhReconciliationOrderSections(
    { ...member, salesOrder: current },
    translate,
  )
})
const isTransferred = computed(() => currentSalesSections.value.length > 0)
const currentSalesSection = computed(() => currentSalesSections.value[0] ?? null)
const originSalesSection = computed(() => {
  const section = orderSections.value[0]
  if (section === undefined) {
    return null
  }
  // 背面是来源单，不再承担核对焦点的流光；正面当前乙才是焦点。
  return {
    id: section.id,
    label: section.label,
    salesOrderId: section.salesOrderId,
    orderNo: section.orderNo,
    states: section.states,
    fields: section.fields,
    amountFields: section.amountFields,
  }
})
const purchaseSection = computed(() => orderSections.value[1] ?? null)
const transferRecord = computed(() => selectedMember.value?.transferRecord ?? null)
const originOrderNo = computed(() => selectedMember.value?.salesOrder?.orderNo ?? null)
const currentOrderNo = computed(() => selectedMember.value?.currentSalesOrder?.orderNo ?? null)
const loadingItemPanel = computed(() => (
  selectedMember.value === null ? null : buildSlhReconciliationLoadingItemPanel(selectedMember.value, translate)
))
const billLinePanel = computed(() => (
  selectedMember.value === null ? null : buildSlhReconciliationBillLinePanel(selectedMember.value, translate)
))
/** 账单面板金额行的字号与颜色：总额大号加粗、代收货款大号加粗且蓝、台币杂费橙红。 */
function billAmountClass(row: SlhReconciliationBillAmountRow): string {
  if (row.emphasis === 'total') {
    return '!text-xl !font-semibold'
  }
  if (row.emphasis === 'cod') {
    return '!text-xl !font-semibold !text-sky-700 dark:!text-sky-300'
  }
  return row.emphasis === 'warning' ? '!text-amber-700 dark:!text-amber-300' : ''
}

/**
 * 成员变化后收敛选中值：仍在清单里就保持，否则退回第一条，批次为空时清空。
 * 切换器不擅自改模型值，选中项的校正属于页面职责。
 */
watch(members, (list) => {
  if (selectedLineId.value !== null && list.some(member => member.lineId === selectedLineId.value)) {
    return
  }
  selectedLineId.value = list.at(0)?.lineId ?? null
}, { immediate: true })

/** 差异处置的两项窄权限：财务默认拥有，其他角色看不到对应修正入口。 */
const { auth } = useAppAuth()
const canFixLoading = computed(() => auth('slh-reconciliation:fix-loading-item'))
const canAdjustSales = computed(() => auth('slh-reconciliation:adjust-sales-amount'))

/** 订单收款弹窗：从销售段的「实际已收款」进入，弹窗按销售单 ID 自行加载收款明细。 */
const paymentsModalVisible = ref(false)
const paymentsOrder = ref<SalesOrderRecordsOrderRef | null>(null)

function openOrderPayments(salesOrderId: string): void {
  const member = selectedMember.value
  const candidate = [member?.currentSalesOrder, member?.salesOrder]
    .find(order => order?.id === salesOrderId) ?? null
  paymentsOrder.value = {
    id: salesOrderId,
    orderNo: candidate?.orderNo ?? t('slhBill.valueMissing'),
    customerName: candidate?.customerName ?? '',
  }
  paymentsModalVisible.value = true
}

async function load(): Promise<void> {
  controller?.abort()
  const current = new AbortController()
  controller = current
  loading.value = true
  loadError.value = ''
  try {
    const response = await slhReconciliationBatchesApi.get(batchId.value, current.signal)
    if (current.signal.aborted) {
      return
    }
    batch.value = response.data
  }
  catch (failure) {
    if (!current.signal.aborted) {
      batch.value = null
      loadError.value = containerFailure(failure).message
    }
  }
  finally {
    if (controller === current) {
      loading.value = false
    }
  }
}

/** 点完成：门禁未过时只说明原因（按钮仍是软禁用态，可点但看起来不可用）。 */
function requestComplete(): void {
  if (completeBlockReason.value !== null) {
    toast.info(t(resolveSlhReconciliationCompleteBlockLabelKey(completeBlockReason.value), {
      count: Math.max(
        (batch.value?.memberCount ?? 0)
        - (batch.value?.reconciledMemberCount ?? 0)
        - (batch.value?.heldMemberCount ?? 0),
        0,
      ),
    }))
    return
  }
  postedCorrectionAckRequired.value = false
  postedCorrectionAck.value = false
  completeOpen.value = true
}

const SYSTEM_RATE_CURRENCY_CODE = 'TWD'

/** 当前系统汇率（顺联航账单的台币口径）：取不到（无权限/失败）返回 null，由调用方决定怎么退化。 */
async function resolveSystemForeignUnitsPerCny(): Promise<string | null> {
  try {
    const response = await exchangeRatesApi.list(new AbortController().signal)
    return response.data.items
      .find(item => item.currency.code === SYSTEM_RATE_CURRENCY_CODE)
      ?.currentRate
      ?.foreignUnitsPerCny ?? null
  }
  catch {
    return null
  }
}

/** 账单内置汇率：批次详情不带，打开弹窗时按账单 id 取一次账单详情。 */
async function resolveBillForeignUnitsPerCny(): Promise<string | null> {
  const billId = batch.value?.bill.id
  if (billId === undefined) {
    return null
  }
  try {
    const response = await slhBillsApi.get(billId, new AbortController().signal)
    // 账单详情把汇率收在 rate 里：内嵌汇率可能为 null（账单公式没自带汇率）。
    return response.data.rate?.embeddedForeignUnitsPerCny ?? null
  }
  catch {
    return null
  }
}

/** 「本行核对正确」：打开两步的「对账信息」弹窗（只算汇率与两个金额，不落库）。 */
async function openSettleModal(): Promise<void> {
  if (selectedMember.value === null) {
    return
  }
  const [systemRate, billRate] = await Promise.all([
    resolveSystemForeignUnitsPerCny(),
    resolveBillForeignUnitsPerCny(),
  ])
  settleSystemRate.value = systemRate
  settleBillRate.value = billRate
  settleOpen.value = true
}

/**
 * 切换器换行：切到已核对的明细时提示一下，避免误以为这行还没核对过。
 * 打开页面时的自动选中不经过这里，因此不会跟着弹提示。
 */
function selectLine(lineId: string | null): void {
  if (lineId === selectedLineId.value) {
    return
  }
  selectedLineId.value = lineId
  const member = resolveSlhReconciliationSelectedMember(members.value, lineId)
  if (member !== null && isSlhReconciliationMemberReconciled(member)) {
    toast.info(t('slhReconciliation.detail.reconciledNotice'))
  }
}

/** 已核对过的行先问一句是否重新核对，避免无意覆盖既有留痕。 */
const recheckOpen = ref(false)
/** 差异处置：已核对的行先确认作废本行核对，再打开处置弹窗。 */
const exceptionOpen = ref(false)
const revertOpen = ref(false)
/** 可解释放行的备注：处置弹窗交回后随结算一起提交。 */
const settleDifferenceNote = ref<string | null>(null)
/**
 * 点「本行核对正确」：先过订单状态门禁（销售需待对账且已签收已付清、采购需已完成），
 * 未通过只给一句轻提示；通过后已核对的行再问是否重新核对，其余直接打开对账信息弹窗。
 */
function requestSettle(): void {
  const member = selectedMember.value
  if (member === null) {
    return
  }
  const blockReason = resolveSlhReconciliationSettleBlockReason(member)
  if (blockReason !== null) {
    toast.info(t(resolveSlhReconciliationSettleBlockLabelKey(blockReason)))
    return
  }
  if (isSlhReconciliationMemberReconciled(member)) {
    recheckOpen.value = true
    return
  }
  void openSettleModal()
}

async function confirmRecheck(): Promise<void> {
  recheckOpen.value = false
  await openSettleModal()
}

/** 「本行核对有误」：已核对行先确认撤销核对，未核对行直接打开差异处置。 */
function requestReconcileWrong(): void {
  const member = selectedMember.value
  if (member === null) {
    return
  }
  settleDifferenceNote.value = null
  if (isSlhReconciliationMemberReconciled(member)) {
    revertOpen.value = true
    return
  }
  exceptionOpen.value = true
}

/** 撤销本行核对：作废结算并退回未核对，然后进入差异处置。 */
async function confirmRevert(): Promise<void> {
  const member = selectedMember.value
  const currentBatch = batch.value
  if (member === null || currentBatch === null) {
    return
  }
  revertOpen.value = false
  try {
    await slhReconciliationBatchesApi.revertLine(currentBatch.id, member.id, new AbortController().signal)
    await load()
    exceptionOpen.value = true
  }
  catch (failure) {
    toast.error(containerFailure(failure).message)
  }
}

/** 可解释放行：带上备注打开现有结算弹窗，由服务端在核对成功时写一条 EXPLAINED 问题单。 */
function openExceptionExplain(note: string): void {
  settleDifferenceNote.value = note
  toast.info(t('slhReconciliation.exception.explainedToast'))
  void openSettleModal()
}

/** 「查看核对记录」：只读弹窗自己取数，页面只负责开合与当前选中行。 */
const recordsOpen = ref(false)
function openRecordsModal(): void {
  if (selectedMember.value === null) {
    return
  }
  recordsOpen.value = true
}

/**
 * 「快捷询问」：把当前行的销售、装柜、账单金额与差异写成可粘贴文本。
 * 只读当前内存数据（不额外请求），失败只提示重试；复制内容不含任何凭据。
 */
async function copyInquiry(): Promise<void> {
  const member = selectedMember.value
  if (member === null) {
    return
  }
  try {
    if (!navigator.clipboard?.writeText) {
      throw new Error('Clipboard API is unavailable')
    }
    await navigator.clipboard.writeText(buildSlhReconciliationInquiryText(member, members.value))
    toast.success(t('slhReconciliation.detail.inquiryCopied'))
  }
  catch {
    toast.error(t('slhReconciliation.detail.inquiryCopyFailed'))
  }
}

/**
 * 点「确认」：先同步关掉确认弹窗，再交给多步加载器。
 *
 * 弹窗必须在这里关完再去发请求：`QsGenericModal` 的契约是提交期间拒绝一切关闭方式，
 * 请求在途时再让父级把 `modelValue` 改成 false 会被守卫顶回 true，弹窗就再也关不上。
 * 关掉之后弹窗没有任何角色——失败了用户重新点「完成批次对账」即可，不需要它留在屏幕上。
 */
function confirmComplete(): void {
  if (!canComplete.value || completeLoading.value) {
    return
  }
  if (postedCorrectionAckRequired.value && !postedCorrectionAck.value) {
    toast.info(t('slhReconciliation.detail.postedCorrection.ackRequired'))
    return
  }
  completeOpen.value = false
  completeLoading.value = true
}

/** 最后一步的真实请求：整个过程就是这一次入账，取消由这里的控制器负责。 */
async function runCompletion(): Promise<void> {
  completeController?.abort()
  const current = new AbortController()
  completeController = current
  await slhReconciliationBatchesApi.complete(batchId.value, {
    acknowledgePostedCodReversal: postedCorrectionAckRequired.value && postedCorrectionAck.value,
  }, current.signal)
}

/** 加载器完成：收起遮罩、提示成功并重新读回批次（状态标签与按钮禁用都跟着服务端数据走）。 */
function completeFinished(): void {
  completeLoading.value = false
  postedCorrectionAckRequired.value = false
  postedCorrectionAck.value = false
  toast.success(t('slhReconciliation.detail.completedToast'))
  void load()
}

/** 加载器失败：立刻收起遮罩（失败不等最短展示时长），错误用比默认更久的轻提示交代。 */
function completeFailed(failure: unknown): void {
  completeLoading.value = false
  // 已入账代收冲正必须先显式确认作废收款：服务端拒绝后重开确认弹窗，而不是当成普通失败。
  const code = (failure as { body?: { code?: string } } | null | undefined)?.body?.code
  if (code === 'SLH_RECON_CORRECTION_CONFIRMATION_REQUIRED') {
    postedCorrectionAckRequired.value = true
    postedCorrectionAck.value = false
    completeOpen.value = true
    return
  }
  toast.error(containerFailure(failure).message, { duration: ACTION_ERROR_TOAST_DURATION })
  // 代收超收的退回会在服务端重置核对留痕：失败后重读批次，让切换器与完成门禁反映最新状态。
  void load()
}

watch(batchId, () => {
  void load()
}, { immediate: true })
onBeforeUnmount(() => {
  controller?.abort()
  completeController?.abort()
})
</script>

<template>
  <div class="min-w-0">
    <FaPageHeader :title="t('workbench.slhBillReconciliationDetail')">
      <template #description>
        <span v-if="batch" class="qs-type-description text-muted-foreground flex flex-wrap gap-2 items-center">
          <FaTag variant="outline" class="qs-type-status-tag" :class="resolveSlhReconciliationBatchTone(batch.status)">
            {{ t(resolveSlhReconciliationBatchLabelKey(batch.status)) }}
          </FaTag>
          <span class="font-mono">{{ batch.batchNo }}</span>
          <span aria-hidden="true">·</span>
          <span class="font-mono">{{ batch.bill.slhBillNo }}</span>
          <span class="text-foreground">{{ batch.bill.billName }}</span>
        </span>
      </template>
      <div class="flex flex-col gap-2 w-full sm:flex-row sm:w-auto sm:items-center">
        <!-- 已入账行默认隐藏；图标开关放在批次动作最左，随时回看核对记录。 -->
        <FaButton
          v-if="postedMemberCount > 0"
          variant="outline"
          class="shrink-0 w-full sm:p-0 sm:w-9"
          :aria-label="togglePostedLinesLabel"
          :title="togglePostedLinesLabel"
          @click="showPostedMembers = !showPostedMembers"
        >
          <FaIcon :name="showPostedMembers ? 'i-lucide:eye-off' : 'i-lucide:eye'" aria-hidden="true" class="size-4" />
        </FaButton>
        <FaButton
          variant="outline"
          class="w-full sm:w-auto"
          :disabled="batch === null || !canAutoReconcile"
          @click="autoReconcileOpen = true"
        >
          <FaIcon name="i-lucide:sparkles" aria-hidden="true" />{{ t('slhReconciliation.autoReconcile.button') }}
        </FaButton>
        <FaButton
          variant="outline"
          class="w-full sm:w-auto"
          :disabled="batch === null || !canPostReconciled"
          @click="postReconciledOpen = true"
        >
          <FaIcon name="i-lucide:landmark" aria-hidden="true" />{{ t('slhReconciliation.postReconciled.button') }}
        </FaButton>
        <!--
          完成按钮在门禁未过时只做「软禁用」：aria-disabled + 降透明度，但保留点击，
          点了由 requestComplete 说明原因；批次没读到时才是真禁用（页面已有错误与重试）。
        -->
        <FaButton
          :loading="completeLoading"
          :disabled="batch === null || completeLoading"
          :aria-disabled="!canComplete || completeLoading"
          class="w-full sm:w-auto"
          :class="canComplete ? '' : 'opacity-50'"
          @click="requestComplete"
        >
          {{ t('slhReconciliation.detail.completeButton') }}
        </FaButton>
      </div>
    </FaPageHeader>
    <!-- 读取失败给错误与重试；其余批次内容留到详情页重做时再补。 -->
    <FaPageMain v-if="loadError" class="min-w-0">
      <FaAlert variant="destructive" role="alert" :title="loadError" />
      <FaButton class="mt-3" variant="outline" @click="load">
        {{ t('slhBill.retry') }}
      </FaButton>
    </FaPageMain>
    <template v-else-if="batch">
      <template v-if="members.length > 0">
        <!-- 切换器独立成一块面板：只用一个普通容器承接页面外边距，不塞进 FaPageMain 里。 -->
        <div class="m-4 min-w-0">
          <QsReconciliationLineSwitcher
            :model-value="selectedLineId"
            :items="lineSwitcherItems"
            :status-tones="SLH_RECONCILIATION_LINE_TONES"
            :aria-label="t('slhReconciliation.detail.lineSwitcherLabel')"
            @update:model-value="selectLine"
          />
        </div>
        <!--
          核对焦点：三个跨域金额并列展示，只供人工目测比对（不判定、不给差异、不换算币种）。
          按产品要求不显示标题与说明文字；容器只保留一个不可见的无障碍名称。
        -->
        <div
          v-if="selectedMember"
          class="m-4 min-w-0"
          role="group"
          :aria-label="t('slhReconciliation.detail.focusTitle')"
        >
          <div class="gap-4 grid sm:grid-cols-3">
            <div
              v-for="focus in focusValues"
              :key="focus.id"
              data-slot="slh-reconciliation-focus-item"
              class="qs-focus-card p-4 border border-border rounded-xl bg-card min-w-0"
              :class="`qs-focus-card--${focus.accent}`"
            >
              <!-- 装饰图案：与来源同域的大号图标，只做视觉标记，不进无障碍树。 -->
              <FaIcon
                :name="focus.motif"
                aria-hidden="true"
                class="qs-focus-card__motif"
              />
              <!-- 内容自成一格并抬到图案之上，否则绝对定位的图案会盖住金额文字。 -->
              <div class="flex flex-col gap-1 min-w-0 relative z-1">
                <p class="qs-type-compact-label text-muted-foreground m-0">
                  {{ focus.sourceLabel }}
                </p>
                <AmountDisplay
                  v-if="!focus.isEmpty"
                  :value="focus.value"
                  :currency="focus.currency"
                  :currencies="currencyCatalog.currencies.value"
                  class="!text-2xl !font-semibold"
                />
                <!-- 空值＝本行不涉及：只留占位符与说明，与 0.00 区分开。 -->
                <template v-else>
                  <p class="text-base text-muted-foreground m-0">
                    {{ t('slhBill.valueMissing') }}
                  </p>
                  <p class="qs-type-meta text-muted-foreground m-0">
                    {{ t('slhReconciliation.detail.focusEmptyNote') }}
                  </p>
                </template>
                <!--
                  在途表外收款提示只放在实际待收款卡内：不占焦点区一整行，
                  一句「当前在途表外收款 N 笔：金额」解释实际待收为什么偏高。
                -->
                <div
                  v-if="focus.id === 'salesOutstanding' && inFlightNotice"
                  class="qs-type-meta text-amber-700 mt-1 flex flex-wrap gap-1 items-center dark:text-amber-300"
                  role="note"
                >
                  <FaIcon
                    name="i-lucide:info"
                    aria-hidden="true"
                    class="shrink-0 size-3.5"
                  />
                  <span>{{ t('slhReconciliation.detail.inFlightNoticeInline', { count: inFlightNotice.count }) }}</span>
                  <AmountDisplay
                    :value="inFlightNotice.amount"
                    :currency="inFlightNotice.currency"
                    :currencies="currencyCatalog.currencies.value"
                    class="!text-xs !font-semibold"
                  />
                  <span>{{ t('slhReconciliation.detail.inFlightNoticeDifference') }}</span>
                  <AmountDisplay
                    :value="inFlightNotice.differenceAmount"
                    :currency="inFlightNotice.currency"
                    :currencies="currencyCatalog.currencies.value"
                    class="!text-xs !font-semibold"
                  />
                </div>
              </div>
            </div>
          </div>
        </div>
        <!-- 已入账行只读：允许回看核对记录，但不能再核对、修正或撤销挂起。 -->
        <div
          v-if="selectedMemberPosted"
          class="m-4 p-3 border border-border rounded-lg bg-muted/40 flex flex-wrap gap-2 items-center"
          role="note"
        >
          <FaIcon name="i-lucide:lock" aria-hidden="true" class="text-muted-foreground" />
          <span class="qs-type-meta text-muted-foreground">{{ t('slhReconciliation.detail.postedReadonlyNote') }}</span>
        </div>
        <!-- 挂起摘要：挂起行允许跳过完成门禁，但问题本身要一直可见。 -->
        <div
          v-if="selectedMember?.issue"
          class="m-4 p-3 border border-amber-500/40 rounded-lg bg-amber-500/10 flex flex-wrap gap-2 items-center"
          role="note"
        >
          <FaIcon name="i-lucide:triangle-alert" aria-hidden="true" class="text-amber-700 dark:text-amber-300" />
          <span class="font-medium">{{ t('slhReconciliation.exception.issueHeldTitle') }}</span>
          <span class="qs-type-meta text-muted-foreground">{{ selectedMember.issue.description }}</span>
          <FaButton size="sm" variant="outline" class="ml-auto" :disabled="selectedMemberPosted" @click="requestReconcileWrong">
            {{ t('slhReconciliation.exception.cancelHold') }}
          </FaButton>
        </div>
        <div
          v-if="selectedMember"
          class="m-4 gap-4 grid lg:grid-cols-2 xl:grid-cols-3"
        >
          <!-- 调货行：当前乙 + 调货记录 / 原甲 + 采购；普通行保留原销售+采购。 -->
          <SlhOrderFlipCard
            v-if="isTransferred && currentSalesSection && originSalesSection && purchaseSection"
            :front-sales="currentSalesSection"
            :back-sales="originSalesSection"
            :purchase="purchaseSection"
            :transfer="transferRecord"
            :origin-order-no="originOrderNo"
            :current-order-no="currentOrderNo"
            @amount-click="openOrderPayments"
          />
          <FaPageMain v-else class="m-0 min-w-0">
            <template v-for="(section, sectionIndex) in orderSections" :key="section.id">
              <!-- 装饰性分割线不进无障碍树。 -->
              <div
                v-if="sectionIndex > 0"
                class="my-3 border-t border-border"
                aria-hidden="true"
              />
              <SlhOrderSection :section="section" @amount-click="openOrderPayments" />
            </template>
          </FaPageMain>
          <!-- 装柜明细行：顶部信息块（入仓单号 + 匹配依据标签）＋货物明细＋代收货款块＋收货与备注。 -->
          <FaPageMain v-if="loadingItemPanel" class="m-0 min-w-0">
            <h2 class="qs-type-compact-title m-0">
              {{ t('slhReconciliation.detail.loadingItemTitle') }}
            </h2>
            <div class="mt-3 p-3 rounded-lg bg-muted/40 flex flex-col gap-2 min-w-0">
              <p class="m-0 min-w-0">
                <span class="qs-type-compact-label text-muted-foreground">
                  {{ loadingItemPanel.receiptReference.label }}
                </span>
                <span class="qs-type-data-emphasis mt-0.5 block break-all">
                  {{ loadingItemPanel.receiptReference.value }}
                </span>
              </p>
              <div class="flex flex-wrap gap-1.5">
                <FaTag
                  v-for="tag in loadingItemPanel.tags"
                  :key="tag.text"
                  variant="outline"
                  class="qs-type-status-tag"
                  :class="resolveStatusTagToneClass(tag.tone)"
                >
                  {{ tag.text }}
                </FaTag>
              </div>
            </div>
            <!-- 货物明细：与账单侧同名，两侧同名行便于逐项对照。 -->
            <div class="mt-4 min-w-0">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ loadingItemPanel.cargo.label }}
              </h3>
              <dl class="m-0 mt-3 flex flex-col gap-2">
                <div
                  v-for="field in loadingItemPanel.cargo.fields"
                  :key="field.id"
                  class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline"
                >
                  <dt class="qs-type-compact-label text-muted-foreground">
                    {{ field.label }}
                  </dt>
                  <dd class="m-0 min-w-0">
                    <SlhReconciliationOverflowText
                      v-if="field.truncate"
                      :text="field.value"
                    />
                    <span v-else class="qs-type-data">
                      {{ field.value }}
                    </span>
                  </dd>
                </div>
              </dl>
            </div>
            <!-- 费用详情：代收货款是对账焦点之一，单独成块并与核对焦点区同源同格式。 -->
            <div class="mt-4 min-w-0">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ loadingItemPanel.fee.label }}
              </h3>
              <dl class="m-0 mt-3 p-3 border border-border rounded-lg flex flex-col relative overflow-hidden">
                <!-- 核对焦点块：与销售金额块错峰，避免三束光同步转。 -->
                <FaBorderBeam
                  v-if="loadingItemPanel.fee.beam"
                  :size="200"
                  :duration="5000"
                  :delay="1000"
                  :border-width="2"
                  color-from="oklch(var(--primary))"
                  color-to="oklch(var(--primary) / 0.15)"
                  class="motion-reduce:hidden after:![animation-delay:1000ms]"
                  aria-hidden="true"
                />
                <div class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline">
                  <dt class="qs-type-compact-label text-foreground">
                    {{ loadingItemPanel.fee.amount.label }}
                  </dt>
                  <dd class="m-0 text-right">
                    <AmountDisplay
                      v-if="loadingItemPanel.fee.amount.amount"
                      :value="loadingItemPanel.fee.amount.amount.value"
                      :currency="loadingItemPanel.fee.amount.amount.currency"
                      :currencies="currencyCatalog.currencies.value"
                      :class="billAmountClass(loadingItemPanel.fee.amount)"
                    />
                    <span v-else class="qs-type-data">{{ loadingItemPanel.fee.amount.value }}</span>
                  </dd>
                </div>
              </dl>
            </div>
            <!-- 收货与备注：收货信息叠三行，备注走浅色标签，与账单侧同一形态。 -->
            <div class="mt-4 min-w-0">
              <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                {{ loadingItemPanel.recipient.label }}
              </h3>
              <dl class="m-0 mt-3 flex flex-col gap-2">
                <div
                  v-for="field in loadingItemPanel.recipient.fields"
                  :key="field.id"
                  class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline"
                >
                  <dt class="qs-type-compact-label text-muted-foreground">
                    {{ field.label }}
                  </dt>
                  <dd class="m-0 min-w-0">
                    <template v-if="field.lines && field.lines.length > 0">
                      <span v-for="line in field.lines" :key="line" class="qs-type-data block break-all">
                        {{ line }}
                      </span>
                    </template>
                    <span v-else class="qs-type-data">
                      {{ field.value }}
                    </span>
                  </dd>
                </div>
              </dl>
            </div>
          </FaPageMain>
          <!-- 账单明细行：顶部信息块（入仓单号 + 行号/柜号/装柜日期）＋货物明细＋费用结算＋收货与备注。 -->
          <FaPageMain v-if="billLinePanel" class="m-0 min-w-0">
            <h2 class="qs-type-compact-title m-0">
              {{ t('slhReconciliation.detail.billLineTitle') }}
            </h2>
            <div class="mt-3 p-3 rounded-lg bg-muted/40 flex flex-col gap-2 min-w-0">
              <p class="m-0 min-w-0">
                <span class="qs-type-compact-label text-muted-foreground">
                  {{ billLinePanel.receiptReference.label }}
                </span>
                <span class="qs-type-data-emphasis mt-0.5 block break-all">
                  {{ billLinePanel.receiptReference.value }}
                </span>
              </p>
              <div class="flex flex-wrap gap-1.5">
                <FaTag
                  v-for="tag in billLinePanel.tags"
                  :key="tag.text"
                  variant="outline"
                  class="qs-type-status-tag"
                  :class="resolveStatusTagToneClass(tag.tone)"
                >
                  {{ tag.text }}
                </FaTag>
              </div>
            </div>
            <template v-for="section in billLinePanel.sections" :key="section.id">
              <div class="mt-4 min-w-0">
                <!-- 区块标题：竖条范式与销售/采购区块一致（纯装饰，不进无障碍树）。 -->
                <h3 class="qs-type-section-title m-0 flex gap-2 items-center">
                  <span class="rounded-full bg-primary h-4.5 w-1" aria-hidden="true" />
                  {{ section.label }}
                </h3>
                <!-- 字段段：货物明细与收货与备注。 -->
                <dl v-if="section.id !== 'fees'" class="m-0 mt-3 flex flex-col gap-2">
                  <div
                    v-for="field in section.fields"
                    :key="field.id"
                    class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline"
                  >
                    <dt class="qs-type-compact-label text-muted-foreground">
                      {{ field.label }}
                    </dt>
                    <dd class="m-0 min-w-0">
                      <!-- 多行值（收货信息）：名称 / 地址 / 电话各占一行。 -->
                      <template v-if="field.lines && field.lines.length > 0">
                        <span v-for="line in field.lines" :key="line" class="qs-type-data block break-all">
                          {{ line }}
                        </span>
                      </template>
                      <SlhReconciliationOverflowText
                        v-else-if="field.truncate"
                        :text="field.value"
                      />
                      <span v-else class="qs-type-data">
                        {{ field.value }}
                      </span>
                    </dd>
                  </div>
                </dl>
                <!-- 费用段按币种分块：每块＝合计（大号）＋可选的明细合计行＋虚线之后的明细。 -->
                <div v-else class="mt-3 flex flex-col gap-3">
                  <dl
                    v-for="block in section.blocks"
                    :key="block.id"
                    class="m-0 p-3 border border-border rounded-lg flex flex-col gap-2 relative overflow-hidden"
                  >
                    <!-- 核对焦点块（仅台币块）：再错峰一档，三处节奏互不同步。 -->
                    <FaBorderBeam
                      v-if="block.beam"
                      :size="200"
                      :duration="5000"
                      :delay="2000"
                      :border-width="2"
                      color-from="oklch(var(--primary))"
                      color-to="oklch(var(--primary) / 0.15)"
                      class="motion-reduce:hidden after:![animation-delay:2000ms]"
                      aria-hidden="true"
                    />
                    <div class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline">
                      <dt class="qs-type-compact-label text-foreground">
                        {{ block.headline.label }}
                      </dt>
                      <dd class="m-0 text-right">
                        <AmountDisplay
                          v-if="block.headline.amount"
                          :value="block.headline.amount.value"
                          :currency="block.headline.amount.currency"
                          :currencies="currencyCatalog.currencies.value"
                          :class="billAmountClass(block.headline)"
                        />
                        <span v-else class="qs-type-data">{{ block.headline.value }}</span>
                      </dd>
                    </div>
                    <div
                      v-if="block.summary"
                      class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline"
                    >
                      <dt class="qs-type-compact-label text-muted-foreground">
                        {{ block.summary.label }}
                      </dt>
                      <dd class="m-0 text-right">
                        <AmountDisplay
                          v-if="block.summary.amount"
                          :value="block.summary.amount.value"
                          :currency="block.summary.amount.currency"
                          :currencies="currencyCatalog.currencies.value"
                          :class="billAmountClass(block.summary)"
                        />
                        <span v-else class="qs-type-data">{{ block.summary.value }}</span>
                      </dd>
                    </div>
                    <div
                      v-for="(row, index) in block.details"
                      :key="row.id"
                      class="gap-x-3 grid grid-cols-[6.5rem_minmax(0,1fr)] items-baseline"
                      :class="index === 0 ? 'pt-2 border-t border-dashed border-border' : ''"
                    >
                      <dt class="qs-type-compact-label text-muted-foreground flex flex-wrap gap-1 items-center">
                        {{ row.label }}
                        <FaTag
                          v-if="row.tag"
                          variant="outline"
                          class="qs-type-status-tag"
                          :class="resolveStatusTagToneClass(row.tag.tone)"
                        >
                          {{ row.tag.text }}
                        </FaTag>
                      </dt>
                      <dd class="m-0 text-right">
                        <AmountDisplay
                          v-if="row.amount"
                          :value="row.amount.value"
                          :currency="row.amount.currency"
                          :currencies="currencyCatalog.currencies.value"
                          :class="billAmountClass(row)"
                        />
                        <span v-else class="qs-type-data">{{ row.value }}</span>
                      </dd>
                    </div>
                  </dl>
                </div>
              </div>
            </template>
          </FaPageMain>
        </div>
      </template>
      <!-- 没有冻结行时只给一句批次级说明，不让切换器空转。 -->
      <FaPageMain v-else class="min-w-0">
        <p class="qs-type-description text-muted-foreground m-0">
          {{ t(membersEmptyMessageKey) }}
        </p>
      </FaPageMain>
    </template>
    <FaFixedBar position="bottom" class="border-t border-border">
      <div class="flex flex-col gap-3 w-full md:flex-row md:items-center md:justify-end">
        <!-- 只读的查历史放在最左：与右侧的快捷询问和两个核对动作在视觉上分开。 -->
        <FaButton
          variant="outline"
          class="w-full md:mr-auto sm:w-auto"
          :disabled="selectedMember === null"
          @click="openRecordsModal"
        >
          {{ t('slhReconciliation.detail.viewRecords') }}
        </FaButton>
        <FaButton
          variant="outline"
          class="w-full sm:w-auto"
          :disabled="selectedMember === null"
          @click="copyInquiry"
        >
          <FaIcon name="i-lucide:message-square-text" aria-hidden="true" />{{ t('slhReconciliation.detail.inquiryButton') }}
        </FaButton>
        <FaButton
          variant="destructive"
          class="w-full sm:w-auto"
          :disabled="completeLoading || selectedMember === null || selectedMemberPosted"
          @click="requestReconcileWrong"
        >
          {{ t('slhReconciliation.detail.reconcileWrong') }}
        </FaButton>
        <FaButton
          class="w-full sm:w-auto"
          :disabled="selectedMember === null || selectedMemberPosted"
          @click="requestSettle"
        >
          {{ t('slhReconciliation.detail.reconcileCorrect') }}
        </FaButton>
      </div>
    </FaFixedBar>

    <!--
      确认弹窗不接 `submitting`：它只在「点确认」的同一拍里关闭，之后由多步加载器接管，
      因此不存在提交期间请求关闭的窗口（那会被守卫顶回来，弹窗再也关不上）。
    -->
    <QsGenericModal
      v-model="completeOpen"
      :title="t('slhReconciliation.detail.completeTitle')"
      size="lg"
    >
      <p class="qs-type-description text-muted-foreground m-0">
        {{ t('slhReconciliation.detail.completeHint') }}
      </p>
      <!-- 完成前金额预检：只读展示，不作为完成门禁；超收仍由服务端拒绝。 -->
      <div
        v-if="completionPreview && completionPreview.orderCount > 0"
        class="mt-4 p-3 border border-border rounded-lg bg-muted/25 flex flex-col gap-2"
      >
        <div class="flex flex-wrap gap-2 items-baseline justify-between">
          <span class="qs-type-compact-label text-muted-foreground">
            {{ t('slhReconciliation.detail.completePreview.title') }}
          </span>
          <span class="qs-type-meta text-muted-foreground">
            {{ t('slhReconciliation.detail.completePreview.orderCount', { count: completionPreview.orderCount }) }}
          </span>
        </div>
        <div
          v-for="order in completionPreview.orders"
          :key="order.salesOrderId"
          class="py-2 border-t border-border flex flex-col gap-1 first:pt-0 first:border-t-0"
        >
          <div class="flex flex-wrap gap-x-3 gap-y-1 items-baseline justify-between">
            <span class="text-sm font-mono">{{ order.orderNo }}</span>
            <span class="flex flex-wrap gap-2 items-center">
              <span class="qs-type-meta text-muted-foreground">
                {{ t('slhReconciliation.detail.completePreview.expected') }}
              </span>
              <AmountDisplay
                :value="order.expectedOutstandingAmount"
                :currency="order.currencyCode"
                :currencies="currencyCatalog.currencies.value"
                :class="order.overcollected ? 'text-destructive' : ''"
              />
              <span v-if="order.overcollected" class="qs-type-meta text-destructive">
                {{ t('slhReconciliation.detail.completePreview.overcollected') }}
              </span>
            </span>
          </div>
          <p class="qs-type-meta text-muted-foreground m-0">
            {{ t('slhReconciliation.detail.completePreview.breakdown', {
              total: order.totalAmount,
              received: order.receivedAmount,
              inFlight: order.inFlightReceiptAmount,
              billCod: order.billCodAmount,
            }) }}
          </p>
        </div>
        <div class="pt-2 border-t border-border border-dashed flex flex-wrap gap-2 items-baseline justify-between">
          <span class="qs-type-compact-label text-muted-foreground">
            {{ t('slhReconciliation.detail.completePreview.total') }}
          </span>
          <AmountDisplay
            :value="completionPreview.expectedOutstandingTotalTwd"
            currency="TWD"
            :currencies="currencyCatalog.currencies.value"
            class="!font-semibold"
          />
        </div>
        <p class="qs-type-meta text-muted-foreground m-0">
          {{ t('slhReconciliation.detail.completePreview.note') }}
        </p>
      </div>
      <div v-if="postedCorrectionAckRequired" class="mt-4 p-3 border border-amber-300/60 rounded-lg bg-amber-50/60 min-w-0 dark:bg-amber-950/20">
        <p class="qs-type-body-medium m-0">
          {{ t('slhReconciliation.detail.postedCorrection.notice') }}
        </p>
        <FaCheckbox v-model="postedCorrectionAck" class="mt-2">
          {{ t('slhReconciliation.detail.postedCorrection.ack') }}
        </FaCheckbox>
      </div>
      <template #footer>
        <div class="flex flex-col gap-2 w-full sm:flex-row sm:justify-end">
          <FaButton type="button" variant="outline" class="w-full sm:w-auto" @click="completeOpen = false">
            {{ t('slhBill.cancel') }}
          </FaButton>
          <FaButton type="button" class="w-full sm:w-auto" :disabled="postedCorrectionAckRequired && !postedCorrectionAck" @click="confirmComplete">
            {{ t('slhReconciliation.detail.completeConfirm') }}
          </FaButton>
        </div>
      </template>
    </QsGenericModal>

    <!-- 全屏多步加载器：最短展示 2 秒、失败即收尾，都由组件负责；这里只接成功与失败。 -->
    <FaMultiStepLoader
      :loading="completeLoading"
      :steps="completeSteps"
      prevent-close
      @complete="completeFinished"
      @error="completeFailed"
    />

    <SlhReconciliationSettleModal
      v-model="settleOpen"
      :batch="batch"
      :member="selectedMember"
      :system-rate="settleSystemRate"
      :bill-rate="settleBillRate"
      :difference-note="settleDifferenceNote"
      @settled="load"
    />

    <SlhReconciliationAutoReconcileModal
      v-model="autoReconcileOpen"
      :batch-id="batchId"
      @completed="load"
    />

    <SlhReconciliationPostReconciledModal
      v-model="postReconciledOpen"
      :batch-id="batchId"
      @completed="load"
    />

    <!-- 差异处置：修正装柜/销售金额、可解释放行或挂起。 -->
    <SlhReconciliationExceptionModal
      v-model="exceptionOpen"
      :batch="batch"
      :member="selectedMember"
      :members="members"
      :can-fix-loading="canFixLoading"
      :can-adjust-sales="canAdjustSales"
      @changed="load"
      @explain="openExceptionExplain"
    />

    <SlhReconciliationRecordsModal
      v-model="recordsOpen"
      :batch-id="batchId"
      :member="selectedMember"
    />

    <!-- 订单收款：销售段「实际已收款」进入，财务可查看该销售单收了哪些钱。 -->
    <SalesOrderRecordsModal
      v-model="paymentsModalVisible"
      kind="payments"
      :initial-action="null"
      initial-receipt-tab="payments"
      :order="paymentsOrder"
      :currencies="currencyCatalog.currencies.value"
    />

    <!-- 重新核对确认：确认后照常打开「对账信息」弹窗，留痕由后端按取代规则处理。 -->
    <QsGenericModal
      v-model="recheckOpen"
      :title="t('slhReconciliation.detail.recheckTitle')"
      size="sm"
    >
      <p class="qs-type-description text-muted-foreground m-0">
        {{ t('slhReconciliation.detail.recheckHint') }}
      </p>
      <template #footer>
        <div class="flex flex-col gap-2 w-full sm:flex-row sm:justify-end">
          <FaButton type="button" variant="outline" class="w-full sm:w-auto" @click="recheckOpen = false">
            {{ t('slhBill.cancel') }}
          </FaButton>
          <FaButton type="button" class="w-full sm:w-auto" @click="confirmRecheck">
            {{ t('slhReconciliation.detail.recheckConfirm') }}
          </FaButton>
        </div>
      </template>
    </QsGenericModal>

    <!-- 撤销核对确认：已核对行点「核对有误」时先退回待核对，再进入差异处置。 -->
    <QsGenericModal
      v-model="revertOpen"
      :title="t('slhReconciliation.exception.revertTitle')"
      size="sm"
    >
      <p class="qs-type-description text-muted-foreground m-0">
        {{ t('slhReconciliation.exception.revertHint') }}
      </p>
      <template #footer>
        <div class="flex flex-col gap-2 w-full sm:flex-row sm:justify-end">
          <FaButton type="button" variant="outline" class="w-full sm:w-auto" @click="revertOpen = false">
            {{ t('slhBill.cancel') }}
          </FaButton>
          <FaButton type="button" variant="destructive" class="w-full sm:w-auto" @click="confirmRevert">
            {{ t('slhReconciliation.exception.revertConfirm') }}
          </FaButton>
        </div>
      </template>
    </QsGenericModal>
  </div>
</template>

<style scoped>
/*
 * 三张核对焦点卡各自的身份色：纯装饰，不承载任何判定语义（不用语义色的深浅，
 * 只把同色系中调色按固定比例混进当前主题的卡片底色做斜向过渡）。
 * 混色基于 --card，浅色下自动得到淡色高光、深色下得到同色系暗调，无需为明暗各写一套规则。
 */
.qs-focus-card {
  position: relative;
  overflow: hidden;
  background-repeat: no-repeat;
}

/* 装饰图案压在内容下层、不接鼠标事件；颜色同样从主题卡片底色里混出来，明暗主题共用一套。 */
.qs-focus-card__motif {
  position: absolute;
  right: -0.75rem;
  bottom: -1rem;
  z-index: 0;
  width: 6.5rem;
  height: 6.5rem;
  pointer-events: none;
  transform: rotate(-8deg);
}

.qs-focus-card--emerald .qs-focus-card__motif {
  color: color-mix(in oklab, oklch(69.6% 0.17 162.48deg) 14%, oklch(var(--card)));
}

.qs-focus-card--amber .qs-focus-card__motif {
  color: color-mix(in oklab, oklch(76.9% 0.188 70.08deg) 14%, oklch(var(--card)));
}

.qs-focus-card--blue .qs-focus-card__motif {
  color: color-mix(in oklab, oklch(62.3% 0.214 259.815deg) 14%, oklch(var(--card)));
}

.qs-focus-card--emerald {
  background-image:
    radial-gradient(120% 90% at 100% 0%, color-mix(in oklab, oklch(69.6% 0.17 162.48deg) 14%, transparent), transparent 62%),
    linear-gradient(135deg, color-mix(in oklab, oklch(69.6% 0.17 162.48deg) 20%, oklch(var(--card))) 0%, oklch(var(--card)) 70%);
}

.qs-focus-card--amber {
  background-image:
    radial-gradient(120% 90% at 100% 0%, color-mix(in oklab, oklch(76.9% 0.188 70.08deg) 14%, transparent), transparent 62%),
    linear-gradient(135deg, color-mix(in oklab, oklch(76.9% 0.188 70.08deg) 20%, oklch(var(--card))) 0%, oklch(var(--card)) 70%);
}

.qs-focus-card--blue {
  background-image:
    radial-gradient(120% 90% at 100% 0%, color-mix(in oklab, oklch(62.3% 0.214 259.815deg) 14%, transparent), transparent 62%),
    linear-gradient(135deg, color-mix(in oklab, oklch(62.3% 0.214 259.815deg) 20%, oklch(var(--card))) 0%, oklch(var(--card)) 70%);
}
</style>
