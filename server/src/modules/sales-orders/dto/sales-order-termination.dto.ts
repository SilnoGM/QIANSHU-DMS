import { ApiProperty } from '@nestjs/swagger'
import { IsArray, IsIn, IsOptional, IsString, IsUUID, Matches } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import { SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS, type ShipmentLoadGroupReleaseHandling } from '../../shipment-storage/shipment-storage.dto'

const WAREHOUSE_VALUE_PATTERN = /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/u

export class SalesOrderTerminationShipmentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'integer', description: '货件编号。', example: 1 }) readonly partNumber!: number
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'string', description: '当前状态。', example: '示例文本' }) readonly status!: string
  @ApiProperty({ type: 'string', description: '视图状态。', example: '示例文本' }) readonly viewStatus!: string
  @ApiProperty({ type: 'boolean', description: '是否已装柜；已装柜货件释放时走海外仓', example: true }) readonly loaded!: boolean
  @ApiProperty({ type: 'boolean', description: '是否仍归原销售单且未签收，需要释放', example: true }) readonly pending!: boolean
  @ApiProperty({ type: 'boolean', description: '可放行。', example: true }) readonly releasable!: boolean
  @ApiProperty({ type: 'string', nullable: true, description: '阻塞原因。', example: '示例原因' }) readonly blockedReason!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '寄仓状态。', example: '示例文本' }) readonly storageStatus!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '归属人类型。', example: '示例文本' }) readonly ownerType!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已签收时间。', example: '2026-12-01T08:00:00.000Z' }) readonly deliveredAt!: string | null
}

export class SalesOrderTerminationContextDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly orderId!: string
  @ApiProperty({ type: 'string', description: '订单状态。', example: '示例文本' }) readonly orderStatus!: string
  @ApiProperty({ type: 'string', description: '履约状态。', example: '示例文本' }) readonly fulfillmentStatus!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理收款数量。', example: 1 }) readonly pendingReceiptCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理货件数量。', example: 1 }) readonly pendingShipmentCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已处理货件数量。', example: 1 }) readonly processedShipmentCount!: number
  @ApiProperty({ type: 'boolean', description: '全部货件已处理。', example: true }) readonly allShipmentsProcessed!: boolean
  @ApiProperty({ type: 'boolean', description: '是否可终止。', example: true }) readonly canTerminate!: boolean
  @ApiProperty({ type: 'string', nullable: true, description: '阻塞原因。', example: '示例原因' }) readonly blockedReason!: string | null
  @ApiProperty({ type: () => [SalesOrderTerminationShipmentDto], description: '货件。' }) readonly shipments!: readonly SalesOrderTerminationShipmentDto[]
}

export class SalesOrderTerminationRequestDto {
  @ApiProperty({ type: 'string', maxLength: 500 , description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({ type: [String], format: 'uuid', required: false, description: '需要释放进寄仓的货件；为空表示全部货件已处理', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsOptional()
  @IsArray()
  @IsUUID('4', { each: true })
  shipmentIds?: string[]

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '已装柜货件统一使用的海外仓；存在已装柜待释放货件时必填', example: '示例文本' })
  @IsOptional()
  @Matches(WAREHOUSE_VALUE_PATTERN)
  overseasWarehouseValue?: string

  @ApiProperty({
    example: 'REVOKE',
    enum: SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS,
    required: false,
    description: '同票合并组释放方式：REVOKE 撤销组、KEEP 保留历史；省略时未装柜组撤销、已装柜组保留',
  })
  @IsOptional()
  @IsIn(SHIPMENT_LOAD_GROUP_RELEASE_HANDLINGS)
  loadGroupHandling?: ShipmentLoadGroupReleaseHandling
}
