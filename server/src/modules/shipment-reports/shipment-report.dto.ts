import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsEnum, IsIn, IsOptional, Matches } from 'class-validator'

import { PurchaseOrderType, ShipmentStorageLocationScope } from '../../generated/prisma/enums'
import {
  SHIPMENT_REPORT_CHANNEL_ORDER,
  SHIPMENT_REPORT_GRANULARITY_VALUES,
  SHIPMENT_REPORT_STAGE_ORDER,
  SHIPMENT_REPORT_TIME_ZONE,
  type ShipmentReportChannel,
  type ShipmentReportGranularity,
  type ShipmentReportStage,
} from './shipment-report.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u

export class ShipmentReportOverviewQueryDto {
  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-01', description: '开始日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', example: '2026-12-31', description: '结束日期（含），YYYY-MM-DD。' })
  @Matches(DATE_PATTERN)
  dateTo!: string

  @ApiPropertyOptional({
    enum: SHIPMENT_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(SHIPMENT_REPORT_GRANULARITY_VALUES)
  granularity?: ShipmentReportGranularity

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
    description: '运营人员过滤；仅全量数据范围角色可指定，本人范围传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string
}

export class ShipmentReportMetaDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly dateTo!: string

  @ApiProperty({ enum: SHIPMENT_REPORT_GRANULARITY_VALUES })
  readonly granularity!: ShipmentReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：运营本人；ALL：全量数据范围。' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。' })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前生效的运营标签；全量未指定时或本人视角为账号本身。' })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当前视图对应的运营姓名。' })
  readonly selectedIssuerName!: string | null

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含备货采购；本人范围固定为 false。' })
  readonly includesStockPurchase!: boolean

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含无销售归属（寄仓池/公司持有）货件；本人范围固定为 false。' })
  readonly includesNonSalesOwned!: boolean

  @ApiProperty({ type: [String], description: '计入统计的有效货件状态。' })
  readonly effectiveStatuses!: string[]

  @ApiProperty({ type: [String], description: '当前货件阶段分布的固定顺序。' })
  readonly stageOrder!: ShipmentReportStage[]

  @ApiProperty({ type: [String], description: '运输渠道分布的固定顺序。' })
  readonly channelOrder!: ShipmentReportChannel[]

  @ApiProperty({ enum: [SHIPMENT_REPORT_TIME_ZONE] })
  readonly timeZone!: typeof SHIPMENT_REPORT_TIME_ZONE
}

export class ShipmentReportKpisDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货的有效货件数。' })
  readonly shippedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货有效货件的商品数量合计。' })
  readonly shippedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已到仓数量。' })
  readonly receivedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已到仓货件的商品数量合计。' })
  readonly receivedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已装柜或已发海快数量。' })
  readonly departedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已装柜或已发海快货件的商品数量合计。' })
  readonly departedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已离仓货件中已装柜数量。' })
  readonly containerLoadedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已离仓货件中已发海快数量。' })
  readonly seaExpressShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已签收数量。' })
  readonly deliveredShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已签收货件的商品数量合计。' })
  readonly deliveredQuantity!: number

  @ApiProperty({ type: 'string', nullable: true, description: '本期发货且已签收货件的发货到签收平均天数；无样本时为 null。' })
  readonly averageDeliveryDays!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '平均签收时长的有效样本数。' })
  readonly deliverySampleCount!: number
}

export class ShipmentReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shippedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shippedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly receivedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly receivedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly containerLoadedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly containerLoadedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly seaExpressCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly seaExpressQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly deliveredCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly deliveredQuantity!: number
}

export class ShipmentReportStageDistributionItemDto {
  @ApiProperty({ enum: SHIPMENT_REPORT_STAGE_ORDER })
  readonly stage!: ShipmentReportStage

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class ShipmentReportWarehouseRankingItemDto {
  @ApiProperty({ type: 'string', description: 'VALUE:<warehouseValue> 或 MISSING（未记录）。' })
  readonly warehouseKey!: string

  @ApiProperty({ type: 'string', nullable: true, description: 'mainland.warehouse 稳定 value；未记录时为 null。' })
  readonly warehouseValue!: string | null

  @ApiProperty({ type: 'string', description: '字典展示名；未知历史值回退原值，空值显示「未记录」。' })
  readonly warehouseLabel!: string

  @ApiProperty({ type: 'boolean', description: '是否命中当前字典值。' })
  readonly known!: boolean

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class ShipmentReportChannelDistributionItemDto {
  @ApiProperty({ enum: SHIPMENT_REPORT_CHANNEL_ORDER })
  readonly channel!: ShipmentReportChannel

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class ShipmentReportIssuerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class ShipmentReportContainerVolumeTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内至少含一条纳入明细的柜次数。' })
  readonly containerBatchCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '包装件数合计（package_count）。' })
  readonly packageCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '毛重合计 kg；任一纳入明细缺值时为 null。' })
  readonly grossWeightKg!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '材积合计（材）；任一纳入明细缺值时为 null。' })
  readonly volumeCai!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '计费材积合计；任一纳入明细缺值时为 null。' })
  readonly chargeableVolumeCai!: string | null
}

export class ShipmentReportContainerVolumeSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '区间内至少含一条纳入明细的货柜数量（柜次去重）。' })
  readonly containerBatchCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '总包装件数（package_count 合计）。' })
  readonly packageCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '总毛重 kg；任一纳入明细缺值时为 null。前端按吨展示。' })
  readonly grossWeightKg!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜材积（volume_cai 合计）；任一纳入明细缺值时为 null。' })
  readonly volumeCai!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '计费材积（chargeable_volume_cai 合计）；任一纳入明细缺值时为 null。' })
  readonly chargeableVolumeCai!: string | null
}

export class ShipmentReportStorageOverviewItemDto {
  @ApiProperty({ enum: ShipmentStorageLocationScope })
  readonly locationScope!: ShipmentStorageLocationScope

  @ApiProperty({ type: 'string' })
  readonly warehouseValue!: string

  @ApiProperty({ type: 'string' })
  readonly warehouseLabel!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly quantity!: number
}

export class ShipmentReportStorageOverviewDto {
  @ApiProperty({ type: 'string', format: 'date-time', description: '当前快照生成时刻；该块不受时间范围影响。' })
  readonly asOf!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly totalShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly totalQuantity!: number

  @ApiProperty({ type: () => [ShipmentReportStorageOverviewItemDto] })
  readonly items!: ShipmentReportStorageOverviewItemDto[]
}

export class ShipmentReportStorageTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly releasedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly releasedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly claimedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly claimedQuantity!: number
}

export class ShipmentReportTimelinessPointDto {
  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓平均天数；无样本为 null。' })
  readonly shipToReceiveAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓 P50 天数；无样本为 null。' })
  readonly shipToReceiveP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓 P90 天数；无样本为 null。' })
  readonly shipToReceiveP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly shipToReceiveSampleCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快平均天数；无样本为 null。' })
  readonly receiveToDepartAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快 P50 天数；无样本为 null。' })
  readonly receiveToDepartP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快 P90 天数；无样本为 null。' })
  readonly receiveToDepartP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly receiveToDepartSampleCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收平均天数；无样本为 null。' })
  readonly departToDeliverAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收 P50 天数；无样本为 null。' })
  readonly departToDeliverP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收 P90 天数；无样本为 null。' })
  readonly departToDeliverP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0 })
  readonly departToDeliverSampleCount!: number
}

export class ShipmentReportOverviewDto {
  @ApiProperty({ type: () => ShipmentReportMetaDto })
  readonly meta!: ShipmentReportMetaDto

  @ApiProperty({ type: () => ShipmentReportKpisDto })
  readonly kpis!: ShipmentReportKpisDto

  @ApiProperty({ type: () => [ShipmentReportTrendPointDto] })
  readonly trend!: ShipmentReportTrendPointDto[]

  @ApiProperty({ type: () => [ShipmentReportStageDistributionItemDto] })
  readonly stageDistribution!: ShipmentReportStageDistributionItemDto[]

  @ApiProperty({
    type: () => [ShipmentReportWarehouseRankingItemDto],
    description: '按货件数与按件数各自 Top 10 的并集；前端按所选口径排序截取 Top 10。',
  })
  readonly warehouseRanking!: ShipmentReportWarehouseRankingItemDto[]

  @ApiProperty({ type: () => [ShipmentReportChannelDistributionItemDto] })
  readonly channelDistribution!: ShipmentReportChannelDistributionItemDto[]

  @ApiProperty({
    type: () => [ShipmentReportIssuerRankingItemDto],
    description: '按货件数与按件数各自 Top 10 的并集；前端按所选口径排序截取 Top 10。',
  })
  readonly issuerRanking!: ShipmentReportIssuerRankingItemDto[]

  @ApiProperty({ type: () => [ShipmentReportContainerVolumeTrendPointDto] })
  readonly containerVolumeTrend!: ShipmentReportContainerVolumeTrendPointDto[]

  @ApiProperty({
    type: () => ShipmentReportContainerVolumeSummaryDto,
    description: '区间内海运装柜量合计（按纳入明细汇总，缺值指标返回 null）。',
  })
  readonly containerVolumeSummary!: ShipmentReportContainerVolumeSummaryDto

  @ApiProperty({ type: () => ShipmentReportStorageOverviewDto })
  readonly storageOverview!: ShipmentReportStorageOverviewDto

  @ApiProperty({ type: () => [ShipmentReportStorageTrendPointDto] })
  readonly storageTrend!: ShipmentReportStorageTrendPointDto[]

  @ApiProperty({ type: () => [ShipmentReportTimelinessPointDto] })
  readonly timelinessTrend!: ShipmentReportTimelinessPointDto[]
}

export class ShipmentReportIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  readonly userId!: string

  @ApiProperty({ type: 'string' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'] })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class ShipmentReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean' })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [ShipmentReportIssuerOptionDto] })
  readonly items!: ShipmentReportIssuerOptionDto[]
}
