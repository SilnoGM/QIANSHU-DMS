<script setup lang="ts">
import type { ReceiptSubmission } from '../../workbenches/sales-receipts/submission.logic'
import type {
  SalesOrderPaymentDraft,
  SalesOrderPaymentDraftErrors,
  SalesOrderPaymentStatusReasonTone,
  SalesOrderReceiptTab,
  SalesOrderRecordsInitialAction,
  SalesOrderRecordsKind,
  SalesOrderRecordsOrderRef,
} from './sales-order-records-modal.logic'

import type {
  SalesOrderAmountRevisionDto,
  SalesOrderDetailDto,
  SalesOrderDocumentDto,
  SalesOrderPaymentDto,
  SalesOrderStatusHistoryDto,
  SalesOrderTemporaryDocumentDto,
  SalesReceiptRequestDetailDto,
  SalesReceiptStatusCountsDto,
} from '@/api/generated/types.gen'
import type { CurrencyDescriptor } from '@/components/base/currency'
import { useFileDrop } from '@fantastic-admin/components'
import salesOrdersApi from '@/api/modules/sales-orders'
import salesReceiptsApi from '@/api/modules/sales-receipts'
import AmountDisplay from '@/components/base/AmountDisplay/index.vue'
import DateTimeDisplay from '@/components/base/DateTimeDisplay/index.vue'
import MoneyInput from '@/components/base/MoneyInput/index.vue'
import { useQsToast } from '@/components/base/QsToast/useQsToast'
import QsDateTimeField from '@/components/business/QsDateTimeField/index.vue'
import QsDictionarySelect from '@/components/business/QsDictionarySelect/index.vue'
import QsGenericModal from '@/components/business/QsGenericModal/index.vue'
import QsPersonDisplay from '@/components/business/QsPersonDisplay/index.vue'
import QsStatusSwitchToolbar from '@/components/business/QsStatusSwitchToolbar/index.vue'
import { useDictionaryCatalog } from '@/dictionary-catalog/use-dictionary-catalog'

import { mediaThumbnailUrl } from '@/utils/media-variant'
import {
  IMAGE_ONLY_ACCEPT,
  UPLOAD_POLICIES,
  validateUploadFile,
} from '@/utils/upload-policy'
import OrderReceiptRequests from '../../workbenches/sales-receipts/order-receipt-requests.vue'
import { findReceiptSourcePage } from '../../workbenches/sales-receipts/order-receipt-summary.logic'
import { freezeReceiptSubmission, isReceiptResultUnknown } from '../../workbenches/sales-receipts/submission.logic'
import { getSalesOrderApiFailure, isSalesOrderAbortError } from './sales-order-create.logic'
import {
  buildSalesOrderPaymentTermsRequest,
  salesOrderPaymentTermsAdjustment,
  salesOrderPaymentTermsBalance,
  salesOrderPaymentTermsDraftChanged,
} from './sales-order-payment-terms.logic'
import {
  buildReceiptCancelRequest,
  buildSalesOrderDeliveryReceiptRequest,
  buildSalesOrderPaymentRequest,
  countPendingReceiptRequests,
  countTotalReceiptRequests,
  countValidSalesOrderPayments,
  resolveSalesOrderModalCancelAction,
  resolveSalesOrderModalInitialState,
  splitSalesOrderPaymentStatusReason,
} from './sales-order-records-modal.logic'

const props = defineProps<{
  currencies: readonly CurrencyDescriptor[]
  initialAction: SalesOrderRecordsInitialAction
  initialReceiptTab: SalesOrderReceiptTab
  kind: SalesOrderRecordsKind
  modelValue: boolean
  order: SalesOrderRecordsOrderRef | null
}>()

const emit = defineEmits<{
  'detailUpdated': [detail: SalesOrderDetailDto]
  'update:modelValue': [value: boolean]
}>()

interface UploadedVoucher extends SalesOrderTemporaryDocumentDto {
  readonly previewUrl: null | string
}

const { auth } = useAppAuth()
const accountStore = useAppAccountStore()
const { t } = useI18n()
const receiptRequests = shallowRef<SalesReceiptRequestDetailDto[]>([])
const receiptPage = ref(1)
const activeReceiptTab = ref<'payments' | 'requests'>('payments')
const receiptFilter = ref<SalesReceiptRequestDetailDto['status'] | 'ALL'>('ALL')
const receiptCounts = ref<SalesReceiptStatusCountsDto>({ PENDING_REVIEW: 0, PENDING_CONFIRM: 0, PENDING_POSTING: 0, APPROVED: 0, REJECTED: 0, CANCELLED: 0, VOIDED: 0 })
const focusedReceiptId = ref<string | null>(null)
const focusedPaymentId = ref<string | null>(null)
const paymentRecordsRef = ref<HTMLElement | null>(null)
const sourceLoading = ref(false)
const sourceError = ref('')
let sourceController: AbortController | null = null
const receiptTotal = ref(0)
const pendingReceiptAmount = ref('0.0000')
const receiptSubmission = shallowRef<ReceiptSubmission | null>(null)
const receiptUnknown = ref(false)
const legacyVoidId = ref<string | null>(null)
const legacyVoidReason = ref('')
const legacyVoidError = ref('')
const resubmittedFromId = ref<string | null>(null)
const receiptCancelTarget = shallowRef<SalesReceiptRequestDetailDto | null>(null)
const receiptCancelReason = ref('')
const receiptCancelBusy = ref(false)
const receiptCancelError = ref('')
let receiptCancelController: AbortController | null = null
const toast = useQsToast()
const detail = ref<SalesOrderDetailDto | null>(null)
const validPaymentCount = computed(() => countValidSalesOrderPayments(detail.value?.payments ?? []))
const totalPaymentCount = computed(() => detail.value?.payments.length ?? 0)
const pendingReceiptCount = computed(() => countPendingReceiptRequests(receiptCounts.value))
const totalReceiptCount = computed(() => countTotalReceiptRequests(receiptCounts.value))
const receiptTabItems = computed(() => [
  { label: `实际收款（有效：${validPaymentCount.value}/${totalPaymentCount.value}）`, value: 'payments' },
  { label: `收款申请（处理中：${pendingReceiptCount.value}/${totalReceiptCount.value}）`, value: 'requests' },
])
const receiptFilterItems = computed(() => [
  { count: totalReceiptCount.value, label: '全部', value: 'ALL' },
  { count: receiptCounts.value.PENDING_REVIEW, label: '待发群', value: 'PENDING_REVIEW' },
  { count: receiptCounts.value.PENDING_CONFIRM, label: '待确认', value: 'PENDING_CONFIRM' },
  { count: receiptCounts.value.PENDING_POSTING, label: '待入账', value: 'PENDING_POSTING' },
  { count: receiptCounts.value.APPROVED, label: '已完成', value: 'APPROVED' },
  { count: receiptCounts.value.REJECTED, label: '已驳回', value: 'REJECTED' },
  { count: receiptCounts.value.CANCELLED, label: '已取消', value: 'CANCELLED' },
])
const loading = ref(false)
const errorMessage = ref<string | null>(null)
const activeChangeTab = ref<'status' | 'amount'>('status')
const modalState = ref(resolveSalesOrderModalInitialState(props.initialAction))
const actionSubmitting = ref(false)
const actionUploading = ref(false)
const actionError = ref('')
const paymentErrors = shallowRef<SalesOrderPaymentDraftErrors>({})
const receiptErrors = shallowRef<SalesOrderPaymentDraftErrors>({})
const paymentType = ref<SalesOrderPaymentDraft['paymentType']>(null)
const paymentAmount = ref<null | string>(null)
const paymentReceivedAt = ref('')
const paymentMethod = ref<string | null>(null)
const paymentRemark = ref('')
const paymentVoucher = shallowRef<UploadedVoucher | null>(null)
const deliveryReceipt = shallowRef<UploadedVoucher | null>(null)
const deliveryReceiptRemark = ref('')
const paymentTermsEditing = ref(false)
const paymentTermsTotal = ref<string | null>(null)
const paymentTermsDeposit = ref<string | null>(null)
const paymentTermsReason = ref('')
const paymentTermsErrors = shallowRef<Record<string, string>>({})
const paymentTermsError = ref('')
const paymentTermsSubmitting = ref(false)
const paymentFileInputRef = useTemplateRef<HTMLInputElement>('paymentFileInputRef')
const receiptFileInputRef = useTemplateRef<HTMLInputElement>('receiptFileInputRef')
let requestVersion = 0
let detailAbortController: AbortController | null = null
let paymentTermsAbortController: AbortController | null = null
let actionAbortController: AbortController | null = null
const paymentMethodCatalog = useDictionaryCatalog('payment.method')

const modalVisible = computed({
  get: () => props.modelValue,
  set: value => emit('update:modelValue', value),
})
const recordsModalTitle = computed(() => ({
  payments: '订单收款',
  documents: '订单凭证',
  changes: '变更记录',
})[props.kind])
const modalTitle = computed(() => ({
  'create-payment': t('salesReceipt.create'),
  'create-receipt': '货物签收',
  'records': recordsModalTitle.value,
})[modalState.value.view])
const modalDescription = computed(() => props.order === null
  ? '查看销售订单相关记录。'
  : `${props.order.orderNo} · ${props.order.customerName}`)
const recordsModalIcon = computed(() => ({
  payments: 'i-lucide:hand-coins',
  documents: 'i-lucide:files',
  changes: 'i-lucide:history',
})[props.kind])
const modalIcon = computed(() => ({
  'create-payment': 'i-lucide:hand-coins',
  'create-receipt': 'i-lucide:package-check',
  'records': recordsModalIcon.value,
})[modalState.value.view])
const modalSize = computed(() => modalState.value.view === 'create-receipt' ? 'md' : 'xl')
const activeDocuments = computed(() => detail.value?.documents.filter(
  document => document.detachedAt === null,
) ?? [])
const changeTabs = computed(() => [
  {
    label: `变更记录（${detail.value?.statusHistory.length ?? 0}）`,
    value: 'status',
  },
  {
    label: `金额变更（${detail.value?.amountRevisions.length ?? 0}）`,
    value: 'amount',
  },
])
const canRecordPayment = computed(() => (
  auth('sales-orders:payment') && auth('sales-orders:document')
))
/**
 * 收款约定只允许已确认订单修改，并且属于“记录”视图的收款语境；
 * 它与客户/出单信息不是同一套资格，因此不放进订单编辑弹窗。
 */
const canEditPaymentTerms = computed(() => (
  modalState.value.view === 'records'
  && props.kind === 'payments'
  && auth('sales-orders:update')
  && detail.value?.orderStatus === 'CONFIRMED'
))
const paymentTermsBalance = computed(() => detail.value === null
  ? null
  : salesOrderPaymentTermsBalance(
      paymentTermsTotal.value ?? '',
      paymentTermsDeposit.value,
    ))
const paymentTermsAdjustment = computed(() => detail.value === null
  ? null
  : salesOrderPaymentTermsAdjustment(
      detail.value.amounts.lineSubtotalAmount,
      paymentTermsTotal.value,
    ))
const paymentTermsAdjustmentLabel = computed(() => {
  switch (paymentTermsAdjustment.value?.kind) {
    case 'SURCHARGE': return '加收'
    case 'DISCOUNT': return '折让'
    default: return '无差额'
  }
})
const paymentTermsChanged = computed(() => detail.value === null
  ? false
  : salesOrderPaymentTermsDraftChanged(
      detail.value.amounts.agreedTotalAmount,
      detail.value.amounts.depositDueAmount,
      {
        agreedTotalAmount: paymentTermsTotal.value,
        depositDueAmount: paymentTermsDeposit.value,
        reason: paymentTermsReason.value,
      },
    ))
const actionLocked = computed(() => actionSubmitting.value || actionUploading.value)
const paymentLocked = computed(() => (
  actionLocked.value || receiptUnknown.value || paymentTermsSubmitting.value
))
const {
  handlers: paymentDropHandlers,
  isDragging: paymentDragging,
} = useFileDrop({
  accept: IMAGE_ONLY_ACCEPT,
  disabled: computed(() => paymentLocked.value || paymentVoucher.value !== null),
  onFiles: (files) => {
    const file = files[0]
    if (file !== undefined) {
      void uploadActionVoucher(file, 'payment')
    }
  },
  onInvalid: () => {
    actionError.value = '仅支持 JPG/PNG/WebP 图片'
  },
})
const {
  handlers: receiptDropHandlers,
  isDragging: receiptDragging,
} = useFileDrop({
  accept: IMAGE_ONLY_ACCEPT,
  disabled: computed(() => actionLocked.value || deliveryReceipt.value !== null),
  onFiles: (files) => {
    const file = files[0]
    if (file !== undefined) {
      void uploadActionVoucher(file, 'receipt')
    }
  },
  onInvalid: () => {
    actionError.value = '仅支持 JPG/PNG/WebP 图片'
  },
})
// 销售原币金额统一两位小数；资金账户人民币仍独立按两位展示。
const paymentCurrencies = computed(() => props.currencies.map(currency => ({ ...currency, minorUnit: 2 as const })))
const paymentTypeOptions: Array<{
  label: string
  value: NonNullable<SalesOrderPaymentDraft['paymentType']>
}> = [
  { label: '定金', value: 'DEPOSIT' },
  { label: '过程款', value: 'PROGRESS' },
  { label: '开票税金', value: 'INVOICE_TAX' },
  { label: '尾款', value: 'BALANCE' },
  { label: '其他', value: 'OTHER' },
]

function paymentTypeLabel(value: SalesOrderPaymentDto['paymentType']): string {
  return {
    BALANCE: '尾款',
    COD_BALANCE: '代收尾款',
    DEPOSIT: '定金',
    INVOICE_TAX: '开票税金',
    OTHER: '其他',
    PROGRESS: '过程款',
  }[value]
}

/** 收款来源标签：代收回填由对账结算产生，属于表内代收；历史收款是接入审核前的遗留数据。 */
function paymentOriginLabel(value: SalesOrderPaymentDto['origin']): string {
  return {
    COD_SETTLEMENT: '表内代收',
    LEGACY: '历史收款',
    REVIEWED: '财务审核',
  }[value]
}

function paymentOriginTagClass(value: SalesOrderPaymentDto['origin']): string {
  return {
    COD_SETTLEMENT: 'border-sky-500/30 bg-sky-500/8 text-sky-700 dark:text-sky-300',
    LEGACY: 'border-border bg-muted text-muted-foreground',
    REVIEWED: '',
  }[value]
}

function paymentMethodLabel(value: string | null): string {
  if (value === null || value.trim() === '') {
    return '—'
  }
  return paymentMethodCatalog.resolve(value)?.label ?? value
}

function documentTypeLabel(value: SalesOrderDocumentDto['documentType']): string {
  return {
    DELIVERY_RECEIPT: '签收单',
    ORDER_ISSUANCE_VOUCHER: '出单凭证',
    PAYMENT_VOUCHER: '收款凭证',
  }[value]
}

/** 凭证类型以稳定语义色辅助识别，文字仍是凭证类型的唯一含义来源。 */
function documentTypeTagClass(value: SalesOrderDocumentDto['documentType']): string {
  return {
    DELIVERY_RECEIPT: 'border-amber-500/30 bg-amber-500/8 text-amber-700 dark:text-amber-300',
    ORDER_ISSUANCE_VOUCHER: 'border-blue-500/30 bg-blue-500/8 text-blue-700 dark:text-blue-300',
    PAYMENT_VOUCHER: 'border-emerald-500/30 bg-emerald-500/8 text-emerald-700 dark:text-emerald-300',
  }[value]
}

function documentAssociationLabel(document: SalesOrderDocumentDto): string {
  return document.documentType === 'PAYMENT_VOUCHER'
    ? '已关联实际收款记录'
    : '订单级凭证'
}

function linkedPayment(document: SalesOrderDocumentDto): SalesOrderPaymentDto | null {
  return document.paymentId === null
    ? null
    : detail.value?.payments.find(payment => payment.id === document.paymentId) ?? null
}

function statusDimensionLabel(value: SalesOrderStatusHistoryDto['dimension']): string {
  return {
    ORDER: '订单状态',
    FULFILLMENT: '订单进度',
    PAYMENT: '付款状态',
    CUSTOMER: '客户信息',
    SALES_INFO: '出单信息',
  }[value] ?? '变更记录'
}

function statusValueLabel(value: string): string {
  return {
    DRAFT: '草稿',
    CONFIRMED: '已确认',
    PENDING_RECONCILIATION: '待对账',
    COMPLETED: '已完成',
    CANCELLED: '已取消',
    PENDING: '待采购',
    PREPARING: '备货中',
    LAND_TRANSIT: '陆运中',
    WAREHOUSE_ARRIVED: '已到仓',
    SEA_TRANSIT: '海运中',
    SIGNED: '已签收',
    UNPAID: '未付款',
    PARTIALLY_PAID: '部分付款',
    PAID: '已付清',
    BEFORE: '修改前',
    AFTER: '修改后',
  }[value] ?? value
}

function optionalText(value: string | null): string {
  return value?.trim() || '—'
}

/** 收款金额与剩余应收分别使用稳定的业务语义色，原因原文仍由文本片段完整组成。 */
function paymentStatusReasonSegmentClass(
  tone: SalesOrderPaymentStatusReasonTone,
): string {
  return {
    default: '',
    outstanding: 'text-destructive font-semibold',
    received: 'text-emerald-700 dark:text-emerald-300 font-semibold',
  }[tone]
}

function amountRevisionItems(revision: SalesOrderAmountRevisionDto) {
  return [
    {
      label: '销售总价',
      oldValue: revision.oldAgreedTotalAmount,
      newValue: revision.newAgreedTotalAmount,
    },
    {
      label: '定金',
      oldValue: revision.oldDepositDueAmount,
      newValue: revision.newDepositDueAmount,
    },
    {
      label: '尾款',
      oldValue: revision.oldBalanceDueAmount,
      newValue: revision.newBalanceDueAmount,
    },
  ]
}

function handleChangeTab(value: string | number): void {
  if (value === 'status' || value === 'amount') {
    activeChangeTab.value = value
  }
}

function releaseUploadedVoucher(voucher: UploadedVoucher | null): void {
  if (voucher?.previewUrl !== null && voucher?.previewUrl !== undefined) {
    URL.revokeObjectURL(voucher.previewUrl)
  }
}

function resetPaymentForm(): void {
  receiptSubmission.value = null
  receiptUnknown.value = false
  resubmittedFromId.value = null
  releaseUploadedVoucher(paymentVoucher.value)
  paymentType.value = null
  paymentAmount.value = null
  paymentReceivedAt.value = ''
  paymentMethod.value = null
  paymentRemark.value = ''
  paymentVoucher.value = null
  paymentErrors.value = {}
  actionError.value = ''
}

function resetReceiptForm(): void {
  releaseUploadedVoucher(deliveryReceipt.value)
  deliveryReceipt.value = null
  deliveryReceiptRemark.value = ''
  receiptErrors.value = {}
  actionError.value = ''
}

function openPaymentModal(): void {
  cancelPaymentTermsEdit()
  cancelSourceRequest()
  if (!canRecordPayment.value || detail.value === null) {
    return
  }
  resetPaymentForm()
  modalState.value = { origin: 'records', view: 'create-payment' }
}

/** 单一弹窗宿主内切换视图，彻底避免表格快捷操作产生双弹窗闪屏。 */
function cancelActionView(): void {
  if (paymentLocked.value) {
    return
  }
  const action = resolveSalesOrderModalCancelAction(modalState.value)
  resetPaymentForm()
  resetReceiptForm()
  if (action === 'records') {
    modalState.value = { origin: 'records', view: 'records' }
  }
  else {
    modalVisible.value = false
  }
}

function clearPaymentError(field: string): void {
  paymentErrors.value = Object.fromEntries(
    Object.entries(paymentErrors.value).filter(([path]) => path !== field),
  )
  actionError.value = ''
}

function clearReceiptError(field: string): void {
  receiptErrors.value = Object.fromEntries(
    Object.entries(receiptErrors.value).filter(([path]) => path !== field),
  )
  actionError.value = ''
}

function openPaymentFilePicker(): void {
  if (!actionLocked.value && paymentVoucher.value === null) {
    paymentFileInputRef.value?.click()
  }
}

function openReceiptFilePicker(): void {
  if (!actionLocked.value && deliveryReceipt.value === null) {
    receiptFileInputRef.value?.click()
  }
}

async function uploadActionVoucher(
  file: File,
  target: 'payment' | 'receipt',
): Promise<void> {
  const failure = validateUploadFile(file, UPLOAD_POLICIES.IMAGE_ONLY)
  if (failure !== null) {
    actionError.value = failure === 'too-large'
      ? '凭证图片不能超过 10 MiB'
      : failure === 'empty'
        ? '凭证图片为空'
        : '仅支持 JPG/PNG/WebP 图片'
    return
  }
  actionAbortController?.abort()
  const controller = new AbortController()
  actionAbortController = controller
  actionUploading.value = true
  actionError.value = ''
  try {
    const response = await salesOrdersApi.uploadTemporaryDocument(
      file,
      controller.signal,
      // 收款凭证落资金凭证池；签收单落普通销售凭证池，两者都只允许图片。
      target === 'payment' ? 'PAYMENT_VOUCHER' : 'DELIVERY_RECEIPT',
    )
    if (controller.signal.aborted) {
      return
    }
    const uploaded: UploadedVoucher = {
      ...response.data,
      previewUrl: response.data.mediaType === 'IMAGE' ? URL.createObjectURL(file) : null,
    }
    if (target === 'payment') {
      releaseUploadedVoucher(paymentVoucher.value)
      paymentVoucher.value = uploaded
      clearPaymentError('voucher')
    }
    else {
      releaseUploadedVoucher(deliveryReceipt.value)
      deliveryReceipt.value = uploaded
      clearReceiptError('receipt')
    }
  }
  catch (error) {
    if (!isSalesOrderAbortError(error)) {
      actionError.value = getSalesOrderApiFailure(error).message
    }
  }
  finally {
    if (actionAbortController === controller) {
      actionAbortController = null
      actionUploading.value = false
    }
  }
}

function handlePaymentFileInput(event: Event): void {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (file !== undefined) {
    void uploadActionVoucher(file, 'payment')
  }
}

function handleReceiptFileInput(event: Event): void {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (file !== undefined) {
    void uploadActionVoucher(file, 'receipt')
  }
}

function removePaymentVoucher(): void {
  if (actionLocked.value) {
    return
  }
  releaseUploadedVoucher(paymentVoucher.value)
  paymentVoucher.value = null
  clearPaymentError('voucher')
}

function removeDeliveryReceipt(): void {
  if (actionLocked.value) {
    return
  }
  releaseUploadedVoucher(deliveryReceipt.value)
  deliveryReceipt.value = null
  clearReceiptError('receipt')
}

async function submitPayment(): Promise<void> {
  const orderId = detail.value?.id
  if (orderId === undefined || actionLocked.value || !canRecordPayment.value) {
    return
  }
  if (receiptSubmission.value === null) {
    const result = buildSalesOrderPaymentRequest({
      amount: paymentAmount.value,
      paymentMethod: paymentMethod.value ?? '',
      paymentType: paymentType.value,
      receivedAt: paymentReceivedAt.value,
      remark: paymentRemark.value,
      voucherMediaAssetId: paymentVoucher.value?.mediaAssetId ?? null,
    }, 2)
    if (!result.valid) {
      paymentErrors.value = result.fieldErrors
      actionError.value = t('salesReceipt.invalid')
      return
    }
    receiptSubmission.value = freezeReceiptSubmission({
      ...result.request,
      ...(resubmittedFromId.value === null ? {} : { resubmittedFromId: resubmittedFromId.value }),
    }, crypto.randomUUID())
  }
  const controller = new AbortController()
  actionAbortController = controller
  actionSubmitting.value = true
  actionError.value = ''
  try {
    const frozen = receiptSubmission.value
    const submitted = await salesReceiptsApi.submit(orderId, frozen.payload, frozen.idempotencyKey, controller.signal)
    if (controller.signal.aborted) {
      return
    }
    resetPaymentForm()
    modalState.value = { origin: 'records', view: 'records' }
    activeReceiptTab.value = 'requests'
    receiptFilter.value = 'ALL'
    receiptPage.value = 1
    focusedReceiptId.value = submitted.data.id
    toast.success(t('salesReceipt.submitted'))
    await loadDetail()
    if (detail.value) {
      emit('detailUpdated', detail.value)
    }
  }
  catch (error) {
    receiptUnknown.value = isReceiptResultUnknown(error)
    if (!receiptUnknown.value) {
      receiptSubmission.value = null
    }
    actionError.value = receiptUnknown.value
      ? t('salesReceipt.unknown')
      : getSalesOrderApiFailure(error).message
  }
  finally {
    if (actionAbortController === controller) {
      actionAbortController = null
      actionSubmitting.value = false
    }
  }
}

function resubmitReceipt(request: SalesReceiptRequestDetailDto): void {
  if (!canRecordPayment.value) {
    return
  }
  resetPaymentForm()
  // 代收尾款是代收回填专用、不会出现在收款申请里；这里的判空只用于收窄类型。
  if (request.paymentType !== 'COD_BALANCE') {
    paymentType.value = request.paymentType
  }
  paymentAmount.value = request.amount
  paymentReceivedAt.value = request.receivedAt
  paymentMethod.value = request.paymentMethod
  paymentRemark.value = request.remark ?? ''
  resubmittedFromId.value = request.id
  // 新提交只允许图片；历史 DOCUMENT 凭证仅保留只读展示，重提时必须重新上传图片。
  if (request.voucher.mediaType !== 'IMAGE') {
    paymentVoucher.value = null
    paymentErrors.value = {
      voucher: '原收款凭证为文档，请重新上传 JPG/PNG/WebP 图片后提交',
    }
  }
  else {
    // 重提复用服务端冻结的图片凭证；不得撤销原申请的凭证引用。
    paymentVoucher.value = {
      mediaAssetId: request.voucher.mediaAssetId,
      originalFilename: request.voucher.title,
      mediaType: 'IMAGE',
      mimeType: request.voucher.mimeType ?? '',
      sizeBytes: '',
      previewUrl: null,
    }
  }
  modalState.value = { origin: 'records', view: 'create-payment' }
}

async function voidLegacyPayment(): Promise<void> {
  if (!detail.value || !legacyVoidId.value || actionLocked.value || !auth('sales-receipts:void')) {
    return
  }
  if (!legacyVoidReason.value.trim()) {
    legacyVoidError.value = t('salesReceipt.reasonRequired')
    return
  }
  const current = new AbortController()
  actionAbortController = current
  actionSubmitting.value = true
  legacyVoidError.value = ''
  try {
    const response = await salesOrdersApi.voidPayment(detail.value.id, legacyVoidId.value, {
      expectedOrderVersion: detail.value.version,
      reason: legacyVoidReason.value.trim(),
    }, current.signal)
    if (current.signal.aborted) {
      return
    }
    detail.value = response.data
    emit('detailUpdated', response.data)
    legacyVoidId.value = null
    legacyVoidReason.value = ''
    toast.success(t('salesReceipt.saved'))
  }
  catch (failure) {
    if (!current.signal.aborted) {
      legacyVoidError.value = getSalesOrderApiFailure(failure).message
    }
  }
  finally {
    if (actionAbortController === current) {
      actionAbortController = null
      actionSubmitting.value = false
    }
  }
}

async function submitDeliveryReceipt(): Promise<void> {
  const orderId = detail.value?.id
  const previousOrderStatus = detail.value?.orderStatus
  if (orderId === undefined || actionLocked.value) {
    return
  }
  const result = buildSalesOrderDeliveryReceiptRequest(
    deliveryReceipt.value?.mediaAssetId ?? null,
    deliveryReceiptRemark.value,
  )
  if (!result.valid) {
    receiptErrors.value = result.fieldErrors
    actionError.value = '请修正未通过校验的签收信息'
    return
  }

  const controller = new AbortController()
  actionAbortController = controller
  actionSubmitting.value = true
  actionError.value = ''
  try {
    const response = await salesOrdersApi.submitDeliveryReceipt(
      orderId,
      result.request,
      controller.signal,
    )
    if (controller.signal.aborted) {
      return
    }
    detail.value = response.data
    emit('detailUpdated', response.data)
    const returnToRecords = modalState.value.origin === 'records'
    resetReceiptForm()
    if (returnToRecords) {
      modalState.value = { origin: 'records', view: 'records' }
    }
    else {
      modalVisible.value = false
    }
    toast.success(
      previousOrderStatus === 'CONFIRMED'
      && response.data.orderStatus === 'PENDING_RECONCILIATION'
        ? '订单已签收且已付清，已自动进入待对账'
        : '签收单上传成功，订单及全部货件已签收',
    )
  }
  catch (error) {
    if (!isSalesOrderAbortError(error)) {
      actionError.value = getSalesOrderApiFailure(error).message
    }
  }
  finally {
    if (actionAbortController === controller) {
      actionAbortController = null
      actionSubmitting.value = false
    }
  }
}

function cancelSourceRequest(): void {
  sourceController?.abort()
  sourceController = null
  sourceLoading.value = false
}

function handleReceiptTab(value: string | number): void {
  if (value === 'payments' || value === 'requests') {
    cancelSourceRequest()
    activeReceiptTab.value = value
  }
}

async function filterReceiptRequests(value: string | number): Promise<void> {
  if (!['ALL', 'PENDING_REVIEW', 'PENDING_CONFIRM', 'PENDING_POSTING', 'APPROVED', 'REJECTED', 'CANCELLED'].includes(String(value))) {
    return
  }
  receiptFilter.value = value as typeof receiptFilter.value
  receiptPage.value = 1
  focusedReceiptId.value = null
  await loadDetail()
}

async function showPayment(paymentId: string): Promise<void> {
  cancelSourceRequest()
  sourceError.value = ''
  activeReceiptTab.value = 'payments'
  focusedPaymentId.value = paymentId
  await nextTick()
  const element = [...(paymentRecordsRef.value?.querySelectorAll<HTMLElement>('[data-payment-id]') ?? [])].find(item => item.dataset.paymentId === paymentId)
  element?.scrollIntoView({ block: 'nearest' })
  element?.focus({ preventScroll: true })
}

async function showReceiptSource(paymentId: string): Promise<void> {
  const orderId = detail.value?.id
  if (!orderId || sourceLoading.value) {
    return
  }
  const controller = new AbortController()
  sourceController = controller
  sourceLoading.value = true
  sourceError.value = ''
  try {
    const result = await findReceiptSourcePage(paymentId, async page => (await salesReceiptsApi.orderRequests(orderId, { status: 'APPROVED', page, pageSize: 20 }, controller.signal)).data, controller.signal)
    if (controller.signal.aborted || !props.modelValue || props.order?.id !== orderId) {
      return
    }
    if (!result) {
      sourceError.value = '未找到对应的来源申请，请刷新后重试。'
      return
    }
    receiptFilter.value = 'APPROVED'
    receiptPage.value = result.page
    focusedReceiptId.value = result.requestId
    activeReceiptTab.value = 'requests'
    await loadDetail()
  }
  catch (error) {
    if (!controller.signal.aborted) {
      sourceError.value = getSalesOrderApiFailure(error).message
    }
  }
  finally {
    if (sourceController === controller) {
      sourceController = null
      sourceLoading.value = false
    }
  }
}

function cancelDetailRequest(): void {
  requestVersion += 1
  detailAbortController?.abort()
  detailAbortController = null
}

function cancelActionRequest(): void {
  actionAbortController?.abort()
  actionAbortController = null
  actionSubmitting.value = false
  actionUploading.value = false
}

function cancelReceiptCancelRequest(): void {
  receiptCancelController?.abort()
  receiptCancelController = null
  receiptCancelBusy.value = false
}

function resetReceiptCancel(): void {
  cancelReceiptCancelRequest()
  receiptCancelTarget.value = null
  receiptCancelReason.value = ''
  receiptCancelError.value = ''
}

function setReceiptCancelVisible(value: boolean): void {
  if (!value && receiptCancelBusy.value) {
    return
  }
  if (!value) {
    receiptCancelTarget.value = null
    receiptCancelReason.value = ''
    receiptCancelError.value = ''
  }
}

function requestCancelReceipt(request: SalesReceiptRequestDetailDto): void {
  if (!canRecordPayment.value) {
    return
  }
  receiptCancelTarget.value = request
  receiptCancelReason.value = ''
  receiptCancelError.value = ''
}

async function submitReceiptCancel(): Promise<void> {
  const target = receiptCancelTarget.value
  if (!target || receiptCancelBusy.value || !canRecordPayment.value) {
    return
  }
  const request = buildReceiptCancelRequest(target, receiptCancelReason.value)
  if (!request.valid) {
    receiptCancelError.value = t('salesReceipt.cancelReasonRequired')
    return
  }
  const controller = new AbortController()
  receiptCancelController = controller
  receiptCancelBusy.value = true
  receiptCancelError.value = ''
  try {
    await salesReceiptsApi.cancel(request.orderId, request.requestId, request.payload, controller.signal)
    if (controller.signal.aborted) {
      return
    }
    if (receiptRequests.value.length === 1 && receiptPage.value > 1) {
      receiptPage.value -= 1
    }
    // 先释放提交态再关窗：QsGenericModal 在 submitting 期间拒绝受控关闭。
    receiptCancelBusy.value = false
    setReceiptCancelVisible(false)
    toast.success(t('salesReceipt.saved'))
    await loadDetail()
    if (detail.value) {
      emit('detailUpdated', detail.value)
    }
  }
  catch (failure) {
    if (controller.signal.aborted) {
      return
    }
    receiptCancelError.value = `${getSalesOrderApiFailure(failure).message} ${t('salesReceipt.refreshRequired')}`
    void loadDetail()
  }
  finally {
    if (receiptCancelController === controller) {
      receiptCancelController = null
      receiptCancelBusy.value = false
    }
  }
}

function cancelPaymentTermsEdit(): void {
  paymentTermsAbortController?.abort()
  paymentTermsAbortController = null
  paymentTermsEditing.value = false
  paymentTermsTotal.value = null
  paymentTermsDeposit.value = null
  paymentTermsReason.value = ''
  paymentTermsErrors.value = {}
  paymentTermsError.value = ''
  paymentTermsSubmitting.value = false
}

function startPaymentTermsEdit(): void {
  const current = detail.value
  if (current === null || !canEditPaymentTerms.value) {
    return
  }
  paymentTermsEditing.value = true
  paymentTermsTotal.value = current.amounts.agreedTotalAmount
  paymentTermsDeposit.value = current.amounts.depositDueAmount
  paymentTermsReason.value = ''
  paymentTermsErrors.value = {}
  paymentTermsError.value = ''
}

/**
 * 应收总额可以高于或低于产品小计；尾款随总额与定金实时重算，保存后服务端会
 * 写金额变更记录、重算付款状态，并在总额变化时作废进行中批次的对账结算。
 */
async function submitPaymentTerms(): Promise<void> {
  const current = detail.value
  const orderId = props.order?.id
  if (current === null || orderId === undefined || paymentTermsSubmitting.value) {
    return
  }
  const built = buildSalesOrderPaymentTermsRequest({
    receivedAmount: current.amounts.receivedAmount,
    pendingReceiptAmount: pendingReceiptAmount.value,
    draft: {
      agreedTotalAmount: paymentTermsTotal.value,
      depositDueAmount: paymentTermsDeposit.value,
      reason: paymentTermsReason.value,
    },
  })
  if (!built.valid) {
    paymentTermsErrors.value = { ...built.fieldErrors }
    return
  }
  paymentTermsErrors.value = {}
  paymentTermsError.value = ''
  const controller = new AbortController()
  paymentTermsAbortController = controller
  paymentTermsSubmitting.value = true
  try {
    const response = await salesOrdersApi.updatePaymentTerms(
      orderId,
      built.request,
      controller.signal,
    )
    if (controller.signal.aborted) {
      return
    }
    detail.value = response.data
    emit('detailUpdated', response.data)
    toast.success('收款约定已更新')
    cancelPaymentTermsEdit()
  }
  catch (error) {
    if (controller.signal.aborted || isSalesOrderAbortError(error)) {
      return
    }
    const failure = getSalesOrderApiFailure(error)
    paymentTermsError.value = failure.message
    paymentTermsErrors.value = { ...paymentTermsErrors.value, ...failure.fieldErrors }
  }
  finally {
    if (paymentTermsAbortController === controller) {
      paymentTermsAbortController = null
    }
    paymentTermsSubmitting.value = false
  }
}

/** 每次打开都读取最新详情，避免列表计数和弹窗记录在状态变更后出现时间差。 */
async function loadDetail(): Promise<void> {
  const orderId = props.order?.id
  if (!props.modelValue || orderId === undefined) {
    return
  }

  cancelDetailRequest()
  const currentVersion = requestVersion
  const controller = new AbortController()
  detailAbortController = controller
  loading.value = true
  errorMessage.value = null
  detail.value = null

  try {
    const [response, requests] = await Promise.all([
      salesOrdersApi.getById(orderId, controller.signal),
      salesReceiptsApi.orderRequests(orderId, { page: receiptPage.value, pageSize: 20, status: receiptFilter.value === 'ALL' ? undefined : receiptFilter.value }, controller.signal),
    ])
    if (
      currentVersion !== requestVersion
      || controller.signal.aborted
      || props.order?.id !== orderId
      || !props.modelValue
    ) {
      return
    }
    detail.value = response.data
    receiptRequests.value = requests.data.items
    receiptTotal.value = requests.data.total
    receiptCounts.value = requests.data.statusCounts
    pendingReceiptAmount.value = requests.data.pendingAmount ?? '0.0000'
  }
  catch (error) {
    if (isSalesOrderAbortError(error) || currentVersion !== requestVersion) {
      return
    }
    errorMessage.value = getSalesOrderApiFailure(error).message
  }
  finally {
    if (currentVersion === requestVersion) {
      loading.value = false
      detailAbortController = null
    }
  }
}

watch(
  () => [props.modelValue, props.order?.id, props.kind] as const,
  ([visible, orderId]) => {
    cancelSourceRequest()
    if (!visible || orderId === undefined) {
      cancelSourceRequest()
      cancelDetailRequest()
      cancelActionRequest()
      cancelPaymentTermsEdit()
      resetReceiptCancel()
      resetPaymentForm()
      resetReceiptForm()
      detail.value = null
      errorMessage.value = null
      loading.value = false
      return
    }
    modalState.value = resolveSalesOrderModalInitialState(props.initialAction)
    cancelPaymentTermsEdit()
    resetReceiptCancel()
    if (modalState.value.view === 'create-payment') {
      resetPaymentForm()
    }
    else if (modalState.value.view === 'create-receipt') {
      resetReceiptForm()
    }
    receiptPage.value = 1
    activeChangeTab.value = 'status'
    activeReceiptTab.value = props.initialReceiptTab
    receiptFilter.value = 'ALL'
    focusedReceiptId.value = null
    focusedPaymentId.value = null
    sourceError.value = ''
    void loadDetail()
  },
  { immediate: true },
)

watch(() => accountStore.authEpoch, () => {
  cancelSourceRequest()
  cancelDetailRequest()
  cancelActionRequest()
  cancelPaymentTermsEdit()
  resetReceiptCancel()
  resetPaymentForm()
  legacyVoidId.value = null
  legacyVoidReason.value = ''
  receiptRequests.value = []
  detail.value = null
  modalVisible.value = false
})

onBeforeUnmount(() => {
  cancelSourceRequest()
  cancelDetailRequest()
  cancelActionRequest()
  cancelPaymentTermsEdit()
  resetReceiptCancel()
  releaseUploadedVoucher(paymentVoucher.value)
  releaseUploadedVoucher(deliveryReceipt.value)
})
</script>

<template>
  <QsGenericModal
    v-model="modalVisible"
    :title="modalTitle"
    :description="modalDescription"
    :loading="loading"
    :error="errorMessage"
    :size="modalSize"
    :submitting="paymentLocked"
    :dismiss-on-escape="!paymentLocked"
    :dismiss-on-overlay="!paymentLocked"
  >
    <template #header-leading>
      <FaIcon :name="modalIcon" class="size-5" aria-hidden="true" />
    </template>

    <template #header-extra>
      <div class="flex flex-wrap gap-2 items-center">
        <FaButton
          v-if="modalState.view === 'records' && kind === 'payments' && canEditPaymentTerms && !paymentTermsEditing"
          type="button"
          size="sm"
          variant="outline"
          @click="startPaymentTermsEdit"
        >
          <FaIcon name="i-lucide:badge-dollar-sign" aria-hidden="true" />修改收款约定
        </FaButton>
        <FaButton
          v-if="modalState.view === 'records' && kind === 'payments' && canRecordPayment"
          type="button"
          size="sm"
          @click="openPaymentModal"
        >
          <FaIcon name="i-lucide:circle-plus" aria-hidden="true" />{{ t('salesReceipt.create') }}
        </FaButton>
      </div>
    </template>

    <template #error-actions>
      <FaButton type="button" variant="outline" @click="loadDetail">
        <FaIcon name="i-lucide:refresh-cw" aria-hidden="true" />重新加载
      </FaButton>
    </template>

    <template v-if="detail && modalState.view === 'records'">
      <section v-if="kind === 'payments'" aria-label="订单收款" class="flex flex-col gap-4">
        <section
          v-if="paymentTermsEditing"
          aria-label="修改收款约定"
          class="p-4 border border-primary/25 rounded-xl bg-primary/[0.035] space-y-4"
        >
          <div class="min-w-0">
            <h3 class="qs-type-component-title m-0">
              修改收款约定
            </h3>
            <p class="qs-type-meta text-muted-foreground m-0 mt-1">
              约定总价是订单应收总额，可以高于或低于产品小计（加收/折让）；尾款自动按总额减定金重算。
              应收总额不能低于已收款与待审核收款合计；保存后写入金额变更记录并重算付款状态。
            </p>
          </div>
          <div class="gap-4 grid sm:grid-cols-3">
            <div class="min-w-0">
              <span class="qs-type-meta text-muted-foreground block">产品小计（只读）</span>
              <AmountDisplay
                :value="detail.amounts.lineSubtotalAmount"
                :currency="detail.currencyCode"
                :currencies="currencies"
                class="mt-1"
              />
            </div>
            <div class="min-w-0">
              <span class="qs-type-meta text-muted-foreground block">约定总价（应收总额）</span>
              <MoneyInput
                v-model="paymentTermsTotal"
                class="mt-1"
                :currency="detail.currencyCode"
                :currencies="paymentCurrencies"
                :currency-selectable="false"
                :disabled="paymentTermsSubmitting"
                min="0"
                @update:model-value="delete paymentTermsErrors.agreedTotalAmount"
              />
              <p v-if="paymentTermsErrors.agreedTotalAmount" class="text-xs text-destructive m-0 mt-1" role="alert">
                {{ paymentTermsErrors.agreedTotalAmount }}
              </p>
            </div>
            <div class="min-w-0">
              <span class="qs-type-meta text-muted-foreground block">调整额（自动）</span>
              <div v-if="paymentTermsAdjustment" class="mt-1 flex flex-wrap gap-x-2 gap-y-1 items-baseline">
                <span
                  class="qs-type-meta"
                  :class="paymentTermsAdjustment.kind === 'SURCHARGE' ? 'text-primary' : 'text-muted-foreground'"
                >
                  {{ paymentTermsAdjustmentLabel }}
                </span>
                <AmountDisplay
                  v-if="paymentTermsAdjustment.kind !== 'NONE'"
                  :value="paymentTermsAdjustment.amount"
                  :currency="detail.currencyCode"
                  :currencies="currencies"
                  :class="paymentTermsAdjustment.kind === 'SURCHARGE' ? 'text-primary' : ''"
                />
              </div>
              <span v-else class="qs-type-body-medium text-muted-foreground mt-1 block">—</span>
            </div>
            <div class="min-w-0">
              <span class="qs-type-meta text-muted-foreground block">约定定金</span>
              <MoneyInput
                v-model="paymentTermsDeposit"
                class="mt-1"
                :currency="detail.currencyCode"
                :currencies="paymentCurrencies"
                :currency-selectable="false"
                :disabled="paymentTermsSubmitting"
                min="0"
                @update:model-value="delete paymentTermsErrors.depositDueAmount"
              />
              <p v-if="paymentTermsErrors.depositDueAmount" class="text-xs text-destructive m-0 mt-1" role="alert">
                {{ paymentTermsErrors.depositDueAmount }}
              </p>
            </div>
            <div class="min-w-0">
              <span class="qs-type-meta text-muted-foreground block">约定尾款（自动）</span>
              <AmountDisplay
                v-if="paymentTermsBalance !== null"
                :value="paymentTermsBalance"
                :currency="detail.currencyCode"
                :currencies="currencies"
                class="mt-1"
              />
              <span v-else class="qs-type-body-medium text-muted-foreground mt-1 block">—</span>
            </div>
          </div>
          <div class="min-w-0">
            <label for="sales-order-payment-terms-reason" class="text-sm font-medium block">修改原因（必填）</label>
            <FaTextarea
              id="sales-order-payment-terms-reason"
              v-model="paymentTermsReason"
              maxlength="500"
              input-class="min-h-16"
              class="mt-1.5 w-full"
              :disabled="paymentTermsSubmitting"
              @update:model-value="delete paymentTermsErrors.reason"
            />
            <p v-if="paymentTermsErrors.reason" class="text-xs text-destructive m-0 mt-1" role="alert">
              {{ paymentTermsErrors.reason }}
            </p>
          </div>
          <FaAlert v-if="paymentTermsError" variant="destructive" :title="paymentTermsError" />
          <div class="flex flex-wrap gap-2 justify-end">
            <FaButton
              type="button"
              variant="outline"
              :disabled="paymentTermsSubmitting"
              @click="cancelPaymentTermsEdit"
            >
              取消
            </FaButton>
            <FaButton
              type="button"
              :loading="paymentTermsSubmitting"
              :disabled="paymentTermsSubmitting || !paymentTermsChanged"
              @click="submitPaymentTerms"
            >
              保存收款约定
            </FaButton>
          </div>
        </section>
        <dl class="m-0 p-4 border border-border rounded-xl bg-muted/15 gap-4 grid sm:grid-cols-3">
          <div>
            <dt class="qs-type-meta mb-2">
              有效已收款
            </dt><dd class="text-primary m-0">
              <AmountDisplay :value="detail.amounts.receivedAmount" :currency="detail.currencyCode" :currencies="currencies" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta mb-2">
              待审核金额
            </dt><dd class="m-0">
              <AmountDisplay :value="pendingReceiptAmount" :currency="detail.currencyCode" :currencies="currencies" />
            </dd>
          </div>
          <div>
            <dt class="qs-type-meta mb-2">
              待收金额
            </dt><dd class="m-0">
              <AmountDisplay :value="detail.amounts.outstandingAmount" :currency="detail.currencyCode" :currencies="currencies" />
            </dd>
          </div>
        </dl>
        <p class="qs-type-meta m-0">
          待审核金额不计入有效已收款，也不抵扣待收金额；表内代收由顺联航账单结算自动回填，不能手工新增。
        </p>
        <FaAlert v-if="sourceError" variant="destructive" :title="sourceError" />
        <QsStatusSwitchToolbar
          :model-value="activeReceiptTab"
          :items="receiptTabItems"
          aria-label="订单收款类型"
          stretch
          @update:model-value="handleReceiptTab"
        />
        <template v-if="activeReceiptTab === 'requests'">
          <QsStatusSwitchToolbar
            :model-value="receiptFilter"
            :items="receiptFilterItems"
            aria-label="收款申请状态筛选"
            @update:model-value="filterReceiptRequests"
          />
          <OrderReceiptRequests v-model:page="receiptPage" :items="receiptRequests" :currencies="currencies" :total="receiptTotal" :focused-id="focusedReceiptId" :can-submit="canRecordPayment" @cancel="requestCancelReceipt" @resubmit="resubmitReceipt" @page-change="loadDetail" @show-payment="showPayment" />
        </template>
        <template v-else>
          <div ref="paymentRecordsRef">
            <FaEmpty
              v-if="detail.payments.length === 0"
              icon="i-lucide:hand-coins"
              title="暂无实际收款记录"
              description="该订单还没有有效或已作废的收款记录。"
              class="py-10"
            />
            <ul v-else class="m-0 p-0 list-none border-y border-border divide-border divide-y">
              <li
                v-for="payment in detail.payments"
                :key="payment.id"
                :data-payment-id="payment.id"
                tabindex="-1"
                :class="focusedPaymentId === payment.id ? 'ring-2 ring-primary/30' : ''"
                class="px-3 py-4 rounded-lg gap-4 grid sm:grid-cols-[minmax(0,1fr)_auto]"
              >
                <div class="min-w-0">
                  <div class="flex flex-wrap gap-2 items-center">
                    <h3 class="qs-type-section-title m-0">
                      {{ paymentTypeLabel(payment.paymentType) }}
                    </h3>
                    <FaTag
                      variant="outline"
                      class="qs-type-status-tag"
                      :class="payment.voidedAt === null
                        ? 'border-primary/30 bg-primary/10 text-primary'
                        : 'border-destructive/30 bg-destructive/10 text-destructive'"
                    >
                      {{ payment.voidedAt === null ? '有效' : '已作废' }}
                    </FaTag>
                    <FaTag
                      variant="outline"
                      class="qs-type-status-tag"
                      :class="paymentOriginTagClass(payment.origin)"
                    >
                      {{ paymentOriginLabel(payment.origin) }}
                    </FaTag>
                    <FaButton v-if="payment.origin === 'REVIEWED'" variant="link" size="sm" :disabled="sourceLoading" @click="showReceiptSource(payment.id)">
                      查看来源申请
                    </FaButton>
                  </div>
                  <p class="qs-type-meta m-0 mt-2">
                    收款时间：<DateTimeDisplay :value="payment.receivedAt" />
                  </p>
                  <dl class="text-sm m-0 mt-3 gap-x-5 gap-y-2 grid sm:grid-cols-2">
                    <div>
                      <dt class="text-muted-foreground inline">
                        收款方式：
                      </dt><dd class="m-0 inline">
                        {{ paymentMethodLabel(payment.paymentMethod) }}
                      </dd>
                    </div>
                    <div class="sm:col-span-2">
                      <dt class="text-muted-foreground inline">
                        备注：
                      </dt><dd class="m-0 inline break-words">
                        {{ optionalText(payment.remark) }}
                      </dd>
                    </div>
                    <div class="sm:col-span-2">
                      <dt class="text-muted-foreground inline">
                        记录人：
                      </dt>
                      <dd class="m-0 flex flex-col gap-1 items-start">
                        <QsPersonDisplay :display-name="payment.createdBy.displayName" size="sm" :avatar-url="payment.createdBy.avatarUrl" />
                        <span class="text-muted-foreground"><DateTimeDisplay :value="payment.createdAt" /></span>
                      </dd>
                    </div>
                  </dl>
                  <div v-if="payment.voucher" class="mt-3 p-3 border border-border rounded-lg bg-muted/15 flex gap-3 min-w-0 items-center">
                    <FaImagePreview
                      v-if="payment.voucher.mediaType === 'IMAGE'"
                      :src="mediaThumbnailUrl(payment.voucher.contentUrl) ?? payment.voucher.contentUrl"
                      class="rounded-md shrink-0 size-14 object-cover"
                      :aria-label="`收款凭证 ${payment.voucher.title || payment.voucher.originalFilename}`"
                    />
                    <a
                      v-else
                      :href="payment.voucher.contentUrl"
                      target="_blank"
                      rel="noopener noreferrer"
                      class="border border-border rounded-md bg-background flex shrink-0 size-14 items-center justify-center"
                    >
                      <FaIcon name="i-lucide:file-text" class="text-muted-foreground size-6" aria-hidden="true" />
                    </a>
                    <div class="min-w-0">
                      <p class="text-sm font-medium m-0 truncate">
                        {{ payment.voucher.title || payment.voucher.originalFilename }}
                      </p>
                      <p class="qs-type-meta m-0 mt-1 truncate">
                        {{ payment.voucher.originalFilename }}
                      </p>
                    </div>
                  </div>
                  <!-- 代收回填没有凭证文件：凭证即产生这笔收款的账单结算记录。 -->
                  <p v-else class="qs-type-meta m-0 mt-3">
                    无收款凭证（凭证见对应的顺联航账单结算记录）
                  </p>
                  <div
                    v-if="payment.voidedAt"
                    class="text-sm mt-3 p-3 border border-destructive/20 rounded-lg bg-destructive/5"
                  >
                    <p class="m-0 break-words">
                      作废原因：{{ optionalText(payment.voidReason) }}
                    </p>
                    <div class="mt-1 flex flex-col gap-1 items-start">
                      <QsPersonDisplay v-if="payment.voidedBy" :display-name="payment.voidedBy.displayName" size="sm" :avatar-url="payment.voidedBy.avatarUrl" />
                      <span v-else class="text-muted-foreground">未知用户</span>
                      <span class="text-muted-foreground"><DateTimeDisplay :value="payment.voidedAt" /></span>
                    </div>
                  </div>
                </div>
                <AmountDisplay
                  :value="payment.amount"
                  :currency="detail.currencyCode"
                  :currencies="currencies"
                  class="qs-type-data-emphasis text-primary font-semibold whitespace-nowrap self-start sm:text-right"
                />
                <div v-if="payment.origin === 'LEGACY'" class="sm:col-span-2">
                  <p class="text-sm text-muted-foreground">
                    {{ t('salesReceipt.legacy') }}
                  </p>
                  <FaButton v-if="!payment.voidedAt && auth('sales-receipts:void') && legacyVoidId !== payment.id" variant="outline" :disabled="actionLocked" @click="legacyVoidId = payment.id; legacyVoidReason = ''; legacyVoidError = ''">
                    {{ t('salesReceipt.void') }}
                  </FaButton>
                  <div v-if="legacyVoidId === payment.id" class="space-y-3">
                    <FaAlert v-if="legacyVoidError" variant="destructive" :title="legacyVoidError" />
                    <FaTextarea v-model="legacyVoidReason" :maxlength="500" :aria-label="t('salesReceipt.reason')" :placeholder="t('salesReceipt.reasonRequired')" :disabled="actionLocked" />
                    <div class="flex gap-3">
                      <FaButton variant="outline" :disabled="actionLocked" @click="legacyVoidId = null">
                        {{ t('salesReceipt.cancel') }}
                      </FaButton><FaButton :loading="actionSubmitting" :disabled="actionLocked" @click="voidLegacyPayment">
                        {{ t('salesReceipt.confirm') }}
                      </FaButton>
                    </div>
                  </div>
                </div>
              </li>
            </ul>
          </div>
        </template>
      </section>

      <section v-else-if="kind === 'documents'" aria-label="订单凭证列表">
        <FaEmpty
          v-if="activeDocuments.length === 0"
          icon="i-lucide:files"
          title="暂无订单凭证"
          description="该订单目前没有有效凭证。"
          class="py-10"
        />
        <ul v-else class="m-0 p-0 list-none border-y border-border divide-border divide-y">
          <li
            v-for="document in activeDocuments"
            :key="document.id"
            class="py-4 flex gap-4 min-w-0 items-start"
          >
            <FaImagePreview
              v-if="document.mediaType === 'IMAGE'"
              :src="mediaThumbnailUrl(document.contentUrl) ?? document.contentUrl"
              class="shrink-0 size-20 object-cover"
              role="img"
              :aria-label="`凭证图片 ${document.title || document.originalFilename}`"
            >
              <template #error>
                <div class="text-muted-foreground flex size-20 items-center justify-center">
                  <FaIcon name="i-lucide:image-off" class="size-8" aria-hidden="true" />
                  <span class="sr-only">凭证图片加载失败</span>
                </div>
              </template>
            </FaImagePreview>
            <a
              v-else
              :href="document.contentUrl"
              target="_blank"
              rel="noopener noreferrer"
              class="border border-border rounded-lg bg-muted/30 flex shrink-0 size-20 items-center justify-center overflow-hidden"
              :aria-label="`打开凭证 ${document.title || document.originalFilename}`"
            >
              <FaIcon name="i-lucide:file-text" class="text-muted-foreground size-8" aria-hidden="true" />
            </a>
            <div class="flex-1 min-w-0">
              <div class="flex flex-wrap gap-2 items-center">
                <h3 class="qs-type-section-title m-0 break-words">
                  {{ document.title || document.originalFilename }}
                </h3>
                <FaTag
                  variant="outline"
                  class="qs-type-status-tag"
                  :class="documentTypeTagClass(document.documentType)"
                >
                  {{ documentTypeLabel(document.documentType) }}
                </FaTag>
              </div>
              <p class="qs-type-meta m-0 mt-1 break-all">
                {{ document.originalFilename }}<template v-if="document.mimeType">
                  · {{ document.mimeType }}
                </template><template v-if="document.sizeBytes">
                  · {{ document.sizeBytes }} bytes
                </template>
              </p>
              <p class="text-sm m-0 mt-2 break-words">
                备注：{{ optionalText(document.remark) }}
              </p>
              <div
                v-if="linkedPayment(document)"
                class="text-sm mt-3 p-3 border border-primary/40 rounded-lg bg-primary/5 flex flex-wrap gap-x-4 gap-y-2 items-center"
              >
                <span>收款类型：{{ paymentTypeLabel(linkedPayment(document)!.paymentType) }}</span>
                <span class="inline-flex gap-1 items-center">
                  收款金额：
                  <AmountDisplay
                    :value="linkedPayment(document)!.amount"
                    :currency="detail.currencyCode"
                    :currencies="currencies"
                    class="text-primary"
                  />
                </span>
                <span>收款时间：<DateTimeDisplay :value="linkedPayment(document)!.receivedAt" /></span>
                <FaTag
                  variant="outline"
                  class="qs-type-status-tag"
                  :class="linkedPayment(document)!.voidedAt === null
                    ? 'border-primary/30 bg-primary/10 text-primary'
                    : 'border-destructive/30 bg-destructive/10 text-destructive'"
                >
                  {{ linkedPayment(document)!.voidedAt === null ? '有效' : '已作废' }}
                </FaTag>
              </div>
              <div class="qs-type-meta mt-3 flex flex-wrap gap-x-4 gap-y-2 items-center">
                <span class="inline-flex gap-2 items-center">
                  上传人：<QsPersonDisplay :display-name="document.createdBy.displayName" size="sm" :avatar-url="document.createdBy.avatarUrl" />
                </span>
                <span>上传时间：<DateTimeDisplay :value="document.createdAt" /></span>
                <span>{{ documentAssociationLabel(document) }}</span>
              </div>
            </div>
          </li>
        </ul>
      </section>

      <section v-else-if="kind === 'changes'" aria-label="订单变更记录">
        <FaTabs
          :model-value="activeChangeTab"
          :list="changeTabs"
          list-class="h-auto min-h-11 w-full"
          content-class="mt-4 min-w-0"
          @update:model-value="handleChangeTab"
        >
          <template #status>
            <FaEmpty
              v-if="detail.statusHistory.length === 0"
              icon="i-lucide:history"
              title="暂无变更记录"
              description="订单状态、进度、付款、客户信息与出单信息尚无变更记录。"
              class="py-10"
            />
            <ul v-else class="m-0 p-0 list-none border-y border-border divide-border divide-y">
              <li v-for="history in detail.statusHistory" :key="history.id" class="py-4">
                <div class="flex flex-wrap gap-2 items-center justify-between">
                  <h3 class="qs-type-section-title m-0">
                    {{ statusDimensionLabel(history.dimension) }}
                  </h3>
                  <DateTimeDisplay :value="history.changedAt" class="qs-type-meta" />
                </div>
                <p class="m-0 mt-2 flex flex-wrap gap-2 items-center">
                  <FaTag variant="outline" class="qs-type-status-tag">
                    {{ statusValueLabel(history.fromStatus) }}
                  </FaTag>
                  <FaIcon name="i-lucide:arrow-right" class="text-muted-foreground size-4" aria-hidden="true" />
                  <FaTag variant="outline" class="qs-type-status-tag">
                    {{ statusValueLabel(history.toStatus) }}
                  </FaTag>
                </p>
                <p class="text-sm m-0 mt-3 break-words">
                  <span>原因：</span><span
                    v-for="(segment, index) in splitSalesOrderPaymentStatusReason(optionalText(history.reason))"
                    :key="`${history.id}-${index}`"
                    :class="paymentStatusReasonSegmentClass(segment.tone)"
                  >{{ segment.text }}</span>
                </p>
                <div class="qs-type-meta mt-2 inline-flex gap-2 items-center">
                  操作人：<QsPersonDisplay :display-name="history.changedBy.displayName" size="sm" :avatar-url="history.changedBy.avatarUrl" />
                </div>
              </li>
            </ul>
          </template>

          <template #amount>
            <FaEmpty
              v-if="detail.amountRevisions.length === 0"
              icon="i-lucide:badge-dollar-sign"
              title="暂无金额变更"
              description="销售总价、定金和尾款尚无修改记录。"
              class="py-10"
            />
            <ul v-else class="m-0 p-0 list-none border-y border-border divide-border divide-y">
              <li v-for="revision in detail.amountRevisions" :key="revision.id" class="py-4">
                <div class="flex flex-wrap gap-2 items-center justify-between">
                  <h3 class="qs-type-section-title m-0">
                    金额约定变更
                  </h3>
                  <DateTimeDisplay :value="revision.changedAt" class="qs-type-meta" />
                </div>
                <div class="mt-3 gap-3 grid md:grid-cols-3">
                  <div
                    v-for="amount in amountRevisionItems(revision)"
                    :key="amount.label"
                    class="p-3 border border-border rounded-lg bg-muted/15"
                  >
                    <p class="qs-type-compact-label m-0">
                      {{ amount.label }}
                    </p>
                    <div class="mt-2 flex flex-wrap gap-2 items-center">
                      <AmountDisplay :value="amount.oldValue" :currency="detail.currencyCode" :currencies="currencies" />
                      <FaIcon name="i-lucide:arrow-right" class="text-muted-foreground size-4" aria-hidden="true" />
                      <AmountDisplay :value="amount.newValue" :currency="detail.currencyCode" :currencies="currencies" />
                    </div>
                  </div>
                </div>
                <p class="text-sm m-0 mt-3 break-words">
                  原因：{{ revision.reason }}
                </p>
                <div class="qs-type-meta mt-2 inline-flex gap-2 items-center">
                  操作人：<QsPersonDisplay :display-name="revision.changedBy.displayName" size="sm" :avatar-url="revision.changedBy.avatarUrl" />
                </div>
              </li>
            </ul>
          </template>
        </FaTabs>
      </section>
    </template>

    <template v-if="detail && modalState.view === 'create-payment'">
      <p v-if="resubmittedFromId" class="text-sm text-muted-foreground break-words">
        {{ t('salesReceipt.rejectedReason') }}: {{ receiptRequests.find(request => request.id === resubmittedFromId)?.reviewRemark }}
      </p>
      <FaAlert
        v-if="actionError"
        variant="destructive"
        icon="i-lucide:circle-alert"
        :title="t('salesReceipt.notSubmitted')"
        :description="actionError"
        class="mb-4"
        role="alert"
      />

      <FaForm
        :model="{ paymentType, paymentAmount, paymentReceivedAt, paymentMethod, paymentRemark }"
        :disabled="paymentLocked"
      >
        <div class="gap-x-4 gap-y-1 grid sm:grid-cols-2">
          <FaFormItem name="paymentType" label="收款类型" required>
            <FaSelect
              v-model="paymentType"
              :options="paymentTypeOptions"
              placeholder="请选择收款类型"
              class="min-h-11 w-full sm:min-h-9"
              @update:model-value="clearPaymentError('paymentType')"
            />
            <p v-if="paymentErrors.paymentType" class="text-xs text-destructive m-0 mt-1">
              {{ paymentErrors.paymentType }}
            </p>
          </FaFormItem>
          <FaFormItem name="paymentAmount" label="收款金额" required>
            <MoneyInput
              v-model="paymentAmount"
              :currency="detail?.currencyCode ?? null"
              :currencies="paymentCurrencies"
              :disabled="paymentLocked"
              :currency-selectable="false"
              min="0.01"
              @update:model-value="clearPaymentError('amount')"
            />
            <p v-if="paymentErrors.amount" class="text-xs text-destructive m-0 mt-1">
              {{ paymentErrors.amount }}
            </p>
          </FaFormItem>
          <FaFormItem name="paymentReceivedAt" label="收款时间" required :auto-bind="false">
            <QsDateTimeField
              v-model="paymentReceivedAt"
              precision="minute"
              disable-future
              placeholder="请选择收款时间"
              aria-label="收款时间"
              @change="clearPaymentError('receivedAt')"
            />
            <p v-if="paymentErrors.receivedAt" class="text-xs text-destructive m-0 mt-1">
              {{ paymentErrors.receivedAt }}
            </p>
          </FaFormItem>
          <FaFormItem name="paymentMethod" label="收款方式" required>
            <QsDictionarySelect
              v-model="paymentMethod"
              dictionary-code="payment.method"
              :clearable="false"
              placeholder="请选择收款方式"
              class="min-h-11 w-full sm:min-h-9"
              @update:model-value="clearPaymentError('paymentMethod')"
            />
            <p v-if="paymentErrors.paymentMethod" class="text-xs text-destructive m-0 mt-1">
              {{ paymentErrors.paymentMethod }}
            </p>
          </FaFormItem>
          <FaFormItem name="paymentRemark" label="备注" class="sm:col-span-2">
            <FaTextarea
              v-model="paymentRemark"
              maxlength="500"
              class="w-full"
              input-class="min-h-20 max-h-36"
              @update:model-value="clearPaymentError('remark')"
            />
            <p v-if="paymentErrors.remark" class="text-xs text-destructive m-0 mt-1">
              {{ paymentErrors.remark }}
            </p>
          </FaFormItem>
        </div>
      </FaForm>

      <section
        v-bind="paymentDropHandlers"
        class="mt-2 rounded-lg transition-shadow duration-150"
        :class="paymentDragging ? 'ring-2 ring-primary/40 ring-offset-2 bg-primary/5' : ''"
        :data-dragging="paymentDragging ? 'true' : undefined"
        aria-labelledby="payment-voucher-title"
      >
        <h3 id="payment-voucher-title" class="qs-type-section-title m-0">
          收款凭证 <span class="text-destructive" aria-hidden="true">*</span>
        </h3>
        <p class="qs-type-meta m-0 mt-1">
          每笔收款必须上传且只能上传一份凭证，仅支持 JPG/PNG/WebP 图片；可拖入或点击上传，系统提交时自动按“客户名-凭证类型-时间戳”命名。
        </p>
        <div class="mt-3 p-2 rounded-lg">
          <input
            ref="paymentFileInputRef"
            type="file"
            :accept="IMAGE_ONLY_ACCEPT"
            class="sr-only"
            :disabled="paymentLocked"
            @change="handlePaymentFileInput"
          >
          <FaButton
            v-if="paymentVoucher === null"
            type="button"
            variant="outline"
            class="min-h-11 w-full"
            :loading="actionUploading"
            :disabled="paymentLocked"
            @click="openPaymentFilePicker"
          >
            <FaIcon name="i-lucide:upload-cloud" aria-hidden="true" />上传收款凭证
          </FaButton>
          <div v-else class="p-3 border border-border rounded-lg flex gap-3 min-w-0 items-center">
            <FaImagePreview
              v-if="paymentVoucher.previewUrl"
              :src="paymentVoucher.previewUrl"
              class="rounded-md shrink-0 size-16 object-cover"
              :aria-label="`待提交收款凭证 ${paymentVoucher.originalFilename}`"
            />
            <div v-else class="border border-border rounded-md bg-muted/30 flex shrink-0 size-16 items-center justify-center">
              <FaIcon name="i-lucide:file-text" class="text-muted-foreground size-7" aria-hidden="true" />
            </div>
            <div class="flex-1 min-w-0">
              <p class="text-sm font-medium m-0 truncate">
                {{ paymentVoucher.originalFilename }}
              </p>
              <p v-if="paymentVoucher.mimeType" class="qs-type-meta m-0 mt-1">
                {{ paymentVoucher.mimeType }} · {{ paymentVoucher.sizeBytes }} bytes
              </p>
            </div>
            <FaButton type="button" variant="ghost" size="sm" :disabled="paymentLocked" @click="removePaymentVoucher">
              移除
            </FaButton>
          </div>
          <p v-if="paymentErrors.voucher" class="text-xs text-destructive m-0 mt-1">
            {{ paymentErrors.voucher }}
          </p>
        </div>
      </section>
    </template>

    <template v-if="detail && modalState.view === 'create-receipt'">
      <FaAlert
        v-if="actionError"
        variant="destructive"
        icon="i-lucide:circle-alert"
        title="签收单未保存"
        :description="actionError"
        class="mb-4"
        role="alert"
      />
      <div
        v-bind="receiptDropHandlers"
        class="rounded-lg transition-shadow duration-150"
        :class="receiptDragging ? 'ring-2 ring-primary/40 ring-offset-2 bg-primary/5' : ''"
        :data-dragging="receiptDragging ? 'true' : undefined"
      >
        <p class="text-sm text-muted-foreground m-0">
          只需上传一份签收单，仅支持 JPG/PNG/WebP 图片；可拖入或点击上传。提交后作为订单级凭证保存，并自动将订单进度更新为已签收，同时签收该订单下全部货件。若仍有货件未装柜或待审核，提交会被阻断。
        </p>
        <FaForm :model="{ deliveryReceiptRemark }" :disabled="actionLocked" class="mt-4">
          <FaFormItem name="deliveryReceiptRemark" label="备注（选填）">
            <FaTextarea
              v-model="deliveryReceiptRemark"
              :maxlength="500"
              class="w-full"
              input-class="min-h-20 max-h-36"
              placeholder="填写本次货物签收说明"
              @update:model-value="clearReceiptError('remark')"
            />
            <p v-if="receiptErrors.remark" class="text-xs text-destructive m-0 mt-1">
              {{ receiptErrors.remark }}
            </p>
          </FaFormItem>
        </FaForm>
        <div class="p-2 rounded-lg">
          <input
            ref="receiptFileInputRef"
            data-testid="sales-order-delivery-receipt-input"
            type="file"
            :accept="IMAGE_ONLY_ACCEPT"
            class="sr-only"
            :disabled="actionLocked"
            @change="handleReceiptFileInput"
          >
          <FaButton
            v-if="deliveryReceipt === null"
            type="button"
            variant="outline"
            class="min-h-11 w-full"
            :loading="actionUploading"
            :disabled="actionLocked"
            @click="openReceiptFilePicker"
          >
            <FaIcon name="i-lucide:upload-cloud" aria-hidden="true" />上传签收单
          </FaButton>
          <div v-else class="mt-4 p-3 border border-border rounded-lg flex gap-3 min-w-0 items-center">
            <FaImagePreview
              v-if="deliveryReceipt.previewUrl"
              :src="deliveryReceipt.previewUrl"
              class="rounded-md shrink-0 size-16 object-cover"
              :aria-label="`待提交签收单 ${deliveryReceipt.originalFilename}`"
            />
            <div v-else class="border border-border rounded-md bg-muted/30 flex shrink-0 size-16 items-center justify-center">
              <FaIcon name="i-lucide:file-text" class="text-muted-foreground size-7" aria-hidden="true" />
            </div>
            <div class="flex-1 min-w-0">
              <p class="text-sm font-medium m-0 truncate">
                {{ deliveryReceipt.originalFilename }}
              </p>
              <p class="qs-type-meta m-0 mt-1">
                {{ deliveryReceipt.mimeType }} · {{ deliveryReceipt.sizeBytes }} bytes
              </p>
            </div>
            <FaButton type="button" variant="ghost" size="sm" :disabled="actionLocked" @click="removeDeliveryReceipt">
              移除
            </FaButton>
          </div>
        </div>
        <p v-if="receiptErrors.receipt" class="text-xs text-destructive m-0 mt-1">
          {{ receiptErrors.receipt }}
        </p>
        <p class="qs-type-meta m-0 mt-3">
          系统提交时自动按“客户名-签收单-时间戳”命名。
        </p>
      </div>
    </template>

    <template #footer>
      <template v-if="modalState.view === 'create-payment'">
        <FaButton type="button" variant="outline" :disabled="paymentLocked" @click="cancelActionView">
          取消
        </FaButton>
        <FaButton type="button" :loading="actionSubmitting" :disabled="actionLocked" @click="submitPayment">
          {{ receiptUnknown ? t('salesReceipt.retryOriginal') : t('salesReceipt.submit') }}
        </FaButton>
      </template>
      <template v-else-if="modalState.view === 'create-receipt'">
        <FaButton type="button" variant="outline" :disabled="actionLocked" @click="cancelActionView">
          取消
        </FaButton>
        <FaButton type="button" :loading="actionSubmitting" :disabled="actionLocked" @click="submitDeliveryReceipt">
          确认货物签收
        </FaButton>
      </template>
    </template>
  </QsGenericModal>
  <QsGenericModal
    :model-value="receiptCancelTarget !== null"
    :title="t('salesReceipt.cancelRequest')"
    :description="t('salesReceipt.cancelRequestIntro')"
    size="sm"
    :submitting="receiptCancelBusy"
    :dismiss-on-escape="!receiptCancelBusy"
    :dismiss-on-overlay="!receiptCancelBusy"
    @update:model-value="setReceiptCancelVisible"
  >
    <div v-if="receiptCancelTarget" class="space-y-4">
      <p class="qs-type-body m-0">
        <span class="qs-type-data-emphasis break-all">{{ receiptCancelTarget.collectionNo || t('salesReceipt.unnumbered') }}</span>
        <span> · {{ receiptCancelTarget.salesOrder.orderNo }} · {{ receiptCancelTarget.salesOrder.customerName }}</span>
      </p>
      <div class="flex flex-wrap gap-2 items-center">
        <FaTag variant="outline">
          {{ t(`salesReceipt.status.${receiptCancelTarget.status}`) }}
        </FaTag>
        <AmountDisplay :value="receiptCancelTarget.amount" :currency="receiptCancelTarget.currencyCode" :currencies="currencies" />
      </div>
      <FaAlert variant="destructive" :title="t('salesReceipt.cancelRequestWarning')" />
      <FaAlert
        v-if="receiptCancelTarget.status === 'PENDING_CONFIRM' && !receiptCancelTarget.voucherSendSkipped"
        :title="t('salesReceipt.cancelRequestGroupSentWarning')"
      />
      <div>
        <label for="receipt-cancel-reason" class="text-sm font-medium block">
          {{ t('salesReceipt.cancelReason') }}<span class="text-destructive" aria-hidden="true"> *</span>
        </label>
        <FaTextarea
          id="receipt-cancel-reason"
          v-model="receiptCancelReason"
          :maxlength="500"
          :rows="3"
          class="mt-1.5 w-full"
          :placeholder="t('salesReceipt.cancelReasonPlaceholder')"
          :disabled="receiptCancelBusy"
          :aria-label="t('salesReceipt.cancelReason')"
          @update:model-value="receiptCancelError = ''"
        />
        <p class="qs-type-meta m-0 mt-1.5 text-right">
          {{ receiptCancelReason.length }} / 500
        </p>
        <p v-if="receiptCancelError" class="text-xs text-destructive m-0 mt-1" role="alert">
          {{ receiptCancelError }}
        </p>
      </div>
    </div>
    <template #footer>
      <FaButton type="button" variant="outline" :disabled="receiptCancelBusy" @click="setReceiptCancelVisible(false)">
        {{ t('salesReceipt.cancel') }}
      </FaButton>
      <FaButton type="button" variant="destructive" :loading="receiptCancelBusy" :disabled="receiptCancelBusy" @click="submitReceiptCancel">
        {{ t('salesReceipt.cancelRequestConfirm') }}
      </FaButton>
    </template>
  </QsGenericModal>
</template>
