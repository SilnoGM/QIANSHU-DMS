import type {
  SalesOrderCloseoutPaymentDto,
  SalesOrderCloseoutProfitDto,
  SalesOrderCloseoutSalesDto,
  SalesOrderCloseoutSettlementDto,
  SalesOrderCloseoutSettlementsAttributionDto,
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
  REVIEWED: '表外水单',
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

export type CloseoutCostRowId = 'purchase' | 'packaging' | 'freight' | 'surcharge' | 'fee' | 'invoice'

export interface CloseoutCostRow {
  readonly id: CloseoutCostRowId
  readonly label: string
  readonly value: string
}

/**
 * 核算汇总的成本构成。结算金额是净现金，不在成本侧；金流费整单只出现一次。
 * 不可折算时台币杂费没有人民币口径，行内只保留人民币成本项。
 */
export function buildCloseoutCostRows(profit: SalesOrderCloseoutProfitDto): CloseoutCostRow[] {
  const rows: CloseoutCostRow[] = [
    { id: 'purchase', label: '货件采购成本', value: profit.purchaseCostCny },
    { id: 'packaging', label: '包装费', value: profit.packagingCostCny },
    { id: 'freight', label: '海运应付', value: profit.freightPayableCny },
  ]
  if (profit.convertible) {
    rows.push({ id: 'surcharge', label: '台币杂费（折算）', value: profit.ntdSurchargeCny })
  }
  rows.push({ id: 'fee', label: '金流费（整单一次）', value: profit.paymentFeeCny })
  rows.push({ id: 'invoice', label: '开发票成本', value: profit.invoiceCostCny ?? '0.00' })
  return rows
}

/** 成本合计与汇总卡口径一致：不可折算时不计台币杂费。 */
export function sumCloseoutCostCny(profit: SalesOrderCloseoutProfitDto): string {
  const total = new Decimal(profit.purchaseCostCny)
    .plus(profit.packagingCostCny)
    .plus(profit.freightPayableCny)
    .plus(profit.paymentFeeCny)
    .plus(profit.invoiceCostCny ?? '0.00')
  return (profit.convertible ? total.plus(profit.ntdSurchargeCny) : total).toFixed(2)
}

const INVOICE_STATUS_TEXT: Readonly<Record<string, string>> = {
  PENDING_REVIEW: '开票审核中',
  RETURNED: '已退回',
  NOTIFIED: '已通知开票',
  ISSUED: '已开出邮寄',
  SETTLED: '已结算入账',
  CANCELLED: '已取消',
}

/** 关联发票状态文案；未知码原样透出，避免静默隐藏。 */
export function describeCloseoutInvoiceStatus(status: string): string {
  return INVOICE_STATUS_TEXT[status] ?? status
}

export type CloseoutAttributionHintPart
  = | { readonly kind: 'text', readonly text: string }
    | { readonly kind: 'amount', readonly value: string, readonly currency: 'TWD' | 'CNY' }

export interface CloseoutAttributionHint {
  readonly parts: readonly CloseoutAttributionHintPart[]
  readonly tone: 'neutral' | 'warning'
}

function isNonZeroAmount(value: string | null | undefined): boolean {
  return value != null && !new Decimal(value).isZero()
}

/**
 * NTD 杂费卡片下的归属提示：整行金额保持父级口径，只解释本单/原单/公司/旧记录的拆分。
 * 不参与任何金额计算，避免把展示提示变成新的财务口径。
 */
export function buildNtdAttributionHint(
  attribution: SalesOrderCloseoutSettlementsAttributionDto | undefined,
): CloseoutAttributionHint | null {
  if (attribution === undefined) {
    return null
  }
  const { ntd } = attribution
  const hasSplit = isNonZeroAmount(ntd.originTwd)
    || isNonZeroAmount(ntd.companyTwd)
    || isNonZeroAmount(ntd.legacyTwd)
  if (!hasSplit) {
    return {
      parts: [
        { kind: 'text', text: '整行 = 本单 ' },
        { kind: 'amount', value: ntd.totalTwd, currency: 'TWD' },
      ],
      tone: 'neutral',
    }
  }
  const parts: CloseoutAttributionHintPart[] = [
    { kind: 'text', text: '整行 ' },
    { kind: 'amount', value: ntd.totalTwd, currency: 'TWD' },
    { kind: 'text', text: ' · 本单 ' },
    { kind: 'amount', value: ntd.currentTwd, currency: 'TWD' },
  ]
  if (isNonZeroAmount(ntd.originTwd)) {
    const names = ntd.originIssuers.map(row => row.displayName).join('、')
    parts.push(
      { kind: 'text', text: names === '' ? ' · 原单 ' : ` · 原单 ${names} ` },
      { kind: 'amount', value: ntd.originTwd, currency: 'TWD' },
      { kind: 'text', text: '（应转出）' },
    )
  }
  if (isNonZeroAmount(ntd.companyTwd)) {
    parts.push(
      { kind: 'text', text: ' · 公司 ' },
      { kind: 'amount', value: ntd.companyTwd, currency: 'TWD' },
    )
  }
  if (isNonZeroAmount(ntd.legacyTwd)) {
    parts.push(
      { kind: 'text', text: ` · 未分摊旧记录${ntd.legacyCount > 0 ? `（${ntd.legacyCount} 条）` : ''} ` },
      { kind: 'amount', value: ntd.legacyTwd, currency: 'TWD' },
    )
  }
  return { parts, tone: 'warning' }
}

/** 结算金额卡片下的归属提示：整行净现金、本单应入账、原单应转出。 */
export function buildSettlementAmountAttributionHint(
  attribution: SalesOrderCloseoutSettlementsAttributionDto | undefined,
): CloseoutAttributionHint | null {
  if (attribution === undefined) {
    return null
  }
  const { settlementAmount } = attribution
  const hasSplit = isNonZeroAmount(settlementAmount.originCny)
    || isNonZeroAmount(settlementAmount.companyCny)
    || isNonZeroAmount(settlementAmount.legacyCny)
  if (!hasSplit) {
    return {
      parts: [
        { kind: 'text', text: '整行 = 本单 ' },
        { kind: 'amount', value: settlementAmount.totalCny, currency: 'CNY' },
      ],
      tone: 'neutral',
    }
  }
  const parts: CloseoutAttributionHintPart[] = [
    { kind: 'text', text: '整行 ' },
    { kind: 'amount', value: settlementAmount.totalCny, currency: 'CNY' },
    { kind: 'text', text: ' · 本单应入账 ' },
    { kind: 'amount', value: settlementAmount.currentCny, currency: 'CNY' },
  ]
  if (isNonZeroAmount(settlementAmount.originCny)) {
    parts.push(
      { kind: 'text', text: ' · 原单应转出 ' },
      { kind: 'amount', value: settlementAmount.originCny, currency: 'CNY' },
    )
  }
  if (isNonZeroAmount(settlementAmount.companyCny)) {
    parts.push(
      { kind: 'text', text: ' · 公司承担 ' },
      { kind: 'amount', value: settlementAmount.companyCny, currency: 'CNY' },
    )
  }
  if (isNonZeroAmount(settlementAmount.legacyCny)) {
    parts.push(
      { kind: 'text', text: ` · 未分摊旧记录${settlementAmount.legacyCount > 0 ? `（${settlementAmount.legacyCount} 条）` : ''} ` },
      { kind: 'amount', value: settlementAmount.legacyCny, currency: 'CNY' },
    )
  }
  return { parts, tone: 'warning' }
}

/** 汇总卡「台币杂费（折算）」下的小字：整行口径里有多少属于原单/公司/旧记录。 */
export function buildSurchargeCnyHint(
  attribution: SalesOrderCloseoutSettlementsAttributionDto | undefined,
  profit: Pick<SalesOrderCloseoutProfitDto, 'convertible'>,
): CloseoutAttributionHint | null {
  if (attribution === undefined || !profit.convertible) {
    return null
  }
  const { ntd } = attribution
  if (ntd.totalCny === null || ntd.currentCny === null) {
    return null
  }
  const hasSplit = isNonZeroAmount(ntd.originCny)
    || isNonZeroAmount(ntd.companyCny)
    || isNonZeroAmount(ntd.legacyCny)
  if (!hasSplit) {
    return {
      parts: [{ kind: 'text', text: '整行 = 本单' }],
      tone: 'neutral',
    }
  }
  const parts: CloseoutAttributionHintPart[] = [{ kind: 'text', text: '整行，含' }]
  const originCny = ntd.originCny
  const companyCny = ntd.companyCny
  const legacyCny = ntd.legacyCny
  if (originCny !== null && isNonZeroAmount(originCny)) {
    parts.push(
      { kind: 'text', text: '原单 ' },
      { kind: 'amount', value: originCny, currency: 'CNY' },
    )
  }
  if (companyCny !== null && isNonZeroAmount(companyCny)) {
    parts.push(
      { kind: 'text', text: '公司 ' },
      { kind: 'amount', value: companyCny, currency: 'CNY' },
    )
  }
  if (legacyCny !== null && isNonZeroAmount(legacyCny)) {
    parts.push(
      { kind: 'text', text: '未分摊旧记录 ' },
      { kind: 'amount', value: legacyCny, currency: 'CNY' },
    )
  }
  parts.push(
    { kind: 'text', text: ' · 本单 ' },
    { kind: 'amount', value: ntd.currentCny, currency: 'CNY' },
  )
  return { parts, tone: 'warning' }
}

export type CloseoutAmountTone = 'positive' | 'negative' | 'neutral'

export function resolveCloseoutAmountTone(value: string): CloseoutAmountTone {
  const amount = new Decimal(value)
  return amount.greaterThan(0) ? 'positive' : amount.lessThan(0) ? 'negative' : 'neutral'
}

export interface CloseoutSettlementAmountRow {
  readonly id: 'cod' | 'surcharge' | 'payable' | 'settlement'
  readonly label: string
  readonly value: string | null
  readonly currencyCode: 'TWD' | 'CNY'
}

/** 单条结算记录的四个金额；币种随记录成对返回，界面不再重复猜币种。 */
export function buildSettlementAmountRows(
  settlement: SalesOrderCloseoutSettlementDto,
): CloseoutSettlementAmountRow[] {
  return [
    { id: 'cod', label: '代收', value: settlement.codAmountTwd, currencyCode: 'TWD' },
    { id: 'surcharge', label: '杂费', value: settlement.ntdSurchargeAmountTwd, currencyCode: 'TWD' },
    { id: 'payable', label: '应付', value: settlement.payableAmountCny, currencyCode: 'CNY' },
    { id: 'settlement', label: '结算金额', value: settlement.settlementAmountCny, currencyCode: 'CNY' },
  ]
}
