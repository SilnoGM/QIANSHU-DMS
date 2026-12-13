import { Prisma } from '../../generated/prisma/client'
import {
  SlhBillChargeTypeDto, SlhBillFindingKindDto, SlhBillFindingSeverityDto, SlhBillPricingBasisDto, SlhBillRateSourceDto,
  type SlhBillCreditCandidateDto, type SlhBillDto, type SlhBillFindingDto, type SlhBillLineDto, type SlhBillLineLinkDto,
  type SlhBillLineReconciliationStatusDto, type SlhBillListItemDto, type SlhBillPreviewLineDto, type SlhBillReconciliationStatusDto,
} from './slh-bill.dto'
import { resolveSlhBillLineReconciliationStatus, resolveSlhBillReconciliationStatus } from './slh-bill-reconciliation'
import type { ParsedSlhBillLine, SlhBillFinding } from './slh-bill-parser.types'
import { isSlhCreditLine, type SlhCreditCandidate } from './slh-bill-credit-link'

export function toFindingDto(finding: SlhBillFinding): SlhBillFindingDto {
  return {
    kind: finding.kind as SlhBillFindingKindDto,
    severity: finding.severity as SlhBillFindingSeverityDto,
    lineNumber: finding.lineNumber,
    sourceRowNumber: finding.sourceRowNumber,
    message: finding.message,
  }
}

/** 落库的快照是 JSONB，读回来时按字段收敛，避免历史形状漂移直接漏到接口。 */
export function serializeStoredFindings(value: Prisma.JsonValue): SlhBillFindingDto[] {
  if (!Array.isArray(value)) return []
  return value.flatMap((entry) => {
    if (entry === null || typeof entry !== 'object' || Array.isArray(entry)) return []
    const record = entry as Record<string, unknown>
    const kind = typeof record.kind === 'string' ? record.kind : null
    const severity = record.severity === 'difference' || record.severity === 'warning' ? record.severity : null
    const message = typeof record.message === 'string' ? record.message : null
    const lineNumber = typeof record.lineNumber === 'number' ? record.lineNumber : null
    const sourceRowNumber = typeof record.sourceRowNumber === 'number' ? record.sourceRowNumber : null
    if (kind === null || severity === null || message === null) return []
    return [{ kind: kind as SlhBillFindingKindDto, severity: severity as SlhBillFindingSeverityDto, lineNumber, sourceRowNumber, message }]
  })
}

export const slhBillRateInclude = {
  exchangeRate: { select: { id: true, foreignUnitsPerCny: true, version: true } },
  createdBy: { select: { id: true, displayName: true, profile: { select: { avatarUrl: true } } } },
} satisfies Prisma.SlhBillInclude

export const slhBillListInclude = {
  createdBy: { select: { id: true, displayName: true, profile: { select: { avatarUrl: true } } } },
  // 账单级对账状态由明细行汇总派生，不为它单独存列：这里只数已对账的行数。
  _count: { select: { lines: { where: { reconciledAt: { not: null } } } } },
} satisfies Prisma.SlhBillInclude

export type SlhBillRow = Prisma.SlhBillGetPayload<{ include: typeof slhBillRateInclude }>
export type SlhBillListRow = Prisma.SlhBillGetPayload<{ include: typeof slhBillListInclude }>

/**
 * 明细行读取：费用之外再带 ACTIVE 结算对应的批次行入账事实。
 * `posted` 与「对账状态」是两个维度——对账看 `reconciled_at`，入账看结算所在批次行。
 */
const CORRECTION_LINK_SELECT = {
  select: { id: true, lineNumber: true, bill: { select: { id: true, slhBillNo: true } } },
} as const

/** 红字行与原行的互链字段；账单明细与对账批次详情共用同一份选择。 */
export const slhBillLineLinkInclude = {
  correctionOf: CORRECTION_LINK_SELECT,
  correctedBy: CORRECTION_LINK_SELECT,
} satisfies Prisma.SlhBillLineInclude

export const slhBillLineReadInclude = {
  charges: true,
  ...slhBillLineLinkInclude,
  reconciliationSettlements: {
    where: { status: 'ACTIVE' },
    select: {
      status: true,
      codBackfillPolicy: true,
      batchLine: {
        select: { fundPostedAt: true, batch: { select: { completedAt: true } } },
      },
    },
  },
} satisfies Prisma.SlhBillLineInclude

function lineLink(value: { id: string, lineNumber: number, bill: { id: string, slhBillNo: string } } | null): SlhBillLineLinkDto | null {
  return value === null ? null : {
    billId: value.bill.id,
    billNo: value.bill.slhBillNo,
    lineId: value.id,
    lineNumber: value.lineNumber,
  }
}

export function serializeSlhCreditCandidate(candidate: SlhCreditCandidate): SlhBillCreditCandidateDto {
  return {
    source: candidate.source,
    billId: candidate.billId,
    billNo: candidate.billNo,
    billName: candidate.billName,
    lineId: candidate.lineId,
    lineNumber: candidate.lineNumber,
    sourceRowNumber: candidate.sourceRowNumber,
    codAmountTwd: candidate.codAmountTwd,
    payableAmountCny: candidate.payableAmountCny,
    containerBatchNameText: candidate.containerBatchNameText,
    shippingMarkText: candidate.shippingMarkText,
    loadingDate: candidate.loadingDate,
    state: candidate.state,
    settlementId: candidate.settlementId,
    requiresPostedReversalAck: candidate.requiresPostedReversalAck,
    blockedReason: candidate.blockedReason,
  }
}

/**
 * 账单原值的逐行差异在入库后不再重算：账单已冻结，明细只读出已落库的事实。
 * `posted` 由调用方按「批次行已入账」口径算好传入：账单明细页从 ACTIVE 结算取，
 * 批次详情从成员行与批次完成事实取，预览行尚未入库固定为 false。
 */
export function serializeSlhBillLine(
  row: Prisma.SlhBillLineGetPayload<{ include: { charges: true } & typeof slhBillLineLinkInclude }>,
  posted: boolean,
): SlhBillLineDto {
  const volumeDifference = row.volumeCai !== null && row.reportedVolumeCai !== null
    ? row.volumeCai.minus(row.reportedVolumeCai).toFixed(2)
    : null
  return {
    lineNumber: row.lineNumber,
    sourceRowNumber: row.sourceRowNumber,
    loadingDate: row.loadingDate.toISOString().slice(0, 10),
    containerBatchNameText: row.containerBatchNameText,
    containerBatchId: row.containerBatchId,
    warehouseReceiptReference: row.warehouseReceiptReference,
    shippingMarkText: row.shippingMarkText,
    goodsName: row.goodsName,
    packageCount: row.packageCount,
    packageUnit: row.packageUnit,
    grossWeightKg: row.grossWeightKg?.toFixed(2) ?? null,
    weightUnit: row.weightUnit,
    lengthCm: row.lengthCm?.toFixed(0) ?? null,
    widthCm: row.widthCm?.toFixed(0) ?? null,
    heightCm: row.heightCm?.toFixed(0) ?? null,
    volumeCai: row.volumeCai?.toFixed(2) ?? null,
    reportedVolumeCai: row.reportedVolumeCai?.toFixed(2) ?? null,
    volumeDifferenceCai: volumeDifference,
    categoryCode: row.categoryCode,
    unitPriceAmount: row.unitPriceAmount?.toFixed(2) ?? null,
    pricingBasis: row.pricingBasis === null ? null : row.pricingBasis as SlhBillPricingBasisDto,
    // 空表示「本行不涉及此项」，与装柜明细同一口径，界面对 null 渲染缺值占位符。
    freightAmountCny: row.freightAmountCny?.toFixed(2) ?? null,
    codHandlingAmountCny: row.codHandlingAmountCny?.toFixed(2) ?? null,
    surchargeAmountCny: row.surchargeAmountCny?.toFixed(2) ?? null,
    payableAmountCny: row.payableAmountCny?.toFixed(2) ?? null,
    codAmountTwd: row.codAmountTwd?.toFixed(2) ?? null,
    ntdSurchargeAmountTwd: row.ntdSurchargeAmountTwd?.toFixed(2) ?? null,
    recipientInfoRaw: row.recipientInfoRaw,
    recipientName: row.recipientName,
    recipientPhones: row.recipientPhones,
    recipientAddress: row.recipientAddress,
    remark: row.remark,
    reconciliationStatus: resolveSlhBillLineReconciliationStatus(row.reconciledAt) as SlhBillLineReconciliationStatusDto,
    posted,
    kind: isSlhCreditLine({
      freightAmountCny: row.freightAmountCny?.toFixed(2) ?? null,
      codHandlingAmountCny: row.codHandlingAmountCny?.toFixed(2) ?? null,
      payableAmountCny: row.payableAmountCny?.toFixed(2) ?? null,
      codAmountTwd: row.codAmountTwd?.toFixed(2) ?? null,
    }) ? 'CREDIT' : 'NORMAL',
    correctionOf: lineLink(row.correctionOf),
    correctedBy: lineLink(row.correctedBy),
    correctionReason: row.correctionReason,
    charges: row.charges.map(charge => ({
      id: charge.id,
      chargeType: charge.chargeType as SlhBillChargeTypeDto,
      currencyCode: charge.currencyCode,
      amount: charge.amount.toFixed(2),
      sourceRemarkText: charge.sourceRemarkText,
    })),
  }
}

export function serializeSlhBillPreviewLine(
  line: ParsedSlhBillLine,
  findings: readonly SlhBillFinding[],
  credit?: { candidates: readonly SlhCreditCandidate[], correction: SlhCreditCandidate | null },
): SlhBillPreviewLineDto {
  return {
    lineNumber: line.lineNumber,
    sourceRowNumber: line.sourceRowNumber,
    loadingDate: line.loadingDate,
    containerBatchNameText: line.containerBatchName,
    containerBatchId: null,
    warehouseReceiptReference: line.warehouseReceiptReference,
    shippingMarkText: line.shippingMarkText,
    goodsName: line.goodsName,
    packageCount: line.packageCount,
    packageUnit: line.packageUnit,
    grossWeightKg: line.grossWeightKg,
    weightUnit: line.weightUnit,
    lengthCm: line.lengthCm,
    widthCm: line.widthCm,
    heightCm: line.heightCm,
    volumeCai: line.volumeCai,
    reportedVolumeCai: line.reportedVolumeCai,
    volumeDifferenceCai: null,
    categoryCode: line.categoryCode,
    unitPriceAmount: line.unitPriceAmount,
    pricingBasis: line.pricingBasis as SlhBillPricingBasisDto | null,
    freightAmountCny: line.freightAmountCny,
    codHandlingAmountCny: line.codHandlingAmountCny,
    surchargeAmountCny: line.surchargeAmountCny,
    payableAmountCny: line.payableAmountCny,
    codAmountTwd: line.codAmountTwd,
    ntdSurchargeAmountTwd: line.ntdSurchargeAmountTwd,
    recipientInfoRaw: line.recipientInfoRaw,
    recipientName: line.recipientName,
    recipientPhones: line.recipientPhones,
    recipientAddress: line.recipientAddress,
    remark: line.remark,
    // 预览行尚未入库，按定义就是未对账；入库后该值改由行的对账时刻决定。
    reconciliationStatus: 'PENDING' as SlhBillLineReconciliationStatusDto,
    posted: false,
    kind: isSlhCreditLine(line) ? 'CREDIT' : 'NORMAL',
    correctionOf: null,
    correctedBy: null,
    correctionReason: null,
    charges: line.charges.map(charge => ({
      id: null,
      chargeType: charge.chargeType as SlhBillChargeTypeDto,
      currencyCode: charge.currencyCode,
      amount: charge.amount,
      sourceRemarkText: charge.sourceRemarkText,
    })),
    // 行内提示只取本行的出入项；账单级视图用的是完整快照。
    findings: findings.filter(finding => finding.lineNumber === line.lineNumber).map(toFindingDto),
    errors: line.errors,
    correctionCandidates: (credit?.candidates ?? []).map(serializeSlhCreditCandidate),
    correction: credit?.correction === null || credit?.correction === undefined
      ? null
      : serializeSlhCreditCandidate(credit.correction),
  }
}

function rate(row: SlhBillRow): SlhBillDto['rate'] {
  if (row.rateSource === null || row.foreignUnitsPerCnySnapshot === null || row.rateCapturedAt === null) return null
  return {
    source: row.rateSource as SlhBillRateSourceDto,
    foreignUnitsPerCny: row.foreignUnitsPerCnySnapshot.toFixed(4),
    embeddedForeignUnitsPerCny: row.embeddedForeignUnitsPerCny?.toFixed(4) ?? null,
    exchangeRateId: row.exchangeRateId,
    capturedAt: row.rateCapturedAt.toISOString(),
  }
}

export function serializeSlhBill(row: SlhBillRow): SlhBillDto {
  return {
    id: row.id,
    slhBillNo: row.slhBillNo,
    billName: row.billName,
    billMonth: row.billMonth,
    remark: row.remark,
    periodStart: row.periodStart.toISOString().slice(0, 10),
    periodEnd: row.periodEnd.toISOString().slice(0, 10),
    lineCount: row.lineCount,
    containerBatchCount: row.containerBatchCount,
    containerBatchNames: row.containerBatchNames.split(',').filter(Boolean),
    freightTotalAmountCny: row.freightTotalAmountCny.toFixed(2),
    codHandlingTotalAmountCny: row.codHandlingTotalAmountCny.toFixed(2),
    surchargeTotalAmountCny: row.surchargeTotalAmountCny.toFixed(2),
    payableTotalAmountCny: row.payableTotalAmountCny.toFixed(2),
    codTotalAmountTwd: row.codTotalAmountTwd.toFixed(2),
    ntdSurchargeTotalAmountTwd: row.ntdSurchargeTotalAmountTwd.toFixed(2),
    reportedNetAmountTwd: row.reportedNetAmountTwd.toFixed(2),
    rate: rate(row),
    // 账单自报值与公式原文原样留痕，详情页据此与明细累加逐项对比。
    reported: {
      subtotalPayableAmountCny: row.reportedSubtotalPayableAmountCny?.toFixed(2) ?? null,
      subtotalCodAmountTwd: row.reportedSubtotalCodAmountTwd?.toFixed(2) ?? null,
      subtotalNtdSurchargeAmountTwd: row.reportedSubtotalNtdSurchargeAmountTwd?.toFixed(2) ?? null,
      payableAmountCny: row.reportedPayableAmountCny?.toFixed(2) ?? null,
      netAmountTwd: row.reportedNetAmountCell,
      netAmountFormula: row.reportedNetAmountFormula,
      embeddedForeignUnitsPerCny: row.embeddedForeignUnitsPerCny?.toFixed(4) ?? null,
      reportedNetAmountTwd: row.reportedNetAmountTwd.toFixed(2),
    },
    findings: serializeStoredFindings(row.importFindings),
    sourceFileName: row.sourceFileName,
    sourceFileSha256: row.sourceFileSha256,
    supersededById: row.supersededById,
    supersededAt: row.supersededAt?.toISOString() ?? null,
    version: row.version,
    createdAt: row.createdAt.toISOString(),
    createdByDisplayName: row.createdBy.displayName,
    createdByAvatarUrl: row.createdBy.profile?.avatarUrl ?? null,
  }
}

export function serializeSlhBillListItem(row: SlhBillListRow): SlhBillListItemDto {
  return {
    id: row.id,
    slhBillNo: row.slhBillNo,
    billName: row.billName,
    billMonth: row.billMonth,
    periodStart: row.periodStart.toISOString().slice(0, 10),
    periodEnd: row.periodEnd.toISOString().slice(0, 10),
    lineCount: row.lineCount,
    containerBatchCount: row.containerBatchCount,
    // 库里是逗号拼接的柜号集合，出参统一拆成数组（与详情接口同口径）。
    containerBatchNames: row.containerBatchNames.split(',').filter(Boolean),
    payableTotalAmountCny: row.payableTotalAmountCny.toFixed(2),
    codTotalAmountTwd: row.codTotalAmountTwd.toFixed(2),
    ntdSurchargeTotalAmountTwd: row.ntdSurchargeTotalAmountTwd.toFixed(2),
    reportedNetAmountTwd: row.reportedNetAmountTwd.toFixed(2),
    // 列表要展示「折算净额」，把账单内嵌汇率一并给出，由前端按同一口径折算。
    embeddedForeignUnitsPerCny: row.embeddedForeignUnitsPerCny?.toFixed(4) ?? null,
    rateSource: row.rateSource === null ? null : row.rateSource as SlhBillRateSourceDto,
    // 三态由已对账行数与账单行数汇总派生，与详情页的逐行二态同源。
    reconciliationStatus: resolveSlhBillReconciliationStatus({
      lineCount: row.lineCount,
      reconciledLineCount: row._count.lines,
    }) as SlhBillReconciliationStatusDto,
    supersededById: row.supersededById,
    sourceFileName: row.sourceFileName,
    createdAt: row.createdAt.toISOString(),
    createdByDisplayName: row.createdBy.displayName,
    createdByAvatarUrl: row.createdBy.profile?.avatarUrl ?? null,
  }
}
