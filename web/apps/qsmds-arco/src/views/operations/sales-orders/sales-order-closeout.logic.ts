import type {
  SalesOrderCloseoutPaymentDto,
  SalesOrderCloseoutProfitDto,
  SalesOrderCloseoutSalesDto,
  SalesOrderCloseoutSettlementDto,
} from '@/api/generated/types.gen'
import Decimal from 'decimal.js'

/** 结单核算弹窗的纯展示口径：金额比较、拆分与标签映射，便于用单测盯住。 */

const RATE_NOTE_TEXT: Readonly<Record<string, string>> = {
  COD_WEIGHTED: '多条结算汇率不一致，按代收台币加权',
  LATEST_SETTLEMENT: '多条结算汇率不一致，取最近一条有效结算',
  MIXED_RATE_SOURCE: '多条结算汇率一致但来源不同',
  NO_SETTLEMENT_RATE: '没有有效结算汇率，无法折算',
  NON_TWD_ORDER: '非台币订单，不做结算折算',
}

const RATE_SOURCE_TEXT: Readonly<Record<string, string>> = {
  SYSTEM: '系统汇率',
  EMBEDDED: '账单内嵌汇率',
  MANUAL: '手动汇率',
}

const PAYMENT_ORIGIN_TEXT: Readonly<Record<string, string>> = {
  LEGACY: '历史收款',
  REVIEWED: '申请审核',
  COD_SETTLEMENT: '表内代收',
  SEA_EXPRESS_COD_SETTLEMENT: '海快代收',
}

const PAYMENT_TYPE_TEXT: Readonly<Record<string, string>> = {
  DEPOSIT: '定金',
  PROGRESS: '进度款',
  INVOICE_TAX: '开票税额',
  BALANCE: '尾款',
  OTHER: '其他',
  COD_BALANCE: '代收尾款',
}

const PURCHASE_TYPE_TEXT: Readonly<Record<string, string>> = {
  SALES_LINKED: '销售关联',
  STOCK: '备货采购',
}

const PURCHASE_STATUS_TEXT: Readonly<Record<string, string>> = {
  PENDING_REVIEW: '待审核',
  CONFIRMED: '已确认',
  COMPLETED: '已完成',
  CANCELLED: '已取消',
}

const PURCHASE_PAYMENT_STATUS_TEXT: Readonly<Record<string, string>> = {
  UNPAID: '未付款',
  PARTIALLY_PAID: '部分付款',
  PAID: '已付清',
}

const PACKAGING_STATUS_TEXT: Readonly<Record<string, string>> = {
  PENDING_PAYMENT: '待付款',
  PAID: '已付款',
  CANCELLED: '已取消',
}

export function describeRateNote(note: string | null | undefined): string | null {
  return note == null ? null : RATE_NOTE_TEXT[note] ?? note
}

export function describeRateSource(source: string | null | undefined): string {
  return source == null ? '混合来源' : RATE_SOURCE_TEXT[source] ?? source
}

export function describePaymentOrigin(origin: string): string {
  return PAYMENT_ORIGIN_TEXT[origin] ?? origin
}

export function describePaymentType(type: string): string {
  return PAYMENT_TYPE_TEXT[type] ?? type
}

export function describePurchaseType(type: string): string {
  return PURCHASE_TYPE_TEXT[type] ?? type
}

export function describePurchaseStatus(status: string): string {
  return PURCHASE_STATUS_TEXT[status] ?? status
}

export function describePurchasePaymentStatus(status: string): string {
  return PURCHASE_PAYMENT_STATUS_TEXT[status] ?? status
}

export function describePackagingStatus(status: string): string {
  return PACKAGING_STATUS_TEXT[status] ?? status
}

export interface CloseoutDifference {
  readonly hasDifference: boolean
  /** 正数为待收，负数为超收；按原币种两位小数。 */
  readonly amount: string
}

/**
 * 已完成订单理应「已收 = 约定总额」。差额非零说明存在作废/回冲或历史脏数据，
 * 弹窗必须显式提示，不能拿其中一个金额静默核算。
 */
export function resolveCloseoutDifference(
  sales: Pick<SalesOrderCloseoutSalesDto, 'agreedTotalAmount' | 'receivedAmount'>,
): CloseoutDifference {
  const difference = new Decimal(sales.agreedTotalAmount).minus(sales.receivedAmount)
  return {
    hasDifference: !difference.isZero(),
    amount: difference.toFixed(2),
  }
}

export interface CloseoutPaymentSplit {
  readonly valid: readonly SalesOrderCloseoutPaymentDto[]
  readonly voided: readonly SalesOrderCloseoutPaymentDto[]
}

export function splitCloseoutPayments(
  payments: readonly SalesOrderCloseoutPaymentDto[],
): CloseoutPaymentSplit {
  return {
    valid: payments.filter(payment => payment.voidedAt === null),
    voided: payments.filter(payment => payment.voidedAt !== null),
  }
}

export interface CloseoutSettlementSplit {
  readonly active: readonly SalesOrderCloseoutSettlementDto[]
  readonly superseded: readonly SalesOrderCloseoutSettlementDto[]
}

export function splitCloseoutSettlements(
  settlements: readonly SalesOrderCloseoutSettlementDto[],
): CloseoutSettlementSplit {
  return {
    active: settlements.filter(row => row.status === 'ACTIVE'),
    superseded: settlements.filter(row => row.status === 'SUPERSEDED'),
  }
}

export interface CloseoutProfitRow {
  readonly id: 'revenue' | 'purchase' | 'packaging' | 'freight' | 'surcharge' | 'fee' | 'gross'
  readonly label: string
  readonly value: string
  readonly kind: 'revenue' | 'cost' | 'total'
}

/**
 * 核算汇总的展示行。结算金额是净现金，不在成本侧；金流费只出现一次。
 */
export function buildCloseoutProfitRows(profit: SalesOrderCloseoutProfitDto): CloseoutProfitRow[] {
  return [
    { id: 'revenue', label: '收入（约定总额折算）', value: profit.revenueCny, kind: 'revenue' },
    { id: 'purchase', label: '货件采购成本', value: profit.purchaseCostCny, kind: 'cost' },
    { id: 'packaging', label: '包装费', value: profit.packagingCostCny, kind: 'cost' },
    { id: 'freight', label: '海运应付', value: profit.freightPayableCny, kind: 'cost' },
    { id: 'surcharge', label: '台币杂费（折算）', value: profit.ntdSurchargeCny, kind: 'cost' },
    { id: 'fee', label: '金流费（整单一次）', value: profit.paymentFeeCny, kind: 'cost' },
    { id: 'gross', label: '毛利（参考）', value: profit.grossProfitCny, kind: 'total' },
  ]
}
