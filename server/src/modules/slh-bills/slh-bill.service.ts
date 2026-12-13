import { createHash } from 'node:crypto'
import { Injectable } from '@nestjs/common'
import { Prisma } from '../../generated/prisma/client'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { applyTransactionTimeouts } from '../../infrastructure/database/transaction-timeouts'
import { hasPersistenceCode, hasPersistenceTarget, readPersistenceErrorFacts } from '../../infrastructure/database/persistence-error-facts'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { AuditService } from '../audit/audit.service'
import { NumberingGeneratorService } from '../numbering/numbering-generator.service'
import { NumberingGenerationError } from '../numbering/numbering.errors'
import { parseDecimal } from '../ocean-freight-calculation/ocean-decimal'
import { slhBillFailure } from './slh-bill-calculation'
import { resolveSlhBillArchiveDefaults } from './slh-bill-archive'
import { parseSlhBillWorkbook, type ParsedSlhBill, type ParsedSlhBillLine } from './slh-bill-parser'
import {
  findSlhCreditCandidates,
  isSlhCreditLine,
  planSlhCreditCorrections,
  SlhCreditLinkError,
} from './slh-bill-credit-link'
import { SlhBillSourceFileService } from './slh-bill-source-file.service'
import { normalizeSlhBillImport, slhBillUuid, type SlhBillCommandContext, type SlhBillImportInput } from './slh-bill.normalizer'
import { serializeSlhBill, serializeSlhBillPreviewLine, slhBillRateInclude, toFindingDto } from './slh-bill.serializer'
import {
  type SlhBillDto, type SlhBillImportPreviewDto, type SlhBillMediaAssetDto,
} from './slh-bill.dto'

const hash = (input: unknown) => createHash('sha256').update(JSON.stringify(input)).digest('hex')
/** 幂等键与指纹都以 SHA-256 落库，两者都必须是 32 字节。 */
const digest = (value: string) => Buffer.from(createHash('sha256').update(value).digest('hex'), 'hex')
const TWD = 'TWD'

function mapError(error: unknown): never {
  if (error instanceof ApiException) throw error
  if (error instanceof SlhCreditLinkError) throw new ApiException(error.status, error.code, error.publicMessage)
  if (error instanceof NumberingGenerationError) return slhBillFailure('SLH_BILL_NUMBERING_UNAVAILABLE', '账单编号暂时无法派发，请检查编号规则 CTN_BILL_NO 后重试', 409)
  const facts = readPersistenceErrorFacts(error)
  // 红字行与原行的配对由数据库触发器兜底；并发下原行被取代/被引用时给出可理解的业务错误。
  if (facts.constraints.has('slh_bill_lines_credit_pair_check')) {
    return slhBillFailure('SLH_BILL_CREDIT_LINK_INVALID', '红字行与原账单行不匹配或原账单行已变化，请刷新后重新选择', 409)
  }
  if (facts.constraints.has('slh_bill_lines_correction_of_line_id_key')) {
    return slhBillFailure('SLH_BILL_CREDIT_LINK_INVALID', '该原账单行已被另一条红字行冲减', 409)
  }
  // 名称唯一由部分索引保证，靠冲突涉及的列来识别，因此没有「先查后写」的竞态。
  // pg 驱动适配器对 23505 只给出从 DETAIL 解析出的列名（constraint.fields），
  // 不带索引名；索引名分支只在 23503 外键违反时使用，所以这里按列名判定。
  // bill_name 只属于这一个唯一约束，按它判定不会误伤编号或幂等键的冲突。
  if (hasPersistenceTarget(facts, 'bill_name')) {
    throw new ApiException(409, 'SLH_BILL_NAME_TAKEN', '该账单名称已被使用，请换一个名称', { billName: ['该名称已被其它账单使用'] })
  }
  if (['P2002', '23505'].some(code => hasPersistenceCode(facts, code))) return slhBillFailure('SLH_BILL_CONFLICT', '该账单或编号已经存在', 409)
  if (['P2034', '40001', '40P01', '55P03', '57014'].some(code => hasPersistenceCode(facts, code))) return slhBillFailure('SLH_BILL_STATE_CHANGED', '资料已变化或正在处理，请刷新后重试', 409)
  throw error
}

function isoDate(value: Date): string { return value.toISOString().slice(0, 10) }

@Injectable()
export class SlhBillService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly numbering: NumberingGeneratorService,
    private readonly sourceFiles: SlhBillSourceFileService,
    private readonly access: AccessControlService,
    private readonly audit: AuditService,
  ) {}

  private async authorize(tx: Prisma.TransactionClient, actorUserId: string, permission: string) {
    slhBillUuid(actorUserId)
    const user = await tx.user.findUnique({ where: { id: actorUserId }, select: { status: true } })
    const codes = await this.access.getPermissionCodesInTransaction(tx, actorUserId)
    if (user?.status !== 'ACTIVE' || !this.access.hasAll(codes, [permission])) return slhBillFailure('FORBIDDEN', '权限不足', 403)
  }

  /**
   * 系统当前汇率：按 Currency → ExchangeRate 的确定锁序读取，缺失即明确报错，
   * 不静默兜底成 1，否则账单会带着错误汇率入库。
   */
  private async systemRate(tx: Prisma.TransactionClient) {
    const currencies = await tx.$queryRaw<Array<{ id: string, enabled: boolean }>>(Prisma.sql`
      SELECT id, enabled FROM currencies WHERE code = ${TWD} FOR SHARE`)
    const currency = currencies[0]
    if (!currency?.enabled) return slhBillFailure('SLH_BILL_RATE_UNAVAILABLE', '新台币当前未启用，请先在货币管理中启用并配置当前汇率', 409)
    const rates = await tx.$queryRaw<Array<{ id: string, version: number, rate: Prisma.Decimal }>>(Prisma.sql`
      SELECT id, version, foreign_units_per_cny AS rate FROM exchange_rates
      WHERE currency_id = ${currency.id}::uuid FOR SHARE`)
    const rate = rates[0]
    if (!rate || rate.rate.lte(0)) return slhBillFailure('SLH_BILL_RATE_UNAVAILABLE', '新台币当前缺少有效汇率，请先在货币管理中配置', 409)
    return rate
  }

  /** 预览阶段读系统汇率只供展示；入库时会在事务内重新读取并冻结。 */
  private async previewRate(): Promise<string | null> {
    const currency = await this.prisma.currency.findUnique({ where: { code: TWD }, select: { enabled: true, exchangeRate: { select: { foreignUnitsPerCny: true } } } })
    if (!currency?.enabled || !currency.exchangeRate) return null
    return currency.exchangeRate.foreignUnitsPerCny.toFixed(4)
  }

  private async findDuplicate(periodStart: string, periodEnd: string, containerBatchNames: string) {
    return this.prisma.slhBill.findFirst({
      where: {
        supersededById: null,
        containerBatchNames,
        periodStart: { lte: new Date(periodEnd) },
        periodEnd: { gte: new Date(periodStart) },
      },
      select: { id: true, slhBillNo: true, periodStart: true, periodEnd: true },
      orderBy: { createdAt: 'desc' },
    })
  }

  private async readAndParse(mediaAssetId: string, actorUserId: string): Promise<{ parsed: ParsedSlhBill, fileName: string, checksumSha256: string, sizeBytes: number }> {
    const source = await this.sourceFiles.readForParse(mediaAssetId, actorUserId)
    const parsed = await parseSlhBillWorkbook(source.bytes)
    const failed = parsed.lines.flatMap(line => line.errors.map(error => `第 ${line.lineNumber} 行：${error}`))
    if (failed.length > 0) slhBillFailure('SLH_BILL_CONTENT_INVALID', `账单内容无法入库：${failed.slice(0, 5).join('；')}`)
    if (parsed.periodStart === '' || parsed.periodEnd === '') slhBillFailure('SLH_BILL_CONTENT_INVALID', '账单缺少可识别的装柜日期')
    return { parsed, fileName: source.fileName, checksumSha256: source.checksumSha256, sizeBytes: source.sizeBytes }
  }

  async preview(context: SlhBillCommandContext, input: SlhBillMediaAssetDto): Promise<SlhBillImportPreviewDto> {
    await this.requireCreate(context.actorUserId)
    const { parsed, fileName } = await this.readAndParse(input.mediaAssetId, context.actorUserId)
    const archive = resolveSlhBillArchiveDefaults({ periodEnd: parsed.periodEnd, sourceFileName: fileName })
    const duplicate = await this.findDuplicate(parsed.periodStart, parsed.periodEnd, parsed.containerBatchNames.join(','))
    // 账单自带汇率时不读系统汇率：此时系统状态与账单无关，不该因为新台币停用而挡住预览。
    const systemForeignUnitsPerCny = parsed.reported.embeddedForeignUnitsPerCny === null ? await this.previewRate() : null
    const creditCandidates = await findSlhCreditCandidates(this.prisma, parsed.lines)
    return {
      periodStart: parsed.periodStart,
      periodEnd: parsed.periodEnd,
      containerBatchNames: parsed.containerBatchNames,
      lineCount: parsed.lines.length,
      containerBatchCount: parsed.containerBatchNames.length,
      totals: parsed.totals,
      reported: {
        subtotalPayableAmountCny: parsed.reported.subtotalPayableAmountCny,
        subtotalCodAmountTwd: parsed.reported.subtotalCodAmountTwd,
        subtotalNtdSurchargeAmountTwd: parsed.reported.subtotalNtdSurchargeAmountTwd,
        payableAmountCny: parsed.reported.payableAmountCny,
        netAmountTwd: parsed.reported.netAmountTwd,
        netAmountFormula: parsed.reported.netAmountFormula,
        embeddedForeignUnitsPerCny: parsed.reported.embeddedForeignUnitsPerCny,
        reportedNetAmountTwd: parsed.totals.reportedNetAmountTwd,
      },
      systemForeignUnitsPerCny,
      duplicate: duplicate === null ? null : {
        billId: duplicate.id, slhBillNo: duplicate.slhBillNo,
        periodStart: isoDate(duplicate.periodStart), periodEnd: isoDate(duplicate.periodEnd),
      },
      suggestedBillName: archive.billName,
      suggestedBillMonth: archive.billMonth,
      findings: parsed.findings.map(toFindingDto),
      lines: parsed.lines.map(line => {
        if (!isSlhCreditLine(line)) {
          return serializeSlhBillPreviewLine(line, parsed.findings)
        }
        const candidates = creditCandidates.get(line.lineNumber) ?? []
        const selectable = candidates.filter(candidate => candidate.blockedReason === null)
        return serializeSlhBillPreviewLine(line, parsed.findings, {
          candidates,
          correction: selectable.length === 1 ? selectable[0] : null,
        })
      }),
    }
  }

  private async requireCreate(actorUserId: string): Promise<void> {
    slhBillUuid(actorUserId)
    const user = await this.prisma.user.findUnique({ where: { id: actorUserId }, select: { status: true } })
    const codes = await this.access.getPermissionCodes(actorUserId)
    if (user?.status !== 'ACTIVE' || !this.access.hasAll(codes, ['slh-bills:create'])) return slhBillFailure('FORBIDDEN', '权限不足', 403)
  }

  async create(context: SlhBillCommandContext, raw: unknown, key: unknown): Promise<SlhBillDto> {
    const normalized: SlhBillImportInput = normalizeSlhBillImport(raw)
    const importRequestKey = slhBillUuid(key)
    // 确认费用差异/已入账冲减会改变入库结果，属于幂等语义；未确认时不写这些键，保持旧请求的指纹不变。
    const { chargeDifferencesAcknowledged, postedCorrectionAcknowledged, corrections, ...hashable } = normalized
    const payloadHash = hash({
      format: 'slh-bill.create.v1',
      ...hashable,
      ...(chargeDifferencesAcknowledged ? { chargeDifferencesAcknowledged: true } : {}),
      ...(corrections.length > 0 ? { corrections } : {}),
      ...(postedCorrectionAcknowledged ? { postedCorrectionAcknowledged: true } : {}),
    })
    // 解析与实体复核都在事务外完成；事务内的 attach 会重新校验摘要，文件被换掉就无法挂载。
    const { parsed, checksumSha256 } = await this.readAndParse(normalized.mediaAssetId, context.actorUserId)
    // 费用拆解与票面列不一致的行在结算时会被硬拦；入库前要求显式确认，避免整批核对到一半才发现。
    const chargeDifferences = parsed.findings.filter(finding => finding.kind === 'CHARGE_MISMATCH' && finding.severity === 'difference')
    if (chargeDifferences.length > 0 && !chargeDifferencesAcknowledged) {
      return slhBillFailure(
        'SLH_BILL_CHARGE_DIFFERENCES_UNACKNOWLEDGED',
        `账单有 ${chargeDifferences.length} 行备注费用与附加费/NTD杂费不一致，请核对后确认继续导入`,
        409,
      )
    }
    const containerBatchNames = parsed.containerBatchNames.join(',')
    if (parsed.reported.embeddedForeignUnitsPerCny !== null && normalized.manualForeignUnitsPerCny !== null) {
      slhBillFailure('VALIDATION_FAILED', '账单已自带汇率，不能再手填覆盖')
    }
    try {
      return await this.prisma.$transaction(async tx => {
        await applyTransactionTimeouts(tx)
        await this.authorize(tx, context.actorUserId, 'slh-bills:create')
        // 幂等锁在发号之前：网络重试只恢复同一张账单，不再次消耗编号。
        await tx.$queryRaw(Prisma.sql`SELECT 1 AS locked FROM pg_advisory_xact_lock(hashtextextended(${`slh-bill.create:${context.actorUserId}:${importRequestKey}`}, 0))`)
        const previous = await tx.slhBill.findUnique({
          where: { createdById_importRequestKeyHash: { createdById: context.actorUserId, importRequestKeyHash: digest(importRequestKey) } },
          include: slhBillRateInclude,
        })
        if (previous) {
          // 指纹落库时是 digest(payloadHash)（原始 32 字节），比较必须用同一推导：
          // 拿存储值的十六进制去比 payloadHash 自己，两者永远不等，同键重放只能拿到冲突。
          if (!Buffer.from(previous.importPayloadHash).equals(digest(payloadHash))) return slhBillFailure('SLH_BILL_IDEMPOTENCY_CONFLICT', '该提交标识已用于另一张账单', 409)
          return serializeSlhBill(previous)
        }
        const duplicate = await this.findDuplicate(parsed.periodStart, parsed.periodEnd, containerBatchNames)
        if (duplicate && !normalized.duplicateAcknowledged) {
          return slhBillFailure('SLH_BILL_DUPLICATE_PERIOD', `期间与柜号集合与账单 ${duplicate.slhBillNo} 相同，确认后可继续导入`, 409)
        }
        const superseded = normalized.supersedesBillId === null ? null : await tx.slhBill.findUnique({ where: { id: normalized.supersedesBillId }, select: { id: true, supersededById: true, slhBillNo: true } })
        if (normalized.supersedesBillId !== null) {
          if (!superseded) return slhBillFailure('SLH_BILL_NOT_FOUND', '要取代的账单不存在', 404)
          if (superseded.supersededById !== null) return slhBillFailure('SLH_BILL_STATE_CHANGED', `账单 ${superseded.slhBillNo} 已被取代`, 409)
          // 账单一旦开始结算，新账单会重新匹配到已入账的装柜行；没有跨批次去重，重新导入会导致重复结算。
          const activeSettlements = await tx.slhReconciliationSettlement.count({
            where: { billId: superseded.id, status: 'ACTIVE' },
          })
          if (activeSettlements > 0) {
            return slhBillFailure(
              'SLH_BILL_SUPERSEDE_HAS_SETTLEMENTS',
              `账单 ${superseded.slhBillNo} 已有 ${activeSettlements} 条有效结算，不能取代；请先处理已核对行`,
              409,
            )
          }
        }

        // 红字行必须关联原账单行；候选与状态在事务内重新读取，避免预览后原行被结算/入账/取代。
        const creditCandidates = await findSlhCreditCandidates(tx, parsed.lines)
        const creditPlans = planSlhCreditCorrections(
          parsed.lines,
          corrections,
          creditCandidates,
          postedCorrectionAcknowledged,
        )
        if (normalized.supersedesBillId !== null
          && creditPlans.some(plan => plan.original.billId === normalized.supersedesBillId)) {
          return slhBillFailure('SLH_BILL_CREDIT_LINK_INVALID', '红字行不能冲减正在被取代的账单', 409)
        }

        // 汇率来源三选一：账单自带优先，其次手填，最后读系统当前汇率并冻结。
        // 红字账单的代收合计可以为负；这里只判断是否非零，解析必须允许负号。
        const needsRate = parseDecimal(parsed.totals.codTotalAmountTwd, 30, 2, 'codTotalAmountTwd', true) !== 0n
          || parseDecimal(parsed.totals.ntdSurchargeTotalAmountTwd, 30, 2, 'ntdSurchargeTotalAmountTwd', true) !== 0n
        let rate: { source: 'EMBEDDED' | 'SYSTEM' | 'MANUAL', snapshot: string, embedded: string | null, exchangeRateId: string | null, version: number | null, capturedAt: Date | null } | null = null
        if (needsRate) {
          const capturedAt = new Date()
          if (parsed.reported.embeddedForeignUnitsPerCny !== null) {
            rate = { source: 'EMBEDDED', snapshot: parsed.reported.embeddedForeignUnitsPerCny, embedded: parsed.reported.embeddedForeignUnitsPerCny, exchangeRateId: null, version: null, capturedAt }
          }
          else if (normalized.manualForeignUnitsPerCny !== null) {
            rate = { source: 'MANUAL', snapshot: normalized.manualForeignUnitsPerCny, embedded: null, exchangeRateId: null, version: null, capturedAt }
          }
          else {
            const current = await this.systemRate(tx)
            rate = { source: 'SYSTEM', snapshot: current.rate.toFixed(4), embedded: null, exchangeRateId: current.id, version: current.version, capturedAt }
          }
        }
        const { fileName: attachedName } = await this.sourceFiles.attach(tx, normalized.mediaAssetId, context.actorUserId)
        const issuance = await this.numbering.generateScopedInTransaction(tx, {
          ruleCode: 'CTN_BILL_NO', consumerCode: 'SLH_BILL.CREATE',
          idempotencyKey: `${context.actorUserId}:${importRequestKey}`, requestFingerprint: payloadHash,
        })
        const created = await tx.slhBill.create({
          data: {
            slhBillNo: issuance.number,
            numberingIssuanceId: issuance.issuanceId,
            billName: normalized.billName,
            billMonth: normalized.billMonth,
            remark: normalized.remark,
            periodStart: new Date(parsed.periodStart),
            periodEnd: new Date(parsed.periodEnd),
            sourceFileId: normalized.mediaAssetId,
            sourceFileName: attachedName,
            sourceFileSha256: checksumSha256,
            freightTotalAmountCny: parsed.totals.freightTotalAmountCny,
            codHandlingTotalAmountCny: parsed.totals.codHandlingTotalAmountCny,
            surchargeTotalAmountCny: parsed.totals.surchargeTotalAmountCny,
            payableTotalAmountCny: parsed.totals.payableTotalAmountCny,
            codTotalAmountTwd: parsed.totals.codTotalAmountTwd,
            ntdSurchargeTotalAmountTwd: parsed.totals.ntdSurchargeTotalAmountTwd,
            reportedNetAmountTwd: parsed.totals.reportedNetAmountTwd,
            reportedPayableAmountCny: parsed.reported.payableAmountCny ?? null,
            reportedNetAmountCell: parsed.reported.netAmountTwd,
            reportedNetAmountFormula: parsed.reported.netAmountFormula,
            reportedSubtotalPayableAmountCny: parsed.reported.subtotalPayableAmountCny,
            reportedSubtotalCodAmountTwd: parsed.reported.subtotalCodAmountTwd,
            reportedSubtotalNtdSurchargeAmountTwd: parsed.reported.subtotalNtdSurchargeAmountTwd,
            // 差异快照按确认那一刻原样留痕：详情页据此复原当时看到的核对结论。
            importFindings: parsed.findings.map(toFindingDto) as unknown as Prisma.InputJsonValue,
            rateSource: rate?.source ?? null,
            foreignUnitsPerCnySnapshot: rate?.snapshot ?? null,
            embeddedForeignUnitsPerCny: rate?.embedded ?? null,
            exchangeRateId: rate?.exchangeRateId ?? null,
            exchangeRateVersionSnapshot: rate?.version ?? null,
            rateCapturedAt: rate?.capturedAt ?? null,
            lineCount: parsed.lines.length,
            containerBatchCount: parsed.containerBatchNames.length,
            containerBatchNames,
            importRequestKeyHash: digest(importRequestKey),
            importPayloadHash: digest(payloadHash),
            createdById: context.actorUserId,
            updatedById: context.actorUserId,
          },
          include: slhBillRateInclude,
        })

        // 两阶段插入：先插非负数行拿到 id，再插红字行并写 correction_of_line_id。
        // 这样同账单成对与跨账单成对共用一条路径，且不需要更新已插入的账单行（凭证不可改）。
        const lineData = (line: ParsedSlhBillLine) => ({
          billId: created.id,
          lineNumber: line.lineNumber,
          loadingDate: new Date(line.loadingDate),
          containerBatchNameText: line.containerBatchName,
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
          categoryCode: line.categoryCode,
          unitPriceAmount: line.unitPriceAmount,
          pricingBasis: line.pricingBasis,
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
          sourceSheetName: line.sourceSheetName,
          sourceRowNumber: line.sourceRowNumber,
          sourceData: line.sourceData as Prisma.InputJsonValue,
        })
        const normalLines = parsed.lines.filter(line => !isSlhCreditLine(line))
        const creditLines = parsed.lines.filter(isSlhCreditLine)
        const normalRows = normalLines.length === 0 ? [] : await tx.slhBillLine.createManyAndReturn({
          data: normalLines.map(lineData),
          select: { id: true, lineNumber: true },
        })
        const creditPlanByLine = new Map(creditPlans.map(plan => [plan.creditLineNumber, plan]))
        const normalIdByLine = new Map(normalRows.map(row => [row.lineNumber, row.id]))
        const creditRows = creditLines.length === 0 ? [] : await tx.slhBillLine.createManyAndReturn({
          data: creditLines.map((line) => {
            const plan = creditPlanByLine.get(line.lineNumber)
            if (plan === undefined) return slhBillFailure('SLH_BILL_CREDIT_LINK_REQUIRED', `第 ${line.lineNumber} 行红字缺少原账单行关联`)
            const correctionOfLineId = plan.original.source === 'SAME_BILL'
              ? normalIdByLine.get(plan.original.lineNumber) ?? null
              : plan.original.lineId
            if (correctionOfLineId === null) return slhBillFailure('SLH_BILL_CREDIT_LINK_INVALID', `第 ${line.lineNumber} 行的原账单行已不可用`)
            return {
              ...lineData(line),
              correctionOfLineId,
              correctionReason: plan.reason,
            }
          }),
          select: { id: true, lineNumber: true },
        })
        const lineIdByNumber = new Map([...normalRows, ...creditRows].map(row => [row.lineNumber, row.id]))
        const chargeRows = parsed.lines.flatMap(line => line.charges.map(charge => {
          const lineId = lineIdByNumber.get(line.lineNumber)
          if (lineId === undefined) return slhBillFailure('SLH_BILL_CONTENT_INVALID', `第 ${line.lineNumber} 行费用明细缺少关联行`)
          return {
            lineId,
            chargeType: charge.chargeType,
            currencyCode: charge.currencyCode,
            amount: charge.amount,
            sourceRemarkText: charge.sourceRemarkText,
          }
        }))
        if (chargeRows.length > 0) {
          await tx.slhBillLineCharge.createMany({ data: chargeRows })
        }
        if (superseded) {
          await tx.slhBill.update({
            where: { id: superseded.id },
            data: { supersededById: created.id, supersededAt: new Date(), version: { increment: 1 }, updatedById: context.actorUserId },
          })
        }
        await this.audit.record(tx, {
          eventType: 'SLH_BILL_IMPORTED', outcome: 'SUCCESS', actorType: 'USER', actorUserId: context.actorUserId,
          requestId: context.requestId, targetType: 'SLH_BILL', targetId: created.id,
          metadata: { slhBillNo: created.slhBillNo, lineCount: created.lineCount, creditLineCount: creditLines.length, rateSource: created.rateSource, supersededBillNo: superseded?.slhBillNo ?? null },
        })
        return serializeSlhBill(created)
      }, { timeout: 60_000 })
    }
    catch (error) { return mapError(error) }
  }

  /** 详情页与下载共用：确认账单存在并返回其原件引用。 */
  async sourceFile(id: string) {
    const bill = await this.prisma.slhBill.findUnique({
      where: { id: slhBillUuid(id) },
      select: { sourceFile: { select: { objectKey: true, originalFilename: true, sizeBytes: true } } },
    })
    if (!bill) slhBillFailure('SLH_BILL_NOT_FOUND', '账单不存在', 404)
    return bill.sourceFile
  }
}
