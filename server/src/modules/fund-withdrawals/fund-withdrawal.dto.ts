import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, MaxLength, Min } from 'class-validator'
import {
  FUND_WITHDRAWAL_STATUS_FILTER_VALUES,
  FUND_WITHDRAWAL_STATUS_VALUES,
  type FundWithdrawalStatusFilterValue,
  type FundWithdrawalStatusValue,
} from './fund-withdrawal.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const NON_BLANK_PATTERN = /\S/u

export class FundWithdrawalIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class CreateFundWithdrawalDto {
  @ApiProperty({
    type: 'string',
    pattern: '^(?:0|[1-9]\\d{0,27})(?:\\.\\d{1,2})?$',
    example: '100.00',
    description: '人民币金额，必须大于 0，最多两位小数。账户允许负余额，不做余额下限校验。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) amount!: string
}

export class RejectFundWithdrawalDto {
  @ApiProperty({ maxLength: 500, description: '拒绝原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(500) reason!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的申请版本号。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class ApproveFundWithdrawalDto {
  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') paymentProofMediaAssetId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class FundWithdrawalListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: FUND_WITHDRAWAL_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(FUND_WITHDRAWAL_STATUS_FILTER_VALUES) status?: FundWithdrawalStatusFilterValue
}

export class FundWithdrawalProofDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示名：用户展示名-提款{金额}元-YYYYMMDD。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) uploadedAt!: string
}

export class FundWithdrawalDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；审批写操作必须回传。', example: 1 }) version!: number
  @ApiProperty({ description: '提现编号。', example: 'EXAMPLE-001' }) withdrawalNo!: string
  @ApiProperty({ format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) userId!: string
  @ApiProperty({ description: '申请人名称。', example: '示例名称' }) applicantName!: string
  @ApiProperty({ description: '申请人用户名。', example: '示例名称' }) applicantUsername!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '申请人头像地址。', example: '/api/example/content' }) applicantAvatarUrl!: string | null
  @ApiProperty({ type: 'string', description: '金额。', example: '3680.00' }) amount!: string
  @ApiProperty({ description: '币种编码。', example: '示例文本' }) currency!: string
  @ApiProperty({ enum: FUND_WITHDRAWAL_STATUS_VALUES, description: '当前状态。可选值：PENDING=待处理；APPROVED=已通过；REJECTED=已驳回。', example: 'PENDING' }) status!: FundWithdrawalStatusValue
  @ApiProperty({ type: 'string', description: '申请人账户当前余额（人民币，允许为负），仅展示，不参与审批判断。', example: '3680.00' }) accountBalance!: string
  @ApiProperty({ type: 'string', description: '提交时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) reviewedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '审核人名称。', example: '示例名称' }) reviewerName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '审核人头像地址。', example: '/api/example/content' }) reviewerAvatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '驳回原因。', example: '示例原因' }) rejectReason!: string | null
  @ApiPropertyOptional({ type: FundWithdrawalProofDto, nullable: true, description: '付款凭证。' }) paymentProof!: FundWithdrawalProofDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金入账批次编号。', example: 'EXAMPLE-001' }) fundPostingBatchNo!: string | null
}

export class FundWithdrawalStatusCountDto {
  @ApiProperty({ enum: FUND_WITHDRAWAL_STATUS_VALUES, description: '当前状态。可选值：PENDING=待处理；APPROVED=已通过；REJECTED=已驳回。', example: 'PENDING' }) status!: FundWithdrawalStatusValue
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class FundWithdrawalPageDto {
  @ApiProperty({ type: [FundWithdrawalDto], description: '当前页数据列表。' }) items!: FundWithdrawalDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({
    type: [FundWithdrawalStatusCountDto],
    description: '同一数据范围与筛选下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: FundWithdrawalStatusCountDto[]
}

export class FundWithdrawalProofUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示名。', example: 'example.png' }) fileName!: string
}
