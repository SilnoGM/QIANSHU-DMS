import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import { IsBoolean, IsIn, IsInt, IsOptional, IsString, Matches, Max, Min } from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import {
  ORDER_PROFIT_ACCOUNTING_STATES,
  ORDER_PROFIT_MARGIN_BUCKETS,
  ORDER_PROFIT_REPORT_CURRENCY_CODE,
  ORDER_PROFIT_REPORT_GRANULARITY_VALUES,
  ORDER_PROFIT_REPORT_TIME_ZONE,
  ORDER_PROFIT_RATE_NOTES,
  ORDER_PROFIT_SORT_FIELDS,
  ORDER_PROFIT_SUPPLIER_NONE,
  ORDER_PROFIT_SORT_ORDERS,
  type OrderProfitAccountingState,
  type OrderProfitMarginBucket,
  type OrderProfitRateNote,
  type OrderProfitReportGranularity,
  type OrderProfitSortField,
  type OrderProfitSortOrder,
} from './order-profit-report.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

function optionalInteger(value: unknown): unknown {
  return typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value
}

function optionalBoolean(value: unknown): unknown {
  if (value === 'true') return true
  if (value === 'false') return false
  return value
}

/** 概览接口查询参数：下单日期区间、粒度与可选运营。 */
export class OrderProfitReportOverviewQueryDto {
  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-01', description: '开始日期（含），按销售订单下单日期过滤，YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-31', description: '结束日期（含），按销售订单下单日期过滤，YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateTo!: string

  @ApiPropertyOptional({
    example: 'day',
    enum: ORDER_PROFIT_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(ORDER_PROFIT_REPORT_GRANULARITY_VALUES)
  granularity?: OrderProfitReportGranularity

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '运营人员过滤；仅全量数据范围角色可指定，本人范围传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string

  @ApiPropertyOptional({
    type: 'string',
    maxLength: 64,
    example: 'FENGQIWANGONGCHANG',
    description: `供应商筛选：传供应商字典值（service_provider.supplier）时，按销售行产品归属统计包含该供应商产品的订单；传 ${ORDER_PROFIT_SUPPLIER_NONE} 时只统计不含任何供应商产品的订单。`,
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() || undefined : value)
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  supplierValue?: string
}

/** 列表接口查询参数：在概览筛选上追加分页、排序与筛选条件。 */
export class OrderProfitReportOrderListQueryDto extends OrderProfitReportOverviewQueryDto {
  @ApiPropertyOptional({ type: 'integer', minimum: 1, default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  page?: number

  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 100, default: 20, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number

  @ApiPropertyOptional({
    enum: ORDER_PROFIT_SORT_FIELDS,
    default: 'orderDate',
    description: '排序字段：ORDER_DATE 为下单日期；COMPLETED_AT 为完成时间；REVENUE_CNY 为收入；GROSS_PROFIT_CNY 为毛利；GROSS_MARGIN_PERCENT 为毛利率。',
    example: 'orderDate',
  })
  @IsOptional()
  @IsIn(ORDER_PROFIT_SORT_FIELDS)
  sortBy?: OrderProfitSortField

  @ApiPropertyOptional({
    enum: ORDER_PROFIT_SORT_ORDERS,
    default: 'desc',
    description: '排序方向：asc 升序；desc 降序。空值始终排在最后。',
    example: 'desc',
  })
  @IsOptional()
  @IsIn(ORDER_PROFIT_SORT_ORDERS)
  sortOrder?: OrderProfitSortOrder

  @ApiPropertyOptional({
    enum: ORDER_PROFIT_ACCOUNTING_STATES,
    description: '核算状态筛选：COMPLETE=可核算；COST_INCOMPLETE=缺采购成本；RATE_MISSING=缺结算汇率。',
    example: 'COMPLETE',
  })
  @IsOptional()
  @IsIn(ORDER_PROFIT_ACCOUNTING_STATES)
  accountingState?: OrderProfitAccountingState

  @ApiPropertyOptional({
    enum: ['ALL', 'ISSUES', 'LOSS'],
    default: 'ALL',
    description: '列表快捷筛选：ALL=全部；ISSUES=仅异常（缺成本、缺汇率或包装费待付款）；LOSS=仅亏损的可核算订单。',
    example: 'ALL',
  })
  @IsOptional()
  @IsIn(['ALL', 'ISSUES', 'LOSS'])
  flag?: 'ALL' | 'ISSUES' | 'LOSS'

  @ApiPropertyOptional({
    type: 'boolean',
    description: '只看存在包装费待付款的订单；与 accountingState、flag 同时传入时按 AND 收窄。',
    example: false,
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalBoolean(value))
  @IsBoolean()
  packagingPending?: boolean

  @ApiPropertyOptional({
    type: 'string',
    maxLength: 128,
    description: '关键词：按销售单号或客户名包含匹配，客户名支持简繁体互搜；仅过滤列表，不影响概览指标与图表。',
    example: 'SO/20261201-0001',
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() || undefined : value)
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string
}

/** 报表元信息：时间口径、数据范围与排除说明。 */
export class OrderProfitReportMetaDto {
  @ApiProperty({ enum: [ORDER_PROFIT_REPORT_CURRENCY_CODE], description: '金额展示币种。可选值：CNY=人民币。', example: 'CNY' })
  readonly currencyCode!: typeof ORDER_PROFIT_REPORT_CURRENCY_CODE

  @ApiProperty({ enum: ['ORDER_DATE'], description: '统计时间口径。可选值：ORDER_DATE=按下单日期归期。', example: 'ORDER_DATE' })
  readonly timeBasis!: 'ORDER_DATE'

  @ApiProperty({ type: [String], description: '纳入统计的销售订单状态。', example: ['COMPLETED'] })
  readonly orderStatuses!: string[]

  @ApiProperty({ type: 'string', format: 'date', description: '开始日期（含）。', example: '2026-12-01' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', description: '结束日期（含）。', example: '2026-12-31' })
  readonly dateTo!: string

  @ApiProperty({ enum: ORDER_PROFIT_REPORT_GRANULARITY_VALUES, description: '时间桶粒度。可选值：day=日；week=周；month=月；quarter=季；year=年。', example: 'day' })
  readonly granularity!: OrderProfitReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: '数据范围。可选值：ALL=全量；SELF=运营本人。', example: 'ALL' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前生效的运营过滤；全部视角为 null。', example: '00000000-0000-4000-8000-000000000001' })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当前视图对应的运营姓名；全部视角为 null。', example: '示例名称' })
  readonly selectedIssuerName!: string | null

  @ApiProperty({ type: 'boolean', description: '固定为 false：补发配件单不纳入利润核算。', example: false })
  readonly includesReplacementParts!: false

  @ApiProperty({ type: 'integer', minimum: 0, description: '区间内被排除的已完成补发配件单数量。', example: 0 })
  readonly excludedReplacementOrderCount!: number

  @ApiProperty({ enum: ORDER_PROFIT_MARGIN_BUCKETS, isArray: true, description: '毛利率区间分布固定顺序。', example: ['NEGATIVE', '0_10'] })
  readonly marginBuckets!: readonly OrderProfitMarginBucket[]

  @ApiProperty({ enum: [ORDER_PROFIT_REPORT_TIME_ZONE], description: '时间时区。可选值：Asia/Shanghai=上海时区。', example: 'Asia/Shanghai' })
  readonly timeZone!: typeof ORDER_PROFIT_REPORT_TIME_ZONE
}

/** 六项成本金额结构。 */
export class OrderProfitReportCostBreakdownDto {
  @ApiProperty({ type: 'string', description: '货件采购成本（CNY），按货件当前归属与实际采购单价归集。', example: '3600.00' })
  readonly purchaseCostCny!: string

  @ApiProperty({ type: 'string', description: '包装费（CNY），含待付款申请，排除已取消。', example: '0.00' })
  readonly packagingCostCny!: string

  @ApiProperty({ type: 'string', description: '海运应付（CNY），有效结算行合计。', example: '1847.85' })
  readonly freightPayableCny!: string

  @ApiProperty({ type: 'string', description: '台币杂费折算（CNY）。', example: '0.00' })
  readonly ntdSurchargeCny!: string

  @ApiProperty({ type: 'string', description: '金流费（CNY），整单只计一次。', example: '76.73' })
  readonly paymentFeeCny!: string

  @ApiPropertyOptional({ type: 'string', description: '开发票成本（CNY），关联且已结算入账发票的入账成本合计。', example: '0.00' })
  readonly invoiceCostCny?: string
}

/** 顶部概览指标与数据质量统计。 */
export class OrderProfitReportKpisDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '纳入利润汇总的可核算订单数（accountingState=COMPLETE）。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '区间内全部已完成且非补发配件订单数。', example: 2 })
  readonly totalCompletedOrderCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '未纳入汇总的订单数（缺采购成本 + 缺结算汇率）。', example: 1 })
  readonly excludedOrderCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '缺少归属货件或采购行分配、采购成本不完整的订单数。', example: 1 })
  readonly costIncompleteOrderCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '非 TWD 或没有有效结算汇率、不可折算的订单数。', example: 0 })
  readonly rateMissingOrderCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '可核算订单中毛利为负的订单数。', example: 0 })
  readonly lossOrderCount!: number

  @ApiProperty({ type: 'string', description: '可核算订单收入合计（CNY）。', example: '10961.54' })
  readonly revenueCny!: string

  @ApiProperty({ type: 'string', description: '可核算订单六项成本合计（CNY）。', example: '5524.58' })
  readonly costCny!: string

  @ApiProperty({ type: () => OrderProfitReportCostBreakdownDto })
  readonly costBreakdown!: OrderProfitReportCostBreakdownDto

  @ApiProperty({ type: 'string', description: '可核算订单毛利合计（CNY）。', example: '5436.96' })
  readonly grossProfitCny!: string

  @ApiProperty({ type: 'string', nullable: true, description: '综合毛利率＝毛利合计 ÷ 收入合计，按合计加权；收入为 0 时为 null。', example: '49.60' })
  readonly grossMarginPercent!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '单均收入（CNY）；无可核算订单时为 null。', example: '10961.54' })
  readonly averageRevenueCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '单均毛利（CNY）；无可核算订单时为 null。', example: '5436.96' })
  readonly averageOrderProfitCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '成本率＝成本合计 ÷ 收入合计；收入为 0 时为 null。', example: '50.40' })
  readonly costRatePercent!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '存在包装费待付款的已完成订单数（含未纳入汇总的订单）。', example: 0 })
  readonly packagingPendingOrderCount!: number

  @ApiProperty({ type: 'string', description: '包装费待付款金额合计（CNY）。', example: '0.00' })
  readonly packagingPendingAmountCny!: string
}

/** 利润趋势时间桶。 */
export class OrderProfitReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '可核算订单数。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', description: '收入合计（CNY）。', example: '10961.54' })
  readonly revenueCny!: string

  @ApiProperty({ type: 'string', description: '成本合计（CNY）。', example: '5524.58' })
  readonly costCny!: string

  @ApiProperty({ type: () => OrderProfitReportCostBreakdownDto })
  readonly costBreakdown!: OrderProfitReportCostBreakdownDto

  @ApiProperty({ type: 'string', description: '毛利合计（CNY）。', example: '5436.96' })
  readonly grossProfitCny!: string

  @ApiProperty({ type: 'string', nullable: true, description: '毛利率；该桶收入为 0 时为 null。', example: '49.60' })
  readonly grossMarginPercent!: string | null
}

/** 成本结构单项。 */
export class OrderProfitReportCostStructureItemDto {
  @ApiProperty({ enum: ['PURCHASE', 'PACKAGING', 'FREIGHT', 'NTD_SURCHARGE', 'PAYMENT_FEE', 'INVOICE_COST'], description: '成本项。可选值：PURCHASE=采购成本；PACKAGING=包装费；FREIGHT=海运应付；NTD_SURCHARGE=台币杂费；PAYMENT_FEE=金流费；INVOICE_COST=开发票成本。', example: 'PURCHASE' })
  readonly key!: 'PURCHASE' | 'PACKAGING' | 'FREIGHT' | 'NTD_SURCHARGE' | 'PAYMENT_FEE' | 'INVOICE_COST'

  @ApiProperty({ type: 'string', description: '成本项金额（CNY）。', example: '3600.00' })
  readonly amountCny!: string

  @ApiProperty({ type: 'string', nullable: true, description: '占成本合计比例；成本合计为 0 时为 null。', example: '65.16' })
  readonly costSharePercent!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '占收入合计比例；收入为 0 时为 null。', example: '32.84' })
  readonly revenueSharePercent!: string | null
}

/** 毛利率区间分布项。 */
export class OrderProfitReportMarginDistributionItemDto {
  @ApiProperty({ enum: ORDER_PROFIT_MARGIN_BUCKETS, description: '毛利率区间。可选值：NEGATIVE=亏损；0_10=0%–10%；10_20=10%–20%；20_30=20%–30%；30_40=30%–40%；40_PLUS=40% 及以上。', example: 'NEGATIVE' })
  readonly bucket!: OrderProfitMarginBucket

  @ApiProperty({ type: 'integer', minimum: 0, description: '该区间可核算订单数。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', description: '该区间订单收入合计（CNY）。', example: '10961.54' })
  readonly revenueCny!: string

  @ApiProperty({ type: 'string', description: '该区间订单毛利合计（CNY）。', example: '5436.96' })
  readonly grossProfitCny!: string
}

/** 订单出单人引用。 */
export class OrderProfitReportIssuerDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  readonly avatarUrl!: string | null
}

/** 出单人利润排行项。 */
export class OrderProfitReportIssuerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '可核算订单数。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', description: '收入合计（CNY）。', example: '10961.54' })
  readonly revenueCny!: string

  @ApiProperty({ type: 'string', description: '成本合计（CNY）。', example: '5524.58' })
  readonly costCny!: string

  @ApiProperty({ type: 'string', description: '毛利合计（CNY）。', example: '5436.96' })
  readonly grossProfitCny!: string

  @ApiProperty({ type: 'string', nullable: true, description: '毛利率；收入为 0 时为 null。', example: '49.60' })
  readonly grossMarginPercent!: string | null
}

/** 单张已完成销售单的利润明细行。 */
export class OrderProfitReportOrderRowDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly salesOrderId!: string

  @ApiProperty({ type: 'string', description: '销售订单编号。', example: 'SO/20261201-0001' })
  readonly orderNo!: string

  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' })
  readonly orderDate!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最近一次进入已完成状态的时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly completedAt!: string | null

  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' })
  readonly customerName!: string

  @ApiProperty({ type: () => OrderProfitReportIssuerDto })
  readonly issuer!: OrderProfitReportIssuerDto

  @ApiProperty({ enum: ['TWD', 'MYR'], description: '订单币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' })
  readonly currencyCode!: string

  @ApiProperty({ type: 'string', description: '订单币种约定总额。', example: '57000.00' })
  readonly agreedTotalAmount!: string

  @ApiProperty({ type: 'string', nullable: true, description: '折算汇率（1 CNY 对应外币单位数）；不可折算时为 null。', example: '5.2000' })
  readonly rate!: string | null

  @ApiProperty({ enum: ['SYSTEM', 'EMBEDDED', 'MANUAL'], nullable: true, description: '汇率来源；混合或不可折算时为 null。可选值：SYSTEM=系统；EMBEDDED=内嵌；MANUAL=手动。', example: 'SYSTEM' })
  readonly rateSource!: string | null

  @ApiProperty({ enum: ORDER_PROFIT_RATE_NOTES, nullable: true, description: '汇率说明或不可折算原因。可选值：COD_WEIGHTED=代收加权；LATEST_SETTLEMENT=最近结算；MIXED_RATE_SOURCE=多来源；NO_SETTLEMENT_RATE=无结算汇率；NON_TWD_ORDER=非 TWD 订单。', example: 'COD_WEIGHTED' })
  readonly rateNote!: OrderProfitRateNote | null

  @ApiProperty({ enum: ORDER_PROFIT_ACCOUNTING_STATES, description: '核算状态。可选值：COMPLETE=可核算；COST_INCOMPLETE=缺采购成本；RATE_MISSING=缺结算汇率。', example: 'COMPLETE' })
  readonly accountingState!: OrderProfitAccountingState

  @ApiProperty({ type: 'string', nullable: true, description: '收入（CNY）＝约定总额 ÷ 结算汇率；不可折算时为 null。', example: '10961.54' })
  readonly revenueCny!: string | null

  @ApiProperty({ type: 'string', description: '货件采购成本（CNY）。', example: '3600.00' })
  readonly purchaseCostCny!: string

  @ApiProperty({ type: 'string', description: '包装费（CNY）。', example: '0.00' })
  readonly packagingCostCny!: string

  @ApiProperty({ type: 'string', description: '海运应付（CNY）。', example: '1847.85' })
  readonly freightPayableCny!: string

  @ApiProperty({ type: 'string', nullable: true, description: '台币杂费折算（CNY）；不可折算时为 null。', example: '0.00' })
  readonly ntdSurchargeCny!: string | null

  @ApiProperty({ type: 'string', description: '金流费（CNY），整单只计一次。', example: '76.73' })
  readonly paymentFeeCny!: string

  @ApiPropertyOptional({ type: 'string', description: '开发票成本（CNY），关联且已结算入账发票的入账成本合计。', example: '0.00' })
  readonly invoiceCostCny?: string

  @ApiProperty({ type: 'string', nullable: true, description: '六项成本合计（CNY）；不可折算时为 null。', example: '5524.58' })
  readonly costTotalCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '毛利（CNY）；不可折算时为 null。', example: '5436.96' })
  readonly grossProfitCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '毛利率；收入为 0 或不可折算时为 null。', example: '49.60' })
  readonly grossMarginPercent!: string | null

  @ApiProperty({ type: 'boolean', description: '是否存在缺少采购行分配的货件，或订单没有归属货件。', example: false })
  readonly purchaseCostIncomplete!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '缺少采购行分配的归属货件数。', example: 0 })
  readonly missingPurchaseCostShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '当前归属本单的有效货件数。', example: 1 })
  readonly ownedShipmentCount!: number

  @ApiProperty({ type: 'string', description: '包装费待付款金额（CNY）；仍计入包装成本，仅作提示。', example: '0.00' })
  readonly packagingPendingAmountCny!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '有效结算行数量。', example: 1 })
  readonly settlementCount!: number
}

/** 订单利润报表概览响应。 */
export class OrderProfitReportOverviewDto {
  @ApiProperty({ type: () => OrderProfitReportMetaDto })
  readonly meta!: OrderProfitReportMetaDto

  @ApiProperty({ type: () => OrderProfitReportKpisDto })
  readonly kpis!: OrderProfitReportKpisDto

  @ApiProperty({ type: () => [OrderProfitReportTrendPointDto], description: '按下单日期分桶的利润趋势；空桶补零。' })
  readonly trend!: OrderProfitReportTrendPointDto[]

  @ApiProperty({ type: () => [OrderProfitReportCostStructureItemDto], description: '六项成本结构，固定顺序。' })
  readonly costStructure!: OrderProfitReportCostStructureItemDto[]

  @ApiProperty({ type: () => [OrderProfitReportMarginDistributionItemDto], description: '毛利率区间分布，固定六个区间。' })
  readonly marginDistribution!: OrderProfitReportMarginDistributionItemDto[]

  @ApiProperty({ type: () => [OrderProfitReportIssuerRankingItemDto], description: '出单人利润排行；返回完整分组，由前端按所选指标排序截取 Top 10。' })
  readonly issuerRanking!: OrderProfitReportIssuerRankingItemDto[]
}

/** 订单利润列表分页响应。 */
export class OrderProfitReportOrderPageDto {
  @ApiProperty({ type: () => [OrderProfitReportOrderRowDto], description: '当前页订单利润行。' })
  readonly items!: OrderProfitReportOrderRowDto[]

  @ApiProperty({ type: 'integer', minimum: 0, description: '筛选后的总订单数。', example: 1 })
  readonly total!: number

  @ApiProperty({ type: 'integer', minimum: 1, description: '当前页码。', example: 1 })
  readonly page!: number

  @ApiProperty({ type: 'integer', minimum: 1, description: '每页条数。', example: 20 })
  readonly pageSize!: number
}

/** 运营筛选下拉项。 */
export class OrderProfitReportIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

/** 运营筛选下拉响应。 */
export class OrderProfitReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean', description: '是否可选择出单人。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [OrderProfitReportIssuerOptionDto], description: '运营人员可选项列表。' })
  readonly items!: OrderProfitReportIssuerOptionDto[]
}
