import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import { IsBoolean, IsEnum, IsIn, IsInt, IsOptional, IsString, Matches, Max, Min, ValidateIf } from 'class-validator'

import { PurchaseOrderLineType, PurchaseOrderPartStatus, PurchaseOrderProductMode, PurchaseOrderStatus, PurchaseOrderType, ShipmentStorageLocationScope, ShipmentStorageStatus } from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import { isNormalizableDictionaryItemValue, normalizeDictionaryItemValue } from '../../dictionaries/dictionary.normalizer'
import { PurchaseOrderActorDto, PurchaseOrderListImageDto, PurchaseOrderSourceSalesOrderDto, PurchaseOrderSupplierDto } from '../dto/purchase-order-response.dto'

export const PURCHASE_SHIPMENT_VIEWS = ['ALL', 'PENDING_REVIEW', 'AWAITING_SHIPMENT', 'SHIPPED', 'WAREHOUSE_RECEIVED', 'CONTAINER_LOADED', 'SEA_EXPRESS_DISPATCHED', 'DELIVERED', 'CANCELLED'] as const
export type PurchaseShipmentView = typeof PURCHASE_SHIPMENT_VIEWS[number]
export const PURCHASE_SHIPMENT_SORTS = ['CREATED_DESC', 'SHIPPED_DESC', 'WAREHOUSE_RECEIVED_DESC'] as const
export type PurchaseShipmentSort = typeof PURCHASE_SHIPMENT_SORTS[number]
const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu

export class PurchaseShipmentFilterDto {
  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '货件编号、物流单号、采购单号、基础唛头、货件唛头、销售单号、客户、产品名称或自定义供应商名称', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期从。', example: '2026-12-01' })
  @IsOptional() @Matches(/^\d{4}-\d{2}-\d{2}$/u)
  orderDateFrom?: string

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期至。', example: '2026-12-01' })
  @IsOptional() @Matches(/^\d{4}-\d{2}-\d{2}$/u)
  orderDateTo?: string

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '供应商值。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 64)
  supplierValue?: string

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: 'mainland.warehouse 的稳定 value；按字典规则规范化，允许历史停用或未知值；不能与 destinationWarehouseMissing=true 同时使用', example: '示例文本' })
  @Transform(({ value }: { value: unknown }) => isNormalizableDictionaryItemValue(value) ? normalizeDictionaryItemValue(value) : value)
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsString() @IsUnicodeCodePointLength(1, 64) @Matches(/^[A-Z0-9][A-Z0-9._-]*$/u)
  destinationWarehouseValue?: string

  @ApiProperty({ type: 'boolean', required: false, description: '仅 true 筛选目的地仓库未记录（null）的历史货件；false 或省略均不添加缺失条件；true 与 destinationWarehouseValue 互斥', example: true })
  @Transform(({ value }: { value: unknown }) => value === 'true' ? true : value === 'false' ? false : value)
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsBoolean()
  destinationWarehouseMissing?: boolean

  @ApiProperty({ type: 'boolean', required: false, description: '仅 true 时排除已释放进寄仓池的货件；到仓货件页使用，货件管理默认不传', example: true })
  @Transform(({ value }: { value: unknown }) => value === 'true' ? true : value === 'false' ? false : value)
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsBoolean()
  excludeStoragePool?: boolean

  @ApiProperty({ enum: ['DICTIONARY', 'CUSTOM_TEXT'], required: false, description: '供应商来源。可选值：DICTIONARY=字典；CUSTOM_TEXT=自定义文本。', example: 'DICTIONARY' })
  @IsOptional() @IsIn(['DICTIONARY', 'CUSTOM_TEXT'])
  supplierSource?: 'DICTIONARY' | 'CUSTOM_TEXT'

  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '创建人用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @Matches(UUID_PATTERN)
  createdByUserId?: string

  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '按货件当前所在柜次筛选；用于货物对换的柜次级选择', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @Matches(UUID_PATTERN)
  containerBatchId?: string

  @ApiProperty({ enum: PurchaseOrderType, required: false, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' })
  @IsOptional() @IsEnum(PurchaseOrderType)
  purchaseType?: PurchaseOrderType
}

export class PurchaseShipmentListQueryDto extends PurchaseShipmentFilterDto {
  @ApiProperty({ enum: PURCHASE_SHIPMENT_VIEWS, required: false, default: 'AWAITING_SHIPMENT', description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  @IsOptional() @IsIn(PURCHASE_SHIPMENT_VIEWS)
  view?: PurchaseShipmentView

  @ApiProperty({ enum: PURCHASE_SHIPMENT_SORTS, required: false, default: 'CREATED_DESC', description: '按创建、发货或实际到仓时间降序；空时间置后，以创建时间、采购单、货件顺序和 ID 保持分页稳定', example: 'CREATED_DESC' })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsIn(PURCHASE_SHIPMENT_SORTS)
  sort?: PurchaseShipmentSort

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 1000000, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @Transform(({ value }: { value: unknown }) => typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value)
  @IsOptional() @IsInt() @Min(1) @Max(1000000)
  page?: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, default: 20, required: false, description: '每页返回条数。', example: 20 })
  @Transform(({ value }: { value: unknown }) => typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value)
  @IsOptional() @IsInt() @Min(1) @Max(100)
  pageSize?: number
}

export class PurchaseShipmentIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_PATTERN)
  partId!: string
}

export class PurchaseShipmentOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ enum: PurchaseOrderType, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' }) readonly purchaseType!: PurchaseOrderType
  @ApiProperty({ enum: PurchaseOrderProductMode, description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义；MIXED=MIXED。', example: 'CATALOG' }) readonly productMode!: PurchaseOrderProductMode
  @ApiProperty({ enum: PurchaseOrderStatus, description: '订单状态。可选值：PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly orderStatus!: PurchaseOrderStatus
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly createdBy!: PurchaseOrderActorDto
}

export class PurchaseShipmentLinePreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: () => PurchaseOrderListImageDto, nullable: true, description: '主图片。' }) readonly mainImage!: PurchaseOrderListImageDto | null
}

export class PurchaseShipmentLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [PurchaseShipmentLinePreviewDto], description: '预览。' }) readonly previews!: readonly PurchaseShipmentLinePreviewDto[]
}

export class PurchaseShipmentDestinationWarehouseDto {
  @ApiProperty({ type: 'string', description: '历史保存的仓库字典稳定 value', example: '示例文本' }) readonly value!: string
  @ApiProperty({ type: 'string', nullable: true, description: '展示名称或标签。', example: '示例文本' }) readonly label!: string | null
  @ApiProperty({ type: 'boolean', description: '已知。', example: true }) readonly known!: boolean
  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true }) readonly effectiveEnabled!: boolean
}

export class PurchaseShipmentContainerBatchDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '柜次批次编号。', example: 'EXAMPLE-001' }) readonly containerBatchNo!: string
  @ApiProperty({ type: 'string', description: '柜次批次名称。', example: '示例名称' }) readonly containerBatchName!: string
}

export class PurchaseShipmentLoadGroupMemberDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly shipmentId!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'boolean', description: '是否主要。', example: true }) readonly isPrimary!: boolean
}

export class PurchaseShipmentLoadGroupDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '主要货件标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly primaryShipmentId!: string
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: () => [PurchaseShipmentLoadGroupMemberDto], description: '成员。' }) readonly members!: readonly PurchaseShipmentLoadGroupMemberDto[]
}

export class PurchaseShipmentStorageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: ShipmentStorageStatus, description: '当前状态。可选值：IN_STORAGE=入寄仓；RESERVED=RESERVED；CLAIMED=已认领；VOIDED=已作废。', example: 'IN_STORAGE' }) readonly status!: ShipmentStorageStatus
  @ApiProperty({ enum: ShipmentStorageLocationScope, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' }) readonly locationScope!: ShipmentStorageLocationScope
  @ApiProperty({ type: 'string', maxLength: 64, description: '仓库值。', example: '示例文本' }) readonly warehouseValue!: string
}

export class PurchaseShipmentWarehouseMoveDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '序号。', example: 1 }) readonly sequence!: number
  @ApiProperty({ type: 'string', maxLength: 64, description: '从仓库值。', example: '示例文本' }) readonly fromWarehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 128, description: '从仓库标签。', example: '示例文本' }) readonly fromWarehouseLabel!: string | null
  @ApiProperty({ type: 'string', maxLength: 64, description: '至仓库值。', example: '示例文本' }) readonly toWarehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 128, description: '至仓库标签。', example: '示例文本' }) readonly toWarehouseLabel!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, description: '原因说明。', example: '示例原因' }) readonly reason!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '发生时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly occurredAt!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly actor!: PurchaseOrderActorDto
}

export class PurchaseShipmentListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: 'SHIPMENT_NO 派发的永久货件编号；未补号历史货件为空', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '货件编号。', example: 1 }) readonly partNumber!: number
  @ApiProperty({ enum: PurchaseOrderPartStatus, description: '当前状态。可选值：PENDING_REVIEW=待处理审核；ACTIVE=生效；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly status!: PurchaseOrderPartStatus
  @ApiProperty({ enum: PURCHASE_SHIPMENT_VIEWS.filter(value => value !== 'ALL'), description: '视图状态。可选值：PENDING_REVIEW=待处理审核；AWAITING_SHIPMENT=货件；SHIPPED=已发运；WAREHOUSE_RECEIVED=仓库已收；CONTAINER_LOADED=柜次已装柜；SEA_EXPRESS_DISPATCHED=海运快运已发出；DELIVERED=已签收；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly viewStatus!: Exclude<PurchaseShipmentView, 'ALL'>
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已发运时间。', example: '2026-12-01T08:00:00.000Z' }) readonly shippedAt!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已发运人。' }) readonly shippedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '货件已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly shipmentRecordedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '货件备注。', example: '示例备注' }) readonly shipmentRemark!: string | null
  @ApiProperty({ type: 'string', maxLength: 100, nullable: true, description: '货件物流单号；未填写或历史未记录时为空', example: 'EXAMPLE-001' }) readonly trackingNo!: string | null
  @ApiProperty({ type: 'string', maxLength: 64, nullable: true, description: 'mainland.warehouse 的稳定 value；历史未记录时为空', example: '示例文本' }) readonly destinationWarehouseValue!: string | null
  @ApiProperty({ type: () => PurchaseShipmentDestinationWarehouseDto, nullable: true, description: '目的地仓库。' }) readonly destinationWarehouse!: PurchaseShipmentDestinationWarehouseDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '仓库实际收货时间，不代表库存记账', example: '2026-12-01T08:00:00.000Z' }) readonly warehouseReceivedAt!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '仓库已收人标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly warehouseReceivedById!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '仓库已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly warehouseRecordedAt!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '仓库备注。', example: '示例备注' }) readonly warehouseRemark!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '仓库已收人。' }) readonly warehouseReceivedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '被装柜明细关联的装柜时间；未装柜时为空。解绑最后一条明细且货件未签收时撤销并清空，已签收货件不可解绑', example: '2026-12-01T08:00:00.000Z' }) readonly loadedAt!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已装柜人。' }) readonly loadedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已装柜已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly loadedRecordedAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '客户签收时间；签收后不可回退', example: '2026-12-01T08:00:00.000Z' }) readonly deliveredAt!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已签收人。' }) readonly deliveredBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已签收已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly deliveredRecordedAt!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '交付备注。', example: '示例备注' }) readonly deliveryRemark!: string | null
  @ApiProperty({ type: () => PurchaseShipmentContainerBatchDto, nullable: true, description: '货件当前所在装柜柜次；同票成员取主货件的柜次' }) readonly containerBatch!: PurchaseShipmentContainerBatchDto | null
  @ApiProperty({ type: [String], description: '货件当前装柜明细的海运唛头（去重）；同票成员取主货件的唛头', example: ["示例文本"] }) readonly containerLoadingMarks!: readonly string[]
  @ApiProperty({ type: () => PurchaseShipmentLoadGroupDto, nullable: true, description: '装柜合并组；只有 ACTIVE 组返回' }) readonly loadGroup!: PurchaseShipmentLoadGroupDto | null
  @ApiProperty({ type: () => PurchaseShipmentStorageDto, nullable: true, description: '最新一条在仓或已调货的寄仓记录；无寄仓归属时为空' }) readonly storage!: PurchaseShipmentStorageDto | null
  @ApiProperty({ type: () => PurchaseShipmentOrderDto }) readonly purchaseOrder!: PurchaseShipmentOrderDto
  @ApiProperty({ type: () => PurchaseOrderSupplierDto }) readonly supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ type: () => PurchaseOrderSourceSalesOrderDto, nullable: true, description: '销售来源。' }) readonly salesSource!: PurchaseOrderSourceSalesOrderDto | null
  @ApiProperty({ type: () => PurchaseShipmentLineSummaryDto }) readonly lineSummary!: PurchaseShipmentLineSummaryDto
}

export class PurchaseShipmentItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单行标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderLineId!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ enum: PurchaseOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' }) readonly lineType!: PurchaseOrderLineType
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly productId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '产品属性。' }) readonly productAttributes!: readonly Record<string, unknown>[]
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: () => PurchaseOrderListImageDto, nullable: true, description: '主图片。' }) readonly mainImage!: PurchaseOrderListImageDto | null
}

export class PurchaseShipmentDetailDto extends PurchaseShipmentListItemDto {
  @ApiProperty({ type: () => [PurchaseShipmentItemDto], description: '当前页数据列表。' }) readonly items!: readonly PurchaseShipmentItemDto[]
  @ApiProperty({ type: () => [PurchaseShipmentWarehouseMoveDto], description: '按发生顺序倒序返回；最多 20 条' }) readonly warehouseMoves!: readonly PurchaseShipmentWarehouseMoveDto[]
  @ApiProperty({ type: 'boolean', description: '是否存在待付款或已付款的木架提报；仅用于移仓前提示', example: true }) readonly hasActivePackagingCost!: boolean
}

export class PurchaseShipmentDeliverRequestDto {
  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '签收备注；仅随签收事实一次保存', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500)
  remark?: string | null
}

export class PurchaseShipmentWarehouseMoveRequestDto {
  @ApiProperty({ type: 'string', maxLength: 64, description: 'mainland.warehouse 的稳定 value；目标仓库必须当前有效', example: '示例文本' })
  @Transform(({ value }: { value: unknown }) => isNormalizableDictionaryItemValue(value) ? normalizeDictionaryItemValue(value) : value)
  @IsString() @IsUnicodeCodePointLength(1, 64) @Matches(/^[A-Z0-9][A-Z0-9._-]*$/u)
  warehouseValue!: string

  @ApiProperty({ type: 'string', maxLength: 500, description: '移仓原因；必填并写入移仓事实与审计', example: '示例原因' })
  @Transform(({ value }: { value: unknown }) => typeof value === 'string' ? value.trim() : value)
  @IsString() @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '幂等键；同一操作人重复提交同一内容时返回当前详情', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_PATTERN)
  requestKey!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '客户端看到的当前目的地仓库；与数据库不一致时返回 409', example: '示例文本' })
  @Transform(({ value }: { value: unknown }) => isNormalizableDictionaryItemValue(value) ? normalizeDictionaryItemValue(value) : value)
  @IsString() @IsUnicodeCodePointLength(1, 64) @Matches(/^[A-Z0-9][A-Z0-9._-]*$/u)
  expectedWarehouseValue!: string
}

export class PurchaseShipmentDeliverResultDto {
  @ApiProperty({ type: () => PurchaseShipmentDetailDto }) readonly shipment!: PurchaseShipmentDetailDto
  @ApiProperty({ type: 'boolean', description: '本次签收后销售订单是否已签收', example: true }) readonly salesOrderSigned!: boolean
  @ApiProperty({ type: 'integer', minimum: 0, description: '同一销售订单下仍未签收的有效货件数；库存采购固定为 0', example: 1 }) readonly remainingShipmentCount!: number
  @ApiProperty({ type: 'boolean', description: '全部货件已签收但缺少有效签收单时为 true；此时货件已签收，订单保持待签收', example: true }) readonly salesOrderReceiptRequired!: boolean
}

export class PurchaseShipmentPageDto {
  @ApiProperty({ type: () => [PurchaseShipmentListItemDto], description: '当前页数据列表。' }) readonly items!: readonly PurchaseShipmentListItemDto[]
  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', minimum: 1, description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export class PurchaseShipmentStatusCountDto {
  @ApiProperty({ enum: PURCHASE_SHIPMENT_VIEWS, description: '字段值。可选值：ALL=全部；PENDING_REVIEW=待处理审核；AWAITING_SHIPMENT=货件；SHIPPED=已发运；WAREHOUSE_RECEIVED=仓库已收；CONTAINER_LOADED=柜次已装柜；SEA_EXPRESS_DISPATCHED=海运快运已发出；DELIVERED=已签收；CANCELLED=已取消。', example: 'ALL' }) readonly value!: PurchaseShipmentView
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
}

export class PurchaseShipmentWarehouseStatusCountsDto {
  @ApiProperty({ type: 'string', description: '字段值。', example: '示例文本' }) readonly value!: string
  @ApiProperty({ type: () => [PurchaseShipmentStatusCountDto], description: '当前页数据列表。' }) readonly items!: readonly PurchaseShipmentStatusCountDto[]
}

export class PurchaseShipmentStatusCountsDto {
  @ApiProperty({ type: () => [PurchaseShipmentStatusCountDto], description: '当前页数据列表。' }) readonly items!: readonly PurchaseShipmentStatusCountDto[]
  @ApiProperty({ type: () => [PurchaseOrderActorDto], description: '有货件的采购单采购人，不受当前筛选影响' }) readonly buyerOptions!: readonly PurchaseOrderActorDto[]
  @ApiPropertyOptional({
    type: () => [PurchaseShipmentWarehouseStatusCountsDto],
    description: '已到仓视图下按目的地仓库分组的各视图计数；一次请求替代逐仓库计数',
  }) readonly warehouseCounts?: readonly PurchaseShipmentWarehouseStatusCountsDto[]
}
