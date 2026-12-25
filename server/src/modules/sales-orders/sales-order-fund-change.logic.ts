import { Prisma } from '../../generated/prisma/client'

const Decimal = Prisma.Decimal

/** 资金账户变更页签的业务类别。 */
export const SALES_ORDER_FUND_CHANGE_CATEGORIES = [
  'RECEIPT',
  'PURCHASE',
  'PACKAGING',
  'STORAGE',
  'SLH_SETTLEMENT',
  'SEA_EXPRESS',
  'INVOICE_COST',
  'OTHER',
] as const
export type SalesOrderFundChangeCategory = typeof SALES_ORDER_FUND_CHANGE_CATEGORIES[number]

/** 与销售单的关系：现单/原单/公司/普通业务来源。 */
export const SALES_ORDER_FUND_CHANGE_SOURCE_ROLES = [
  'CURRENT_ORDER',
  'ORIGIN_ORDER',
  'COMPANY',
  'GENERAL',
] as const
export type SalesOrderFundChangeSourceRole = typeof SALES_ORDER_FUND_CHANGE_SOURCE_ROLES[number]

export const SALES_ORDER_FUND_CHANGE_DIRECTIONS = ['IN', 'OUT', 'NONE'] as const
export type SalesOrderFundChangeDirection = typeof SALES_ORDER_FUND_CHANGE_DIRECTIONS[number]

export const SALES_ORDER_FUND_CHANGE_ACCOUNT_SUMMARIES = [
  'CURRENT_ISSUER',
  'COMPANY_ONLY',
  'CURRENT_AND_COMPANY',
  'OTHER_ACCOUNT',
] as const
export type SalesOrderFundChangeAccountSummary = typeof SALES_ORDER_FUND_CHANGE_ACCOUNT_SUMMARIES[number]

export interface SalesOrderFundChangeLinkCandidate {
  readonly batchId: string
  readonly category: SalesOrderFundChangeCategory
  readonly sourceRole?: SalesOrderFundChangeSourceRole
  readonly note?: string | null
}

export interface SalesOrderFundChangeLink extends Required<Omit<SalesOrderFundChangeLinkCandidate, 'note'>> {
  readonly note: string | null
}

const CATEGORY_PRIORITY: Readonly<Record<SalesOrderFundChangeCategory, number>> = {
  SLH_SETTLEMENT: 60,
  SEA_EXPRESS: 60,
  RECEIPT: 50,
  PURCHASE: 40,
  PACKAGING: 30,
  INVOICE_COST: 25,
  STORAGE: 20,
  OTHER: 10,
}

const SOURCE_ROLE_PRIORITY: Readonly<Record<SalesOrderFundChangeSourceRole, number>> = {
  CURRENT_ORDER: 40,
  ORIGIN_ORDER: 30,
  COMPANY: 20,
  GENERAL: 10,
}

function fixed(value: Prisma.Decimal): string {
  return value.toDecimalPlaces(2, Decimal.ROUND_HALF_UP).toFixed(2)
}

function amount(value: string | null | undefined): Prisma.Decimal {
  if (value === null || value === undefined || value.trim() === '') {
    return new Decimal(0)
  }
  return new Decimal(value)
}

/**
 * 同一资金批次可能被多个业务来源命中（最常见是 COD 回填收款与海运结算指向同一批次）。
 * 归集时保留更具体的类别/来源角色，并合并备注；不产生重复批次。
 */
export function mergeSalesOrderFundChangeLinks(
  candidates: readonly SalesOrderFundChangeLinkCandidate[],
): SalesOrderFundChangeLink[] {
  const merged = new Map<string, SalesOrderFundChangeLink>()
  for (const candidate of candidates) {
    const sourceRole = candidate.sourceRole ?? 'GENERAL'
    const note = candidate.note?.trim() || null
    const existing = merged.get(candidate.batchId)
    if (existing === undefined) {
      merged.set(candidate.batchId, {
        batchId: candidate.batchId,
        category: candidate.category,
        sourceRole,
        note,
      })
      continue
    }
    const category = CATEGORY_PRIORITY[candidate.category] > CATEGORY_PRIORITY[existing.category]
      ? candidate.category
      : existing.category
    const role = SOURCE_ROLE_PRIORITY[sourceRole] > SOURCE_ROLE_PRIORITY[existing.sourceRole]
      ? sourceRole
      : existing.sourceRole
    const notes = [existing.note, note].filter((value): value is string => value !== null && value !== '')
    merged.set(candidate.batchId, {
      batchId: candidate.batchId,
      category,
      sourceRole: role,
      note: notes.length === 0 ? null : [...new Set(notes)].join('；'),
    })
  }
  return [...merged.values()]
}

export interface SalesOrderFundChangeEntryAmount {
  readonly direction: 'CREDIT' | 'DEBIT'
  readonly amount: string
}

export interface SalesOrderFundChangeAmountSummary {
  readonly signedAmountCny: string
  readonly direction: SalesOrderFundChangeDirection
}

/** 批次金额按分录方向汇总：CREDIT 为正、DEBIT 为负；零净额不标记方向。 */
export function resolveSalesOrderFundChangeAmount(
  entries: readonly SalesOrderFundChangeEntryAmount[],
): SalesOrderFundChangeAmountSummary {
  const signed = entries.reduce((sum, entry) => (
    entry.direction === 'CREDIT'
      ? sum.plus(amount(entry.amount))
      : sum.minus(amount(entry.amount))
  ), new Decimal(0))
  return {
    signedAmountCny: fixed(signed),
    direction: signed.greaterThan(0) ? 'IN' : signed.lessThan(0) ? 'OUT' : 'NONE',
  }
}

export interface SalesOrderFundChangeEntryOwner extends SalesOrderFundChangeEntryAmount {
  readonly accountTarget: 'USER' | 'COMPANY'
  readonly accountUserId: string | null
}

/** 账户摘要只回答“这笔批次涉及哪些本单可见账户”，不暴露其他运营账户。 */
export function resolveSalesOrderFundChangeAccountSummary(
  entries: readonly SalesOrderFundChangeEntryOwner[],
  issuerUserId: string,
): SalesOrderFundChangeAccountSummary {
  const visible = entries.filter(entry => (
    entry.accountTarget === 'COMPANY'
    || (entry.accountTarget === 'USER' && entry.accountUserId === issuerUserId)
  ))
  if (visible.length === 0) {
    return 'OTHER_ACCOUNT'
  }
  const hasCurrentUser = visible.some(entry => (
    entry.accountTarget === 'USER' && entry.accountUserId === issuerUserId
  ))
  const hasCompany = visible.some(entry => entry.accountTarget === 'COMPANY')
  if (hasCurrentUser && hasCompany) return 'CURRENT_AND_COMPANY'
  if (hasCurrentUser) return 'CURRENT_ISSUER'
  return 'COMPANY_ONLY'
}

export interface SalesOrderFundChangeTotalsSource {
  readonly entries: readonly SalesOrderFundChangeEntryOwner[]
}

export interface SalesOrderFundChangeSideTotals {
  readonly inflowCny: string
  readonly outflowCny: string
  readonly netCny: string
}

export interface SalesOrderFundChangeTotals {
  /** 主列表全部批次的分录合计，包含公司及其他账户。 */
  readonly business: SalesOrderFundChangeSideTotals
  /** 只统计本单出单人 USER 分录。 */
  readonly personal: SalesOrderFundChangeSideTotals & { readonly hasEntries: boolean }
}

function sumSide(entries: readonly SalesOrderFundChangeEntryAmount[]): SalesOrderFundChangeSideTotals {
  let inflow = new Decimal(0)
  let outflow = new Decimal(0)
  for (const entry of entries) {
    const value = amount(entry.amount)
    if (entry.direction === 'CREDIT') {
      inflow = inflow.plus(value)
    }
    else {
      outflow = outflow.plus(value)
    }
  }
  return {
    inflowCny: fixed(inflow),
    outflowCny: fixed(outflow),
    netCny: fixed(inflow.minus(outflow)),
  }
}

export function sumSalesOrderFundChangeTotals(
  batches: readonly SalesOrderFundChangeTotalsSource[],
  issuerUserId: string,
): SalesOrderFundChangeTotals {
  const businessEntries = batches.flatMap(batch => batch.entries)
  const personalEntries = businessEntries.filter(entry => (
    entry.accountTarget === 'USER' && entry.accountUserId === issuerUserId
  ))
  return {
    business: sumSide(businessEntries),
    personal: {
      ...sumSide(personalEntries),
      hasEntries: personalEntries.length > 0,
    },
  }
}

export interface SharedPurchasePaymentSource {
  readonly purchaseOrderNo: string
  readonly amount: string
  readonly paidAt: string
  readonly paymentType: string
  readonly voidedAt?: string | null
}

export interface SharedPurchaseReference {
  readonly purchaseOrderNo: string
  readonly paidAmountCny: string
  readonly paymentCount: number
  readonly latestPaidAt: string
}

/** 备货采购整单付款参考：只汇总未作废付款，按采购单聚合，不进入任何净额。 */
export function buildSharedPurchaseReferences(
  payments: readonly SharedPurchasePaymentSource[],
): SharedPurchaseReference[] {
  const grouped = new Map<string, {
    amount: Prisma.Decimal
    count: number
    latestPaidAt: string
  }>()
  for (const payment of payments) {
    if (payment.voidedAt !== null && payment.voidedAt !== undefined) {
      continue
    }
    const current = grouped.get(payment.purchaseOrderNo) ?? {
      amount: new Decimal(0),
      count: 0,
      latestPaidAt: payment.paidAt,
    }
    grouped.set(payment.purchaseOrderNo, {
      amount: current.amount.plus(amount(payment.amount)),
      count: current.count + 1,
      latestPaidAt: payment.paidAt > current.latestPaidAt ? payment.paidAt : current.latestPaidAt,
    })
  }
  return [...grouped.entries()]
    .sort((left, right) => (
      right[1].latestPaidAt.localeCompare(left[1].latestPaidAt)
      || left[0].localeCompare(right[0])
    ))
    .map(([purchaseOrderNo, value]) => ({
      purchaseOrderNo,
      paidAmountCny: fixed(value.amount),
      paymentCount: value.count,
      latestPaidAt: value.latestPaidAt,
    }))
}

export interface OriginTransferSource {
  readonly issuerDisplayName: string | null
  readonly settlementAmountCny: string | null
}

export interface OriginTransferReference {
  readonly issuerDisplayName: string
  readonly amountCny: string
  readonly count: number
}

/** 原单转出参考：按原单出单人聚合，只展示姓名与金额，不进入本单任何净额。 */
export function buildOriginTransferReferences(
  parties: readonly OriginTransferSource[],
): OriginTransferReference[] {
  const grouped = new Map<string, { amount: Prisma.Decimal, count: number }>()
  for (const party of parties) {
    const value = amount(party.settlementAmountCny)
    if (value.isZero()) {
      continue
    }
    const displayName = party.issuerDisplayName ?? '未知出单人'
    const current = grouped.get(displayName) ?? { amount: new Decimal(0), count: 0 }
    grouped.set(displayName, {
      amount: current.amount.plus(value.abs()),
      count: current.count + 1,
    })
  }
  return [...grouped.entries()]
    .sort((left, right) => (
      right[1].amount.comparedTo(left[1].amount)
      || left[0].localeCompare(right[0])
    ))
    .map(([issuerDisplayName, value]) => ({
      issuerDisplayName,
      amountCny: fixed(value.amount),
      count: value.count,
    }))
}
