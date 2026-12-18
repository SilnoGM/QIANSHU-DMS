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
    example: 'day',
    enum: PURCHASE_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(PURCHASE_REPORT_GRANULARITY_VALUES)
  granularity?: PurchaseReportGranularity

  @ApiPropertyOptional({
    example: 'SALES_LINKED',
    enum: PurchaseOrderType,
    description: '采购类型筛选：销售关联采购或备货采购。',
  })
  @IsOptional()
  @IsEnum(PurchaseOrderType)
  purchaseType?: PurchaseOrderType

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '采购经办人过滤；仅全量数据范围角色可指定，本人范围传入会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  buyerUserId?: string
}

export class PurchaseReportMetaDto {
  @ApiProperty({ enum: [PURCHASE_REPORT_CURRENCY_CODE], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' })
  readonly currencyCode!: typeof PURCHASE_REPORT_CURRENCY_CODE

  @ApiProperty({ type: [String], description: '计入采购统计的有效采购单状态。', example: ["示例文本"] })
  readonly purchaseStatuses!: string[]

  @ApiProperty({ type: [String], description: '当前履约阶段分布展示的状态顺序。', example: ["示例文本"] })
  readonly fulfillmentStatuses!: string[]

  @ApiProperty({ type: 'string', format: 'date', description: '开始日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', description: '结束日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateTo!: string

  @ApiProperty({ enum: PURCHASE_REPORT_GRANULARITY_VALUES, description: '粒度。可选值：day=日；week=week；month=月份；quarter=quarter；year=年份。', example: 'day' })
  readonly granularity!: PurchaseReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：本人销售关联采购；ALL：全量数据范围。', example: 'ALL' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可筛选采购经办人。', example: true })
  readonly canSelectBuyer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '已选采购经办人用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  readonly selectedBuyerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '已选采购经办人名称。', example: '示例名称' })
  readonly selectedBuyerName!: string | null

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含备货采购；本人范围固定为 false。', example: true })
  readonly includesStockPurchase!: boolean

  @ApiProperty({ enum: [PURCHASE_REPORT_TIME_ZONE], description: '时间时区。可选值：Asia/Shanghai=上海时区。', example: 'Asia/Shanghai' })
  readonly timeZone!: typeof PURCHASE_REPORT_TIME_ZONE
}

export class PurchaseReportKpisDto {
  @ApiProperty({ type: 'string', description: 'CNY 采购总价合计，两位小数。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '平均单额；无采购单时为 null。', example: '3680.00' })
  readonly averageOrderAmount!: string | null

  @ApiProperty({ type: 'string', description: '所选采购单未作废付款合计，两位小数；不按付款日筛选。', example: '3680.00' })
  readonly paidAmount!: string

  @ApiProperty({ type: 'string', description: '采购金额 - 未作废付款合计，两位小数。', example: '3680.00' })
  readonly outstandingAmount!: string
}

export class PurchaseReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: '桶内采购总价合计，CNY 两位小数。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class PurchaseReportSupplierRankingItemDto {
  @ApiProperty({ type: 'string', description: 'DICTIONARY:<value> 或 CUSTOM:<name>，来源不同不合并。', example: '示例文本' })
  readonly supplierKey!: string

  @ApiProperty({ enum: ['DICTIONARY', 'CUSTOM'], description: '供应商来源。可选值：DICTIONARY=字典；CUSTOM=自定义。', example: 'DICTIONARY' })
  readonly supplierSource!: 'DICTIONARY' | 'CUSTOM'

  @ApiProperty({ type: 'string', description: '供应商名称。', example: '示例供应商' })
  readonly supplierName!: string

  @ApiProperty({ type: 'string', description: '采购金额。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class PurchaseReportSupplierDurationItemDto {
  @ApiProperty({ type: 'string', description: '供应商字典 raw value。', example: '示例文本' })
  readonly supplierValue!: string

  @ApiProperty({ type: 'string', description: '供应商名称。', example: '示例供应商' })
  readonly supplierName!: string

  @ApiProperty({ type: 'string', description: '平均天数（Asia/Shanghai 自然日差），保留两位小数。', example: '示例文本' })
  readonly averageDays!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '参与平均的有效采购单数。', example: 1 })
  readonly sampleCount!: number
}

export class PurchaseReportProductRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '目录产品 ID；自定义行或未关联产品时为 null。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productId!: string | null

  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' })
  readonly productName!: string

  @ApiProperty({ type: 'string', description: '采购行小计合计，CNY 两位小数。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '采购数量合计。', example: 1 })
  readonly quantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '包含该产品的有效采购单数，同一采购单多行只计一次。', example: 1 })
  readonly orderCount!: number
}

export class PurchaseReportBuyerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'string', description: '采购金额。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class PurchaseReportFulfillmentStatusItemDto {
  @ApiProperty({ enum: PURCHASE_REPORT_FULFILLMENT_STATUSES, description: '当前状态。可选值：PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'PREPARING' })
  readonly status!: PurchaseReportFulfillmentStatus

  @ApiProperty({ type: 'string', description: '采购金额。', example: '3680.00' })
  readonly purchaseAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number
}

export class PurchaseReportPaymentTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', description: 'paymentType=DEPOSIT 的付款金额。', example: '3680.00' })
  readonly depositAmount!: string

  @ApiProperty({ type: 'string', description: 'paymentType=BALANCE 的付款金额。', example: '3680.00' })
  readonly balanceAmount!: string

  @ApiProperty({ type: 'string', description: 'paymentType=OTHER 的付款金额。', example: '3680.00' })
  readonly otherAmount!: string

  @ApiProperty({ type: 'string', description: '桶内全部类型付款合计。', example: '3680.00' })
  readonly totalAmount!: string
}

export class PurchaseReportOverviewDto {
  @ApiProperty({ type: () => PurchaseReportMetaDto })
  readonly meta!: PurchaseReportMetaDto

  @ApiProperty({ type: () => PurchaseReportKpisDto })
  readonly kpis!: PurchaseReportKpisDto

  @ApiProperty({ type: () => [PurchaseReportTrendPointDto], description: '趋势。' })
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

  @ApiProperty({ type: () => [PurchaseReportFulfillmentStatusItemDto], description: '履约状态分布。' })
  readonly fulfillmentStatusDistribution!: PurchaseReportFulfillmentStatusItemDto[]

  @ApiProperty({ type: () => [PurchaseReportPaymentTrendPointDto], description: '付款趋势。' })
  readonly paymentTrend!: PurchaseReportPaymentTrendPointDto[]
}

export class PurchaseReportBuyerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class PurchaseReportBuyerOptionsDto {
  @ApiProperty({ type: 'boolean', description: '是否可选择采购经办人。', example: true })
  readonly canSelectBuyer!: boolean

  @ApiProperty({ type: () => [PurchaseReportBuyerOptionDto], description: '当前页数据列表。' })
  readonly items!: PurchaseReportBuyerOptionDto[]
}
