import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsIn, IsOptional, Matches } from 'class-validator'

import { SalesOrderFulfillmentStatus } from '../../generated/prisma/enums'
import {
  SALES_REPORT_CURRENCY_CODE,
  SALES_REPORT_GRANULARITY_VALUES,
  SALES_REPORT_TIME_ZONE,
  type SalesReportGranularity,
} from './sales-report.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

export class SalesReportOverviewQueryDto {
  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-01', description: '开始日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-31', description: '结束日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateTo!: string

  @ApiPropertyOptional({ enum: SALES_REPORT_GRANULARITY_VALUES, default: 'day', description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。', example: 'day' })
  @IsOptional()
  @IsIn(SALES_REPORT_GRANULARITY_VALUES)
  granularity?: SalesReportGranularity

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '仅全量数据范围角色可指定某个运营人员；运营角色只能查看本人，传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string
}

export class SalesReportMetaDto {
  @ApiProperty({ enum: [SALES_REPORT_CURRENCY_CODE], description: '币种编码。可选值：TWD=新台币。', example: 'TWD' })
  readonly currencyCode!: typeof SALES_REPORT_CURRENCY_CODE

  @ApiProperty({ type: [String], description: '计入销售额的订单状态口径。', example: ["示例文本"] })
  readonly orderStatuses!: string[]

  @ApiProperty({ type: 'string', format: 'date', description: '开始日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', description: '结束日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateTo!: string

  @ApiProperty({ enum: SALES_REPORT_GRANULARITY_VALUES, description: '粒度。可选值：day=日；week=week；month=月份；quarter=quarter；year=年份。', example: 'day' })
  readonly granularity!: SalesReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：运营本人；ALL：全量数据范围。', example: 'ALL' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前生效的出单人过滤；全部视角为 null。', example: '00000000-0000-4000-8000-000000000001' })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当前视图对应的出单人姓名；全部视角为 null。', example: '示例名称' })
  readonly selectedIssuerName!: string | null

  @ApiProperty({ type: 'boolean', description: '固定为 true：口径包含补发配件单。', example: true })
  readonly includesReplacementParts!: boolean

  @ApiProperty({ enum: [SALES_REPORT_TIME_ZONE], description: '时间时区。可选值：Asia/Shanghai=上海时区。', example: 'Asia/Shanghai' })
  readonly timeZone!: typeof SALES_REPORT_TIME_ZONE
}

export class SalesReportKpisDto {
  @ApiProperty({ type: 'string', description: 'TWD 销售额（约定总价合计），两位小数。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '客单价；无订单时为 null。', example: '示例文本' })
  readonly averageOrderValue!: string | null

  @ApiProperty({ type: 'string', description: '所选订单范围内未作废收款合计，两位小数；不按收款日筛选。', example: '3680.00' })
  readonly receivedAmount!: string

  @ApiProperty({ type: 'string', description: '所选订单当前待收：销售额 - 未作废收款合计，不扣除在途收款申请。', example: '3680.00' })
  readonly outstandingAmount!: string
}

export class SalesReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '桶起始日（含）。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '桶结束日（含）；首尾桶按查询范围裁剪。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: '桶内销售额，两位小数。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class SalesReportIssuerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'string', description: '销售金额。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class SalesReportProductRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '目录产品 ID；自定义行或未关联产品时为 null。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productId!: string | null

  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' })
  readonly productName!: string

  @ApiProperty({ type: 'string', description: '产品行小计合计，不含订单约定总价调整。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '单量：包含该产品的有效订单数，同一订单多行只计一次。', example: 1 })
  readonly orderCount!: number
}

export class SalesReportRegionRankingItemDto {
  @ApiProperty({ type: 'string', description: '地区名称。', example: '示例地区' })
  readonly regionName!: string

  @ApiProperty({ type: 'string', description: '销售金额。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class SalesReportFulfillmentStatusItemDto {
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '当前状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly status!: SalesOrderFulfillmentStatus

  @ApiProperty({ type: 'string', description: '销售金额。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class SalesReportCollectionTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: 'origin=REVIEWED 的收款金额。', example: '3680.00' })
  readonly reviewedAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=LEGACY 的历史收款金额。', example: '3680.00' })
  readonly legacyAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=COD_SETTLEMENT 的海运代收回填金额。', example: '3680.00' })
  readonly codSettlementAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=SEA_EXPRESS_COD_SETTLEMENT 的海快代收回填金额。', example: '3680.00' })
  readonly seaExpressCodSettlementAmount!: string

  @ApiProperty({ type: 'string', description: '桶内全部来源收款合计。', example: '3680.00' })
  readonly totalAmount!: string
}

export class SalesReportOverviewDto {
  @ApiProperty({ type: () => SalesReportMetaDto })
  readonly meta!: SalesReportMetaDto

  @ApiProperty({ type: () => SalesReportKpisDto })
  readonly kpis!: SalesReportKpisDto

  @ApiProperty({ type: () => [SalesReportTrendPointDto], description: '趋势。' })
  readonly trend!: SalesReportTrendPointDto[]

  @ApiProperty({ type: () => [SalesReportIssuerRankingItemDto], description: '按销售额与按单量各自 Top 10 的并集；前端按所选口径排序截取 Top 10。' })
  readonly issuerRanking!: SalesReportIssuerRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportProductRankingItemDto], description: '按销售额与按单量各自 Top 10 的并集；前端按所选口径排序截取 Top 10。' })
  readonly productRanking!: SalesReportProductRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportRegionRankingItemDto], description: '按第三级城市地址快照聚合；按销售额与按单量各自 Top 10 的并集，前端按所选口径排序截取 Top 10。' })
  readonly cityRanking!: SalesReportRegionRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportFulfillmentStatusItemDto], description: '履约状态分布。' })
  readonly fulfillmentStatusDistribution!: SalesReportFulfillmentStatusItemDto[]

  @ApiProperty({ type: () => [SalesReportCollectionTrendPointDto], description: '归集趋势。' })
  readonly collectionTrend!: SalesReportCollectionTrendPointDto[]
}

export class SalesReportIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class SalesReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean', description: '是否可选择出单人。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [SalesReportIssuerOptionDto], description: '当前页数据列表。' })
  readonly items!: SalesReportIssuerOptionDto[]
}
