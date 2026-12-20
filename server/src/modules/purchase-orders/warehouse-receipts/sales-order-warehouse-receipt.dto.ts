import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsISO8601,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator'

import {
  PurchaseOrderFulfillmentStatus,
  SalesOrderFulfillmentStatus,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  PurchaseOrderListImageDto,
  PurchaseOrderPartDto,
  PurchaseOrderSupplierDto,
} from '../dto/purchase-order-response.dto'

export class SalesOrderWarehouseReceiptProductPreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: () => PurchaseOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: PurchaseOrderListImageDto | null
}

export class SalesOrderWarehouseReceiptLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [SalesOrderWarehouseReceiptProductPreviewDto], description: '预览。' })
  readonly previews!: readonly SalesOrderWarehouseReceiptProductPreviewDto[]
}

export class SalesOrderWarehouseReceiptContextPurchaseOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ type: () => PurchaseOrderSupplierDto })
  readonly supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  readonly fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: () => SalesOrderWarehouseReceiptLineSummaryDto })
  readonly lineSummary!: SalesOrderWarehouseReceiptLineSummaryDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '该采购单已确认入仓的有效货件数', example: 1 })
  readonly receivedPartCount!: number
  @ApiProperty({ type: () => [PurchaseOrderPartDto], description: '仅包含已发货且尚未入仓的有效货件' })
  readonly parts!: readonly PurchaseOrderPartDto[]
}

export class SalesOrderWarehouseReceiptContextSalesOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ enum: ['LAND_TRANSIT'], description: '履约状态。可选值：LAND_TRANSIT=到港在途。', example: 'LAND_TRANSIT' }) readonly fulfillmentStatus!: 'LAND_TRANSIT'
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
}

export class SalesOrderWarehouseReceiptContextDto {
  @ApiProperty({ type: () => SalesOrderWarehouseReceiptContextSalesOrderDto })
  readonly salesOrder!: SalesOrderWarehouseReceiptContextSalesOrderDto
  @ApiProperty({ type: () => [SalesOrderWarehouseReceiptContextPurchaseOrderDto], description: '采购订单。' })
  readonly purchaseOrders!: readonly SalesOrderWarehouseReceiptContextPurchaseOrderDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理收款货件数量。', example: 1 })
  readonly pendingReceiptPartCount!: number
}

export class SalesOrderWarehouseReceiptTargetDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  purchaseOrderId!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'array', items: { type: 'string', format: 'uuid' }, minItems: 1, maxItems: 1000, uniqueItems: true, description: '货件标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  partIds!: string[]
}

export class SalesOrderWarehouseReceiptRequestDto {
  @ApiProperty({ type: () => [SalesOrderWarehouseReceiptTargetDto], minItems: 1, maxItems: 100, description: '按采购单分组；同一货件只能出现一次，整次最多确认 1000 件' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SalesOrderWarehouseReceiptTargetDto)
  targets!: SalesOrderWarehouseReceiptTargetDto[]

  @ApiProperty({ type: 'string', format: 'date-time', required: false, description: '实际入仓时间；省略时使用服务器当前时间，不能早于所有所选货件的发货时间或晚于当前时间。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsISO8601({ strict: true, strictSeparator: true })
  @Matches(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?(Z|[+-]\d{2}:\d{2})$/u)
  receivedAt?: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  remark?: string | null
}

export class SalesOrderWarehouseReceiptPurchaseOrderResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  readonly fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ type: 'integer', minimum: 0, description: '已收货件数量。', example: 1 }) readonly receivedPartCount!: number
  @ApiProperty({ type: 'boolean', description: '已变更。', example: true }) readonly changed!: boolean
}

export class SalesOrderWarehouseReceiptSalesOrderResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ type: 'boolean', description: '已推进至仓库已到达。', example: true }) readonly advancedToWarehouseArrived!: boolean
}

export class SalesOrderWarehouseReceiptResultDto {
  @ApiProperty({ type: () => [SalesOrderWarehouseReceiptPurchaseOrderResultDto], description: '采购订单。' })
  readonly purchaseOrders!: readonly SalesOrderWarehouseReceiptPurchaseOrderResultDto[]
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已收货件数量。', example: 1 }) readonly receivedPartCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已变更采购订单数量。', example: 1 }) readonly changedPurchaseOrderCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '剩余待处理收款数量。', example: 1 }) readonly remainingPendingReceiptCount!: number
  @ApiProperty({ type: () => SalesOrderWarehouseReceiptSalesOrderResultDto })
  readonly salesOrder!: SalesOrderWarehouseReceiptSalesOrderResultDto
}
