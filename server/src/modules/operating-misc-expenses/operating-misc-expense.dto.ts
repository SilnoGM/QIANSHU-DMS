import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsArray,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator'

import {
  OPERATING_MISC_EXPENSE_CATEGORY_VALUES,
  OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH,
  OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH,
  OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
  OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES,
  OPERATING_MISC_EXPENSE_STATUS_VALUES,
  type OperatingMiscExpenseCategoryValue,
  type OperatingMiscExpenseSettlementModeValue,
  type OperatingMiscExpenseStatusFilterValue,
  type OperatingMiscExpenseStatusValue,
} from './operating-misc-expense.contract'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$/u
const NON_BLANK_PATTERN = /\S/u

export class OperatingMiscExpenseIdDto {
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') id!: string
}

export class OperatingMiscExpenseItemDto {
  @ApiProperty({ format: 'uuid', description: '结算对象用户 id。' })
  @IsUUID('4') userId!: string

  @ApiProperty({
    type: 'string',
    pattern: AMOUNT_PATTERN.source,
    description: '该结算对象的结算金额（CNY），两位小数，必须大于 0。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) amount!: string
}

export class CreateOperatingMiscExpenseDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES, description: '杂费类别；除「其他」外结算方式由服务端派生。' })
  @IsIn(OPERATING_MISC_EXPENSE_CATEGORY_VALUES) category!: OperatingMiscExpenseCategoryValue

  @ApiPropertyOptional({
    enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
    description: '仅「其他」类别必填；非「其他」类别传入会被拒绝。',
  })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES)
  settlementMode?: OperatingMiscExpenseSettlementModeValue

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '结算金额合计（CNY），两位小数，必须大于 0。' })
  @IsString() @Matches(AMOUNT_PATTERN) totalAmountCny!: string

  @ApiPropertyOptional({ maxLength: OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH, description: '备注，选填，最长 500 字。' })
  @IsOptional() @IsString() @MaxLength(OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH) remark?: string

  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。' })
  @IsUUID('4') paymentProofMediaAssetId!: string

  @ApiPropertyOptional({
    type: [OperatingMiscExpenseItemDto],
    description: '结算对象与各自金额；公司全担必须为空或省略，其余结算方式至少一项且合计等于结算金额。',
  })
  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => OperatingMiscExpenseItemDto)
  items?: OperatingMiscExpenseItemDto[]
}

export class VoidOperatingMiscExpenseDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的记录版本号。' })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number

  @ApiProperty({ maxLength: OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH, description: '作废原因，必填。' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH) reason!: string
}

export class OperatingMiscExpenseListQueryDto {
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES, default: 'ALL' })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES) status?: OperatingMiscExpenseStatusFilterValue
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_CATEGORY_VALUES) category?: OperatingMiscExpenseCategoryValue
  @ApiPropertyOptional({ maxLength: 128, description: '按单号、备注、录入人或结算对象姓名查询。' })
  @IsOptional() @IsString() @MaxLength(128) keyword?: string
}

export class OperatingMiscExpensePersonDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() name!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) avatarUrl!: string | null
}

export class OperatingMiscExpenseMediaDto {
  @ApiProperty({ format: 'uuid' }) mediaAssetId!: string
  @ApiProperty() fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。' }) uploadedAt!: string
}

export class OperatingMiscExpenseAllocationDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) user!: OperatingMiscExpensePersonDto
  @ApiProperty({ type: 'string', description: '该结算对象的结算金额（CNY）。' }) amount!: string
  @ApiProperty({ description: '资金批次号。' }) fundPostingBatchNo!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。' }) fundReversalBatchNo!: string | null
}

export class OperatingMiscExpenseCompanyPostingDto {
  @ApiProperty({ type: 'string', description: '公司全担的资金金额（CNY）。' }) amount!: string
  @ApiProperty({ description: '资金批次号。' }) fundPostingBatchNo!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。' }) fundReversalBatchNo!: string | null
}

export class OperatingMiscExpenseVoidDto {
  @ApiProperty({ type: 'string', description: '作废时间，ISO 8601。' }) voidedAt!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) voidedBy!: OperatingMiscExpensePersonDto
  @ApiProperty() reason!: string
  @ApiProperty({ type: [String], description: '全部冲正资金批次号。' }) reversalBatchNos!: string[]
}

export class OperatingMiscExpenseDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；所有写操作必须回传。' }) version!: number
  @ApiProperty() expenseNo!: string
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_STATUS_VALUES }) status!: OperatingMiscExpenseStatusValue
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES }) category!: OperatingMiscExpenseCategoryValue
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES }) settlementMode!: OperatingMiscExpenseSettlementModeValue
  @ApiProperty({ type: 'string', description: '结算金额（CNY）。' }) totalAmountCny!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) remark!: string | null
  @ApiProperty({ type: 'string', description: '录入时间，ISO 8601。' }) submittedAt!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) submittedBy!: OperatingMiscExpensePersonDto
  @ApiProperty({ type: OperatingMiscExpenseMediaDto }) paymentProof!: OperatingMiscExpenseMediaDto
  @ApiProperty({ type: [OperatingMiscExpenseAllocationDto], description: '按比例/用户全担时的结算对象明细；公司全担为空。' })
  allocations!: OperatingMiscExpenseAllocationDto[]
  @ApiPropertyOptional({ type: OperatingMiscExpenseCompanyPostingDto, nullable: true, description: '公司全担时的整笔公司账户批次。' })
  companyPosting!: OperatingMiscExpenseCompanyPostingDto | null
  @ApiPropertyOptional({ type: OperatingMiscExpenseVoidDto, nullable: true }) void!: OperatingMiscExpenseVoidDto | null
}

export class OperatingMiscExpenseStatusCountDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_STATUS_VALUES }) status!: OperatingMiscExpenseStatusValue
  @ApiProperty({ type: 'integer', minimum: 0 }) count!: number
}

export class OperatingMiscExpensePageDto {
  @ApiProperty({ type: [OperatingMiscExpenseDto] }) items!: OperatingMiscExpenseDto[]
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
  @ApiProperty({
    type: [OperatingMiscExpenseStatusCountDto],
    description: '同一筛选条件（不含状态）下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: OperatingMiscExpenseStatusCountDto[]
}

export class OperatingMiscExpenseMediaUploadDto {
  @ApiProperty({ format: 'uuid' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示文件名。' }) fileName!: string
}

export class OperatingMiscExpenseCategoryOptionDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES }) value!: OperatingMiscExpenseCategoryValue
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES, nullable: true, description: '固定结算方式；「其他」为 null。' })
  settlementMode!: OperatingMiscExpenseSettlementModeValue | null
}

export class OperatingMiscExpenseUserCandidateDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() username!: string
  @ApiProperty() displayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) avatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金账户当前用户分成比例（两位小数）；未开户为 null。' })
  userShareRate!: string | null
  @ApiProperty({ description: '是否可作为结算对象（已开户且有有效分成比例）。' }) selectable!: boolean
  @ApiPropertyOptional({
    type: 'string',
    nullable: true,
    enum: ['FUND_ACCOUNT_MISSING', 'SHARE_RATE_MISSING'],
    description: '不可选原因；可选时为 null。',
  })
  unavailableReason!: 'FUND_ACCOUNT_MISSING' | 'SHARE_RATE_MISSING' | null
}

export class OperatingMiscExpenseOptionsDto {
  @ApiProperty({ type: [OperatingMiscExpenseCategoryOptionDto] }) categories!: OperatingMiscExpenseCategoryOptionDto[]
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES, isArray: true, description: '「其他」类别可选的三种结算方式。' })
  otherSettlementModes!: OperatingMiscExpenseSettlementModeValue[]
  @ApiProperty({ type: [OperatingMiscExpenseUserCandidateDto] }) userCandidates!: OperatingMiscExpenseUserCandidateDto[]
}
