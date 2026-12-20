import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsArray,
  ArrayMaxSize,
  ArrayMinSize,
  IsEnum,
  IsDefined,
  IsIn,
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
  PurchaseOrderPaymentType,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

export class PurchaseOrderReviewRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '审核前已生成并预览的采购单图片草稿', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  imageDraftId!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, required: false, description: '原因说明。', example: '示例原因' })
  @ValidateIf((_object: unknown, value: unknown) => value !== undefined)
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason?: string
}

export class PurchaseOrderPrepareReviewShippingMarksRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number
}

export class PurchaseOrderStatusRequestDto {
  @ApiProperty({ enum: ['CANCELLED'], description: '至状态。可选值：CANCELLED=已取消。', example: 'CANCELLED' })
  @IsIn(['CANCELLED'])
  toStatus!: 'CANCELLED'

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason?: string | null
}

export class PurchaseOrderRejectRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '驳回修改要求，必填并写入状态历史', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string
}

export class PurchaseOrderFulfillmentStatusRequestDto {
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '至状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  @IsEnum(PurchaseOrderFulfillmentStatus)
  toStatus!: PurchaseOrderFulfillmentStatus

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason?: string | null
}

export class PurchaseOrderPaymentVoucherInputDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  mediaAssetId!: string
}

export class PurchaseOrderPaymentRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '收款人账户标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') recipientAccountId!: string
  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '收款人资料版本。', example: 1 }) @IsInt() @Min(1) @Max(Number.MAX_SAFE_INTEGER) recipientProfileVersion!: number

  @ApiProperty({ enum: PurchaseOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；BALANCE=余额；OTHER=其他。', example: 'DEPOSIT' })
  @IsEnum(PurchaseOrderPaymentType)
  paymentType!: PurchaseOrderPaymentType

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '金额。', example: '3680.00' })
  @Matches(AMOUNT_PATTERN)
  amount!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  @IsString()
  paidAt!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '付款方式。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  paymentMethod!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false, description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  remark?: string | null

  @ApiProperty({
    type: () => PurchaseOrderPaymentVoucherInputDto,
  })
  @IsDefined()
  @ValidateNested()
  @Type(() => PurchaseOrderPaymentVoucherInputDto)
  voucher!: PurchaseOrderPaymentVoucherInputDto
}

export class PurchaseOrderPaymentVoidRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string
}

export class PurchaseOrderAmountRevisionLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  lineId!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    pattern: AMOUNT_PATTERN.source,
    description: '新的实际采购单价，数量保持不变。',
  })
  @Matches(AMOUNT_PATTERN)
  actualUnitPriceAmount!: string
}

export class PurchaseOrderAmountRevisionRequestDto {
  @ApiProperty({
    description: '客户端读取到的版本号，用于乐观锁校验。',
    example: 1,
    type: 'integer',
    minimum: 1,
    maximum: Number.MAX_SAFE_INTEGER,
  })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500 , description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    pattern: AMOUNT_PATTERN.source,
    description: '修改后的定金；尾款由总价减定金计算。',
  })
  @Matches(AMOUNT_PATTERN)
  depositDueAmount!: string

  @ApiProperty({
    type: [PurchaseOrderAmountRevisionLineDto],
    minItems: 1,
    maxItems: 1000,
    description: '必须覆盖该采购单全部采购行，数量不可修改。',
  })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ValidateNested({ each: true })
  @Type(() => PurchaseOrderAmountRevisionLineDto)
  lines!: PurchaseOrderAmountRevisionLineDto[]
}
