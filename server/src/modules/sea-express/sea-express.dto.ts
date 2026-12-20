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
  @ApiProperty({ enum: SEA_EXPRESS_VENDOR_PATHS, description: 'slh=顺联航，youji=优集', example: 'slh' })
  @IsIn(SEA_EXPRESS_VENDOR_PATHS)
  vendor!: SeaExpressVendorPath
}

export class SeaExpressRowIdParamDto extends SeaExpressVendorParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  id!: string
}

export class SeaExpressRowListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SEA_EXPRESS_ROW_STATUS_VALUES, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(SEA_EXPRESS_ROW_STATUS_VALUES) status?: SeaExpressRowStatusValue
  @ApiPropertyOptional({ maxLength: 64, description: '按货件编号、入仓单号、唛头、客户、收件人或品名查询。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(64) keyword?: string
  @ApiPropertyOptional({ maxLength: 64, description: '仓库值。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(64) warehouseValue?: string
}

export class DispatchSeaExpressDto {
  @ApiProperty({ format: 'uuid', description: '到仓货件 id；渠道由货件目的地仓库决定。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  shipmentId!: string

  @ApiPropertyOptional({ type: 'string', example: '12.50', description: '优集必填：出货重量（kg，两位小数）。' })
  @IsOptional() @IsString() @MaxLength(32) grossWeightKg?: string

  @ApiPropertyOptional({ type: 'string', example: '95.00', description: '优集必填：运费（RMB，两位小数）。' })
  @IsOptional() @IsString() @MaxLength(32) freightAmountCny?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.receipt, description: '优集必填：入仓单号。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.receipt) warehouseReceiptReference?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.goodsName, description: '优集必填：货物品名。', example: '示例名称' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.goodsName) goodsName?: string
}

export class VoidSeaExpressDto {
  @ApiProperty({ maxLength: SEA_EXPRESS_TEXT_LIMITS.voidReason, description: '作废原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(SEA_EXPRESS_TEXT_LIMITS.voidReason)
  reason!: string

  @ApiProperty({ minimum: 1, description: '行版本号；并发修改时拒绝覆盖。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1)
  version!: number
}

export class SeaExpressRowDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: ['SLH', 'YOUJI'], description: '渠道。可选值：SLH=顺联航；YOUJI=YOUJI。', example: 'SLH' }) vendor!: 'SLH' | 'YOUJI'
  @ApiProperty({ enum: SEA_EXPRESS_ROW_STATUS_VALUES, description: '当前状态。可选值：DISPATCHED=已发出；BILL_ONLY=账单仅；BILLED=BILLED；SETTLED=已结算；VOID=作废。', example: 'DISPATCHED' }) status!: SeaExpressRowStatusValue
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库值。', example: '示例文本' }) warehouseValue!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库标签。', example: '示例仓库' }) warehouseLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '客户名称。', example: '示例客户' }) customerName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人姓名。', example: '示例收件人' }) recipientName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人电话。', example: '13800000000' }) recipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '出单人显示名称。', example: '示例名称' }) issuerDisplayName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '已发出时间。', example: '2026-12-01T08:00:00.000Z' }) dispatchedAt!: string | null
  @ApiProperty({ description: '运输模式。', example: '示例文本' }) transportMode!: string
  @ApiProperty({ type: 'string', nullable: true, description: '装柜日期。', example: '2026-12-01' }) loadingDate!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '承运商唛头文本。', example: '示例文本' }) carrierMarkText!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '商品名称。', example: '示例名称' }) goodsName!: string | null
  @ApiProperty({ type: 'integer', nullable: true, description: '包装数量。', example: 1 }) packageCount!: number | null
  @ApiProperty({ type: 'string', nullable: true, description: '毛重量千克。', example: '示例文本' }) grossWeightKg!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '尺寸原始。', example: '示例文本' }) dimensionsRaw!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '单位价格金额。', example: '3680.00' }) unitPriceAmount!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '体积材积。', example: '示例文本' }) volumeCai!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '运费金额人民币。', example: '3680.00' }) freightAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '税金额新台币。', example: '3680.00' }) taxAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '超尺寸金额新台币。', example: '3680.00' }) oversizeAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '代收货款处理金额新台币。', example: '3680.00' }) codHandlingAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '交付费用人民币。', example: '3680.00' }) deliveryFeeCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '应付净额金额人民币。', example: '3680.00' }) payableNetAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收款人信息原始。', example: '示例文本' }) recipientInfoRaw!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '账单内嵌比例。', example: '3680.00' }) billEmbeddedRate!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '账单已导入时间。', example: '2026-12-01T08:00:00.000Z' }) billImportedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '已结算时间。', example: '2026-12-01T08:00:00.000Z' }) settledAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) voidedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '作废原因。', example: '示例原因' }) voidReason!: string | null
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', description: '更新时间，ISO 8601 格式。', example: '2026-12-01' }) updatedAt!: string
}

export class SeaExpressStatusCountDto {
  @ApiProperty({ enum: SEA_EXPRESS_ROW_STATUS_VALUES, description: '字段值。可选值：DISPATCHED=已发出；BILL_ONLY=账单仅；BILLED=BILLED；SETTLED=已结算；VOID=作废。', example: 'DISPATCHED' }) value!: SeaExpressRowStatusValue
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class SeaExpressRowPageDto {
  @ApiProperty({ type: [SeaExpressRowDto], description: '当前页数据列表。' }) items!: SeaExpressRowDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: [SeaExpressStatusCountDto], description: '同筛选条件下的各状态数量；与状态筛选无关。' })
  statusCounts!: SeaExpressStatusCountDto[]
}

export class SeaExpressBillRejectedRowDto {
  @ApiProperty({ type: 'integer', description: '来源行编号。', example: 1 }) sourceRowNumber!: number
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
}

export class SeaExpressBillImportResultDto {
  @ApiProperty({ description: '文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'integer', description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ type: 'integer', description: '已匹配。', example: 1 }) matched!: number
  @ApiProperty({ type: 'integer', description: '创建。', example: 1 }) created!: number
  @ApiProperty({ type: 'integer', description: '已覆盖。', example: 1 }) overwritten!: number
  @ApiProperty({ type: [SeaExpressBillRejectedRowDto], description: '已驳回。' }) readonly rejected!: readonly SeaExpressBillRejectedRowDto[]
}

/** 手工补全/覆盖账单字段：字段缺省表示不修改，显式 null 表示清空。 */
export class SeaExpressRowUpdateDto {
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) @IsInt() @Min(1) version!: number

  @ApiPropertyOptional({ type: 'string', format: 'date', nullable: true, description: '装柜日期。', example: '2026-12-01' })
  @IsOptional() @IsString() loadingDate?: string | null

  @ApiPropertyOptional({ maxLength: 64, description: '运输模式。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(64) transportMode?: string

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.receipt, nullable: true, description: '仓库收款参考。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.receipt) warehouseReceiptReference?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.carrierMark, nullable: true, description: '承运商唛头文本。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.carrierMark) carrierMarkText?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.goodsName, nullable: true, description: '商品名称。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.goodsName) goodsName?: string | null

  @ApiPropertyOptional({ type: 'integer', nullable: true, description: '包装数量。', example: 1 })
  @IsOptional() @IsInt() @Min(0) packageCount?: number | null

  @ApiPropertyOptional({ type: 'string', nullable: true, description: '毛重量千克。', example: '示例文本' })
  @IsOptional() @IsString() grossWeightKg?: string | null

  @ApiPropertyOptional({ maxLength: SEA_EXPRESS_TEXT_LIMITS.dimensions, nullable: true, description: '尺寸原始。' })
  @IsOptional() @IsString() @MaxLength(SEA_EXPRESS_TEXT_LIMITS.dimensions) dimensionsRaw?: string | null

  @ApiPropertyOptional({ type: 'string', nullable: true, description: '单位价格金额。', example: '3680.00' }) @IsOptional() @IsString() unitPriceAmount?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '体积材积。', example: '示例文本' }) @IsOptional() @IsString() volumeCai?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '运费金额人民币。', example: '3680.00' }) @IsOptional() @IsString() freightAmountCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '税金额新台币。', example: '3680.00' }) @IsOptional() @IsString() taxAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '超尺寸金额新台币。', example: '3680.00' }) @IsOptional() @IsString() oversizeAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) @IsOptional() @IsString() codAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代收货款处理金额新台币。', example: '3680.00' }) @IsOptional() @IsString() codHandlingAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '交付费用人民币。', example: '3680.00' }) @IsOptional() @IsString() deliveryFeeCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '应付净额金额人民币。', example: '3680.00' }) @IsOptional() @IsString() payableNetAmountCny?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单内嵌比例。', example: '3680.00' }) @IsOptional() @IsString() billEmbeddedRate?: string | null

  @ApiPropertyOptional({ maxLength: 2000, nullable: true, description: '收款人信息原始。' })
  @IsOptional() @IsString() @MaxLength(2000) recipientInfoRaw?: string | null
}

export class SeaExpressLinkRowDto {
  @ApiPropertyOptional({ format: 'uuid', description: '货件 id；与 shipmentNo 至少填一个。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') shipmentId?: string

  @ApiPropertyOptional({ maxLength: 64, description: '货件编号；财务通常按编号关联。', example: 'SH/20261201-0001' })
  @IsOptional() @IsString() @MaxLength(64) shipmentNo?: string

  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) @IsInt() @Min(1) version!: number
}

export const SEA_EXPRESS_RATE_SOURCES = ['EMBEDDED', 'SYSTEM', 'MANUAL'] as const
export type SeaExpressRateSourceValue = (typeof SEA_EXPRESS_RATE_SOURCES)[number]

export class SeaExpressShipmentCandidateQueryDto {
  @ApiProperty({ minLength: 1, maxLength: 64, description: '货件编号、销售单号、客户名或客户电话。', example: '示例文本' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(64) keyword!: string
}

export class SeaExpressShipmentCandidateDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '客户名称。', example: '示例客户' }) customerName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '收件人电话。', example: '13800000000' }) recipientPhone!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库值。', example: '示例文本' }) warehouseValue!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库标签。', example: '示例仓库' }) warehouseLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '已发出时间。', example: '2026-12-01T08:00:00.000Z' }) dispatchedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '已签收时间。', example: '2026-12-01T08:00:00.000Z' }) deliveredAt!: string | null
  @ApiProperty({ enum: ['SLH', 'YOUJI'], nullable: true, description: '海运快运渠道。可选值：SLH=顺联航；YOUJI=YOUJI。', example: 'SLH' }) seaExpressVendor!: 'SLH' | 'YOUJI' | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '海运快运行标识。', example: '00000000-0000-4000-8000-000000000001' }) seaExpressRowId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '海运快运行状态。', example: '示例文本' }) seaExpressRowStatus!: string | null
}

export class SeaExpressSettleDto {
  @ApiProperty({ enum: SEA_EXPRESS_RATE_SOURCES, description: '默认账单内嵌汇率，可改选系统汇率或手动输入。', example: 'EMBEDDED' })
  @IsIn(SEA_EXPRESS_RATE_SOURCES) rateSource!: SeaExpressRateSourceValue

  @ApiPropertyOptional({ type: 'string', example: '4.8000', description: '手动汇率；rateSource=MANUAL 时必填。' })
  @IsOptional() @IsString() @MaxLength(32) rate?: string

  @ApiProperty({ maxLength: 128, description: '客户端幂等键；同一行重复提交返回原结算结果。', example: '示例文本' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(128) requestKey!: string

  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) @IsInt() @Min(1) version!: number
}

export class SeaExpressReverseDto {
  @ApiProperty({ maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(500) reason!: string
  @ApiProperty({ maxLength: 128, description: '申请键。', example: '示例文本' }) @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(128) requestKey!: string
}

export class SeaExpressSettleResultDto {
  @ApiProperty({ type: SeaExpressRowDto }) row!: SeaExpressRowDto
  @ApiProperty({ type: 'string', nullable: true , description: '结算金额人民币。', example: '3680.00' }) settlementAmountCny!: string | null
  @ApiProperty({ type: 'string', description: '结算比例。', example: '3680.00' }) settlementRate!: string
}
