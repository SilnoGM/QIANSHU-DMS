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
    example: 'day',
    enum: SHIPMENT_REPORT_GRANULARITY_VALUES,
    default: 'day',
    description: '时间桶粒度；日期序列由服务端按 Asia/Shanghai 聚合。',
  })
  @IsOptional()
  @IsIn(SHIPMENT_REPORT_GRANULARITY_VALUES)
  granularity?: ShipmentReportGranularity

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
    description: '运营人员过滤；仅全量数据范围角色可指定，本人范围传入其他 ID 会被拒绝。',
  })
  @IsOptional()
  @Matches(UUID_PATTERN)
  issuerUserId?: string
}

export class ShipmentReportMetaDto {
  @ApiProperty({ type: 'string', format: 'date', description: '开始日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateFrom!: string

  @ApiProperty({ type: 'string', format: 'date', description: '结束日期（含），YYYY-MM-DD。', example: '2026-12-01' })
  readonly dateTo!: string

  @ApiProperty({ enum: SHIPMENT_REPORT_GRANULARITY_VALUES, description: '粒度。可选值：day=日；week=week；month=月份；quarter=quarter；year=年份。', example: 'day' })
  readonly granularity!: ShipmentReportGranularity

  @ApiProperty({ enum: ['ALL', 'SELF'], description: 'SELF：运营本人；ALL：全量数据范围。', example: 'ALL' })
  readonly viewScope!: 'ALL' | 'SELF'

  @ApiProperty({ type: 'boolean', description: '当前角色是否可切换到指定运营人员视角。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前生效的运营标签；全量未指定时或本人视角为账号本身。', example: '00000000-0000-4000-8000-000000000001' })
  readonly selectedIssuerUserId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当前视图对应的运营姓名。', example: '示例名称' })
  readonly selectedIssuerName!: string | null

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含备货采购；本人范围固定为 false。', example: true })
  readonly includesStockPurchase!: boolean

  @ApiProperty({ type: 'boolean', description: '当前数据范围是否包含无销售归属（寄仓池/公司持有）货件；本人范围固定为 false。', example: true })
  readonly includesNonSalesOwned!: boolean

  @ApiProperty({ type: [String], description: '计入统计的有效货件状态。', example: ["示例文本"] })
  readonly effectiveStatuses!: string[]

  @ApiProperty({ type: [String], description: '当前货件阶段分布的固定顺序。', example: ["示例文本"] })
  readonly stageOrder!: ShipmentReportStage[]

  @ApiProperty({ type: [String], description: '运输渠道分布的固定顺序。', example: ["示例文本"] })
  readonly channelOrder!: ShipmentReportChannel[]

  @ApiProperty({ enum: [SHIPMENT_REPORT_TIME_ZONE], description: '时间时区。可选值：Asia/Shanghai=上海时区。', example: 'Asia/Shanghai' })
  readonly timeZone!: typeof SHIPMENT_REPORT_TIME_ZONE
}

export class ShipmentReportKpisDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货的有效货件数。', example: 1 })
  readonly shippedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货有效货件的商品数量合计。', example: 1 })
  readonly shippedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已到仓数量。', example: 1 })
  readonly receivedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已到仓货件的商品数量合计。', example: 1 })
  readonly receivedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已装柜或已发海快数量。', example: 1 })
  readonly departedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已装柜或已发海快货件的商品数量合计。', example: 1 })
  readonly departedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已离仓货件中已装柜数量。', example: 1 })
  readonly containerLoadedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已离仓货件中已发海快数量。', example: 1 })
  readonly seaExpressShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货货件中已签收数量。', example: 1 })
  readonly deliveredShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '本期发货且已签收货件的商品数量合计。', example: 1 })
  readonly deliveredQuantity!: number

  @ApiProperty({ type: 'string', nullable: true, description: '本期发货且已签收货件的发货到签收平均天数；无样本时为 null。', example: '示例文本' })
  readonly averageDeliveryDays!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '平均签收时长的有效样本数。', example: 1 })
  readonly deliverySampleCount!: number
}

export class ShipmentReportTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '已发运数量。', example: 1 })
  readonly shippedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已发运数量。', example: 1 })
  readonly shippedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已收数量。', example: 1 })
  readonly receivedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已收数量。', example: 1 })
  readonly receivedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '柜次已装柜数量。', example: 1 })
  readonly containerLoadedCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '柜次已装柜数量。', example: 1 })
  readonly containerLoadedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '海运快运数量。', example: 1 })
  readonly seaExpressCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '海运快运数量。', example: 1 })
  readonly seaExpressQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已签收数量。', example: 1 })
  readonly deliveredCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已签收数量。', example: 1 })
  readonly deliveredQuantity!: number
}

export class ShipmentReportStageDistributionItemDto {
  @ApiProperty({ enum: SHIPMENT_REPORT_STAGE_ORDER, description: '阶段。可选值：SHIPPED=已发运；WAREHOUSE_RECEIVED=仓库已收；CONTAINER_LOADED=柜次已装柜；SEA_EXPRESS_DISPATCHED=海运快运已发出；DELIVERED=已签收；STORED=STORED。', example: 'SHIPPED' })
  readonly stage!: ShipmentReportStage

  @ApiProperty({ type: 'integer', minimum: 0, description: '货件数量。', example: 1 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly quantity!: number
}

export class ShipmentReportWarehouseRankingItemDto {
  @ApiProperty({ type: 'string', description: 'VALUE:<warehouseValue> 或 MISSING（未记录）。', example: '示例文本' })
  readonly warehouseKey!: string

  @ApiProperty({ type: 'string', nullable: true, description: 'mainland.warehouse 稳定 value；未记录时为 null。', example: '示例文本' })
  readonly warehouseValue!: string | null

  @ApiProperty({ type: 'string', description: '字典展示名；未知历史值回退原值，空值显示「未记录」。', example: '示例仓库' })
  readonly warehouseLabel!: string

  @ApiProperty({ type: 'boolean', description: '是否命中当前字典值。', example: true })
  readonly known!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '货件数量。', example: 1 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly quantity!: number
}

export class ShipmentReportChannelDistributionItemDto {
  @ApiProperty({ enum: SHIPMENT_REPORT_CHANNEL_ORDER, description: '渠道。可选值：CONTAINER=柜次；SEA_EXPRESS_SLH=海运快运顺联航；SEA_EXPRESS_YOUJI=海运快运。', example: 'CONTAINER' })
  readonly channel!: ShipmentReportChannel

  @ApiProperty({ type: 'integer', minimum: 0, description: '货件数量。', example: 1 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly quantity!: number
}

export class ShipmentReportIssuerRankingItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '货件数量。', example: 1 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly quantity!: number
}

export class ShipmentReportContainerVolumeTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '桶内至少含一条纳入明细的柜次数。', example: 1 })
  readonly containerBatchCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '包装件数合计（package_count）。', example: 1 })
  readonly packageCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '毛重合计 kg；任一纳入明细缺值时为 null。', example: '示例文本' })
  readonly grossWeightKg!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '材积合计（材）；任一纳入明细缺值时为 null。', example: '示例文本' })
  readonly volumeCai!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '计费材积合计；任一纳入明细缺值时为 null。', example: '示例文本' })
  readonly chargeableVolumeCai!: string | null
}

export class ShipmentReportContainerVolumeSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '区间内至少含一条纳入明细的货柜数量（柜次去重）。', example: 1 })
  readonly containerBatchCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '总包装件数（package_count 合计）。', example: 1 })
  readonly packageCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '总毛重 kg；任一纳入明细缺值时为 null。前端按吨展示。', example: '示例文本' })
  readonly grossWeightKg!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜材积（volume_cai 合计）；任一纳入明细缺值时为 null。', example: '示例文本' })
  readonly volumeCai!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '计费材积（chargeable_volume_cai 合计）；任一纳入明细缺值时为 null。', example: '示例文本' })
  readonly chargeableVolumeCai!: string | null
}

export class ShipmentReportStorageOverviewItemDto {
  @ApiProperty({ enum: ShipmentStorageLocationScope, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' })
  readonly locationScope!: ShipmentStorageLocationScope

  @ApiProperty({ type: 'string', description: '仓库值。', example: '示例文本' })
  readonly warehouseValue!: string

  @ApiProperty({ type: 'string', description: '仓库标签。', example: '示例仓库' })
  readonly warehouseLabel!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '货件数量。', example: 1 })
  readonly shipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly quantity!: number
}

export class ShipmentReportStorageOverviewDto {
  @ApiProperty({ type: 'string', format: 'date-time', description: '当前快照生成时刻；该块不受时间范围影响。', example: '2026-12-01T08:00:00.000Z' })
  readonly asOf!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '合计货件数量。', example: 1 })
  readonly totalShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 })
  readonly totalQuantity!: number

  @ApiProperty({ type: () => [ShipmentReportStorageOverviewItemDto], description: '当前页数据列表。' })
  readonly items!: ShipmentReportStorageOverviewItemDto[]
}

export class ShipmentReportStorageTrendPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '已放行货件数量。', example: 1 })
  readonly releasedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已放行数量。', example: 1 })
  readonly releasedQuantity!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已认领货件数量。', example: 1 })
  readonly claimedShipmentCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已认领数量。', example: 1 })
  readonly claimedQuantity!: number
}

export class ShipmentReportTimelinessPointDto {
  @ApiProperty({ type: 'string', format: 'date', description: '存储桶开始。', example: '2026-12-01' })
  readonly bucketStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '存储桶结束。', example: '2026-12-01' })
  readonly bucketEnd!: string

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓平均天数；无样本为 null。', example: '示例文本' })
  readonly shipToReceiveAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓 P50 天数；无样本为 null。', example: '示例文本' })
  readonly shipToReceiveP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '发货到到仓 P90 天数；无样本为 null。', example: '示例文本' })
  readonly shipToReceiveP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '发运至收货示例数量。', example: 1 })
  readonly shipToReceiveSampleCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快平均天数；无样本为 null。', example: '示例文本' })
  readonly receiveToDepartAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快 P50 天数；无样本为 null。', example: '示例文本' })
  readonly receiveToDepartP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '到仓到装柜/海快 P90 天数；无样本为 null。', example: '示例文本' })
  readonly receiveToDepartP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '收货至发出示例数量。', example: 1 })
  readonly receiveToDepartSampleCount!: number

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收平均天数；无样本为 null。', example: '示例文本' })
  readonly departToDeliverAvgDays!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收 P50 天数；无样本为 null。', example: '示例文本' })
  readonly departToDeliverP50Days!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '装柜/海快到签收 P90 天数；无样本为 null。', example: '示例文本' })
  readonly departToDeliverP90Days!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '发出至交付示例数量。', example: 1 })
  readonly departToDeliverSampleCount!: number
}

export class ShipmentReportOverviewDto {
  @ApiProperty({ type: () => ShipmentReportMetaDto })
  readonly meta!: ShipmentReportMetaDto

  @ApiProperty({ type: () => ShipmentReportKpisDto })
  readonly kpis!: ShipmentReportKpisDto

  @ApiProperty({ type: () => [ShipmentReportTrendPointDto], description: '趋势。' })
  readonly trend!: ShipmentReportTrendPointDto[]

  @ApiProperty({ type: () => [ShipmentReportStageDistributionItemDto], description: '阶段分布。' })
  readonly stageDistribution!: ShipmentReportStageDistributionItemDto[]

  @ApiProperty({
    type: () => [ShipmentReportWarehouseRankingItemDto],
    description: '按货件数与按件数各自 Top 10 的并集；前端按所选口径排序截取 Top 10。',
  })
  readonly warehouseRanking!: ShipmentReportWarehouseRankingItemDto[]

  @ApiProperty({ type: () => [ShipmentReportChannelDistributionItemDto], description: '渠道分布。' })
  readonly channelDistribution!: ShipmentReportChannelDistributionItemDto[]

  @ApiProperty({
    type: () => [ShipmentReportIssuerRankingItemDto],
    description: '按货件数与按件数各自 Top 10 的并集；前端按所选口径排序截取 Top 10。',
  })
  readonly issuerRanking!: ShipmentReportIssuerRankingItemDto[]

  @ApiProperty({ type: () => [ShipmentReportContainerVolumeTrendPointDto], description: '柜次体积趋势。' })
  readonly containerVolumeTrend!: ShipmentReportContainerVolumeTrendPointDto[]

  @ApiProperty({
    type: () => ShipmentReportContainerVolumeSummaryDto,
    description: '区间内海运装柜量合计（按纳入明细汇总，缺值指标返回 null）。',
  })
  readonly containerVolumeSummary!: ShipmentReportContainerVolumeSummaryDto

  @ApiProperty({ type: () => ShipmentReportStorageOverviewDto })
  readonly storageOverview!: ShipmentReportStorageOverviewDto

  @ApiProperty({ type: () => [ShipmentReportStorageTrendPointDto], description: '寄仓趋势。' })
  readonly storageTrend!: ShipmentReportStorageTrendPointDto[]

  @ApiProperty({ type: () => [ShipmentReportTimelinessPointDto], description: '时效趋势。' })
  readonly timelinessTrend!: ShipmentReportTimelinessPointDto[]
}

export class ShipmentReportIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ enum: ['ACTIVE', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  readonly status!: 'ACTIVE' | 'DISABLED'
}

export class ShipmentReportIssuerOptionsDto {
  @ApiProperty({ type: 'boolean', description: '是否可选择出单人。', example: true })
  readonly canSelectIssuer!: boolean

  @ApiProperty({ type: () => [ShipmentReportIssuerOptionDto], description: '当前页数据列表。' })
  readonly items!: ShipmentReportIssuerOptionDto[]
}
