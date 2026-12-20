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
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class OperatingMiscExpenseItemDto {
  @ApiProperty({ format: 'uuid', description: '结算对象用户 id。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') userId!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    pattern: AMOUNT_PATTERN.source,
    description: '该结算对象的结算金额（CNY），两位小数，必须大于 0。',
  })
  @IsString() @Matches(AMOUNT_PATTERN) amount!: string
}

export class CreateOperatingMiscExpenseDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES, description: '杂费类别；除「其他」外结算方式由服务端派生。', example: 'AD_ACCOUNT_OPENING' })
  @IsIn(OPERATING_MISC_EXPENSE_CATEGORY_VALUES) category!: OperatingMiscExpenseCategoryValue

  @ApiPropertyOptional({
    example: 'USER_COMPANY_SHARE',
    enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES,
    description: '仅「其他」类别必填；非「其他」类别传入会被拒绝。',
  })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES)
  settlementMode?: OperatingMiscExpenseSettlementModeValue

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source, description: '结算金额合计（CNY），两位小数，必须大于 0。', example: '3680.00' })
  @IsString() @Matches(AMOUNT_PATTERN) totalAmountCny!: string

  @ApiPropertyOptional({ maxLength: OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH, description: '备注，选填，最长 500 字。', example: '示例备注' })
  @IsOptional() @IsString() @MaxLength(OPERATING_MISC_EXPENSE_REMARK_MAX_LENGTH) remark?: string

  @ApiProperty({ format: 'uuid', description: '财务上传并预览后的付款截图媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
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
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的记录版本号。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number

  @ApiProperty({ maxLength: OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH, description: '作废原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @MaxLength(OPERATING_MISC_EXPENSE_REASON_MAX_LENGTH) reason!: string
}

export class OperatingMiscExpenseListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_STATUS_FILTER_VALUES) status?: OperatingMiscExpenseStatusFilterValue
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES, description: '按杂费类别筛选。可选值：AD_ACCOUNT_OPENING=广告开户；ACCOUNT_PAGE_BM_LINE=个号/主页/BM/LINE；UNBAN_CERTIFICATION=解封解限认证；REPAIR=维修费；RENT_PROPERTY=房租物业；UTILITY_AIRCON_HEAT=水电空调暖气；OFFICE_DRINKING_WATER=办公室饮用水；PUBLIC_VPN=公共VPN；TAIWAN_ACCOUNT_TRANSFER=台湾账户转账；MACHINE_VIEWING_SHARED=展机看机均摊；DMS_DEVELOPMENT_MAINTENANCE=千树DMS开发维护；OTHER=其他。', example: 'AD_ACCOUNT_OPENING' })
  @IsOptional() @IsIn(OPERATING_MISC_EXPENSE_CATEGORY_VALUES) category?: OperatingMiscExpenseCategoryValue
  @ApiPropertyOptional({ maxLength: 128, description: '按单号、备注、录入人或结算对象姓名查询。', example: '示例文本' })
  @IsOptional() @IsString() @MaxLength(128) keyword?: string
}

export class OperatingMiscExpensePersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}

export class OperatingMiscExpenseMediaDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'string', description: '上传时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) uploadedAt!: string
}

export class OperatingMiscExpenseAllocationDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) user!: OperatingMiscExpensePersonDto
  @ApiProperty({ type: 'string', description: '该结算对象的结算金额（CNY）。', example: '3680.00' }) amount!: string
  @ApiProperty({ description: '资金批次号。', example: 'EXAMPLE-001' }) fundPostingBatchNo!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。', example: 'EXAMPLE-001' }) fundReversalBatchNo!: string | null
}

export class OperatingMiscExpenseCompanyPostingDto {
  @ApiProperty({ type: 'string', description: '公司全担的资金金额（CNY）。', example: '3680.00' }) amount!: string
  @ApiProperty({ description: '资金批次号。', example: 'EXAMPLE-001' }) fundPostingBatchNo!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '冲正资金批次号。', example: 'EXAMPLE-001' }) fundReversalBatchNo!: string | null
}

export class OperatingMiscExpenseVoidDto {
  @ApiProperty({ type: 'string', description: '作废时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) voidedAt!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) voidedBy!: OperatingMiscExpensePersonDto
  @ApiProperty({ description: '原因说明。', example: '示例原因' }) reason!: string
  @ApiProperty({ type: [String], description: '全部冲正资金批次号。', example: ["示例文本"] }) reversalBatchNos!: string[]
}

export class OperatingMiscExpenseDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；所有写操作必须回传。', example: 1 }) version!: number
  @ApiProperty({ description: '费用编号。', example: 'EXAMPLE-001' }) expenseNo!: string
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_STATUS_VALUES, description: '当前状态。可选值：POSTED=已入账；VOIDED=已作废。', example: 'POSTED' }) status!: OperatingMiscExpenseStatusValue
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES, description: '分类。可选值：AD_ACCOUNT_OPENING=广告开户；ACCOUNT_PAGE_BM_LINE=个号/主页/BM/LINE；UNBAN_CERTIFICATION=解封解限认证；REPAIR=维修费；RENT_PROPERTY=房租物业；UTILITY_AIRCON_HEAT=水电空调暖气；OFFICE_DRINKING_WATER=办公室饮用水；PUBLIC_VPN=公共VPN；TAIWAN_ACCOUNT_TRANSFER=台湾账户转账；MACHINE_VIEWING_SHARED=展机看机均摊；DMS_DEVELOPMENT_MAINTENANCE=千树DMS开发维护；OTHER=其他。', example: 'AD_ACCOUNT_OPENING' }) category!: OperatingMiscExpenseCategoryValue
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES, description: '结算模式。可选值：USER_COMPANY_SHARE=用户公司分成；COMPANY_FULL=公司完整；USER_FULL=用户完整。', example: 'USER_COMPANY_SHARE' }) settlementMode!: OperatingMiscExpenseSettlementModeValue
  @ApiProperty({ type: 'string', description: '结算金额（CNY）。', example: '3680.00' }) totalAmountCny!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ type: 'string', description: '录入时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiProperty({ type: OperatingMiscExpensePersonDto }) submittedBy!: OperatingMiscExpensePersonDto
  @ApiProperty({ type: OperatingMiscExpenseMediaDto }) paymentProof!: OperatingMiscExpenseMediaDto
  @ApiProperty({ type: [OperatingMiscExpenseAllocationDto], description: '按比例/用户全担时的结算对象明细；公司全担为空。' })
  allocations!: OperatingMiscExpenseAllocationDto[]
  @ApiPropertyOptional({ type: OperatingMiscExpenseCompanyPostingDto, nullable: true, description: '公司全担时的整笔公司账户批次。' })
  companyPosting!: OperatingMiscExpenseCompanyPostingDto | null
  @ApiPropertyOptional({ type: OperatingMiscExpenseVoidDto, nullable: true, description: '作废。' }) void!: OperatingMiscExpenseVoidDto | null
}

export class OperatingMiscExpenseStatusCountDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_STATUS_VALUES, description: '当前状态。可选值：POSTED=已入账；VOIDED=已作废。', example: 'POSTED' }) status!: OperatingMiscExpenseStatusValue
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class OperatingMiscExpensePageDto {
  @ApiProperty({ type: [OperatingMiscExpenseDto], description: '当前页数据列表。' }) items!: OperatingMiscExpenseDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({
    type: [OperatingMiscExpenseStatusCountDto],
    description: '同一筛选条件（不含状态）下的各状态数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: OperatingMiscExpenseStatusCountDto[]
}

export class OperatingMiscExpenseMediaUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '自动生成的展示文件名。', example: 'example.png' }) fileName!: string
}

export class OperatingMiscExpenseCategoryOptionDto {
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_CATEGORY_VALUES, description: '字段值。可选值：AD_ACCOUNT_OPENING=广告开户；ACCOUNT_PAGE_BM_LINE=个号/主页/BM/LINE；UNBAN_CERTIFICATION=解封解限认证；REPAIR=维修费；RENT_PROPERTY=房租物业；UTILITY_AIRCON_HEAT=水电空调暖气；OFFICE_DRINKING_WATER=办公室饮用水；PUBLIC_VPN=公共VPN；TAIWAN_ACCOUNT_TRANSFER=台湾账户转账；MACHINE_VIEWING_SHARED=展机看机均摊；DMS_DEVELOPMENT_MAINTENANCE=千树DMS开发维护；OTHER=其他。', example: 'AD_ACCOUNT_OPENING' }) value!: OperatingMiscExpenseCategoryValue
  @ApiPropertyOptional({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES, nullable: true, description: '固定结算方式；「其他」为 null。', example: 'USER_COMPANY_SHARE' })
  settlementMode!: OperatingMiscExpenseSettlementModeValue | null
}

export class OperatingMiscExpenseUserCandidateDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '登录用户名。', example: 'example_user' }) username!: string
  @ApiProperty({ description: '展示名称。', example: '示例名称' }) displayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金账户当前用户分成比例（两位小数）；未开户为 null。', example: '3680.00' })
  userShareRate!: string | null
  @ApiProperty({ description: '是否可作为结算对象（已开户且有有效分成比例）。', example: true }) selectable!: boolean
  @ApiPropertyOptional({
    example: 'FUND_ACCOUNT_MISSING',
    type: 'string',
    nullable: true,
    enum: ['FUND_ACCOUNT_MISSING', 'SHARE_RATE_MISSING'],
    description: '不可选原因；可选时为 null。',
  })
  unavailableReason!: 'FUND_ACCOUNT_MISSING' | 'SHARE_RATE_MISSING' | null
}

export class OperatingMiscExpenseOptionsDto {
  @ApiProperty({ type: [OperatingMiscExpenseCategoryOptionDto], description: '分类。' }) categories!: OperatingMiscExpenseCategoryOptionDto[]
  @ApiProperty({ enum: OPERATING_MISC_EXPENSE_SETTLEMENT_MODE_VALUES, isArray: true, description: '「其他」类别可选的三种结算方式。', example: ["USER_COMPANY_SHARE"] })
  otherSettlementModes!: OperatingMiscExpenseSettlementModeValue[]
  @ApiProperty({ type: [OperatingMiscExpenseUserCandidateDto], description: '用户候选。' }) userCandidates!: OperatingMiscExpenseUserCandidateDto[]
}
