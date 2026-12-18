import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform, Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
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

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  FUND_BUSINESS_SOURCE_SORT_FIELDS,
  FUND_POSTING_TYPE_SORT_FIELDS,
  type FundBusinessSourceSortField,
  type FundConfigurationSortOrder,
  type FundPostingRuleStatus,
  type FundPostingTypeSortField,
} from '../application/fund-configuration.contract'
import {
  FUND_ACCOUNT_TARGETS,
  FUND_ADJUSTMENT_MODES,
  FUND_AMOUNT_SIGN_POLICIES,
  FUND_AMOUNT_STRATEGIES,
  FUND_BUSINESS_CATEGORIES,
  FUND_DIRECTION_POLICIES,
  FUND_RULE_INPUT_MODES,
  type FundAccountTarget,
  type FundAdjustmentMode,
  type FundAmountSignPolicy,
  type FundAmountStrategy,
  type FundBusinessCategory,
  type FundDirectionPolicy,
  type FundRuleInputMode,
} from '../domain'

const MAX_INT32 = 2_147_483_647
const CODE_PATTERN = /^[A-Z][A-Z0-9_]{0,63}$/u

/**
 * HTTP 查询参数均以字符串进入应用。这里只转换严格的 true/false，其他值原样
 * 交给 class-validator 拒绝，避免 Boolean('false') 被误判为 true。
 */
function transformBooleanQueryValue(value: unknown): unknown {
  if (value === 'true') return true
  if (value === 'false') return false
  return value
}

export class FundPostingTypeIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'postingTypeId 必须是有效的 UUID' })
  postingTypeId!: string
}

export class FundBusinessSourceIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '业务来源标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'businessSourceId 必须是有效的 UUID' })
  businessSourceId!: string
}

abstract class FundConfigurationPaginationQueryDto {
  @ApiPropertyOptional({ type: 'integer', minimum: 1, default: 1, description: '页码，从 1 开始。', example: 1 })
  @Type(() => Number)
  @IsInt({ message: 'page 必须是整数' })
  @Min(1, { message: 'page 不能小于 1' })
  page = 1

  @ApiPropertyOptional({
    description: '每页返回条数。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: 100,
    default: 20,
  })
  @Type(() => Number)
  @IsInt({ message: 'pageSize 必须是整数' })
  @Min(1, { message: 'pageSize 不能小于 1' })
  @Max(100, { message: 'pageSize 不能超过 100' })
  pageSize = 20

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '搜索关键词。', example: '示例文本' })
  @ValidateIf((_object: FundConfigurationPaginationQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: 'search 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'search 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'search 不能为空白文本' })
  search?: string
}

export class FundPostingTypeListQueryDto
  extends FundConfigurationPaginationQueryDto {
  @ApiPropertyOptional({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' })
  @ValidateIf((_object: FundPostingTypeListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_BUSINESS_CATEGORIES, {
    message: 'businessCategory 不在白名单内',
  })
  businessCategory?: FundBusinessCategory

  @ApiPropertyOptional({ type: 'boolean', description: '是否启用。', example: true })
  @Transform(({ value }: { value: unknown }) =>
    transformBooleanQueryValue(value),
  )
  @ValidateIf((_object: FundPostingTypeListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsBoolean({ message: 'enabled 必须是布尔值' })
  enabled?: boolean

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: FUND_POSTING_TYPE_SORT_FIELDS,
    default: 'updatedAt',
  })
  @IsIn(FUND_POSTING_TYPE_SORT_FIELDS, { message: 'sortBy 不在白名单内' })
  sortBy: FundPostingTypeSortField = 'updatedAt'

  @ApiPropertyOptional({ type: 'string', enum: ['asc', 'desc'], default: 'desc', description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。', example: 'asc' })
  @IsIn(['asc', 'desc'], { message: 'sortOrder 只允许 asc 或 desc' })
  sortOrder: FundConfigurationSortOrder = 'desc'
}

export class FundBusinessSourceListQueryDto
  extends FundConfigurationPaginationQueryDto {
  @ApiPropertyOptional({ type: 'boolean', description: '是否启用。', example: true })
  @Transform(({ value }: { value: unknown }) =>
    transformBooleanQueryValue(value),
  )
  @ValidateIf((_object: FundBusinessSourceListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsBoolean({ message: 'enabled 必须是布尔值' })
  enabled?: boolean

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: FUND_BUSINESS_SOURCE_SORT_FIELDS,
    default: 'updatedAt',
  })
  @IsIn(FUND_BUSINESS_SOURCE_SORT_FIELDS, { message: 'sortBy 不在白名单内' })
  sortBy: FundBusinessSourceSortField = 'updatedAt'

  @ApiPropertyOptional({ type: 'string', enum: ['asc', 'desc'], default: 'desc', description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。', example: 'asc' })
  @IsIn(['asc', 'desc'], { message: 'sortOrder 只允许 asc 或 desc' })
  sortOrder: FundConfigurationSortOrder = 'desc'
}

export class FundPostingRuleLegRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 8, description: '位置。', example: 1 })
  @IsInt({ message: 'position 必须是整数' })
  @Min(1, { message: 'position 不能小于 1' })
  @Max(8, { message: 'position 不能超过 8' })
  position!: number

  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS, description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  @IsIn(FUND_ACCOUNT_TARGETS, { message: 'accountTarget 不在白名单内' })
  accountTarget!: FundAccountTarget

  @ApiProperty({ type: 'string', enum: FUND_DIRECTION_POLICIES, description: '方向策略。可选值：CREDIT=CREDIT；DEBIT=DEBIT；FOLLOW_AMOUNT_SIGN=金额符号。', example: 'CREDIT' })
  @IsIn(FUND_DIRECTION_POLICIES, {
    message: 'directionPolicy 不在白名单内',
  })
  directionPolicy!: FundDirectionPolicy

  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_STRATEGIES, description: '金额策略。可选值：FULL_AMOUNT=完整金额；USER_SHARE=用户分成；COMPANY_REMAINDER=公司。', example: 'FULL_AMOUNT' })
  @IsIn(FUND_AMOUNT_STRATEGIES, {
    message: 'amountStrategy 不在白名单内',
  })
  amountStrategy!: FundAmountStrategy

  @ApiPropertyOptional({ type: 'string', enum: FUND_ADJUSTMENT_MODES, description: '调整模式。可选值：USER_ONLY=用户仅；USER_AND_COMPANY_BY_SHARE=用户公司人分成。', example: 'USER_ONLY' })
  @IsOptional()
  @IsIn(FUND_ADJUSTMENT_MODES, {
    message: 'adjustmentMode 不在白名单内',
  })
  adjustmentMode?: FundAdjustmentMode
}

abstract class FundPostingTypeProfileRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  @IsString({ message: 'name 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'name 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'name 不能为空白文本' })
  name!: string

  @ApiPropertyOptional({
    description: '业务说明。',
    example: '示例描述',
    type: 'string',
    maxLength: 500,
    nullable: true,
  })
  @ValidateIf((_object: FundPostingTypeProfileRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString({ message: 'description 必须是字符串或 null' })
  @IsUnicodeCodePointLength(0, 500, {
    message: 'description 不能超过 500 个字符',
  })
  description?: string | null
}

export class CreateFundPostingTypeRequestDto
  extends FundPostingTypeProfileRequestDto {
  @ApiProperty({ type: 'string', pattern: CODE_PATTERN.source, description: '业务编码。', example: 'EXAMPLE_CODE' })
  @IsString({ message: 'code 必须是字符串' })
  @Matches(CODE_PATTERN, { message: 'code 格式无效' })
  code!: string

  @ApiProperty({
    description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL。',
    example: 'REVENUE',
    type: 'string',
    enum: FUND_BUSINESS_CATEGORIES.filter(value => value !== 'ADJUSTMENT'),
  })
  @IsIn(FUND_BUSINESS_CATEGORIES.filter(value => value !== 'ADJUSTMENT'), {
    message: 'businessCategory 不允许 ADJUSTMENT',
  })
  businessCategory!: Exclude<FundBusinessCategory, 'ADJUSTMENT'>

  @ApiProperty({ type: 'boolean', description: '需要用户。', example: true })
  @IsBoolean({ message: 'requiresUser 必须是布尔值' })
  requiresUser!: boolean

  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_SIGN_POLICIES, description: '金额符号策略。可选值：POSITIVE_ONLY=仅；NON_ZERO_SIGNED=非已签收。', example: 'POSITIVE_ONLY' })
  @IsIn(FUND_AMOUNT_SIGN_POLICIES, {
    message: 'amountSignPolicy 不在白名单内',
  })
  amountSignPolicy!: FundAmountSignPolicy

  @ApiProperty({ type: () => [FundPostingRuleLegRequestDto], description: '段。' })
  @IsArray({ message: 'legs 必须是数组' })
  @ArrayMinSize(1, { message: 'legs 至少包含一项' })
  @ArrayMaxSize(8, { message: 'legs 不能超过八项' })
  @ValidateNested({ each: true })
  @Type(() => FundPostingRuleLegRequestDto)
  legs!: FundPostingRuleLegRequestDto[]
}

export class UpdateFundPostingTypeRequestDto
  extends FundPostingTypeProfileRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(MAX_INT32, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number
}

export class ReplaceFundDraftRuleRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(MAX_INT32, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number

  @ApiProperty({ type: () => [FundPostingRuleLegRequestDto], description: '段。' })
  @IsArray({ message: 'legs 必须是数组' })
  @ArrayMinSize(1, { message: 'legs 至少包含一项' })
  @ArrayMaxSize(8, { message: 'legs 不能超过八项' })
  @ValidateNested({ each: true })
  @Type(() => FundPostingRuleLegRequestDto)
  legs!: FundPostingRuleLegRequestDto[]
}

export class PublishFundPostingRuleRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '草稿规则版本标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'draftRuleVersionId 必须是有效的 UUID' })
  draftRuleVersionId!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(MAX_INT32, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number
}

export class ChangeFundConfigurationStatusRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(MAX_INT32, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number
}

abstract class FundBusinessSourceProfileRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  @IsString({ message: 'name 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'name 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'name 不能为空白文本' })
  name!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 500, nullable: true, description: '业务说明。', example: '示例描述' })
  @ValidateIf((_object: FundBusinessSourceProfileRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString({ message: 'description 必须是字符串或 null' })
  @IsUnicodeCodePointLength(0, 500, {
    message: 'description 不能超过 500 个字符',
  })
  description?: string | null

  @ApiProperty({
    description: '允许入账类型标识列表。',
    example: ["00000000-0000-4000-8000-000000000001"],
    type: 'array',
    items: { type: 'string', format: 'uuid' },
    uniqueItems: true,
  })
  @IsArray({ message: 'allowedPostingTypeIds 必须是数组' })
  @ArrayMaxSize(100, { message: 'allowedPostingTypeIds 不能超过 100 项' })
  @IsUUID(undefined, {
    each: true,
    message: 'allowedPostingTypeIds 必须全部是有效 UUID',
  })
  allowedPostingTypeIds!: string[]
}

export class CreateFundBusinessSourceRequestDto
  extends FundBusinessSourceProfileRequestDto {
  @ApiProperty({ type: 'string', pattern: CODE_PATTERN.source, description: '业务编码。', example: 'EXAMPLE_CODE' })
  @IsString({ message: 'code 必须是字符串' })
  @Matches(CODE_PATTERN, { message: 'code 格式无效' })
  code!: string

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  @IsBoolean({ message: 'enabled 必须是布尔值' })
  enabled!: boolean
}

export class UpdateFundBusinessSourceRequestDto
  extends FundBusinessSourceProfileRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(MAX_INT32, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number
}

export class FundPostingRuleLegDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '位置。', example: 1 }) position!: number
  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS, description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' }) accountTarget!: FundAccountTarget
  @ApiProperty({ type: 'string', enum: FUND_DIRECTION_POLICIES, description: '方向策略。可选值：CREDIT=CREDIT；DEBIT=DEBIT；FOLLOW_AMOUNT_SIGN=金额符号。', example: 'CREDIT' }) directionPolicy!: FundDirectionPolicy
  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_STRATEGIES, description: '金额策略。可选值：FULL_AMOUNT=完整金额；USER_SHARE=用户分成；COMPANY_REMAINDER=公司。', example: 'FULL_AMOUNT' }) amountStrategy!: FundAmountStrategy
  @ApiProperty({ type: 'string', enum: FUND_ADJUSTMENT_MODES, nullable: true, description: '调整模式。可选值：USER_ONLY=用户仅；USER_AND_COMPANY_BY_SHARE=用户公司人分成。', example: 'USER_ONLY' }) adjustmentMode!: FundAdjustmentMode | null
}

export class FundPostingRuleVersionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '修订。', example: 1 }) revision!: number
  @ApiProperty({ type: 'string', enum: ['DRAFT', 'ACTIVE', 'RETIRED'], description: '当前状态。可选值：DRAFT=草稿；ACTIVE=生效；RETIRED=RETIRED。', example: 'DRAFT' }) status!: FundPostingRuleStatus
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '创建人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) createdByUserId!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '已发布人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) publishedByUserId!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已发布时间。', example: '2026-12-01T08:00:00.000Z' }) publishedAt!: string | null
  @ApiProperty({ type: () => [FundPostingRuleLegDto], description: '段。' }) legs!: readonly FundPostingRuleLegDto[]
}

export class FundPostingTypeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' }) code!: string
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) description!: string | null
  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' }) businessCategory!: FundBusinessCategory
  @ApiProperty({ type: 'boolean', description: '需要用户。', example: true }) requiresUser!: boolean
  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_SIGN_POLICIES, description: '金额符号策略。可选值：POSITIVE_ONLY=仅；NON_ZERO_SIGNED=非已签收。', example: 'POSITIVE_ONLY' }) amountSignPolicy!: FundAmountSignPolicy
  @ApiProperty({ type: 'string', enum: FUND_RULE_INPUT_MODES, description: '输入模式。可选值：STANDARD=标准；ADMIN_ADJUSTMENT=调整。', example: 'STANDARD' }) inputMode!: FundRuleInputMode
  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前规则版本标识。', example: '00000000-0000-4000-8000-000000000001' }) currentRuleVersionId!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: () => FundPostingRuleVersionDto, nullable: true, description: '生效规则。' }) activeRule!: FundPostingRuleVersionDto | null
  @ApiProperty({ type: () => FundPostingRuleVersionDto, nullable: true, description: '草稿规则。' }) draftRule!: FundPostingRuleVersionDto | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
}

export class FundPostingTypePageDto {
  @ApiProperty({ type: () => [FundPostingTypeDto], description: '当前页数据列表。' }) items!: readonly FundPostingTypeDto[]
  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class FundPostingTypeMutationResultDto {
  @ApiProperty({ type: 'boolean', description: '已变更。', example: true }) changed!: boolean
  @ApiProperty({ type: () => FundPostingTypeDto }) postingType!: FundPostingTypeDto
}

export class FundBusinessSourceAllowedPostingTypeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' }) code!: string
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' }) businessCategory!: FundBusinessCategory
  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ type: 'string', format: 'date-time', description: '允许时间。', example: '2026-12-01T08:00:00.000Z' }) allowedAt!: string
}

export class FundBusinessSourceDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' }) code!: string
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) description!: string | null
  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true }) enabled!: boolean
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: () => [FundBusinessSourceAllowedPostingTypeDto], description: '允许入账类型列表。' }) allowedPostingTypes!: readonly FundBusinessSourceAllowedPostingTypeDto[]
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
}

export class FundBusinessSourcePageDto {
  @ApiProperty({ type: () => [FundBusinessSourceDto], description: '当前页数据列表。' }) items!: readonly FundBusinessSourceDto[]
  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class FundBusinessSourceMutationResultDto {
  @ApiProperty({ type: 'boolean', description: '已变更。', example: true }) changed!: boolean
  @ApiProperty({ type: () => FundBusinessSourceDto }) businessSource!: FundBusinessSourceDto
}
