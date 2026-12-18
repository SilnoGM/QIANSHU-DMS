import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayNotEmpty,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import type {
  ShipmentStorageClaimRequestStatus,
  ShipmentStorageLocationScope,
  ShipmentStorageStatus,
} from '../../generated/prisma/enums'

export const SHIPMENT_STORAGE_STATUSES = ['IN_STORAGE', 'RESERVED', 'CLAIMED', 'VOIDED'] as const
export const SHIPMENT_STORAGE_LOCATION_SCOPES = ['MAINLAND', 'OVERSEAS'] as const
export const SHIPMENT_STORAGE_REASONS = ['CUSTOMER_CANCEL', 'CUSTOMER_REJECT', 'OTHER'] as const
export const SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS = ['REVOKE', 'KEEP'] as const
export type ShipmentLoadGroupReleaseHandling = typeof SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS[number]
export const SHIPMENT_STORAGE_CLAIM_REQUEST_STATUSES = ['PENDING', 'APPROVED', 'REJECTED', 'WITHDRAWN'] as const
const WAREHOUSE_VALUE_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/u

export class ShipmentStorageListQueryDto {
  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '精确查看单条寄仓记录；用于从货件列表跳转', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional()
  @IsUUID('4')
  storageId?: string

  @ApiProperty({ enum: SHIPMENT_STORAGE_STATUSES, required: false, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional()
  @IsIn(SHIPMENT_STORAGE_STATUSES)
  status?: ShipmentStorageStatus

  @ApiProperty({ enum: SHIPMENT_STORAGE_LOCATION_SCOPES, required: false, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' })
  @IsOptional()
  @IsIn(SHIPMENT_STORAGE_LOCATION_SCOPES)
  locationScope?: ShipmentStorageLocationScope

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '仓库值。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @Matches(WAREHOUSE_VALUE_PATTERN)
  warehouseValue?: string

  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '货件编号、货件唛头、装柜唛头、来源销售单号、来源采购单号或客户名称', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'integer', minimum: 1, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @Transform(({ value }: { value: unknown }) => typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value)
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(1_000_000)
  page?: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, default: 20, required: false, description: '每页返回条数。', example: 20 })
  @Transform(({ value }: { value: unknown }) => typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value)
  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number
}

export class ReleaseShipmentStorageRequestDto {
  @ApiProperty({ type: [String], format: 'uuid', maxItems: 50, description: '货件标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsArray()
  @ArrayNotEmpty()
  @ArrayMaxSize(50)
  @IsUUID('4', { each: true })
  shipmentIds!: string[]

  @ApiProperty({ enum: SHIPMENT_STORAGE_LOCATION_SCOPES, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' })
  @IsIn(SHIPMENT_STORAGE_LOCATION_SCOPES)
  locationScope!: ShipmentStorageLocationScope

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '仅 OVERSEAS 使用：overseas.warehouse 的稳定 value', example: '示例文本' })
  @IsOptional()
  @Matches(WAREHOUSE_VALUE_PATTERN)
  overseasWarehouseValue?: string

  @ApiProperty({ enum: SHIPMENT_STORAGE_REASONS, description: '原因说明。可选值：CUSTOMER_CANCEL=客户取消；CUSTOMER_REJECT=客户驳回；OTHER=其他。', example: 'CUSTOMER_CANCEL' })
  @IsIn(SHIPMENT_STORAGE_REASONS)
  reason!: typeof SHIPMENT_STORAGE_REASONS[number]

  @ApiProperty({ type: 'string', maxLength: 500, required: false, description: '说明。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  note?: string | null

  @ApiProperty({
    example: 'REVOKE',
    enum: SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS,
    required: false,
    description: '同票合并组释放方式：REVOKE 撤销组、KEEP 保留历史；省略时未装柜组撤销、已装柜组保留',
  })
  @IsOptional()
  @IsIn(SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS)
  loadGroupHandling?: ShipmentLoadGroupReleaseHandling

  @ApiProperty({ type: 'string', format: 'uuid', description: '申请键。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  requestKey!: string
}

export class RelocateShipmentStorageRequestDto {
  @ApiProperty({ type: 'string', maxLength: 64, description: 'overseas.warehouse 的稳定 value', example: '示例文本' })
  @Matches(WAREHOUSE_VALUE_PATTERN)
  warehouseValue!: string

  @ApiProperty({ type: 'string', maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '申请键。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  requestKey!: string
}

export const SHIPMENT_STORAGE_CLAIM_PRODUCT_MATCH_MODES = [
  'AUTO',
  'MANUAL_OVERRIDE',
  'UNKNOWN',
] as const

export type ShipmentStorageClaimProductMatchMode
  = typeof SHIPMENT_STORAGE_CLAIM_PRODUCT_MATCH_MODES[number]

export class ClaimShipmentStorageLineDto {
  @ApiProperty({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '寄仓记录中的库存分配行（来源采购行）',
  })
  @IsUUID('4')
  purchaseOrderLineId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单行标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  salesOrderLineId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 })
  @IsInt()
  @Min(1)
  quantity!: number

  @ApiProperty({
    example: true,
    type: 'boolean',
    required: false,
    description: '自定义产品名称不一致时，是否已人工确认与库存产品为同一产品',
  })
  @IsOptional()
  @IsBoolean()
  productMatchOverride?: boolean

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    maxLength: 500,
    required: false,
    description: '跨产品人工确认原因，仅在 productMatchOverride 为 true 时必填',
  })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  productMatchNote?: string
}

export class ClaimShipmentStorageContainerChangeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '装柜明细 ID', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  loadingItemId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '申请/认领时看到的装柜明细版本', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '收件人姓名。', example: '示例收件人' })
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  recipientName!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '收件人电话。', example: '13800000000' })
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  recipientPhone!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 2000, description: '收件人地址。', example: '示例收件地址' })
  @IsString()
  @IsUnicodeCodePointLength(1, 2000)
  recipientAddress!: string

  @ApiProperty({
    example: true,
    type: 'boolean',
    required: false,
    description: '用户是否主动编辑过 COD；未编辑时保持当前值',
  })
  @IsOptional()
  @IsBoolean()
  codTouched?: boolean

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    required: false,
    maxLength: 31,
    description: '编辑后的 COD；空值或 0 一律表示本行不涉及代收',
  })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 31)
  codAmountTwd?: string | null
}

export class ClaimShipmentStorageRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  salesOrderId!: string

  @ApiProperty({ type: () => [ClaimShipmentStorageLineDto], description: '明细行。' })
  @IsArray()
  @ArrayNotEmpty()
  @ArrayMaxSize(100)
  lines!: ClaimShipmentStorageLineDto[]

  @ApiProperty({ type: () => [ClaimShipmentStorageContainerChangeDto], required: false, description: '柜次变更。' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(100)
  containerChanges?: ClaimShipmentStorageContainerChangeDto[]

  @ApiProperty({ type: 'string', format: 'uuid', description: '申请键。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  requestKey!: string
}

export class RejectShipmentStorageClaimRequestDto {
  @ApiProperty({ type: 'string', maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string
}

export class ShipmentStorageClaimRequestParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '寄仓记录标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  storageRecordId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '申请标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  requestId!: string
}

export class ShipmentStoragePersonDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) readonly avatarUrl!: string | null
}

export class ShipmentStorageClaimContainerChangeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '装柜明细标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly loadingItemId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly containerBatchId!: string
  @ApiProperty({ type: 'string', description: '柜次批次名称。', example: '示例名称' }) readonly containerBatchName!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'string', nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) readonly oceanShippingMarkText!: string | null
  @ApiProperty({ type: 'integer', description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) readonly expectedVersion!: number
  @ApiProperty({ type: 'string', nullable: true, description: '之前收款人名称。', example: '示例名称' }) readonly beforeRecipientName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '之前收款人电话。', example: '13800000000' }) readonly beforeRecipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '之前收款人地址。', example: '示例地址' }) readonly beforeRecipientAddress!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '之前代收货款金额新台币。', example: '3680.00' }) readonly beforeCodAmountTwd!: string | null
  @ApiProperty({ type: 'string', description: '之后收款人名称。', example: '示例名称' }) readonly afterRecipientName!: string
  @ApiProperty({ type: 'string', description: '之后收款人电话。', example: '13800000000' }) readonly afterRecipientPhone!: string
  @ApiProperty({ type: 'string', description: '之后收款人地址。', example: '示例地址' }) readonly afterRecipientAddress!: string
  @ApiProperty({ type: 'string', nullable: true, description: '之后代收货款金额新台币。', example: '3680.00' }) readonly afterCodAmountTwd!: string | null
  @ApiProperty({ type: 'boolean', description: '收款人已变更。', example: true }) readonly recipientChanged!: boolean
  @ApiProperty({ type: 'boolean', description: '代收货款已变更。', example: true }) readonly codChanged!: boolean
}

export class ShipmentStorageClaimRequestAllocationDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '历史申请可能缺少库存分配映射', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderLineId!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单行标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly salesOrderLineId!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '产品描述。', example: '示例描述' }) readonly productDescription!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源产品名称。', example: '示例名称' }) readonly sourceProductName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源产品描述。', example: '示例描述' }) readonly sourceProductDescription!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源销售产品名称。', example: '示例名称' }) readonly sourceSalesProductName!: string | null
  @ApiProperty({ type: 'integer', description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ enum: SHIPMENT_STORAGE_CLAIM_PRODUCT_MATCH_MODES, description: '产品匹配模式。可选值：AUTO=自动；MANUAL_OVERRIDE=手动覆盖；UNKNOWN=UNKNOWN。', example: 'AUTO' }) readonly productMatchMode!: ShipmentStorageClaimProductMatchMode
  @ApiProperty({ type: 'string', nullable: true, description: '产品匹配说明。', example: '示例文本' }) readonly productMatchNote!: string | null
}

export class ShipmentStorageClaimRequestSummaryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: () => ShipmentStoragePersonDto }) readonly applicant!: ShipmentStoragePersonDto
  @ApiProperty({ type: 'string', description: '目标销售订单编号。', example: 'EXAMPLE-001' }) readonly targetSalesOrderNo!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
}

export class ShipmentStorageClaimRequestDto extends ShipmentStorageClaimRequestSummaryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '寄仓记录标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly storageRecordId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '目标销售订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly targetSalesOrderId!: string
  @ApiProperty({ type: 'string', description: '费用合计人民币。', example: '3680.00' }) readonly costTotalCny!: string
  @ApiProperty({ type: () => [ShipmentStorageClaimRequestAllocationDto], description: '分摊。' }) readonly allocations!: readonly ShipmentStorageClaimRequestAllocationDto[]
  @ApiProperty({
    type: () => [ShipmentStorageClaimContainerChangeDto],
    nullable: true,
    description: '历史申请可能缺少装柜修改快照',
  }) readonly containerChanges!: readonly ShipmentStorageClaimContainerChangeDto[] | null
  @ApiProperty({ type: 'string', enum: SHIPMENT_STORAGE_CLAIM_REQUEST_STATUSES, description: '当前状态。可选值：PENDING=待处理；APPROVED=已通过；REJECTED=已驳回；WITHDRAWN=已撤回。', example: 'PENDING' }) readonly status!: ShipmentStorageClaimRequestStatus
  @ApiProperty({ type: 'string', nullable: true, description: '驳回原因。', example: '示例原因' }) readonly rejectReason!: string | null
  @ApiProperty({ type: () => ShipmentStoragePersonDto, nullable: true, description: '已审核人。' }) readonly reviewedBy!: ShipmentStoragePersonDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly reviewedAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly updatedAt!: string
}

export class ShipmentStorageIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '寄仓记录标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  storageRecordId!: string
}

export class ShipmentStorageLineImageParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '寄仓记录标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  storageRecordId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  lineId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  productMediaId!: string
}

export class ShipmentStorageProductImageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class ShipmentStorageProductPreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ enum: ['CATALOG', 'CUSTOM', 'UNRESOLVED'], description: 'UNRESOLVED 表示来源采购行缺失，不能用于产品匹配', example: 'CATALOG' }) readonly lineType!: 'CATALOG' | 'CUSTOM' | 'UNRESOLVED'
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly productId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '产品描述。', example: '示例描述' }) readonly productDescription!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源销售产品名称。', example: '示例名称' }) readonly sourceSalesProductName!: string | null
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '自定义产品名称别名（已规范化）', example: ["示例文本"] }) readonly normalizedNames!: readonly string[]
  @ApiProperty({ type: 'integer', description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: () => ShipmentStorageProductImageDto, nullable: true, description: '主图片。' }) readonly mainImage!: ShipmentStorageProductImageDto | null
}

export class ShipmentStorageLineSummaryDto {
  @ApiProperty({ type: 'integer', description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [ShipmentStorageProductPreviewDto], description: '预览。' }) readonly previews!: readonly ShipmentStorageProductPreviewDto[]
}

export class ShipmentStorageContainerBatchDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '柜次批次编号。', example: 'EXAMPLE-001' }) readonly containerBatchNo!: string
  @ApiProperty({ type: 'string', description: '柜次批次名称。', example: '示例名称' }) readonly containerBatchName!: string
  @ApiProperty({ type: 'string', format: 'date', description: '装柜日期。', example: '2026-12-01' }) readonly loadingDate!: string
}

export class ShipmentStorageContainerItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'string', nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) readonly oceanShippingMarkText!: string | null
  @ApiProperty({ type: 'string', description: '商品名称。', example: '示例名称' }) readonly goodsName!: string
  @ApiProperty({ type: 'integer', description: '包装数量。', example: 1 }) readonly packageCount!: number
  @ApiProperty({ type: 'string', nullable: true, description: '包装单位。', example: '示例文本' }) readonly packageUnit!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '毛重量千克。', example: '示例文本' }) readonly grossWeightKg!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '长度厘米。', example: '示例文本' }) readonly lengthCm!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '宽度厘米。', example: '示例文本' }) readonly widthCm!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '高度厘米。', example: '示例文本' }) readonly heightCm!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '体积材积。', example: '示例文本' }) readonly volumeCai!: string | null
  @ApiProperty({ type: 'number', nullable: true, description: '计费体积材积。', example: 1 }) readonly chargeableVolumeCai!: number | null
  @ApiProperty({ type: 'string', nullable: true, description: '报关体积材积。', example: '示例文本' }) readonly reportedVolumeCai!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人姓名。', example: '示例收件人' }) readonly recipientName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人电话。', example: '13800000000' }) readonly recipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人地址。', example: '示例收件地址' }) readonly recipientAddress!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) readonly codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库收款参考。', example: '示例文本' }) readonly warehouseReceiptReference!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: () => ShipmentStorageContainerBatchDto }) readonly containerBatch!: ShipmentStorageContainerBatchDto
}

export class ShipmentStorageCostDto {
  @ApiProperty({ type: 'string', description: '采购费用人民币。', example: '3680.00' }) readonly purchaseCostCny!: string
  @ApiProperty({ type: 'string', description: '包装费用人民币。', example: '3680.00' }) readonly packagingCostCny!: string
  @ApiProperty({ type: 'string', description: '合计费用人民币。', example: '3680.00' }) readonly totalCostCny!: string
}

export class ShipmentStorageListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly shipmentId!: string
  @ApiProperty({ type: 'string', enum: SHIPMENT_STORAGE_STATUSES, description: '当前状态。可选值：IN_STORAGE=入寄仓；RESERVED=RESERVED；CLAIMED=已认领；VOIDED=已作废。', example: 'IN_STORAGE' }) readonly status!: ShipmentStorageStatus
  @ApiProperty({ type: 'string', enum: SHIPMENT_STORAGE_LOCATION_SCOPES, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' }) readonly locationScope!: ShipmentStorageLocationScope
  @ApiProperty({ type: 'string', description: '仓库值。', example: '示例文本' }) readonly warehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true, description: '仓库标签。', example: '示例仓库' }) readonly warehouseLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '当前已装柜的装柜唛头，按装柜明细顺序返回', example: ["示例文本"] }) readonly containerMarks!: readonly string[]
  @ApiProperty({ type: () => ShipmentStorageLineSummaryDto }) readonly lineSummary!: ShipmentStorageLineSummaryDto
  @ApiProperty({ type: 'string', description: '来源采购订单编号。', example: 'EXAMPLE-001' }) readonly originPurchaseOrderNo!: string
  @ApiProperty({ type: () => ShipmentStoragePersonDto, nullable: true, description: '来源采购创建人。' }) readonly originPurchaseCreator!: ShipmentStoragePersonDto | null
  @ApiProperty({ type: 'string', description: '来源销售订单编号。', example: 'EXAMPLE-001' }) readonly originSalesOrderNo!: string
  @ApiProperty({ type: () => ShipmentStoragePersonDto, nullable: true, description: '来源出单人。' }) readonly originIssuer!: ShipmentStoragePersonDto | null
  @ApiProperty({ type: 'string', description: '来源客户名称。', example: '示例名称' }) readonly originCustomerName!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '来源销售订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly originSalesOrderId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '来源出单人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly originIssuerUserId!: string
  @ApiProperty({ type: () => ShipmentStorageCostDto }) readonly cost!: ShipmentStorageCostDto
  @ApiProperty({ type: () => ShipmentStorageClaimRequestSummaryDto, nullable: true, description: '认领申请。' }) readonly claimRequest!: ShipmentStorageClaimRequestSummaryDto | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '快照时间。', example: '2026-12-01T08:00:00.000Z' }) readonly snapshotAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '位置更新时间。', example: '2026-12-01T08:00:00.000Z' }) readonly locationUpdatedAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已认领时间。', example: '2026-12-01T08:00:00.000Z' }) readonly claimedAt!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '已认领销售订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly claimedSalesOrderId!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
}

export class ShipmentStorageLocationEventDto {
  @ApiProperty({ type: 'integer', description: '序号。', example: 1 }) readonly sequence!: number
  @ApiProperty({ type: 'string', enum: SHIPMENT_STORAGE_LOCATION_SCOPES, nullable: true, description: '从位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' }) readonly fromLocationScope!: ShipmentStorageLocationScope | null
  @ApiProperty({ type: 'string', nullable: true, description: '从仓库值。', example: '示例文本' }) readonly fromWarehouseValue!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '从仓库标签。', example: '示例文本' }) readonly fromWarehouseLabel!: string | null
  @ApiProperty({ type: 'string', enum: SHIPMENT_STORAGE_LOCATION_SCOPES, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' }) readonly locationScope!: ShipmentStorageLocationScope
  @ApiProperty({ type: 'string', description: '仓库值。', example: '示例文本' }) readonly warehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true, description: '仓库标签。', example: '示例仓库' }) readonly warehouseLabel!: string | null
  @ApiProperty({ type: 'string', description: '原因说明。', example: '示例原因' }) readonly reason!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '发生时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly occurredAt!: string
}

export class ShipmentStorageCostTransferDto {
  @ApiProperty({ type: 'string', enum: ['RELEASE', 'CLAIM', 'RELEASE_REVERSAL'], description: '方向。可选值：RELEASE=放行；CLAIM=认领；RELEASE_REVERSAL=放行冲正。', example: 'RELEASE' }) readonly direction!: 'RELEASE' | 'CLAIM' | 'RELEASE_REVERSAL'
  @ApiProperty({ type: 'string', description: '金额人民币。', example: '3680.00' }) readonly amountCny!: string
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '资金动账批次号；历史或零成本可能为空', example: ["示例文本"] }) readonly batchNos!: readonly string[]
  @ApiProperty({ type: 'string', format: 'date-time', description: '发生时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly occurredAt!: string
}

export class ShipmentStorageDetailDto extends ShipmentStorageListItemDto {
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '来源分摊。' }) readonly originAllocations!: readonly unknown[]
  @ApiPropertyOptional({
    type: () => [ShipmentStorageClaimContainerChangeDto],
    description: '认领/审批成功时返回实际生效的装柜修改',
  }) readonly containerChanges?: readonly ShipmentStorageClaimContainerChangeDto[]
  @ApiProperty({ type: 'object', additionalProperties: true, nullable: true, description: '柜次快照。' }) readonly containerSnapshot!: unknown
  @ApiProperty({ type: () => [ShipmentStorageContainerItemDto], description: '柜次装柜明细。' }) readonly containerLoadingItems!: readonly ShipmentStorageContainerItemDto[]
  @ApiProperty({ type: () => [ShipmentStorageLocationEventDto], description: '位置事件。' }) readonly locationEvents!: readonly ShipmentStorageLocationEventDto[]
  @ApiProperty({ type: () => [ShipmentStorageCostTransferDto], description: '费用调拨。' }) readonly costTransfers!: readonly ShipmentStorageCostTransferDto[]
}

export class ShipmentStoragePageDto {
  @ApiProperty({ type: () => [ShipmentStorageListItemDto], description: '当前页数据列表。' }) readonly items!: readonly ShipmentStorageListItemDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export const SHIPMENT_STORAGE_COUNT_VALUES = ['ALL', 'IN_STORAGE', 'CLAIMED', 'VOIDED'] as const

export class ShipmentStorageStatusCountDto {
  @ApiProperty({ enum: SHIPMENT_STORAGE_COUNT_VALUES, description: '字段值。可选值：ALL=全部；IN_STORAGE=入寄仓；CLAIMED=已认领；VOIDED=已作废。', example: 'ALL' }) readonly value!: typeof SHIPMENT_STORAGE_COUNT_VALUES[number]
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
}

export class ShipmentStorageStatusCountsDto {
  @ApiProperty({ type: () => [ShipmentStorageStatusCountDto], description: '当前页数据列表。' }) readonly items!: readonly ShipmentStorageStatusCountDto[]
}
