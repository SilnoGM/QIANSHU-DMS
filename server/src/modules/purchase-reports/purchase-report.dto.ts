import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsEnum, IsIn, IsOptional, Matches } from 'class-validator'

import { PurchaseOrderType } from '../../generated/prisma/enums'
import {
  PURCHASE_REPORT_CURRENCY_CODE,
  PURCHASE_REPORT_FULFILLMENT_STATUSES,
  PURCHASE_REPORT_GRANULARITY_VALUES,
  PURCHASE_REPORT_TIME_ZONE,
  type PurchaseReportFulfillmentStatus,
  type PurchaseReportGranularity,
} from './purchase-report.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

export class PurchaseReportOverviewQueryDto {
  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-01', description: '开始日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-31', description: '结束日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateTo!: string

  @ApiPropertyOptional({
    enum: PURCHASE_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(PURCHASE_REPORT_GRANULARITY_VALUES)
  granularity?: PurchaseReportGranularity

  @ApiPropertyOptional({
    enum: PurchaseOrderType,
    description: '采购类型筛选：销售关联采购或备货采购。',
  })
  @IsOptional()
  @IsEnum(PurchaseOrderType)
  purchaseType?: PurchaseOrderType

  @ApiPropertyOptional({
    type: 'string',
    format: 'uuid',
    description: '采购经办人过滤；仅全量数据范围角色可指定，本人范围传入会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  buyerUserId?: string
}

export class PurchaseReportMetaDto {
  @ApiProperty({ enum: [PURCHASE_REPORT_CURRENCY_CODE] })
  readonly currencyCode!: typeof PURCHASE_REPORT_CURRENCY_CODE

  @ApiProperty({ type: [String], description: '计入采购统计的有效采购单状态。' })
  readonly purchaseStatuses!: string[]

  @ApiProperty({ type: [String], description: '当前履约阶段分布展示的状态顺序。' })
  readonly fulfillmentStatuses!: string[]

  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateTo!: string

  @ApiProperty({ enum: PURCHASE_REPORT_GRANULARITY_VALUES })
  readonly granularity!: PurchaseReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：本人销售关联采购；ALL：全量数据范围。' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可筛选采购经办人。' })
  readonly canSelectBuyer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  readonly selectedBuyerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  readonly selectedBuyerName!: string | null

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含备货采购；本人范围固定为 false。' })
  readonly includesStockPurchase!: boolean

  @ApiProperty({ enum: [PURCHASE_REPORT_TIME_ZONE] })
  readonly timeZone!: typeof PURCHASE_REPORT_TIME_ZONE
}

export class PurchaseReportKpisDto {
  @ApiProperty({ type: 'string', description: 'CNY 采购总价合计，两位小数。' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '平均单额；无采购单时为 null。' })
  readonly averageOrderAmount!: string | null

  @ApiProperty({ type: 'string', description: '所选采购单未作废付款合计，两位小数；不按付款日筛选。' })
  readonly paidAmount!: string

  @ApiProperty({ type: 'string', description: '采购金额 - 未作废付款合计，两位小数。' })
  readonly outstandingAmount!: string
}

export class PurchaseReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: '桶内采购总价合计，CNY 两位小数。' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class PurchaseReportSupplierRankingItemDto {
  @ApiProperty({ type: 'string', description: 'DICTIONARY:<value> 或 CUSTOM:<name>，来源不同不合并。' })
  readonly supplierKey!: string

  @ApiProperty({ enum: ['DICTIONARY', 'CUSTOM'] })
  readonly supplierSource!: 'DICTIONARY' | 'CUSTOM'

  @ApiProperty({ type: 'string' })
  readonly supplierName!: string

  @ApiProperty({ type: 'string' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class PurchaseReportSupplierDurationItemDto {
  @ApiProperty({ type: 'string', description: '供应商字典 raw value。' })
  readonly supplierValue!: string

  @ApiProperty({ type: 'string' })
  readonly supplierName!: string

  @ApiProperty({ type: 'string', description: '平均天数（Asia/Shanghai 自然日差），保留两位小数。' })
  readonly averageDays!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '参与平均的有效采购单数。' })
  readonly sampleCount!: number
}

export class PurchaseReportProductRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '目录产品 ID；自定义行或未关联产品时为 null。' })
  readonly productId!: string | null

  @ApiProperty({ type: 'string' })
  readonly productName!: string

  @ApiProperty({ type: 'string', description: '采购行小计合计，CNY 两位小数。' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '采购数量合计。' })
  readonly quantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '包含该产品的有效采购单数，同一采购单多行只计一次。' })
  readonly orderCount!: number
}

export class PurchaseReportBuyerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ type: 'string' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class PurchaseReportFulfillmentStatusItemDto {
  @ApiProperty({ enum: PURCHASE_REPORT_FULFILLMENT_STATUSES })
  readonly status!: PurchaseReportFulfillmentStatus

  @ApiProperty({ type: 'string' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly orderCount!: number
}

export class PurchaseReportPaymentTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: 'paymentType=DEPOSIT 的付款金额。' })
  readonly depositAmount!: string

  @ApiProperty({ type: 'string', description: 'paymentType=BALANCE 的付款金额。' })
  readonly balanceAmount!: string

  @ApiProperty({ type: 'string', description: 'paymentType=OTHER 的付款金额。' })
  readonly otherAmount!: string

  @ApiProperty({ type: 'string', description: '桶内全部类型付款合计。' })
  readonly totalAmount!: string
}

export class PurchaseReportOverviewDto {
  @ApiProperty({ type: () => PurchaseReportMetaDto })
  readonly meta!: PurchaseReportMetaDto

  @ApiProperty({ type: () => PurchaseReportKpisDto })
  readonly kpis!: PurchaseReportKpisDto

  @ApiProperty({ type: () => [PurchaseReportTrendPointDto] })
  readonly trend!: PurchaseReportTrendPointDto[]

  @ApiProperty({ type: () => [PurchaseReportSupplierRankingItemDto], description: '按采购额与按单量各自 Top 10 的并集；前端按所选口径排序截取 Top 10。' })
  readonly supplierRanking!: PurchaseReportSupplierRankingItemDto[]

  @ApiProperty({ type: () => [PurchaseReportSupplierDurationItemDto], description: '供应商平均交货时间：按采购日期到全部有效货件已发货的自然日差，仅统计供应商字典供应商。' })
  readonly supplierDeliveryMetrics!: PurchaseReportSupplierDurationItemDto[]

  @ApiProperty({ type: () => [PurchaseReportSupplierDurationItemDto], description: '采购单平均完成时间：按采购日期到最近一次已完成的自然日差，仅统计当前已完成且属于供应商字典的采购单。' })
  readonly supplierCompletionMetrics!: PurchaseReportSupplierDurationItemDto[]

  @ApiProperty({ type: () => [PurchaseReportSupplierDurationItemDto], description: '物流平均运输时长：全部有效货件已发货到全部已入仓的自然日差，仅统计供应商字典供应商。' })
  readonly supplierTransitMetrics!: PurchaseReportSupplierDurationItemDto[]

  @ApiProperty({ type: () => [PurchaseReportProductRankingItemDto], description: '按采购额与按采购量各自 Top 10 的并集；前端按所选口径排序截取 Top 10。' })
  readonly productRanking!: PurchaseReportProductRankingItemDto[]

  @ApiProperty({ type: () => [PurchaseReportBuyerRankingItemDto], description: '按采购额与按单量各自 Top 10 的并集；前端按所选口径排序截取 Top 10。' })
  readonly buyerRanking!: PurchaseReportBuyerRankingItemDto[]

  @ApiProperty({ type: () => [PurchaseReportFulfillmentStatusItemDto] })
  readonly fulfillmentStatusDistribution!: PurchaseReportFulfillmentStatusItemDto[]

  @ApiProperty({ type: () => [PurchaseReportPaymentTrendPointDto] })
  readonly paymentTrend!: PurchaseReportPaymentTrendPointDto[]
}

export class PurchaseReportBuyerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'] })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class PurchaseReportBuyerOptionsDto {
  @ApiProperty({ type: 'boolean' })
  readonly canSelectBuyer!: boolean

  @ApiProperty({ type: () => [PurchaseReportBuyerOptionDto] })
  readonly items!: PurchaseReportBuyerOptionDto[]
}
