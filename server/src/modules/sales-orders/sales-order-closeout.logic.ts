import { Prisma } from '../../generated/prisma/client'

/** Prisma 暴露的 Decimal 就是 decimal.js 的实现，服务端不额外引入直接依赖。 */
const Decimal = Prisma.Decimal

/**
 * 结单核算的纯计算口径。所有金额进入这里前都已经过 Prisma 映射为两位小数字符串；
 * 除法（汇率折算）统一 HALF_UP 到两位小数，避免界面与财务留痕出现分差。
 */
const AMOUNT_PLACES = 2
const RATE_PLACES = 4
const PERCENT_PLACES = 2

function money(value: Prisma.Decimal): string {
  return value.toDecimalPlaces(AMOUNT_PLACES, Decimal.ROUND_HALF_UP).toFixed(AMOUNT_PLACES)
}

function rate(value: Prisma.Decimal): string {
  return value.toDecimalPlaces(RATE_PLACES, Decimal.ROUND_HALF_UP).toFixed(RATE_PLACES)
}

/** 比率统一按 0.01 个百分点四舍五入，返回不带百分号的字符串。 */
function percent(value: Prisma.Decimal): string {
  return value.times(100).toDecimalPlaces(PERCENT_PLACES, Decimal.ROUND_HALF_UP).toFixed(PERCENT_PLACES)
}

function amount(value: string | null): Prisma.Decimal {
  if (value === null || value.trim() === '') {
    return new Decimal(0)
  }
  return new Decimal(value)
}

/** 汇总一列金额：null 视为 0，统一两位小数。 */
export function sumCloseoutAmounts(values: readonly (string | null)[]): string {
  return money(values.reduce((sum, value) => sum.plus(amount(value)), new Decimal(0)))
}

export type CloseoutSettlementStatus = 'ACTIVE' | 'SUPERSEDED'

export interface CloseoutSettlementAmountSource {
  readonly status: CloseoutSettlementStatus
  readonly codAmountTwd: string | null
  readonly ntdSurchargeAmountTwd: string | null
  readonly payableAmountCny: string | null
  readonly settlementAmountCny: string | null
  readonly paymentFeeAmountCny: string | null
  readonly foreignUnitsPerCny: string
  readonly rateSource: string
  readonly createdAt: string
}

export interface CloseoutSettlementTotals {
  readonly codAmountTwd: string
  readonly ntdSurchargeAmountTwd: string
  readonly payableAmountCny: string
  readonly settlementAmountCny: string
}

/**
 * 结算情况合计：只累计当前有效行。salesAmount 在每条记录里都是整单总额（重复快照），
 * 调用方不得把它放进来求和；这里也不提供该字段。
 */
export function sumActiveSettlementTotals(
  settlements: readonly CloseoutSettlementAmountSource[],
): CloseoutSettlementTotals {
  const active = settlements.filter(row => row.status === 'ACTIVE')
  return {
    codAmountTwd: sumCloseoutAmounts(active.map(row => row.codAmountTwd)),
    ntdSurchargeAmountTwd: sumCloseoutAmounts(active.map(row => row.ntdSurchargeAmountTwd)),
    payableAmountCny: sumCloseoutAmounts(active.map(row => row.payableAmountCny)),
    settlementAmountCny: sumCloseoutAmounts(active.map(row => row.settlementAmountCny)),
  }
}

export type CloseoutSettlementAttributionTarget = 'CURRENT_ORDER' | 'ORIGIN_ORDER' | 'COMPANY'

export interface CloseoutSettlementAttributionPartySource {
  readonly target: CloseoutSettlementAttributionTarget
  readonly salesOrderId: string | null
  readonly salesOrderNo: string | null
  readonly issuerDisplayName: string | null
  readonly ntdSurchargeAmountTwd: string | null
  readonly settlementAmountCny: string | null
}

export interface CloseoutSettlementAttributionSource {
  readonly status: CloseoutSettlementStatus
  readonly ntdSurchargeAmountTwd: string | null
  readonly settlementAmountCny: string | null
  /** null 表示没有分摊快照；此时整行金额只能进入「未分摊」桶，不能冒充本单承担。 */
  readonly parties: readonly CloseoutSettlementAttributionPartySource[] | null
}

export interface CloseoutNtdAttribution {
  readonly totalTwd: string
  readonly currentTwd: string
  readonly originTwd: string
  readonly companyTwd: string
  readonly legacyTwd: string
  readonly totalCny: string | null
  readonly currentCny: string | null
  readonly originCny: string | null
  readonly companyCny: string | null
  readonly legacyCny: string | null
  /** 原单出单人维度合并，供页面一行提示使用。 */
  readonly originIssuers: readonly { readonly displayName: string, readonly amountTwd: string }[]
  readonly legacyCount: number
}

export interface CloseoutSettlementAmountAttribution {
  readonly totalCny: string
  readonly currentCny: string
  readonly originCny: string
  readonly companyCny: string
  readonly legacyCny: string
  readonly legacyCount: number
}

export interface CloseoutSettlementAttribution {
  readonly ntd: CloseoutNtdAttribution
  readonly settlementAmount: CloseoutSettlementAmountAttribution
}

/**
 * 结单核算的归属提示：整行金额保持父级口径不变，只额外给出本单/原单/公司/未分摊的拆分。
 * 该结果只服务页面提示，不参与毛利计算；`rate` 只用于把 NTD 折算成人民币提示。
 */
export function buildCloseoutSettlementAttribution(
  settlements: readonly CloseoutSettlementAttributionSource[],
  rate: string | null,
): CloseoutSettlementAttribution {
  const buckets = {
    CURRENT_ORDER: { ntd: new Decimal(0), settlement: new Decimal(0) },
    ORIGIN_ORDER: { ntd: new Decimal(0), settlement: new Decimal(0) },
    COMPANY: { ntd: new Decimal(0), settlement: new Decimal(0) },
  }
  const originByIssuer = new Map<string, Prisma.Decimal>()
  let totalNtd = new Decimal(0)
  let totalSettlement = new Decimal(0)
  let legacyNtd = new Decimal(0)
  let legacySettlement = new Decimal(0)
  let legacyCount = 0

  for (const row of settlements) {
    if (row.status !== 'ACTIVE') {
      continue
    }
    const parentNtd = amount(row.ntdSurchargeAmountTwd)
    const parentSettlement = amount(row.settlementAmountCny)
    totalNtd = totalNtd.plus(parentNtd)
    totalSettlement = totalSettlement.plus(parentSettlement)

    if (row.parties === null) {
      legacyNtd = legacyNtd.plus(parentNtd)
      legacySettlement = legacySettlement.plus(parentSettlement)
      legacyCount += 1
      continue
    }

    let attributedNtd = new Decimal(0)
    let attributedSettlement = new Decimal(0)
    for (const party of row.parties) {
      const partyNtd = amount(party.ntdSurchargeAmountTwd)
      const partySettlement = amount(party.settlementAmountCny)
      const bucket = buckets[party.target]
      bucket.ntd = bucket.ntd.plus(partyNtd)
      bucket.settlement = bucket.settlement.plus(partySettlement)
      attributedNtd = attributedNtd.plus(partyNtd)
      attributedSettlement = attributedSettlement.plus(partySettlement)
      if (party.target === 'ORIGIN_ORDER' && !partyNtd.isZero()) {
        const displayName = party.issuerDisplayName ?? party.salesOrderNo ?? '未知出单人'
        originByIssuer.set(
          displayName,
          (originByIssuer.get(displayName) ?? new Decimal(0)).plus(partyNtd),
        )
      }
    }

    // 快照 party 合计与父级出现残差时，残差只能算未分摊，不能静默归到本单。
    const residualNtd = parentNtd.minus(attributedNtd)
    const residualSettlement = parentSettlement.minus(attributedSettlement)
    if (!residualNtd.isZero() || !residualSettlement.isZero()) {
      legacyNtd = legacyNtd.plus(residualNtd)
      legacySettlement = legacySettlement.plus(residualSettlement)
      legacyCount += 1
    }
  }

  const rateValue = rate === null ? null : new Decimal(rate)
  const convert = (value: Prisma.Decimal): string | null => {
    if (rateValue === null || !rateValue.greaterThan(0)) {
      return null
    }
    return money(value.div(rateValue))
  }

  return {
    ntd: {
      totalTwd: money(totalNtd),
      currentTwd: money(buckets.CURRENT_ORDER.ntd),
      originTwd: money(buckets.ORIGIN_ORDER.ntd),
      companyTwd: money(buckets.COMPANY.ntd),
      legacyTwd: money(legacyNtd),
      totalCny: convert(totalNtd),
      currentCny: convert(buckets.CURRENT_ORDER.ntd),
      originCny: convert(buckets.ORIGIN_ORDER.ntd),
      companyCny: convert(buckets.COMPANY.ntd),
      legacyCny: convert(legacyNtd),
      originIssuers: [...originByIssuer.entries()]
        .sort((left, right) => right[1].comparedTo(left[1]) || left[0].localeCompare(right[0]))
        .map(([displayName, value]) => ({ displayName, amountTwd: money(value) })),
      legacyCount,
    },
    settlementAmount: {
      totalCny: money(totalSettlement),
      currentCny: money(buckets.CURRENT_ORDER.settlement),
      originCny: money(buckets.ORIGIN_ORDER.settlement),
      companyCny: money(buckets.COMPANY.settlement),
      legacyCny: money(legacySettlement),
      legacyCount,
    },
  }
}

export type CloseoutRateNote
  = | 'COD_WEIGHTED'
    | 'LATEST_SETTLEMENT'
    | 'MIXED_RATE_SOURCE'
    | 'NO_SETTLEMENT_RATE'

export interface CloseoutRateResolution {
  readonly convertible: boolean
  readonly rate: string | null
  readonly rateSource: string | null
  readonly note: CloseoutRateNote | null
}

/**
 * 折算汇率取自本单有效结算记录。多条记录汇率不一致时按代收台币加权（ΣCOD ÷ Σ(COD/汇率)），
 * 代收全空时退回最近一条有效记录的汇率；两条路径都不使用整单销售额，避免重复快照干扰。
 */
export function resolveCloseoutRate(
  settlements: readonly CloseoutSettlementAmountSource[],
): CloseoutRateResolution {
  const usable = settlements
    .filter(row => row.status === 'ACTIVE')
    .map(row => ({
      rate: new Decimal(row.foreignUnitsPerCny),
      cod: amount(row.codAmountTwd),
      rateSource: row.rateSource,
      createdAt: row.createdAt,
    }))
    .filter(row => row.rate.greaterThan(0))

  if (usable.length === 0) {
    return { convertible: false, rate: null, rateSource: null, note: 'NO_SETTLEMENT_RATE' }
  }

  const firstRate = usable[0].rate
  if (usable.every(row => row.rate.equals(firstRate))) {
    const sources = new Set(usable.map(row => row.rateSource))
    return {
      convertible: true,
      rate: rate(firstRate),
      rateSource: sources.size === 1 ? usable[0].rateSource : null,
      note: sources.size === 1 ? null : 'MIXED_RATE_SOURCE',
    }
  }

  const codTotal = usable.reduce((sum, row) => sum.plus(row.cod), new Decimal(0))
  if (codTotal.greaterThan(0)) {
    const cnyTotal = usable.reduce(
      (sum, row) => row.cod.greaterThan(0) ? sum.plus(row.cod.div(row.rate)) : sum,
      new Decimal(0),
    )
    if (cnyTotal.greaterThan(0)) {
      return { convertible: true, rate: rate(codTotal.div(cnyTotal)), rateSource: null, note: 'COD_WEIGHTED' }
    }
  }

  const latest = [...usable].sort((left, right) => (
    left.createdAt < right.createdAt ? 1 : left.createdAt > right.createdAt ? -1 : 0
  ))[0]
  return { convertible: true, rate: rate(latest.rate), rateSource: latest.rateSource, note: 'LATEST_SETTLEMENT' }
}

/**
 * 金流费按销售单只计提一次（规格：同一销售单跨多行、跨批次只入一次）。
 * 每条结算记录都按整单销售额算了一份费用，这里取最早一条有效记录的正费用，绝不横向相加。
 */
export function resolvePaymentFeeOnceCny(
  settlements: readonly CloseoutSettlementAmountSource[],
): string {
  const charged = settlements
    .filter(row => row.status === 'ACTIVE')
    .map(row => ({ fee: amount(row.paymentFeeAmountCny), createdAt: row.createdAt }))
    .filter(row => row.fee.greaterThan(0))
    .sort((left, right) => (
      left.createdAt < right.createdAt ? -1 : left.createdAt > right.createdAt ? 1 : 0
    ))
  return charged.length === 0 ? '0.00' : money(charged[0].fee)
}

export interface CloseoutInvoiceCostSource {
  readonly status: string
  readonly settleAmountCny: string | null
}

/** 关联发票成本：只累计已结算入账（SETTLED）的发票入账成本，未结算/已取消不计。 */
export function sumSettledInvoiceCosts(
  invoices: readonly CloseoutInvoiceCostSource[],
): string {
  return money(invoices
    .filter(row => row.status === 'SETTLED')
    .reduce((sum, row) => sum.plus(amount(row.settleAmountCny)), new Decimal(0)))
}

export interface CloseoutPartCostItem {
  readonly quantity: number
  readonly unitPriceAmount: string
}

export interface CloseoutPartCostResult {
  /** 货件缺少采购行分配时无法归集成本，返回 null 而不是静默按 0 处理。 */
  readonly costAmount: string | null
  readonly incomplete: boolean
}

/** 单个货件的采购成本：Σ(该货件行数量 × 采购行实际单价)。 */
export function computePartCost(items: readonly CloseoutPartCostItem[]): CloseoutPartCostResult {
  if (items.length === 0) {
    return { costAmount: null, incomplete: true }
  }
  const total = items.reduce(
    (sum, item) => sum.plus(new Decimal(item.unitPriceAmount).times(item.quantity)),
    new Decimal(0),
  )
  return { costAmount: money(total), incomplete: false }
}

export interface CloseoutProfitSource {
  readonly agreedTotalAmount: string
  readonly purchaseCostCny: string
  readonly packagingCostCny: string
  readonly freightPayableCny: string
  readonly ntdSurchargeAmountTwd: string
  readonly paymentFeeCny: string
  readonly invoiceCostCny: string
  readonly rate: string
}

export interface CloseoutProfitResult {
  readonly revenueCny: string
  readonly ntdSurchargeCny: string
  readonly grossProfitCny: string
  /** 毛利 ÷ 收入；收入折算后为 0.00 时无法定义比率，返回 null。 */
  readonly grossMarginPercent: string | null
}

/**
 * 权责发生制毛利：收入用约定总额 ÷ 结算汇率（已完成订单必然已收齐，二者逐分相等）；
 * 成本为货件采购成本 + 包装费 + 海运应付 + 台币杂费折算 + 整单一次金流费 + 开发票成本。
 * 结算金额是顺联航结回的净现金，不是费用，不能再次扣减。
 */
export function computeCloseoutProfit(source: CloseoutProfitSource): CloseoutProfitResult {
  const rateValue = new Decimal(source.rate)
  if (!rateValue.greaterThan(0)) {
    throw new RangeError('结算汇率必须大于零')
  }
  const revenue = new Decimal(source.agreedTotalAmount).div(rateValue)
  const ntdSurcharge = new Decimal(source.ntdSurchargeAmountTwd).div(rateValue)
  const grossProfit = revenue
    .minus(source.purchaseCostCny)
    .minus(source.packagingCostCny)
    .minus(source.freightPayableCny)
    .minus(ntdSurcharge)
    .minus(source.paymentFeeCny)
    .minus(source.invoiceCostCny)
  const revenueCny = money(revenue)
  const grossProfitCny = money(grossProfit)
  return {
    revenueCny,
    ntdSurchargeCny: money(ntdSurcharge),
    grossProfitCny,
    // 毛利率用未舍入的收入与毛利计算，最后统一落到两位小数；收入舍入后为 0.00
    // 时不再给比率，避免极小分母被放大成异常百分比。
    grossMarginPercent: new Decimal(revenueCny).greaterThan(0)
      ? percent(grossProfit.div(revenue))
      : null,
  }
}
