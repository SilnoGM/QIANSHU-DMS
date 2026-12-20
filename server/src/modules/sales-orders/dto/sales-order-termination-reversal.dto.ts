import { ApiProperty } from '@nestjs/swagger'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsInt,
  IsString,
  IsUUID,
  Min,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class SalesOrderTerminationReversalBlockerDto {
  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' }) readonly code!: string
  @ApiProperty({ type: 'string', description: '消息内容。', example: '示例消息' }) readonly message!: string
}

export class SalesOrderTerminationReversalStorageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly shipmentId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'string', description: '位置范围。', example: '示例文本' }) readonly locationScope!: string
  @ApiProperty({ type: 'string', description: '仓库值。', example: '示例文本' }) readonly warehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true, description: '仓库标签。', example: '示例仓库' }) readonly warehouseLabel!: string | null
  @ApiProperty({ type: 'string', description: '当前状态。', example: '示例文本' }) readonly status!: string
  @ApiProperty({ type: 'string', description: '费用人民币。', example: '3680.00' }) readonly costCny!: string
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '释放成本对应的原始资金批次；零成本为空', example: ["示例文本"] })
  readonly originalFundBatchIds!: readonly string[]
}

export class SalesOrderTerminationReversalContextDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '订单标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly orderId!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', description: '订单状态。', example: '示例文本' }) readonly orderStatus!: string
  @ApiProperty({ type: 'string', description: '履约状态。', example: '示例文本' }) readonly fulfillmentStatus!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: 'boolean', description: '是否可应用。', example: true }) readonly canApply!: boolean
  @ApiProperty({ type: () => [SalesOrderTerminationReversalBlockerDto], description: '阻塞项。' })
  readonly blockers!: readonly SalesOrderTerminationReversalBlockerDto[]
  @ApiProperty({ type: () => [SalesOrderTerminationReversalStorageDto], description: '寄仓记录。' })
  readonly storageRecords!: readonly SalesOrderTerminationReversalStorageDto[]
  @ApiProperty({ type: 'string', description: '合计费用人民币。', example: '3680.00' }) readonly totalCostCny!: string
}

export class SalesOrderTerminationReversalRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  expectedVersion!: number

  @ApiProperty({ type: 'string', maxLength: 64, description: '必须与销售单号完全一致', example: 'EXAMPLE-001' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  confirmOrderNo!: string

  @ApiProperty({ type: 'string', maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({
    example: ["00000000-0000-4000-8000-000000000001"],
    type: [String],
    format: 'uuid',
    minItems: 1,
    maxItems: 50,
    description: '本次撤销终止要作废的寄仓记录；必须与上下文返回的集合完全一致',
  })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(50)
  @IsUUID('4', { each: true })
  storageRecordIds!: string[]
}

export class SalesOrderTerminationReversalResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '冲正标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly reversalId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly salesOrderId!: string
  @ApiProperty({ type: 'string', description: '销售单号。', example: 'SO/20261201-0001' }) readonly salesOrderNo!: string
  @ApiProperty({ type: 'string', description: '订单状态。', example: '示例文本' }) readonly orderStatus!: string
  @ApiProperty({ type: 'string', description: '履约状态。', example: '示例文本' }) readonly fulfillmentStatus!: string
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '寄仓记录标识列表。', example: ["示例文本"] }) readonly storageRecordIds!: readonly string[]
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '冲正资金批次标识列表。', example: ["示例文本"] }) readonly reversalFundBatchIds!: readonly string[]
  @ApiProperty({ type: 'string', description: '合计费用人民币。', example: '3680.00' }) readonly totalCostCny!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '已应用时间。', example: '2026-12-01T08:00:00.000Z' }) readonly appliedAt!: string
}

export class SalesOrderTerminationReversalIdempotencyConflictDto {
  @ApiProperty({ type: 'string', enum: ['SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT'], description: '业务编码。', example: 'EXAMPLE' })
  readonly code!: 'SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT'
}
