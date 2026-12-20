import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator'

import {
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderProductMode,
  SalesOrderFulfillmentStatus,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  PurchaseOrderListImageDto,
  PurchaseOrderPartDto,
  PurchaseOrderSupplierDto,
} from '../dto/purchase-order-response.dto'

export class FactoryShipmentTrackingNumberDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '本次已选中的货件 ID，同一请求不得重复', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  partId!: string

  @ApiProperty({ type: 'string', maxLength: 100, nullable: true, description: '物流单号；空白或 null 表示未填写，不改写已有单号', example: 'EXAMPLE-001' })
  @ValidateIf((_object, value: unknown) => value !== null)
  @IsString()
  @IsUnicodeCodePointLength(0, 100)
  @Matches(/^[^\p{Cc}]*$/u)
  trackingNo!: string | null
}

export class FactoryShipmentDestinationWarehouseDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '本次已选中的货件 ID，与 partIds 一一对应且不得重复', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  partId!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: 'mainland.warehouse 中当前有效的字典项稳定 value', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  warehouseValue!: string
}

export class PurchaseOrderFactoryShipmentRequestDto {
  @ApiProperty({ type: [String], minItems: 1, maxItems: 1000, uniqueItems: true, description: '货件标识列表。', example: ["示例文本"] })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  partIds!: string[]

  @ApiProperty({ type: () => [FactoryShipmentDestinationWarehouseDto], minItems: 1, maxItems: 1000, description: '每个已选货件必须提供目的地仓库，与 partIds 完全对应' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ValidateNested({ each: true })
  @Type(() => FactoryShipmentDestinationWarehouseDto)
  destinationWarehouses!: FactoryShipmentDestinationWarehouseDto[]

  @ApiProperty({ type: () => [FactoryShipmentTrackingNumberDto], required: false, maxItems: 1000, description: '跟踪编号列表。' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(1000)
  @ValidateNested({ each: true })
  @Type(() => FactoryShipmentTrackingNumberDto)
  trackingNumbers?: FactoryShipmentTrackingNumberDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  expectedVersion!: number

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  reason?: string | null
}

export class SalesOrderFactoryShipmentTargetDto {
  @ApiProperty({ type: [String], minItems: 1, maxItems: 1000, uniqueItems: true, description: '货件标识列表。', example: ["示例文本"] })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  partIds!: string[]

  @ApiProperty({ type: () => [FactoryShipmentDestinationWarehouseDto], minItems: 1, maxItems: 1000, description: '每个已选货件必须提供目的地仓库，与 partIds 完全对应' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ValidateNested({ each: true })
  @Type(() => FactoryShipmentDestinationWarehouseDto)
  destinationWarehouses!: FactoryShipmentDestinationWarehouseDto[]

  @ApiProperty({ type: () => [FactoryShipmentTrackingNumberDto], required: false, maxItems: 1000, description: '跟踪编号列表。' })
  @IsOptional()
  @IsArray()
  @ArrayMaxSize(1000)
  @ValidateNested({ each: true })
  @Type(() => FactoryShipmentTrackingNumberDto)
  trackingNumbers?: FactoryShipmentTrackingNumberDto[]

  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  purchaseOrderId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  expectedVersion!: number
}

export class SalesOrderFactoryShipmentRequestDto {
  @ApiProperty({ enum: ['SELECTED', 'ALL_PENDING'], description: '模式。可选值：SELECTED=已选；ALL_PENDING=全部待处理。', example: 'SELECTED' })
  @IsIn(['SELECTED', 'ALL_PENDING'])
  mode!: 'SELECTED' | 'ALL_PENDING'

  @ApiProperty({ type: () => [SalesOrderFactoryShipmentTargetDto], description: '目标。' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SalesOrderFactoryShipmentTargetDto)
  targets!: SalesOrderFactoryShipmentTargetDto[]

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  reason?: string | null
}

export class FactoryShipmentPurchaseOrderResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: ['PARTIALLY_SHIPPED', 'SHIPPED', 'SIGNED'], description: '履约状态。可选值：PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'PARTIALLY_SHIPPED' })
  readonly fulfillmentStatus!: 'PARTIALLY_SHIPPED' | 'SHIPPED' | 'SIGNED'
  @ApiProperty({ type: 'boolean', description: '已变更。', example: true }) readonly changed!: boolean
}

export class FactoryShipmentSalesOrderResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ type: 'boolean', description: '已推进至到港在途。', example: true }) readonly advancedToLandTransit!: boolean
}

export class FactoryShipmentResultDto {
  @ApiProperty({ type: () => [FactoryShipmentPurchaseOrderResultDto], description: '采购订单。' })
  readonly purchaseOrders!: readonly FactoryShipmentPurchaseOrderResultDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '已变更采购订单数量。', example: 1 })
  readonly changedPurchaseOrderCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已经已满足数量。', example: 1 })
  readonly alreadySatisfiedCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '剩余待处理货件数量。', example: 1 })
  readonly remainingPendingShipmentCount!: number
  @ApiProperty({ type: () => FactoryShipmentSalesOrderResultDto, nullable: true, description: '销售订单。' })
  readonly salesOrder!: FactoryShipmentSalesOrderResultDto | null
}

export class SalesOrderFactoryShipmentContextSalesOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ enum: ['PREPARING'], description: '履约状态。可选值：PREPARING=PREPARING。', example: 'PREPARING' }) readonly fulfillmentStatus!: 'PREPARING'
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
}

export class FactoryShipmentProductPreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: () => PurchaseOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: PurchaseOrderListImageDto | null
}

export class FactoryShipmentLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [FactoryShipmentProductPreviewDto], description: '预览。' })
  readonly previews!: readonly FactoryShipmentProductPreviewDto[]
}

export class SalesOrderFactoryShipmentContextPurchaseOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ enum: PurchaseOrderProductMode, description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义；MIXED=MIXED。', example: 'CATALOG' })
  readonly productMode!: PurchaseOrderProductMode
  @ApiProperty({ type: () => PurchaseOrderSupplierDto })
  readonly supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  readonly fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: () => FactoryShipmentLineSummaryDto })
  readonly lineSummary!: FactoryShipmentLineSummaryDto
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: () => [PurchaseOrderPartDto], description: '货件。' }) readonly parts!: readonly PurchaseOrderPartDto[]
}

export class SalesOrderFactoryShipmentContextDto {
  @ApiProperty({ type: () => SalesOrderFactoryShipmentContextSalesOrderDto })
  readonly salesOrder!: SalesOrderFactoryShipmentContextSalesOrderDto
  @ApiProperty({ type: () => [SalesOrderFactoryShipmentContextPurchaseOrderDto], description: '采购订单。' })
  readonly purchaseOrders!: readonly SalesOrderFactoryShipmentContextPurchaseOrderDto[]
  @ApiProperty({ type: 'integer', minimum: 0 , description: '待处理货件数量。', example: 1 }) readonly pendingShipmentCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '货件已满足数量。', example: 1 }) readonly shipmentSatisfiedCount!: number
}
