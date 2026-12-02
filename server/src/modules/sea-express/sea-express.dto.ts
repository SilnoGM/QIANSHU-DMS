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

export class SeaExpressBillRejectedRowDto {
  @ApiProperty({ type: 'integer' }) sourceRowNumber!: number
  @ApiProperty() reason!: string
}

export class SeaExpressBillImportResultDto {
  @ApiProperty() fileName!: string
  @ApiProperty({ type: 'integer' }) lineCount!: number
  @ApiProperty({ type: 'integer' }) matched!: number
  @ApiProperty({ type: 'integer' }) created!: number
  @ApiProperty({ type: 'integer' }) overwritten!: number
  @ApiProperty({ type: [SeaExpressBillRejectedRowDto] }) readonly rejected!: readonly SeaExpressBillRejectedRowDto[]
}

/** 手工补全/覆盖账单字段：字段缺省表示不修改，显式 null 表示清空。 */
export class SeaExpressRowUpdateDto {
  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) version!: number

  @ApiPropertyOptional({ type: 'string', format: 'date', nullable: true })
  @IsOptional() @IsString() loadingDate?: string | null

  @ApiPropertyOptional({ maxLength: 64 })
  @IsOptional() @IsString() @MaxLength(64) transportMode?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.receipt, nullable: true })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.receipt) warehouseReceiptReference?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.carrierMark, nullable: true })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.carrierMark) carrierMarkText?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.goodsName, nullable: true })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.goodsName) goodsName?: string | null

  @ApiPropertyOptional({ type: 'integer', nullable: true })
  @IsOptional() @IsInt() @Min(0) packageCount?: number | null

  @ApiPropertyOptional({ type: 'string', nullable: true })
  @IsOptional() @IsString() grossWeightKg?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.dimensions, nullable: true })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.dimensions) dimensionsRaw?: string | null

  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() unitPriceAmount?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() volumeCai?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() freightAmountCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() taxAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() oversizeAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() codAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() codHandlingAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() deliveryFeeCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() payableNetAmountCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) @IsOptional() @IsString() billEmbeddedRate?: string | null

  @ApiPropertyOptional({ maxLength: 2000, nullable: true })
  @IsOptional() @IsString() @MaxLength(2000) recipientInfoRaw?: string | null
}

export class SeaExpressLinkRowDto {
  @ApiPropertyOptional({ format: 'uuid', description: '货件 id；与 shipmentNo 至少填一个。' })
  @IsOptional() @IsUUID('4') shipmentId?: string

  @ApiPropertyOptional({ maxLength: 64, description: '货件编号；财务通常按编号关联。' })
  @IsOptional() @IsString() @MaxLength(64) shipmentNo?: string

  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) version!: number
}

export const SEA_EXPRESS_RATE_SOURCES = ['EMBEDDED', 'SYSTEM', 'MANUAL'] as const
export type SeaExpressRateSourceValue = (typeof SEA_EXPRESS_RATE_SOURCES)[number]

export class SeaExpressShipmentCandidateQueryDto {
  @ApiProperty({ minLength: 1, maxLength: 64, description: '货件编号、销售单号、客户名或客户电话。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(64) keyword!: string
}

export class SeaExpressShipmentCandidateDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'string', nullable: true }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) customerName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) recipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseValue!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true }) dispatchedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true }) deliveredAt!: string | null
  @ApiProperty({ enum: ['SLH', 'YOUJI'], nullable: true }) seaExpressVendor!: 'SLH' | 'YOUJI' | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true }) seaExpressRowId!: string | null
  @ApiProperty({ type: 'string', nullable: true }) seaExpressRowStatus!: string | null
}

export class SeaExpressSettleDto {
  @ApiProperty({ enum: SEA_EXPRESS_RATE_SOURCES, description: '默认账单内嵌汇率，可改选系统汇率或手动输入。' })
  @IsIn(SEA_EXPRESS_RATE_SOURCES) rateSource!: SeaExpressRateSourceValue

  @ApiPropertyOptional({ type: 'string', example: '4.8000', description: '手动汇率；rateSource=MANUAL 时必填。' })
  @IsOptional() @IsString() @MaxLength(32) rate?: string

  @ApiProperty({ maxLength: 128, description: '客户端幂等键；同一行重复提交返回原结算结果。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(128) requestKey!: string

  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) version!: number
}

export class SeaExpressReverseDto {
  @ApiProperty({ maxLength: 500 }) @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(500) reason!: string
  @ApiProperty({ maxLength: 128 }) @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(128) requestKey!: string
}

export class SeaExpressSettleResultDto {
  @ApiProperty({ type: SeaExpressRowDto }) row!: SeaExpressRowDto
  @ApiProperty({ type: 'string', nullable: true }) settlementAmountCny!: string | null
  @ApiProperty({ type: 'string' }) settlementRate!: string
}
