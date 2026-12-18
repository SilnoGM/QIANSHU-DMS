import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator'

import {
  ADVERTISING_ACCOUNT_TEXT_MAX_LENGTH,
  ADVERTISING_ACCOUNT_TYPE_VALUES,
  ADVERTISING_RECHARGE_CURRENCY_VALUES,
  ADVERTISING_RECHARGE_REASON_MAX_LENGTH,
  ADVERTISING_RECHARGE_REMARK_MAX_LENGTH,
  ADVERTISING_RECHARGE_STATUS_FILTER_VALUES,
  ADVERTISING_RECHARGE_STATUS_VALUES,
  type AdvertisingAccountTypeValue,
  type AdvertisingRechargeCurrencyValue,
  type AdvertisingRechargeStatusFilterValue,
  type AdvertisingRechargeStatusValue,
} from './advertising-recharge.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const NON_BLANK_PATTERN = /\S/u

export class AdvertisingRechargeIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class CreateAdvertisingRechargeDto {
  @ApiProperty({ enum: ADVERTISING_ACCOUNT_TYPE_VALUES, description: '个人户必须上传收款二维码，非个人户不接受该字段。', example: 'PERSONAL' })
  @IsIn(ADVERTISING_ACCOUNT_TYPE_VALUES) accountType!: AdvertisingAccountTypeValue

  @ApiProperty({ maxLength: ADVERTISING_ACCOUNT_TEXT_MAX_LENGTH, example: '千树-美国投放户', description: '广告账户名称。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(ADVERTISING_ACCOUNT_TEXT_MAX_LENGTH) adAccountName!: string

  @ApiProperty({ maxLength: ADVERTISING_ACCOUNT_TEXT_MAX_LENGTH, example: 'act_1234567890', description: '广告账户编号。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(ADVERTISING_ACCOUNT_TEXT_MAX_LENGTH) adAccountNo!: string

  @ApiProperty({
    type: 'string',
    pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$',
    example: '500.00',
    description: '计划充值金额，必须大于 0，最多两位小数。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) rechargeAmount!: string

  @ApiPropertyOptional({ enum: ADVERTISING_RECHARGE_CURRENCY_VALUES, default: 'USD', description: '充值金额币种，缺省美元。', example: 'CNY' })
  @IsOptional() @IsIn(ADVERTISING_RECHARGE_CURRENCY_VALUES) rechargeCurrency?: AdvertisingRechargeCurrencyValue

  @ApiPropertyOptional({ format: 'uuid', description: '个人户收款二维码媒体资产 id，由二维码上传接口返回。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') paymentQrMediaAssetId?: string

  @ApiPropertyOptional({ maxLength: ADVERTISING_RECHARGE_REMARK_MAX_LENGTH, description: '业务备注。', example: '示例备注' })
  @IsOptional() @IsString() @MaxLength(ADVERTISING_RECHARGE_REMARK_MAX_LENGTH) remark?: string
}

export class AdvertisingRechargeVersionDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的申请版本号。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class RejectAdvertisingRechargeDto extends AdvertisingRechargeVersionDto {
  @ApiProperty({ maxLength: ADVERTISING_RECHARGE_REASON_MAX_LENGTH, description: '驳回原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(ADVERTISING_RECHARGE_REASON_MAX_LENGTH) reason!: string
}

export class VoidAdvertisingRechargeDto extends AdvertisingRechargeVersionDto {
  @ApiProperty({ maxLength: ADVERTISING_RECHARGE_REASON_MAX_LENGTH, description: '作废原因，必填；资金批次按原金额整单冲正。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(ADVERTISING_RECHARGE_REASON_MAX_LENGTH) reason!: string
}

/**
 * 非个人户补付款码：超管上传付款码后申请转入待付款。
 * 二维码只允许回填一次，重复提交由服务端按 409 拒绝。
 */
export class SupplementAdvertisingRechargePaymentCodeDto extends AdvertisingRechargeVersionDto {
  @ApiProperty({ format: 'uuid', description: '超级管理员补传的付款码媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') paymentQrMediaAssetId!: string
}

export class PayAdvertisingRechargeDto extends AdvertisingRechargeVersionDto {  @ApiProperty({
    type: 'string',
    pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$',
    example: '3680.00',
    description: '财务实际支付的 CNY 金额，按申请人分成比例分摊到个人与公司账户。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) paymentAmountCny!: string

  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') paymentProofMediaAssetId!: string
}

export class AdvertisingRechargeListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: ADVERTISING_RECHARGE_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(ADVERTISING_RECHARGE_STATUS_FILTER_VALUES) status?: AdvertisingRechargeStatusFilterValue
  @ApiPropertyOptional({ maxLength: 128, description: '按单号、广告账户名称或广告账户编号查询；财务列表还可按申请人姓名查询。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(128) keyword?: string
}

export class AdvertisingRechargeMediaDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '上传时的展示文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) uploadedAt!: string
}

export class AdvertisingRechargePersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}

export class AdvertisingRechargePaymentDto {
  @ApiProperty({ type: 'string', description: '财务实付人民币金额。', example: '3680.00' }) amountCny!: string
  @ApiProperty({ type: AdvertisingRechargeMediaDto }) proof!: AdvertisingRechargeMediaDto
  @ApiProperty({ type: 'string', description: '付款时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string
  @ApiProperty({ type: AdvertisingRechargePersonDto }) paidBy!: AdvertisingRechargePersonDto
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金批次号。', example: 'EXAMPLE-001' }) fundPostingBatchNo!: string | null
}

export class AdvertisingRechargeRejectDto {
  @ApiProperty({ type: 'string', description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) reviewedAt!: string
  @ApiProperty({ type: AdvertisingRechargePersonDto }) reviewedBy!: AdvertisingRechargePersonDto
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
}

export class AdvertisingRechargeVoidDto {
  @ApiProperty({ type: 'string', description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) voidedAt!: string
  @ApiProperty({ type: AdvertisingRechargePersonDto }) voidedBy!: AdvertisingRechargePersonDto
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。', example: 'EXAMPLE-001' }) reversalBatchNo!: string | null
}

export class AdvertisingRechargeDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；所有写操作必须回传。', example: 1 }) version!: number
  @ApiProperty({ description: '充值编号。', example: 'EXAMPLE-001' }) rechargeNo!: string
  @ApiProperty({ enum: ADVERTISING_RECHARGE_STATUS_VALUES, description: '当前状态。可选值：PENDING=待处理；PENDING_PAYMENT_CODE=待处理付款编码；PAID=已付；REJECTED=已驳回；WITHDRAWN=已撤回；VOIDED=已作废。', example: 'PENDING' }) status!: AdvertisingRechargeStatusValue
  @ApiProperty({ enum: ADVERTISING_ACCOUNT_TYPE_VALUES, description: '账户类型。可选值：PERSONAL=个人；NON_PERSONAL=非个人。', example: 'PERSONAL' }) accountType!: AdvertisingAccountTypeValue
  @ApiProperty({ description: '广告账户名称。', example: '示例名称' }) adAccountName!: string
  @ApiProperty({ description: '广告账户编号。', example: 'EXAMPLE-001' }) adAccountNo!: string
  @ApiProperty({ type: 'string', description: '充值金额。', example: '3680.00' }) rechargeAmount!: string
  @ApiProperty({ enum: ADVERTISING_RECHARGE_CURRENCY_VALUES, description: '充值币种。可选值：CNY=人民币；USD=USD。', example: 'CNY' }) rechargeCurrency!: AdvertisingRechargeCurrencyValue
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ type: AdvertisingRechargePersonDto }) applicant!: AdvertisingRechargePersonDto
  @ApiProperty({ type: 'string', description: '提交时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiPropertyOptional({ type: AdvertisingRechargeMediaDto, nullable: true, description: '付款二维码。' }) paymentQr!: AdvertisingRechargeMediaDto | null
  @ApiPropertyOptional({ type: AdvertisingRechargePaymentDto, nullable: true, description: '付款。' }) payment!: AdvertisingRechargePaymentDto | null
  @ApiPropertyOptional({ type: AdvertisingRechargeRejectDto, nullable: true, description: '驳回。' }) reject!: AdvertisingRechargeRejectDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已撤回时间。', example: '2026-12-01T08:00:00.000Z' }) withdrawnAt!: string | null
  @ApiPropertyOptional({ type: AdvertisingRechargeVoidDto, nullable: true, description: '作废。' }) void!: AdvertisingRechargeVoidDto | null
}

export class AdvertisingRechargeStatusCountDto {
  @ApiProperty({ enum: ADVERTISING_RECHARGE_STATUS_VALUES, description: '当前状态。可选值：PENDING=待处理；PENDING_PAYMENT_CODE=待处理付款编码；PAID=已付；REJECTED=已驳回；WITHDRAWN=已撤回；VOIDED=已作废。', example: 'PENDING' }) status!: AdvertisingRechargeStatusValue
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class AdvertisingRechargePageDto {
  @ApiProperty({ type: [AdvertisingRechargeDto], description: '当前页数据列表。' }) items!: AdvertisingRechargeDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({
    type: [AdvertisingRechargeStatusCountDto],
    description: '同一数据范围下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: AdvertisingRechargeStatusCountDto[]
}

export class AdvertisingRechargeMediaUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示文件名。', example: 'example.png' }) fileName!: string
}
