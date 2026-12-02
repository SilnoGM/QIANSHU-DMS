import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator'

import {
  SEA_EXPRESS_ROW_STATUS_VALUES,
  SEA_EXPRESS_TEXT_LIMITS,
  SEA_EXPRESS_VENDOR_PATHS,
  type SeaExpressRowStatusValue,
  type SeaExpressVendorPath,
} from './sea-express.contract'

const NON_BLANK_PATTERN = /\S/u

export class SeaExpressVendorParamDto {
  @ApiProperty({ enum: SEA_EXPRESS_VENDOR_PATHS, description: 'slh=顺联航，youji=优集' })
  @IsIn(SEA_EXPRESS_VENDOR_PATHS)
  vendor!: SeaExpressVendorPath
}

export class SeaExpressRowIdParamDto extends SeaExpressVendorParamDto {
  @ApiProperty({ format: 'uuid' })
  @IsUUID('4')
  id!: string
}

export class SeaExpressRowListQueryDto {
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SEA_EXPRESS_ROW_STATUS_VALUES })
  @IsOptional() @IsIn(SEA_EXPRESS_ROW_STATUS_VALUES) status?: SeaExpressRowStatusValue
  @ApiPropertyOptional({ maxLength: 64, description: '按货件编号、入仓单号、唛头、客户、收件人或品名查询。' })
  @IsOptional() @IsString() @MaxLength(64) keyword?: string
  @ApiPropertyOptional({ maxLength: 64 })
  @IsOptional() @IsString() @MaxLength(64) warehouseValue?: string
}

export class DispatchSeaExpressDto {
  @ApiProperty({ format: 'uuid', description: '到仓货件 id；渠道由货件目的地仓库决定。' })
  @IsUUID('4')
  shipmentId!: string

  @ApiPropertyOptional({ type: 'string', example: '12.50', description: '优集必填：出货重量（kg，两位小数）。' })
  @IsOptional() @IsString() @MaxLength(32) grossWeightKg?: string

  @ApiPropertyOptional({ type: 'string', example: '95.00', description: '优集必填：运费（RMB，两位小数）。' })
  @IsOptional() @IsString() @MaxLength(32) freightAmountCny?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.receipt, description: '优集必填：入仓单号。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.receipt) warehouseReceiptReference?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.goodsName, description: '优集必填：货物品名。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.goodsName) goodsName?: string
}

export class VoidSeaExpressDto {
  @ApiProperty({ maxLength: SEA_EXPRESS_TEXT_LIMITS.voidReason, description: '作废原因，必填。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(SEA_EXPRESS_TEXT_LIMITS.voidReason)
  reason!: string

  @ApiProperty({ minimum: 1, description: '行版本号；并发修改时拒绝覆盖。' })
  @Type(() => Number) @IsInt() @Min(1)
  version!: number
}

export class SeaExpressRowDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: ['SLH', 'YOUJI'] }) vendor!: 'SLH' | 'YOUJI'
  @ApiProperty({ enum: SEA_EXPRESS_ROW_STATUS_VALUES }) status!: SeaExpressRowStatusValue
  @ApiProperty({ type: 'string', nullable: true }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseValue!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true }) customerName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) recipientName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) recipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) issuerDisplayName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) dispatchedAt!: string | null
  @ApiProperty() transportMode!: string
  @ApiProperty({ type: 'string', nullable: true }) loadingDate!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseReceiptReference!: string | null
  @ApiProperty({ type: 'string', nullable: true }) carrierMarkText!: string | null
  @ApiProperty({ type: 'string', nullable: true }) goodsName!: string | null
  @ApiProperty({ type: 'integer', nullable: true }) packageCount!: number | null
  @ApiProperty({ type: 'string', nullable: true }) grossWeightKg!: string | null
  @ApiProperty({ type: 'string', nullable: true }) dimensionsRaw!: string | null
  @ApiProperty({ type: 'string', nullable: true }) unitPriceAmount!: string | null
  @ApiProperty({ type: 'string', nullable: true }) volumeCai!: string | null
  @ApiProperty({ type: 'string', nullable: true }) freightAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) taxAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) oversizeAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) codHandlingAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) deliveryFeeCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) payableNetAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) recipientInfoRaw!: string | null
  @ApiProperty({ type: 'string', nullable: true }) billEmbeddedRate!: string | null
  @ApiProperty({ type: 'string', nullable: true }) billImportedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true }) settledAt!: string | null
  @ApiProperty({ type: 'string', nullable: true }) voidedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true }) voidReason!: string | null
  @ApiProperty() version!: number
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiProperty({ type: 'string' }) updatedAt!: string
}

export class SeaExpressStatusCountDto {
  @ApiProperty({ enum: SEA_EXPRESS_ROW_STATUS_VALUES }) value!: SeaExpressRowStatusValue
  @ApiProperty() count!: number
}

export class SeaExpressRowPageDto {
  @ApiProperty({ type: [SeaExpressRowDto] }) items!: SeaExpressRowDto[]
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
  @ApiProperty({ type: [SeaExpressStatusCountDto], description: '同筛选条件下的各状态数量；与状态筛选无关。' })
  statusCounts!: SeaExpressStatusCountDto[]
}
