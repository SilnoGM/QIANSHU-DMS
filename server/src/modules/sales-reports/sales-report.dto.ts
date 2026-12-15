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

  @ApiPropertyOptional({ enum: SALES_REPORT_GRANULARITY_VALUES, default: 'day', description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。' })
  @IsOptional()
  @IsIn(SALES_REPORT_GRANULARITY_VALUES)
  granularity?: SalesReportGranularity

  @ApiPropertyOptional({
    type: 'string',
    format: 'uuid',
    description: '仅全量数据范围角色可指定某个运营人员；运营角色只能查看本人，传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string
}

export class SalesReportMetaDto {
  @ApiProperty({ enum: [SALES_REPORT_CURRENCY_CODE] })
  readonly currencyCode!: typeof SALES_REPORT_CURRENCY_CODE

  @ApiProperty({ type: [String], description: '计入销售额的订单状态口径。' })
  readonly orderStatuses!: string[]

  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateTo!: string

  @ApiProperty({ enum: SALES_REPORT_GRANULARITY_VALUES })
  readonly granularity!: SalesReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：运营本人；ALL：全量数据范围。' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。' })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前生效的出单人过滤；全部视角为 null。' })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当前视图对应的出单人姓名；全部视角为 null。' })
  readonly selectedIssuerName!: string | null

  @ApiProperty({ type: 'boolean', description: '固定为 true：口径包含补发配件单。' })
  readonly includesReplacementParts!: boolean

  @ApiProperty({ enum: [SALES_REPORT_TIME_ZONE] })
  readonly timeZone!: typeof SALES_REPORT_TIME_ZONE
}

export class SalesReportKpisDto {
  @ApiProperty({ type: 'string', description: 'TWD 销售额（约定总价合计），两位小数。' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '客单价；无订单时为 null。' })
  readonly averageOrderValue!: string | null

  @ApiProperty({ type: 'string', description: '所选订单范围内未作废收款合计，两位小数；不按收款日筛选。' })
  readonly receivedAmount!: string

  @ApiProperty({ type: 'string', description: '所选订单当前待收：销售额 - 未作废收款合计，不扣除在途收款申请。' })
  readonly outstandingAmount!: string
}

export class SalesReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '桶起始日（含）。' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '桶结束日（含）；首尾桶按查询范围裁剪。' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: '桶内销售额，两位小数。' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class SalesReportIssuerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ type: 'string' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class SalesReportProductRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '目录产品 ID；自定义行或未关联产品时为 null。' })
  readonly productId!: string | null

  @ApiProperty({ type: 'string' })
  readonly productName!: string

  @ApiProperty({ type: 'string', description: '产品行小计合计，不含订单约定总价调整。' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class SalesReportRegionRankingItemDto {
  @ApiProperty({ type: 'string' })
  readonly regionName!: string

  @ApiProperty({ type: 'string' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class SalesReportRegionRankingsDto {
  @ApiProperty({ type: () => [SalesReportRegionRankingItemDto] })
  readonly country!: SalesReportRegionRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportRegionRankingItemDto] })
  readonly province!: SalesReportRegionRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportRegionRankingItemDto] })
  readonly city!: SalesReportRegionRankingItemDto[]
}

export class SalesReportFulfillmentStatusItemDto {
  @ApiProperty({ enum: SalesOrderFulfillmentStatus })
  readonly status!: SalesOrderFulfillmentStatus

  @ApiProperty({ type: 'string' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class SalesReportCollectionTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: 'origin=REVIEWED 的收款金额。' })
  readonly reviewedAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=LEGACY 的历史收款金额。' })
  readonly legacyAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=COD_SETTLEMENT 的海运代收回填金额。' })
  readonly codSettlementAmount!: string

  @ApiProperty({ type: 'string', description: 'origin=SEA_EXPRESS_COD_SETTLEMENT 的海快代收回填金额。' })
  readonly seaExpressCodSettlementAmount!: string

  @ApiProperty({ type: 'string', description: '桶内全部来源收款合计。' })
  readonly totalAmount!: string
}

export class SalesReportOverviewDto {
  @ApiProperty({ type: () => SalesReportMetaDto })
  readonly meta!: SalesReportMetaDto

  @ApiProperty({ type: () => SalesReportKpisDto })
  readonly kpis!: SalesReportKpisDto

  @ApiProperty({ type: () => [SalesReportTrendPointDto] })
  readonly trend!: SalesReportTrendPointDto[]

  @ApiProperty({ type: () => [SalesReportIssuerRankingItemDto] })
  readonly issuerRanking!: SalesReportIssuerRankingItemDto[]

  @ApiProperty({ type: () => [SalesReportProductRankingItemDto] })
  readonly productRanking!: SalesReportProductRankingItemDto[]

  @ApiProperty({ type: () => SalesReportRegionRankingsDto })
  readonly regionRankings!: SalesReportRegionRankingsDto

  @ApiProperty({ type: () => [SalesReportFulfillmentStatusItemDto] })
  readonly fulfillmentStatusDistribution!: SalesReportFulfillmentStatusItemDto[]

  @ApiProperty({ type: () => [SalesReportCollectionTrendPointDto] })
  readonly collectionTrend!: SalesReportCollectionTrendPointDto[]
}

export class SalesReportIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'] })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class SalesReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean' })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [SalesReportIssuerOptionDto] })
  readonly items!: SalesReportIssuerOptionDto[]
}
