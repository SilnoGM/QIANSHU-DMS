import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsDefined,
  IsInt,
  IsIn,
  Min,
  IsEnum,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  ValidateNested,
} from 'class-validator'

import {
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentType,
  SalesOrderStatus,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

/**
 * 收款申请可提交的类型：COD_BALANCE 是代收回填收款专用（由账单结算产生），
 * 不开放给人工申请；枚举加值不会自动放宽这道口子。
 */
const SUBMITTABLE_PAYMENT_TYPES = [
  SalesOrderPaymentType.DEPOSIT,
  SalesOrderPaymentType.PROGRESS,
  SalesOrderPaymentType.INVOICE_TAX,
  SalesOrderPaymentType.BALANCE,
  SalesOrderPaymentType.OTHER,
] as const

export class SalesOrderStatusRequestDto {
  @ApiProperty({ enum: SalesOrderStatus, description: '至状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' })
  @IsEnum(SalesOrderStatus)
  toStatus!: SalesOrderStatus

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string | null
}

export class SalesOrderFulfillmentStatusRequestDto {
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '至状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  @IsEnum(SalesOrderFulfillmentStatus)
  toStatus!: SalesOrderFulfillmentStatus

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '原因说明。', example: '示例原因' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string | null
}

export class SalesOrderPaymentTermsRequestDto {
  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '约定合计金额。', example: '3680.00' })
  @Matches(AMOUNT_PATTERN)
  agreedTotalAmount!: string

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '定金应付金额。', example: '3680.00' })
  @Matches(AMOUNT_PATTERN)
  depositDueAmount!: string

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '余额应付金额。', example: '3680.00' })
  @Matches(AMOUNT_PATTERN)
  balanceDueAmount!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string
}

export class SalesOrderPaymentVoucherInputDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  mediaAssetId!: string
}

export class SalesOrderPaymentRequestDto {
  @ApiProperty({ enum: SUBMITTABLE_PAYMENT_TYPES, description: '付款类型。可选值：DEPOSIT=定金；PROGRESS=进度；INVOICE_TAX=开票税；BALANCE=余额；OTHER=其他。', example: 'DEPOSIT' })
  @IsIn(SUBMITTABLE_PAYMENT_TYPES)
  paymentType!: SalesOrderPaymentType

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '金额。', example: '3680.00' })
  @Matches(AMOUNT_PATTERN)
  amount!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已收时间。', example: '2026-12-01T08:00:00.000Z' })
  @IsString()
  receivedAt!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '付款方式。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  paymentMethod!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  remark!: string | null

  @ApiProperty({ type: () => SalesOrderPaymentVoucherInputDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => SalesOrderPaymentVoucherInputDto)
  voucher!: SalesOrderPaymentVoucherInputDto
}

export class SalesOrderPaymentVoidRequestDto {
  @ApiProperty({ minimum: 1 , description: '期望订单版本。', example: 1 })
  @IsInt()
  @Min(1)
  expectedOrderVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500 , description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string
}
