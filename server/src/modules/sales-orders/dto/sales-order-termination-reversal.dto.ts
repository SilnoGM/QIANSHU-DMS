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
  @ApiProperty({ type: 'string' }) readonly code!: string
  @ApiProperty({ type: 'string' }) readonly message!: string
}

export class SalesOrderTerminationReversalStorageDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly shipmentId!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'string' }) readonly locationScope!: string
  @ApiProperty({ type: 'string' }) readonly warehouseValue!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly warehouseLabel!: string | null
  @ApiProperty({ type: 'string' }) readonly status!: string
  @ApiProperty({ type: 'string' }) readonly costCny!: string
  @ApiProperty({ type: 'array', items: { type: 'string' }, description: '释放成本对应的原始资金批次；零成本为空' })
  readonly originalFundBatchIds!: readonly string[]
}

export class SalesOrderTerminationReversalContextDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly orderId!: string
  @ApiProperty({ type: 'string' }) readonly orderNo!: string
  @ApiProperty({ type: 'string' }) readonly orderStatus!: string
  @ApiProperty({ type: 'string' }) readonly fulfillmentStatus!: string
  @ApiProperty({ type: 'integer', minimum: 1 }) readonly version!: number
  @ApiProperty({ type: 'boolean' }) readonly canApply!: boolean
  @ApiProperty({ type: () => [SalesOrderTerminationReversalBlockerDto] })
  readonly blockers!: readonly SalesOrderTerminationReversalBlockerDto[]
  @ApiProperty({ type: () => [SalesOrderTerminationReversalStorageDto] })
  readonly storageRecords!: readonly SalesOrderTerminationReversalStorageDto[]
  @ApiProperty({ type: 'string' }) readonly totalCostCny!: string
}

export class SalesOrderTerminationReversalRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1 })
  @IsInt()
  @Min(1)
  expectedVersion!: number

  @ApiProperty({ type: 'string', maxLength: 64, description: '必须与销售单号完全一致' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  confirmOrderNo!: string

  @ApiProperty({ type: 'string', maxLength: 500 })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({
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
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly reversalId!: string
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly salesOrderId!: string
  @ApiProperty({ type: 'string' }) readonly salesOrderNo!: string
  @ApiProperty({ type: 'string' }) readonly orderStatus!: string
  @ApiProperty({ type: 'string' }) readonly fulfillmentStatus!: string
  @ApiProperty({ type: 'array', items: { type: 'string' } }) readonly storageRecordIds!: readonly string[]
  @ApiProperty({ type: 'array', items: { type: 'string' } }) readonly reversalFundBatchIds!: readonly string[]
  @ApiProperty({ type: 'string' }) readonly totalCostCny!: string
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly appliedAt!: string
}

export class SalesOrderTerminationReversalIdempotencyConflictDto {
  @ApiProperty({ type: 'string', enum: ['SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT'] })
  readonly code!: 'SALES_ORDER_REVERSAL_IDEMPOTENCY_CONFLICT'
}
