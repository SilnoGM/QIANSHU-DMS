import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsIn,
  IsInt,
  IsObject,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  FUND_ACCOUNT_OWNER_TYPES,
  FUND_ACCOUNT_SORT_FIELDS,
  type FundAccountOwnerType,
  type FundAccountSortField,
  type FundAccountSortOrder,
} from '../application/fund-account.contract'
import { FUND_ADJUSTMENT_MODES, type FundAdjustmentMode } from '../domain'

export const FUND_NON_ZERO_AMOUNT_INPUT_PATTERN =
  '^-?(?:0\\.(?=\\d{1,2}$)\\d*[1-9]\\d*|[1-9]\\d{0,25}(?:\\.\\d{1,2})?)$'
export const FUND_POSITIVE_AMOUNT_INPUT_PATTERN =
  '^(?:0\\.(?=\\d{1,2}$)\\d*[1-9]\\d*|[1-9]\\d{0,25}(?:\\.\\d{1,2})?)$'
export const FUND_SHARE_RATE_INPUT_PATTERN =
  '^(?:100(?:\\.0{1,2})?|(?:0|[1-9]\\d?)(?:\\.\\d{1,2})?)$'
export const FUND_DECIMAL_OUTPUT_PATTERN =
  '^-?(?:0|[1-9]\\d*)\\.\\d{2}$'

export class FundAccountIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '账户标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'accountId 必须是有效的 UUID' })
  accountId!: string
}

export class FundAccountListQueryDto {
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
  @ValidateIf((_object: FundAccountListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: 'search 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'search 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'search 不能为空白文本' })
  search?: string

  @ApiPropertyOptional({ type: 'string', enum: FUND_ACCOUNT_OWNER_TYPES, description: '归属人类型。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  @ValidateIf((_object: FundAccountListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_ACCOUNT_OWNER_TYPES, { message: 'ownerType 不在白名单内' })
  ownerType?: FundAccountOwnerType

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: FUND_ACCOUNT_SORT_FIELDS,
    default: 'updatedAt',
  })
  @IsIn(FUND_ACCOUNT_SORT_FIELDS, { message: 'sortBy 不在白名单内' })
  sortBy: FundAccountSortField = 'updatedAt'

  @ApiPropertyOptional({
    description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。',
    example: 'asc',
    type: 'string',
    enum: ['asc', 'desc'],
    default: 'desc',
  })
  @IsIn(['asc', 'desc'], { message: 'sortOrder 只允许 asc 或 desc' })
  sortOrder: FundAccountSortOrder = 'desc'
}

export class CreateFundAccountRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'userId 必须是有效的 UUID' })
  userId!: string

  @ApiProperty({
    description: '用户分成比例。',
    type: 'string',
    pattern: FUND_SHARE_RATE_INPUT_PATTERN,
    example: '30.00',
  })
  @IsString({ message: 'userShareRate 必须是字符串' })
  @Matches(new RegExp(FUND_SHARE_RATE_INPUT_PATTERN, 'u'), {
    message: 'userShareRate 必须是 0 到 100 的两位以内小数',
  })
  userShareRate!: string
}

export class UpdateFundShareRateRequestDto {
  @ApiProperty({
    description: '用户分成比例。',
    type: 'string',
    pattern: FUND_SHARE_RATE_INPUT_PATTERN,
    example: '30.00',
  })
  @IsString({ message: 'userShareRate 必须是字符串' })
  @Matches(new RegExp(FUND_SHARE_RATE_INPUT_PATTERN, 'u'), {
    message: 'userShareRate 必须是 0 到 100 的两位以内小数',
  })
  userShareRate!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 2_147_483_647, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: 'expectedVersion 必须是整数' })
  @Min(1, { message: 'expectedVersion 不能小于 1' })
  @Max(2_147_483_647, { message: 'expectedVersion 超出范围' })
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString({ message: 'reason 必须是字符串' })
  @IsUnicodeCodePointLength(1, 500, {
    message: 'reason 长度必须为 1 到 500 个字符',
  })
  @Matches(/\S/u, { message: 'reason 不能为空白文本' })
  reason!: string
}

export class CreateFundManualAdjustmentRequestDto {
  @ApiProperty({
    description: '金额。',
    type: 'string',
    pattern: FUND_NON_ZERO_AMOUNT_INPUT_PATTERN,
    example: '-100.00',
  })
  @IsString({ message: 'amount 必须是字符串' })
  @Matches(new RegExp(FUND_NON_ZERO_AMOUNT_INPUT_PATTERN, 'u'), {
    message: 'amount 必须是非零且最多两位小数的十进制字符串',
  })
  amount!: string

  @ApiProperty({ type: 'string', enum: FUND_ADJUSTMENT_MODES, description: '调整模式。可选值：USER_ONLY=用户仅；USER_AND_COMPANY_BY_SHARE=用户公司人分成。', example: 'USER_ONLY' })
  @IsIn(FUND_ADJUSTMENT_MODES, { message: 'adjustmentMode 不在白名单内' })
  adjustmentMode!: FundAdjustmentMode

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString({ message: 'reason 必须是字符串' })
  @IsUnicodeCodePointLength(1, 500, {
    message: 'reason 长度必须为 1 到 500 个字符',
  })
  @Matches(/\S/u, { message: 'reason 不能为空白文本' })
  reason!: string

  @ApiPropertyOptional({
    description: '元数据。',
    type: 'object',
    additionalProperties: {
      oneOf: [
        { type: 'string' },
        { type: 'number' },
        { type: 'boolean' },
        { type: 'null' },
      ],
    },
  })
  @IsOptional()
  @IsObject({ message: 'metadata 必须是对象' })
  metadata?: Readonly<Record<string, string | number | boolean | null>>
}

export class FundAccountUserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', enum: ['ACTIVE', 'DISABLED'], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  status!: 'ACTIVE' | 'DISABLED'
}

export class FundAccountDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_OWNER_TYPES, description: '归属人类型。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  ownerType!: FundAccountOwnerType

  @ApiProperty({ type: () => FundAccountUserDto, nullable: true, description: '用户。' })
  user!: FundAccountUserDto | null

  @ApiProperty({ type: 'string', enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' })
  currency!: 'CNY'

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额。', example: '100.00' })
  balance!: string

  @ApiProperty({
    description: '用户分成比例。',
    example: '100.00',
    type: 'string',
    pattern: FUND_DECIMAL_OUTPUT_PATTERN,
    nullable: true,
  })
  userShareRate!: string | null

  @ApiProperty({
    description: '公司分成比例。',
    example: '100.00',
    type: 'string',
    pattern: FUND_DECIMAL_OUTPUT_PATTERN,
    nullable: true,
  })
  companyShareRate!: string | null

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '分成比例更新时间。', example: '2026-12-01T08:00:00.000Z' })
  shareRateUpdatedAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class FundAccountPageDto {
  @ApiProperty({ type: () => [FundAccountDto], description: '当前页数据列表。' })
  items!: readonly FundAccountDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

/** 新建账户下拉的候选归属人；只暴露选择所需的四个字段。 */
export class FundAccountOwnerCandidateListDto {
  @ApiProperty({ type: () => [FundAccountUserDto], description: '当前页数据列表。' })
  items!: readonly FundAccountUserDto[]
}

export class FundAccountMutationResultDto {
  @ApiProperty({ type: 'boolean', description: '已变更。', example: true })
  changed!: boolean

  @ApiProperty({ type: () => FundAccountDto })
  account!: FundAccountDto
}

/**
 * 运营本人账户：只下发本人可感知字段。
 *
 * 公司分成比例即使可由 userShareRate 推导，也不在响应中明文出现。
 */
export class FundSelfAccountDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' })
  currency!: 'CNY'

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额。', example: '100.00' })
  balance!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '用户分成比例。', example: '100.00' })
  userShareRate!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '分成比例更新时间。', example: '2026-12-01T08:00:00.000Z' })
  shareRateUpdatedAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class FundSelfAccountResponseDto {
  @ApiProperty({ type: () => FundSelfAccountDto, nullable: true , description: '账户。' })
  account!: FundSelfAccountDto | null
}
