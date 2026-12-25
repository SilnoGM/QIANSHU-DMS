import { DATA_SCOPE_ALL } from '../access-control/data-scope'
import {
  ADVERTISING_RECHARGE_PERMISSION_READ,
  ADVERTISING_RECHARGE_PERMISSION_READ_SELF,
} from '../advertising-recharges/advertising-recharge.contract'
import {
  OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
  OPERATING_MISC_EXPENSE_PERMISSION_READ,
  OPERATING_MISC_EXPENSE_PERMISSION_READ_SELF,
  type OperatingMiscExpenseCategoryValue,
} from '../operating-misc-expenses/operating-misc-expense.contract'
import {
  PROXY_NODE_RENEWAL_PERMISSION_READ,
  PROXY_NODE_RENEWAL_PERMISSION_READ_SELF,
} from '../proxy-node-renewals/proxy-node-renewal.contract'
import {
  REPORT_GRANULARITY_VALUES,
  REPORT_TIME_ZONE,
  ReportValidationError,
  bucketKeyForDate,
  enumerateReportBuckets,
  formatShanghaiDateKey,
  resolveReportDateRange,
  resolveShanghaiReportRangeUtc,
  type ReportBucket,
  type ReportDateRange,
  type ReportGranularity,
} from '../operations-reports/report-period'

/** 报表金额统一展示币种：四类费用均来自 CNY 资金成本。 */
export const DAILY_OPERATIONS_REPORT_CURRENCY_CODE = 'CNY' as const
export const DAILY_OPERATIONS_REPORT_TIME_ZONE = REPORT_TIME_ZONE
export const DAILY_OPERATIONS_REPORT_GRANULARITY_VALUES = REPORT_GRANULARITY_VALUES
export type DailyOperationsReportGranularity = ReportGranularity

/** 报表四类费用的固定顺序；接口与前端图表共用同一顺序。 */
export const DAILY_OPERATIONS_REPORT_DOMAINS = [
  'INVOICE',
  'ADVERTISING',
  'PROXY_NODE',
  'MISC',
] as const
export type DailyOperationsReportDomain = (typeof DAILY_OPERATIONS_REPORT_DOMAINS)[number]

/** 单个账号对某类费用的可见范围：无权限 / 本人 / 全量。 */
export type DailyOperationsReportDomainScope = 'NONE' | 'SELF' | 'ALL'

export type DailyOperationsReportScope = 'ALL' | 'SELF'

/** 报表接口的任一权限即可进入，具体分类再由服务层按权限逐域裁剪。 */
export const DAILY_OPERATIONS_REPORT_READ_PERMISSIONS = [
  'invoice-requests:read',
  ADVERTISING_RECHARGE_PERMISSION_READ_SELF,
  ADVERTISING_RECHARGE_PERMISSION_READ,
  PROXY_NODE_RENEWAL_PERMISSION_READ_SELF,
  PROXY_NODE_RENEWAL_PERMISSION_READ,
  OPERATING_MISC_EXPENSE_PERMISSION_READ,
  OPERATING_MISC_EXPENSE_PERMISSION_READ_SELF,
] as const

/** 杂费类别固定按契约枚举顺序展示，避免前后端顺序漂移。 */
export const DAILY_OPERATIONS_REPORT_MISC_CATEGORIES = OPERATING_MISC_EXPENSE_CATEGORY_VALUES

export { ReportValidationError as DailyOperationsReportValidationError }
export type DailyOperationsReportDateRange = ReportDateRange
export type DailyOperationsReportBucket = ReportBucket

/** 校验并解析报表日期范围，非法日期或倒置区间抛出校验错误。 */
export function resolveDailyOperationsReportDateRange(
  dateFrom: string,
  dateTo: string,
): DailyOperationsReportDateRange {
  return resolveReportDateRange(dateFrom, dateTo)
}

/** 按查询范围与粒度枚举时间桶，首尾桶按范围裁剪。 */
export function enumerateDailyOperationsReportBuckets(
  dateFrom: string,
  dateTo: string,
  granularity: DailyOperationsReportGranularity,
): DailyOperationsReportBucket[] {
  return enumerateReportBuckets(dateFrom, dateTo, granularity)
}

export { formatShanghaiDateKey, resolveShanghaiReportRangeUtc }

/** 当前账号在报表中的分类可见范围与是否可切换运营。 */
export interface DailyOperationsReportAccess {
  readonly scope: DailyOperationsReportScope
  readonly canSelectIssuer: boolean
  readonly domainScopes: Readonly<Record<DailyOperationsReportDomain, DailyOperationsReportDomainScope>>
  readonly visibleDomains: readonly DailyOperationsReportDomain[]
}

/**
 * 合并 DataScope 与各业务域读取权限，计算每个分类的可见范围。
 *
 * - 开发票沿用开票域全量判定：`invoice-requests:read-all` 或 `data-scope:all` 才算全量；
 * - 广告/静态节点/杂费：持有全量读取码且 DataScope 为 ALL 才算全量，否则持有任一读取码
 *   （全量码或 read-self）按本人范围；
 * - DataScope 为 SELF 时即使持有全量读取码也强制收窄为本人，与销售报表一致。
 */
export function resolveDailyOperationsReportAccess(
  permissionCodes: readonly string[],
  dataScope: DailyOperationsReportScope,
): DailyOperationsReportAccess {
  const granted = new Set(permissionCodes)
  const all = dataScope === 'ALL'
  const invoiceVisible = granted.has('invoice-requests:read')
  const invoiceFull = all
    && (granted.has('invoice-requests:read-all') || granted.has(DATA_SCOPE_ALL))
  const domainScopes: Record<DailyOperationsReportDomain, DailyOperationsReportDomainScope> = {
    INVOICE: !invoiceVisible ? 'NONE' : invoiceFull ? 'ALL' : 'SELF',
    ADVERTISING: resolveSelfOrFullScope(
      granted,
      all,
      ADVERTISING_RECHARGE_PERMISSION_READ,
      ADVERTISING_RECHARGE_PERMISSION_READ_SELF,
    ),
    PROXY_NODE: resolveSelfOrFullScope(
      granted,
      all,
      PROXY_NODE_RENEWAL_PERMISSION_READ,
      PROXY_NODE_RENEWAL_PERMISSION_READ_SELF,
    ),
    MISC: resolveSelfOrFullScope(
      granted,
      all,
      OPERATING_MISC_EXPENSE_PERMISSION_READ,
      OPERATING_MISC_EXPENSE_PERMISSION_READ_SELF,
    ),
  }
  return {
    scope: dataScope,
    canSelectIssuer: all,
    domainScopes,
    visibleDomains: DAILY_OPERATIONS_REPORT_DOMAINS.filter(
      domain => domainScopes[domain] !== 'NONE',
    ),
  }
}

function resolveSelfOrFullScope(
  granted: ReadonlySet<string>,
  dataScopeAll: boolean,
  fullPermissionCode: string,
  selfPermissionCode: string,
): DailyOperationsReportDomainScope {
  if (dataScopeAll && granted.has(fullPermissionCode)) return 'ALL'
  if (granted.has(fullPermissionCode) || granted.has(selfPermissionCode)) return 'SELF'
  return 'NONE'
}

/**
 * 计算单个分类最终使用的运营过滤条件。
 *
 * - 返回 `ALL` 表示不按运营过滤；
 * - 返回 UUID 表示只看该运营；
 * - 返回 `NONE` 表示该分类在当前选择下不可见（例如只有 read-self 的用户选择查看他人）。
 */
export function resolveDailyOperationsReportIssuerFilter(
  domainScope: DailyOperationsReportDomainScope,
  reportScope: DailyOperationsReportScope,
  selectedIssuerUserId: string | null,
  actorUserId: string,
): string {
  if (domainScope === 'NONE') return 'NONE'
  if (reportScope === 'SELF') return actorUserId
  if (selectedIssuerUserId !== null) {
    if (domainScope === 'SELF' && selectedIssuerUserId !== actorUserId) return 'NONE'
    return selectedIssuerUserId
  }
  return domainScope === 'ALL' ? 'ALL' : actorUserId
}

/**
 * 单条费用事实。时间已转换为 UTC Date，由聚合函数按上海时区归入日期桶；
 * 金额是最多两位小数的 CNY 字符串；公司承担额来自资金分录的 COMPANY 借方合计。
 */
export interface DailyOperationsReportFact {
  readonly occurredAt: Date
  readonly amountCny: string
  readonly companyAmountCny: string
  /** 仅开发票事实使用：票面含税总额（TWD 整数元字符串）。 */
  readonly invoiceFaceAmountTwd?: string
  /** 仅开发票事实使用：票面税额（TWD 整数元字符串）。 */
  readonly invoiceTaxAmountTwd?: string
  /** 仅杂费事实使用：杂费类别。 */
  readonly miscCategory?: OperatingMiscExpenseCategoryValue
}

/** 四类费用的原始事实集合；未授权分类传空数组。 */
export interface DailyOperationsReportFacts {
  readonly invoice: readonly DailyOperationsReportFact[]
  readonly advertising: readonly DailyOperationsReportFact[]
  readonly proxyNode: readonly DailyOperationsReportFact[]
  readonly misc: readonly DailyOperationsReportFact[]
}

/** 分类汇总（KPI 卡片的分类维度）。 */
export interface DailyOperationsReportCategorySummary {
  readonly domain: DailyOperationsReportDomain
  readonly amountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly count: number
}

/** 报表 KPI 汇总；category 数组按四类固定顺序且仅包含当前可见分类。 */
export interface DailyOperationsReportKpis {
  readonly totalAmountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly totalCount: number
  readonly invoiceFaceAmountTwd: string
  readonly invoiceTaxAmountTwd: string
  readonly categories: readonly DailyOperationsReportCategorySummary[]
}

/** 时间桶趋势点；不可见分类的金额与笔数固定为 0。 */
export interface DailyOperationsReportTrendPoint {
  readonly bucketStart: string
  readonly bucketEnd: string
  readonly totalAmountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly invoiceAmountCny: string
  readonly advertisingAmountCny: string
  readonly proxyNodeAmountCny: string
  readonly miscAmountCny: string
  readonly invoiceCount: number
  readonly advertisingCount: number
  readonly proxyNodeCount: number
  readonly miscCount: number
}

/** 杂费类别分布项：固定 12 个类别按契约顺序返回。 */
export interface DailyOperationsReportMiscCategoryItem {
  readonly category: OperatingMiscExpenseCategoryValue
  readonly amountCny: string
  readonly companyAmountCny: string
  readonly userAmountCny: string
  readonly count: number
}

/** 报表纯函数聚合结果。 */
export interface DailyOperationsReportAggregation {
  readonly kpis: DailyOperationsReportKpis
  readonly trend: readonly DailyOperationsReportTrendPoint[]
  readonly miscCategoryDistribution: readonly DailyOperationsReportMiscCategoryItem[]
}

interface Accumulator {
  amountCents: bigint
  companyCents: bigint
  count: number
}

interface InvoiceExtras {
  faceTwd: bigint
  taxTwd: bigint
}

interface DomainKeyMap {
  invoice: Accumulator
  advertising: Accumulator
  proxyNode: Accumulator
  misc: Accumulator
}

const AMOUNT_PATTERN = /^(?:0|[1-9]\d*)(?:\.\d{1,2})?$/u
const WHOLE_UNIT_PATTERN = /^(?:0|[1-9]\d*)$/u

function emptyAccumulator(): Accumulator {
  return { amountCents: 0n, companyCents: 0n, count: 0 }
}

function parseCents(value: string): bigint {
  const normalized = value.trim()
  if (!AMOUNT_PATTERN.test(normalized)) {
    throw new RangeError(`金额格式无效：${value}`)
  }
  const [whole, fraction = ''] = normalized.split('.')
  return BigInt(whole) * 100n + BigInt(fraction.padEnd(2, '0'))
}

function formatCents(cents: bigint): string {
  const negative = cents < 0n
  const absolute = negative ? -cents : cents
  const whole = absolute / 100n
  const fraction = (absolute % 100n).toString().padStart(2, '0')
  return `${negative ? '-' : ''}${whole}.${fraction}`
}

function parseWholeUnits(value: string): bigint {
  const normalized = value.trim()
  if (!WHOLE_UNIT_PATTERN.test(normalized)) {
    throw new RangeError(`整数金额格式无效：${value}`)
  }
  return BigInt(normalized)
}

function addFact(accumulator: Accumulator, fact: DailyOperationsReportFact): void {
  const amount = parseCents(fact.amountCny)
  const company = parseCents(fact.companyAmountCny)
  accumulator.amountCents += amount
  accumulator.companyCents += company
  accumulator.count += 1
}

function userCents(accumulator: Pick<Accumulator, 'amountCents' | 'companyCents'>): bigint {
  return accumulator.amountCents - accumulator.companyCents
}

function emptyDomainKeyMap(): DomainKeyMap {
  return {
    invoice: emptyAccumulator(),
    advertising: emptyAccumulator(),
    proxyNode: emptyAccumulator(),
    misc: emptyAccumulator(),
  }
}

function toCategorySummary(
  domain: DailyOperationsReportDomain,
  accumulator: Accumulator,
): DailyOperationsReportCategorySummary {
  return {
    domain,
    amountCny: formatCents(accumulator.amountCents),
    companyAmountCny: formatCents(accumulator.companyCents),
    userAmountCny: formatCents(userCents(accumulator)),
    count: accumulator.count,
  }
}

/**
 * 聚合四类费用事实：按时间桶分桶、计算分类结构、公司/个人承担与杂费类别分布。
 *
 * 所有金额使用整数分累加，`userAmount = amount - companyAmount`，公司承担额来自入账
 * 分录快照。不可见分类不进入 KPI 合计，趋势中对应字段固定为 0，避免隐藏分类泄露。
 */
export function buildDailyOperationsReportAggregation(input: {
  readonly buckets: readonly DailyOperationsReportBucket[]
  readonly granularity: DailyOperationsReportGranularity
  readonly visibleDomains: readonly DailyOperationsReportDomain[]
  readonly facts: DailyOperationsReportFacts
}): DailyOperationsReportAggregation {
  const visible = new Set(input.visibleDomains)
  const totals: DomainKeyMap = emptyDomainKeyMap()
  const invoiceExtras: InvoiceExtras = { faceTwd: 0n, taxTwd: 0n }
  const trendByKey = new Map<string, DomainKeyMap>(
    input.buckets.map(bucket => [bucket.key, emptyDomainKeyMap()]),
  )
  const miscTotals = new Map<OperatingMiscExpenseCategoryValue, Accumulator>(
    DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.map(category => [category, emptyAccumulator()]),
  )

  const domainFacts: ReadonlyArray<{
    readonly domain: DailyOperationsReportDomain
    readonly key: keyof DomainKeyMap
    readonly facts: readonly DailyOperationsReportFact[]
  }> = [
    { domain: 'INVOICE', key: 'invoice', facts: input.facts.invoice },
    { domain: 'ADVERTISING', key: 'advertising', facts: input.facts.advertising },
    { domain: 'PROXY_NODE', key: 'proxyNode', facts: input.facts.proxyNode },
    { domain: 'MISC', key: 'misc', facts: input.facts.misc },
  ]

  for (const group of domainFacts) {
    if (!visible.has(group.domain)) continue
    for (const fact of group.facts) {
      addFact(totals[group.key], fact)
      const bucketKey = bucketKeyForDate(
        formatShanghaiDateKey(fact.occurredAt),
        input.granularity,
      )
      const bucket = trendByKey.get(bucketKey)
      if (bucket !== undefined) {
        addFact(bucket[group.key], fact)
      }
      if (group.domain === 'INVOICE') {
        invoiceExtras.faceTwd += parseWholeUnits(fact.invoiceFaceAmountTwd ?? '0')
        invoiceExtras.taxTwd += parseWholeUnits(fact.invoiceTaxAmountTwd ?? '0')
      }
      if (group.domain === 'MISC') {
        if (fact.miscCategory === undefined) {
          throw new Error('杂费事实缺少类别')
        }
        const categoryAccumulator = miscTotals.get(fact.miscCategory)
        if (categoryAccumulator !== undefined) {
          addFact(categoryAccumulator, fact)
        }
      }
    }
  }

  const categories: DailyOperationsReportCategorySummary[] = []
  if (visible.has('INVOICE')) categories.push(toCategorySummary('INVOICE', totals.invoice))
  if (visible.has('ADVERTISING')) categories.push(toCategorySummary('ADVERTISING', totals.advertising))
  if (visible.has('PROXY_NODE')) categories.push(toCategorySummary('PROXY_NODE', totals.proxyNode))
  if (visible.has('MISC')) categories.push(toCategorySummary('MISC', totals.misc))

  let totalCents = 0n
  let totalCompanyCents = 0n
  let totalCount = 0
  for (const category of categories) {
    totalCents += parseCents(category.amountCny)
    totalCompanyCents += parseCents(category.companyAmountCny)
    totalCount += category.count
  }

  const trend: DailyOperationsReportTrendPoint[] = input.buckets.map((bucket) => {
    const accumulator = trendByKey.get(bucket.key) ?? emptyDomainKeyMap()
    const totalAmount = accumulator.invoice.amountCents
      + accumulator.advertising.amountCents
      + accumulator.proxyNode.amountCents
      + accumulator.misc.amountCents
    const totalCompany = accumulator.invoice.companyCents
      + accumulator.advertising.companyCents
      + accumulator.proxyNode.companyCents
      + accumulator.misc.companyCents
    return {
      bucketStart: bucket.bucketStart,
      bucketEnd: bucket.bucketEnd,
      totalAmountCny: formatCents(totalAmount),
      companyAmountCny: formatCents(totalCompany),
      userAmountCny: formatCents(totalAmount - totalCompany),
      invoiceAmountCny: formatCents(accumulator.invoice.amountCents),
      advertisingAmountCny: formatCents(accumulator.advertising.amountCents),
      proxyNodeAmountCny: formatCents(accumulator.proxyNode.amountCents),
      miscAmountCny: formatCents(accumulator.misc.amountCents),
      invoiceCount: accumulator.invoice.count,
      advertisingCount: accumulator.advertising.count,
      proxyNodeCount: accumulator.proxyNode.count,
      miscCount: accumulator.misc.count,
    }
  })

  const miscCategoryDistribution: DailyOperationsReportMiscCategoryItem[] = visible.has('MISC')
    ? DAILY_OPERATIONS_REPORT_MISC_CATEGORIES.map((category) => {
        const accumulator = miscTotals.get(category) ?? emptyAccumulator()
        return {
          category,
          amountCny: formatCents(accumulator.amountCents),
          companyAmountCny: formatCents(accumulator.companyCents),
          userAmountCny: formatCents(userCents(accumulator)),
          count: accumulator.count,
        }
      })
    : []

  return {
    kpis: {
      totalAmountCny: formatCents(totalCents),
      companyAmountCny: formatCents(totalCompanyCents),
      userAmountCny: formatCents(totalCents - totalCompanyCents),
      totalCount,
      invoiceFaceAmountTwd: visible.has('INVOICE') ? invoiceExtras.faceTwd.toString() : '0',
      invoiceTaxAmountTwd: visible.has('INVOICE') ? invoiceExtras.taxTwd.toString() : '0',
      categories,
    },
    trend,
    miscCategoryDistribution,
  }
}
