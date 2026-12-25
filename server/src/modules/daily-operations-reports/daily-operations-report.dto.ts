import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsIn, IsOptional, Matches } from 'class-validator'

import { OPERATING_MISC_EXPENSE_CATEGORY_VALUES } from '../operating-misc-expenses/operating-misc-expense.contract'
import {
  DAILY_OPERATIONS_REPORT_CURRENCY_CODE,
  DAILY_OPERATIONS_REPORT_DOMAINS,
  DAILY_OPERATIONS_REPORT_GRANULARITY_VALUES,
  DAILY_OPERATIONS_REPORT_TIME_ZONE,
  type DailyOperationsReportDomain,
  type DailyOperationsReportGranularity,
} from './daily-operations-report.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

/** 日常运营报表概览查询参数：日期区间、粒度与可选运营筛选。 */
export class DailyOperationsReportOverviewQueryDto {
  @ApiProperty({
    type: 'string',
    format: 'date',
    example: '2026-12-01',
    description: '开始日期（含），按各分类实际费用发生日期过滤，YYYY-MM-DD。',
  })
  @Matches(DATE_PATTERN)
  dateFrom!: string

  @ApiProperty({
    type: 'string',
    format: 'date',
    example: '2026-12-31',
    description: '结束日期（含），按各分类实际费用发生日期过滤，YYYY-MM-DD。',
  })
  @Matches(DATE_PATTERN)
  dateTo!: string

  @ApiPropertyOptional({
    example: 'day',
    enum: DAILY_OPERATIONS_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(DAILY_OPERATIONS_REPORT_GRANULARITY_VALUES)
  granularity?: DailyOperationsReportGranularity

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '运营人员过滤；仅全量数据范围角色可指定，本人范围传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string
}

/** 报表元信息：币种、时间口径、数据范围与当前账号可见分类。 */
export class DailyOperationsReportMetaDto {
  @ApiProperty({
    enum: [DAILY_OPERATIONS_REPORT_CURRENCY_CODE],
    description: '金额展示币种。可选值：CNY=人民币。',
    example: 'CNY',
  })
  readonly currencyCode!: typeof DAILY_OPERATIONS_REPORT_CURRENCY_CODE

  @ApiProperty({
    enum: [DAILY_OPERATIONS_REPORT_TIME_ZONE],
    description: '时间时区。可选值：Asia/Shanghai=上海时区。',
    example: 'Asia/Shanghai',
  })
  readonly timeZone!: typeof DAILY_OPERATIONS_REPORT_TIME_ZONE

  @ApiProperty({ type: 'string', format: 'date', description: '开始日期（含）。', example: '2026-12-01' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', description: '结束日期（含）。', example: '2026-12-31' })
  readonly dateTo!: string

  @ApiProperty({
    enum: DAILY_OPERATIONS_REPORT_GRANULARITY_VALUES,
    description: '时间桶粒度。可选值：day=日；week=周；month=月；quarter=季；year=年。',
    example: 'day',
  })
  readonly granularity!: DailyOperationsReportGranularity

  @ApiProperty({
    enum: ['ALL', 'SELF'],
    description: '数据范围。可选值：ALL=全量；SELF=运营本人。',
    example: 'ALL',
  })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({
    type: 'string',
    format: 'uuid',
    nullable: true,
    description: '当前生效的运营过滤；全部视角为 null，本人视角为当前登录用户。',
    example: '00000000-0000-4000-8000-000000000001',
  })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({
    type: 'string',
    nullable: true,
    description: '当前视图对应的运营姓名；全部视角为 null。',
    example: '示例名称',
  })
  readonly selectedIssuerName!: string | null

  @ApiProperty({
    enum: DAILY_OPERATIONS_REPORT_DOMAINS,
    isArray: true,
    description: '当前账号有权查看的费用分类，按固定顺序返回。',
    example: ['INVOICE', 'ADVERTISING', 'PROXY_NODE', 'MISC'],
  })
  readonly visibleDomains!: readonly DailyOperationsReportDomain[]
}

/** 单类费用汇总，包含总费用、公司/个人承担与笔数。 */
export class DailyOperationsReportCategorySummaryDto {
  @ApiProperty({
    enum: DAILY_OPERATIONS_REPORT_DOMAINS,
    description: '费用分类。可选值：INVOICE=开发票；ADVERTISING=广告费；PROXY_NODE=静态节点；MISC=各种杂费。',
    example: 'INVOICE',
  })
  readonly domain!: DailyOperationsReportDomain

  @ApiProperty({ type: 'string', description: '该分类费用合计（CNY），两位小数。', example: '3680.00' })
  readonly amountCny!: string

  @ApiProperty({ type: 'string', description: '公司承担金额（CNY），来自入账分录快照。', example: '3680.00' })
  readonly companyAmountCny!: string

  @ApiProperty({ type: 'string', description: '个人承担金额（CNY），等于费用合计减公司承担。', example: '0.00' })
  readonly userAmountCny!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '该分类的有效笔数或张数。', example: 1 })
  readonly count!: number
}

/** 报表核心指标；开发票票面金额为 TWD 整数，不混入 CNY 合计。 */
export class DailyOperationsReportKpisDto {
  @ApiProperty({ type: 'string', description: '四类费用合计（CNY），两位小数。', example: '3680.00' })
  readonly totalAmountCny!: string

  @ApiProperty({ type: 'string', description: '四类费用公司承担合计（CNY），两位小数。', example: '3680.00' })
  readonly companyAmountCny!: string

  @ApiProperty({ type: 'string', description: '四类费用个人承担合计（CNY），两位小数。', example: '0.00' })
  readonly userAmountCny!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '四类费用有效记录总数。', example: 1 })
  readonly totalCount!: number

  @ApiProperty({ type: 'string', description: '开发票票面含税总额（TWD 整数元字符串），不参与 CNY 合计。', example: '105000' })
  readonly invoiceFaceAmountTwd!: string

  @ApiProperty({ type: 'string', description: '开发票票面税额（TWD 整数元字符串），不参与 CNY 合计。', example: '5250' })
  readonly invoiceTaxAmountTwd!: string

  @ApiProperty({
    type: () => [DailyOperationsReportCategorySummaryDto],
    description: '分类汇总；仅包含当前账号可见分类，顺序固定为开发票、广告费、静态节点、各种杂费。',
  })
  readonly categories!: DailyOperationsReportCategorySummaryDto[]
}

/** 时间桶趋势点：四类费用堆叠金额与总费用、公司/个人承担。 */
export class DailyOperationsReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '桶起始日（含）。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '桶结束日（含）；首尾桶按查询范围裁剪。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: '桶内四类费用合计（CNY），两位小数。', example: '3680.00' })
  readonly totalAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内公司承担合计（CNY），两位小数。', example: '3680.00' })
  readonly companyAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内个人承担合计（CNY），两位小数。', example: '0.00' })
  readonly userAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内开发票费用（CNY），两位小数。', example: '3680.00' })
  readonly invoiceAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内广告费（CNY），两位小数。', example: '0.00' })
  readonly advertisingAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内静态节点续费费用（CNY），两位小数。', example: '0.00' })
  readonly proxyNodeAmountCny!: string

  @ApiProperty({ type: 'string', description: '桶内各种杂费（CNY），两位小数。', example: '0.00' })
  readonly miscAmountCny!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内开发票结算张数。', example: 1 })
  readonly invoiceCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内广告充值已付款笔数。', example: 0 })
  readonly advertisingCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内静态节点续费完成笔数。', example: 0 })
  readonly proxyNodeCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内杂费已入账笔数。', example: 0 })
  readonly miscCount!: number
}

/** 杂费类别分布项；12 个类别按契约顺序返回。 */
export class DailyOperationsReportMiscCategoryItemDto {
  @ApiProperty({
    enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
    description: '杂费类别。可选值：AD_ACCOUNT_OPENING=广告开户；ACCOUNT_PAGE_BM_LINE=个号/主页/BM/LINE；UNBAN_CERTIFICATION=解封解限认证；REPAIR=维修费；RENT_PROPERTY=房租物业；UTILITY_AIRCON_HEAT=水电空调暖气；OFFICE_DRINKING_WATER=办公室饮用水；PUBLIC_VPN=公共VPN；TAIWAN_ACCOUNT_TRANSFER=台湾账户转账；MACHINE_VIEWING_SHARED=展机看机均摊；DMS_DEVELOPMENT_MAINTENANCE=千树DMS开发维护；OTHER=其他。',
    example: 'AD_ACCOUNT_OPENING',
  })
  readonly category!: (typeof OPERATING_MISC_EXPENSE_CATEGORY_VALUES)[number]

  @ApiProperty({ type: 'string', description: '该类别费用合计（CNY），两位小数。', example: '3680.00' })
  readonly amountCny!: string

  @ApiProperty({ type: 'string', description: '该类别公司承担金额（CNY），两位小数。', example: '3680.00' })
  readonly companyAmountCny!: string

  @ApiProperty({ type: 'string', description: '该类别个人承担金额（CNY），两位小数。', example: '0.00' })
  readonly userAmountCny!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '该类别有效笔数。', example: 1 })
  readonly count!: number
}

/** 日常运营报表概览响应。 */
export class DailyOperationsReportOverviewDto {
  @ApiProperty({ type: () => DailyOperationsReportMetaDto })
  readonly meta!: DailyOperationsReportMetaDto

  @ApiProperty({ type: () => DailyOperationsReportKpisDto })
  readonly kpis!: DailyOperationsReportKpisDto

  @ApiProperty({ type: () => [DailyOperationsReportTrendPointDto], description: '时间桶费用趋势。' })
  readonly trend!: DailyOperationsReportTrendPointDto[]

  @ApiProperty({
    type: () => [DailyOperationsReportMiscCategoryItemDto],
    description: '杂费类别分布；当前账号不可见杂费时返回空数组。',
  })
  readonly miscCategoryDistribution!: DailyOperationsReportMiscCategoryItemDto[]
}

/** 运营筛选可选项。 */
export class DailyOperationsReportIssuerOptionDto {
  @ApiProperty({
    type: 'string',
    format: 'uuid',
    description: '用户唯一标识（UUID）。',
    example: '00000000-0000-4000-8000-000000000001',
  })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({
    enum: ['ACTIVE', 'DISABLED'],
    description: '账号状态。可选值：ACTIVE=生效；DISABLED=已停用。',
    example: 'ACTIVE',
  })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

/** 运营筛选下拉响应；本人范围固定返回不可选择。 */
export class DailyOperationsReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean', description: '是否可选择运营人员。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [DailyOperationsReportIssuerOptionDto], description: '运营人员可选项。' })
  readonly items!: DailyOperationsReportIssuerOptionDto[]
}
