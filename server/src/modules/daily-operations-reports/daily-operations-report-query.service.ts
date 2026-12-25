import { HttpStatus, Injectable } from '@nestjs/common'

import { Prisma } from '../../generated/prisma/client'
import type { UserStatus } from '../../generated/prisma/enums'
import { PrismaService } from '../../infrastructure/database/prisma.service'
import { ApiException } from '../../infrastructure/http/api.exception'
import { AccessControlService } from '../access-control/access-control.service'
import { OPERATIONS_STAFF_ROLE_CODE } from '../access-control/data-scope'
import { DataScopeService, dataScopeFallback } from '../access-control/data-scope.service'
import {
  buildDailyOperationsReportAggregation,
  DailyOperationsReportValidationError,
  enumerateDailyOperationsReportBuckets,
  resolveDailyOperationsReportAccess,
  resolveDailyOperationsReportDateRange,
  resolveDailyOperationsReportIssuerFilter,
  resolveShanghaiReportRangeUtc,
  type DailyOperationsReportAggregation,
  type DailyOperationsReportDomain,
  type DailyOperationsReportFact,
  type DailyOperationsReportGranularity,
  type DailyOperationsReportScope,
} from './daily-operations-report.logic'

/** 概览接口查询入参。 */
export interface DailyOperationsReportOverviewInput {
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity?: DailyOperationsReportGranularity
  readonly issuerUserId?: string
}

/** 运营筛选下拉响应。 */
export interface DailyOperationsReportIssuerOptions {
  readonly canSelectIssuer: boolean
  readonly items: readonly {
    readonly userId: string
    readonly displayName: string
    readonly status: UserStatus
  }[]
}

/** 报表元信息。 */
export interface DailyOperationsReportMeta {
  readonly currencyCode: 'CNY'
  readonly timeZone: 'Asia/Shanghai'
  readonly dateFrom: string
  readonly dateTo: string
  readonly granularity: DailyOperationsReportGranularity
  readonly viewScope: DailyOperationsReportScope
  readonly canSelectIssuer: boolean
  readonly selectedIssuerUserId: string | null
  readonly selectedIssuerName: string | null
  readonly visibleDomains: readonly DailyOperationsReportDomain[]
}

/** 概览响应：元信息、KPI、趋势与杂费类别分布。 */
export interface DailyOperationsReportOverview extends DailyOperationsReportAggregation {
  readonly meta: DailyOperationsReportMeta
}

const INVOICE_SELECT = {
  id: true,
  settledAt: true,
  settleAmountCny: true,
  totalAmount: true,
  taxAmount: true,
  fundPostingBatchId: true,
} satisfies Prisma.InvoiceRequestSelect

type InvoiceRow = Prisma.InvoiceRequestGetPayload<{ select: typeof INVOICE_SELECT }>

const ADVERTISING_SELECT = {
  id: true,
  paidAt: true,
  paymentAmountCny: true,
  fundPostingBatchId: true,
} satisfies Prisma.AdvertisingRechargeRequestSelect

type AdvertisingRow = Prisma.AdvertisingRechargeRequestGetPayload<{
  select: typeof ADVERTISING_SELECT
}>

const PROXY_NODE_RENEWAL_SELECT = {
  id: true,
  paidAt: true,
  renewalCostCny: true,
  fundPostingBatchId: true,
} satisfies Prisma.ProxyNodeRenewalRequestSelect

type ProxyNodeRenewalRow = Prisma.ProxyNodeRenewalRequestGetPayload<{
  select: typeof PROXY_NODE_RENEWAL_SELECT
}>

const MISC_POSTING_SELECT = {
  id: true,
  amount: true,
  fundPostingBatchId: true,
} as const

const MISC_SELECT = {
  id: true,
  submittedAt: true,
  category: true,
  totalAmountCny: true,
  postings: { select: MISC_POSTING_SELECT },
} satisfies Prisma.OperatingMiscExpenseSelect

type MiscRow = Prisma.OperatingMiscExpenseGetPayload<{ select: typeof MISC_SELECT }>

function sumDecimalAmounts(values: readonly string[]): string {
  return values
    .reduce((total, value) => total.plus(value), new Prisma.Decimal(0))
    .toFixed(2)
}


/**
 * 日常运营报表查询服务。
 *
 * 只读聚合四类已发生费用：开票结算、广告充值付款、静态节点续费完成、运营杂费入账。
 * 权限在服务内逐域裁剪：DataScope 决定全量/本人，具体业务读取权限决定分类可见性；
 * 每笔费用的公司/个人承担来自入账资金分录的 COMPANY 借方，不能用当前分成比例倒推。
 * 杂费在运营筛选下按 `operating_misc_expense_postings.user_id` 归属并取该 posting 金额，
 * 公司全担杂费没有用户归属，只在全部运营视图出现。
 */
@Injectable()
export class DailyOperationsReportQueryService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly accessControl: AccessControlService,
    private readonly dataScope: DataScopeService = dataScopeFallback(),
  ) {}

  async issuerOptions(actorUserId: string): Promise<DailyOperationsReportIssuerOptions> {
    const scope = await this.dataScope.resolve(actorUserId)
    if (scope === 'SELF') {
      return { canSelectIssuer: false, items: [] }
    }
    const users = await this.prisma.user.findMany({
      where: {
        roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
      },
      orderBy: [{ status: 'asc' }, { displayName: 'asc' }, { id: 'asc' }],
      select: { id: true, displayName: true, status: true },
    })
    return {
      canSelectIssuer: true,
      items: users.map(user => ({
        userId: user.id,
        displayName: user.displayName,
        status: user.status,
      })),
    }
  }

  async overview(
    input: DailyOperationsReportOverviewInput,
    actorUserId: string,
  ): Promise<DailyOperationsReportOverview> {
    try {
      resolveDailyOperationsReportDateRange(input.dateFrom, input.dateTo)
    }
    catch (error) {
      if (error instanceof DailyOperationsReportValidationError) {
        throw new ApiException(
          HttpStatus.UNPROCESSABLE_ENTITY,
          'VALIDATION_FAILED',
          error.message,
        )
      }
      throw error
    }
    const granularity = input.granularity ?? 'day'
    const [scope, permissionCodes] = await Promise.all([
      this.dataScope.resolve(actorUserId),
      this.accessControl.getPermissionCodes(actorUserId),
    ])
    const access = resolveDailyOperationsReportAccess(permissionCodes, scope)
    if (access.visibleDomains.length === 0) {
      throw new ApiException(
        HttpStatus.FORBIDDEN,
        'FORBIDDEN',
        '当前账号没有查看日常运营报表的权限',
      )
    }

    const selectedIssuer = await this.resolveSelectedIssuer(input.issuerUserId, access.scope, actorUserId)
    const effectiveIssuerUserId = access.scope === 'SELF'
      ? actorUserId
      : selectedIssuer?.id ?? null
    const selectedIssuerName = selectedIssuer?.displayName
      ?? (access.scope === 'SELF' ? await this.resolveUserDisplayName(actorUserId) : null)

    const domainFilters: Record<DailyOperationsReportDomain, string> = {
      INVOICE: resolveDailyOperationsReportIssuerFilter(
        access.domainScopes.INVOICE,
        access.scope,
        selectedIssuer?.id ?? null,
        actorUserId,
      ),
      ADVERTISING: resolveDailyOperationsReportIssuerFilter(
        access.domainScopes.ADVERTISING,
        access.scope,
        selectedIssuer?.id ?? null,
        actorUserId,
      ),
      PROXY_NODE: resolveDailyOperationsReportIssuerFilter(
        access.domainScopes.PROXY_NODE,
        access.scope,
        selectedIssuer?.id ?? null,
        actorUserId,
      ),
      MISC: resolveDailyOperationsReportIssuerFilter(
        access.domainScopes.MISC,
        access.scope,
        selectedIssuer?.id ?? null,
        actorUserId,
      ),
    }

    const buckets = enumerateDailyOperationsReportBuckets(
      input.dateFrom,
      input.dateTo,
      granularity,
    )
    const utcRange = resolveShanghaiReportRangeUtc(input.dateFrom, input.dateTo)
    const periodWhere = {
      gte: utcRange.start,
      lt: utcRange.endExclusive,
    }

    const [invoiceRows, advertisingRows, proxyNodeRows, miscRows] = await Promise.all([
      this.loadInvoiceRows(domainFilters.INVOICE, periodWhere),
      this.loadAdvertisingRows(domainFilters.ADVERTISING, periodWhere),
      this.loadProxyNodeRenewalRows(domainFilters.PROXY_NODE, periodWhere),
      this.loadMiscRows(domainFilters.MISC, periodWhere),
    ])

    const batchIds = new Set<string>()
    for (const row of invoiceRows) {
      if (row.fundPostingBatchId !== null) batchIds.add(row.fundPostingBatchId)
    }
    for (const row of advertisingRows) {
      if (row.fundPostingBatchId !== null) batchIds.add(row.fundPostingBatchId)
    }
    for (const row of proxyNodeRows) {
      if (row.fundPostingBatchId !== null) batchIds.add(row.fundPostingBatchId)
    }
    for (const row of miscRows) {
      for (const posting of row.postings) batchIds.add(posting.fundPostingBatchId)
    }
    const companyAmountByBatch = await this.loadCompanyAmountByBatch([...batchIds])

    const facts = {
      invoice: this.buildInvoiceFacts(invoiceRows, companyAmountByBatch),
      advertising: this.buildAdvertisingFacts(advertisingRows, companyAmountByBatch),
      proxyNode: this.buildProxyNodeFacts(proxyNodeRows, companyAmountByBatch),
      misc: this.buildMiscFacts(miscRows, domainFilters.MISC, companyAmountByBatch),
    }

    const aggregation = buildDailyOperationsReportAggregation({
      buckets,
      granularity,
      visibleDomains: access.visibleDomains,
      facts,
    })

    return {
      meta: {
        currencyCode: 'CNY',
        timeZone: 'Asia/Shanghai',
        dateFrom: input.dateFrom,
        dateTo: input.dateTo,
        granularity,
        viewScope: access.scope,
        canSelectIssuer: access.canSelectIssuer,
        selectedIssuerUserId: effectiveIssuerUserId,
        selectedIssuerName,
        visibleDomains: access.visibleDomains,
      },
      ...aggregation,
    }
  }

  private async resolveSelectedIssuer(
    issuerUserId: string | undefined,
    scope: DailyOperationsReportScope,
    actorUserId: string,
  ): Promise<{ readonly id: string; readonly displayName: string } | null> {
    if (scope === 'SELF') {
      if (issuerUserId !== undefined && issuerUserId !== actorUserId) {
        throw new ApiException(
          HttpStatus.FORBIDDEN,
          'FORBIDDEN',
          '运营人员只能查看本人运营数据',
        )
      }
      return null
    }
    if (issuerUserId === undefined) return null
    const selected = await this.prisma.user.findFirst({
      where: {
        id: issuerUserId,
        roles: { some: { role: { code: OPERATIONS_STAFF_ROLE_CODE } } },
      },
      select: { id: true, displayName: true },
    })
    if (selected === null) {
      throw new ApiException(
        HttpStatus.UNPROCESSABLE_ENTITY,
        'VALIDATION_FAILED',
        '指定的运营人员不存在',
        { issuerUserId: ['指定的运营人员不存在'] },
      )
    }
    return selected
  }

  private async resolveUserDisplayName(userId: string): Promise<string | null> {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { displayName: true },
    })
    return user?.displayName ?? null
  }

  private async loadInvoiceRows(
    issuer: string,
    periodWhere: { readonly gte: Date, readonly lt: Date },
  ): Promise<InvoiceRow[]> {
    if (issuer === 'NONE') return []
    return this.prisma.invoiceRequest.findMany({
      where: {
        status: 'SETTLED',
        settledAt: periodWhere,
        ...(issuer === 'ALL' ? {} : { createdById: issuer }),
      },
      select: INVOICE_SELECT,
    })
  }

  private async loadAdvertisingRows(
    issuer: string,
    periodWhere: { readonly gte: Date, readonly lt: Date },
  ): Promise<AdvertisingRow[]> {
    if (issuer === 'NONE') return []
    return this.prisma.advertisingRechargeRequest.findMany({
      where: {
        status: 'PAID',
        paidAt: periodWhere,
        ...(issuer === 'ALL' ? {} : { applicantUserId: issuer }),
      },
      select: ADVERTISING_SELECT,
    })
  }

  private async loadProxyNodeRenewalRows(
    issuer: string,
    periodWhere: { readonly gte: Date, readonly lt: Date },
  ): Promise<ProxyNodeRenewalRow[]> {
    if (issuer === 'NONE') return []
    return this.prisma.proxyNodeRenewalRequest.findMany({
      where: {
        status: 'COMPLETED',
        paidAt: periodWhere,
        ...(issuer === 'ALL' ? {} : { applicantUserId: issuer }),
      },
      select: PROXY_NODE_RENEWAL_SELECT,
    })
  }

  private async loadMiscRows(
    issuer: string,
    periodWhere: { readonly gte: Date, readonly lt: Date },
  ): Promise<MiscRow[]> {
    if (issuer === 'NONE') return []
    const postings = issuer === 'ALL'
      ? { select: MISC_POSTING_SELECT }
      : { where: { userId: issuer }, select: MISC_POSTING_SELECT }
    return this.prisma.operatingMiscExpense.findMany({
      where: {
        status: 'POSTED',
        submittedAt: periodWhere,
        ...(issuer === 'ALL' ? {} : { postings: { some: { userId: issuer } } }),
      },
      select: {
        id: MISC_SELECT.id,
        submittedAt: MISC_SELECT.submittedAt,
        category: MISC_SELECT.category,
        totalAmountCny: MISC_SELECT.totalAmountCny,
        postings,
      },
    })
  }

  private async loadCompanyAmountByBatch(
    batchIds: readonly string[],
  ): Promise<Map<string, string>> {
    if (batchIds.length === 0) return new Map()
    const entries = await this.prisma.fundLedgerEntry.findMany({
      where: {
        batchId: { in: [...batchIds] },
        accountTarget: 'COMPANY',
        direction: 'DEBIT',
      },
      select: { batchId: true, amount: true },
    })
    const totals = new Map<string, Prisma.Decimal>()
    for (const entry of entries) {
      const previous = totals.get(entry.batchId) ?? new Prisma.Decimal(0)
      totals.set(entry.batchId, previous.plus(entry.amount))
    }
    return new Map([...totals.entries()].map(([batchId, amount]) => [batchId, amount.toFixed(2)]))
  }

  private buildInvoiceFacts(
    rows: readonly InvoiceRow[],
    companyAmountByBatch: ReadonlyMap<string, string>,
  ): DailyOperationsReportFact[] {
    return rows.flatMap((row) => {
      if (row.settledAt === null || row.settleAmountCny === null) return []
      return [{
        occurredAt: row.settledAt,
        amountCny: row.settleAmountCny.toFixed(2),
        companyAmountCny: companyAmountByBatch.get(row.fundPostingBatchId ?? '') ?? '0.00',
        invoiceFaceAmountTwd: row.totalAmount.toFixed(0),
        invoiceTaxAmountTwd: row.taxAmount.toFixed(0),
      }]
    })
  }

  private buildAdvertisingFacts(
    rows: readonly AdvertisingRow[],
    companyAmountByBatch: ReadonlyMap<string, string>,
  ): DailyOperationsReportFact[] {
    return rows.flatMap((row) => {
      if (row.paidAt === null || row.paymentAmountCny === null) return []
      return [{
        occurredAt: row.paidAt,
        amountCny: row.paymentAmountCny.toFixed(2),
        companyAmountCny: companyAmountByBatch.get(row.fundPostingBatchId ?? '') ?? '0.00',
      }]
    })
  }

  private buildProxyNodeFacts(
    rows: readonly ProxyNodeRenewalRow[],
    companyAmountByBatch: ReadonlyMap<string, string>,
  ): DailyOperationsReportFact[] {
    return rows.flatMap((row) => {
      if (row.paidAt === null || row.renewalCostCny === null) return []
      return [{
        occurredAt: row.paidAt,
        amountCny: row.renewalCostCny.toFixed(2),
        companyAmountCny: companyAmountByBatch.get(row.fundPostingBatchId ?? '') ?? '0.00',
      }]
    })
  }

  private buildMiscFacts(
    rows: readonly MiscRow[],
    issuer: string,
    companyAmountByBatch: ReadonlyMap<string, string>,
  ): DailyOperationsReportFact[] {
    if (issuer === 'NONE') return []
    if (issuer === 'ALL') {
      return rows.map((row) => {
        const companyAmounts = row.postings.flatMap((posting) => {
          const amount = companyAmountByBatch.get(posting.fundPostingBatchId)
          return amount === undefined ? [] : [amount]
        })
        return {
          occurredAt: row.submittedAt,
          amountCny: row.totalAmountCny.toFixed(2),
          companyAmountCny: sumDecimalAmounts(companyAmounts),
          miscCategory: row.category,
        }
      })
    }
    return rows.flatMap(row => row.postings.map(posting => ({
      occurredAt: row.submittedAt,
      amountCny: posting.amount.toFixed(2),
      companyAmountCny: companyAmountByBatch.get(posting.fundPostingBatchId) ?? '0.00',
      miscCategory: row.category,
    })))
  }
}
