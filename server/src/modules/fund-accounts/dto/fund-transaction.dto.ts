import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsIn,
  IsInt,
  IsISO8601,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  FUND_SOURCE_KINDS,
  FUND_SOURCE_LINK_KINDS,
} from '../application/fund-source-snapshot'
import {
  FUND_TRANSACTION_REVERSAL_STATUSES,
  FUND_TRANSACTION_SORT_FIELDS,
  type FundTransactionSourceView,
  type FundPostingBatchKind,
  type FundTransactionReversalStatus,
  type FundTransactionSortField,
} from '../application/fund-transaction.contract'
import {
  FUND_ACCOUNT_TARGETS,
  FUND_ADJUSTMENT_MODES,
  FUND_AMOUNT_STRATEGIES,
  FUND_BUSINESS_CATEGORIES,
  FUND_ENTRY_DIRECTIONS,
  type FundAccountTarget,
  type FundAdjustmentMode,
  type FundAmountStrategy,
  type FundBusinessCategory,
  type FundEntryDirection,
} from '../domain'
import {
  FUND_DECIMAL_OUTPUT_PATTERN,
  FUND_POSITIVE_AMOUNT_INPUT_PATTERN,
  FundAccountUserDto,
} from './fund-account.dto'

export class FundPostingBatchIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: 'batchId 必须是有效的 UUID' })
  batchId!: string
}

export class FundTransactionListQueryDto {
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

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '账户标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: 'accountId 必须是有效的 UUID' })
  accountId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: 'userId 必须是有效的 UUID' })
  userId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: 'postingTypeId 必须是有效的 UUID' })
  postingTypeId?: string

  @ApiPropertyOptional({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_BUSINESS_CATEGORIES, {
    message: 'businessCategory 不在白名单内',
  })
  businessCategory?: FundBusinessCategory

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '业务来源标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: 'businessSourceId 必须是有效的 UUID' })
  businessSourceId?: string

  @ApiPropertyOptional({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_ENTRY_DIRECTIONS, { message: 'direction 不在白名单内' })
  direction?: FundEntryDirection

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '业务编号。', example: 'EXAMPLE-001' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: 'businessNo 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'businessNo 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'businessNo 不能为空白文本' })
  businessNo?: string

  /* 跨字段关键词：命中摘要、客户名、供应商名、业务单号或来源单号。 */
  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '关键词。', example: '示例文本' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: 'keyword 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'keyword 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'keyword 不能为空白文本' })
  keyword?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '发生从。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsISO8601({ strict: true, strictSeparator: true }, {
    message: 'occurredFrom 必须是 ISO 8601 时间',
  })
  occurredFrom?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '发生至。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsISO8601({ strict: true, strictSeparator: true }, {
    message: 'occurredTo 必须是 ISO 8601 时间',
  })
  occurredTo?: string

  @ApiPropertyOptional({
    description: '冲正状态。可选值：NONE=NONE；PARTIAL=PARTIAL；FULL=完整；NOT_APPLICABLE=NOT_APPLICABLE。',
    example: 'NONE',
    type: 'string',
    enum: FUND_TRANSACTION_REVERSAL_STATUSES,
  })
  @ValidateIf((_object: FundTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_TRANSACTION_REVERSAL_STATUSES, {
    message: 'reversalStatus 不在白名单内',
  })
  reversalStatus?: FundTransactionReversalStatus

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: FUND_TRANSACTION_SORT_FIELDS,
    default: 'postedAt',
  })
  @IsIn(FUND_TRANSACTION_SORT_FIELDS, { message: 'sortBy 不在白名单内' })
  sortBy: FundTransactionSortField = 'postedAt'

  @ApiPropertyOptional({
    description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。',
    example: 'asc',
    type: 'string',
    enum: ['asc', 'desc'],
    default: 'desc',
  })
  @IsIn(['asc', 'desc'], { message: 'sortOrder 只允许 asc 或 desc' })
  sortOrder: 'asc' | 'desc' = 'desc'
}

/**
 * 运营本人流水查询：只开放方向、业务发生时间与业务类型三类筛选。
 *
 * accountId 与 userId 由服务端按会话解析；全局 forbidNonWhitelisted
 * 会拒绝客户端额外传入的越权范围字段。
 */
export class FundSelfTransactionListQueryDto {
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

  @ApiPropertyOptional({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  @ValidateIf((_object: FundSelfTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsIn(FUND_ENTRY_DIRECTIONS, { message: 'direction 不在白名单内' })
  direction?: FundEntryDirection

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '发生从。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: FundSelfTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsISO8601({ strict: true, strictSeparator: true }, {
    message: 'occurredFrom 必须是 ISO 8601 时间',
  })
  occurredFrom?: string

  @ApiPropertyOptional({ type: 'string', format: 'date-time', description: '发生至。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object: FundSelfTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsISO8601({ strict: true, strictSeparator: true }, {
    message: 'occurredTo 必须是 ISO 8601 时间',
  })
  occurredTo?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: FundSelfTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: 'postingTypeId 必须是有效的 UUID' })
  postingTypeId?: string

  /* 跨字段关键词：命中摘要、客户名、供应商名、业务单号或来源单号。 */
  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '关键词。', example: '示例文本' })
  @ValidateIf((_object: FundSelfTransactionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: 'keyword 必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, {
    message: 'keyword 长度必须为 1 到 128 个字符',
  })
  @Matches(/\S/u, { message: 'keyword 不能为空白文本' })
  keyword?: string

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: FUND_TRANSACTION_SORT_FIELDS,
    default: 'postedAt',
  })
  @IsIn(FUND_TRANSACTION_SORT_FIELDS, { message: 'sortBy 不在白名单内' })
  sortBy: FundTransactionSortField = 'postedAt'

  @ApiPropertyOptional({
    description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。',
    example: 'asc',
    type: 'string',
    enum: ['asc', 'desc'],
    default: 'desc',
  })
  @IsIn(['asc', 'desc'], { message: 'sortOrder 只允许 asc 或 desc' })
  sortOrder: 'asc' | 'desc' = 'desc'
}

export class CreateFundReversalRequestDto {
  @ApiProperty({
    description: '金额。',
    type: 'string',
    pattern: FUND_POSITIVE_AMOUNT_INPUT_PATTERN,
    example: '50.00',
  })
  @IsString({ message: 'amount 必须是字符串' })
  @Matches(new RegExp(FUND_POSITIVE_AMOUNT_INPUT_PATTERN, 'u'), {
    message: 'amount 必须是大于零且最多两位小数的十进制字符串',
  })
  amount!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsString({ message: 'reason 必须是字符串' })
  @IsUnicodeCodePointLength(1, 500, {
    message: 'reason 长度必须为 1 到 500 个字符',
  })
  @Matches(/\S/u, { message: 'reason 不能为空白文本' })
  reason!: string
}

export class FundTransactionAccountDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', enum: ['USER', 'COMPANY'], description: '归属人类型。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  ownerType!: 'USER' | 'COMPANY'

  @ApiProperty({ type: () => FundAccountUserDto, nullable: true, description: '用户。' })
  user!: FundAccountUserDto | null
}

export class FundTransactionSourceDetailDto {
  @ApiProperty({ type: 'string', description: '展示名称或标签。', example: '示例文本' })
  label!: string

  @ApiProperty({ type: 'string', description: '字段值。', example: '示例文本' })
  value!: string
}

export class FundTransactionSourceLinkDto {
  @ApiProperty({ type: 'string', enum: FUND_SOURCE_LINK_KINDS, description: '业务类别。可选值：SALES_ORDER=销售订单；PURCHASE_ORDER=采购订单；SALES_RECEIPT=销售收款；INVOICE_REQUEST=开票申请；SLH_RECONCILIATION=顺联航对账；PACKAGING_COST=包装费用；SHIPMENT_STORAGE=货件寄仓；FUND_WITHDRAWAL=资金提现；ADVERTISING_RECHARGE=充值；PROXY_NODE_RENEWAL=代理节点续费；OPERATING_MISC_EXPENSE=费用。', example: 'SALES_ORDER' })
  kind!: (typeof FUND_SOURCE_LINK_KINDS)[number]

  @ApiProperty({ type: 'string', description: '记录唯一标识（UUID）。', example: '示例文本' })
  id!: string
}

/** 来源说明随流水行返回；link 只表达单据身份，是否可点由 web 侧按路由与权限决定。 */
export class FundTransactionSourceDto {
  @ApiProperty({ type: 'string', enum: FUND_SOURCE_KINDS, description: '业务类别。可选值：SALES_RECEIPT=销售收款；PURCHASE_PAYMENT=采购付款；PACKAGING_COST=包装费用；INVOICE_REQUEST=开票申请；SHIPMENT_STORAGE=货件寄仓；SLH_SETTLEMENT=顺联航结算；SLH_FEE=顺联航费用；SLH_COMPANY_ALLOCATION=顺联航公司分摊；WITHDRAWAL=提现；ADVERTISING_RECHARGE=充值；PROXY_NODE_RENEWAL=代理节点续费；OPERATING_MISC_EXPENSE=费用；MANUAL_ADJUSTMENT=手动调整；REVERSAL=冲正；UNRESOLVED=UNRESOLVED。', example: 'SALES_RECEIPT' })
  kind!: FundTransactionSourceView['kind']

  @ApiProperty({ type: 'string', description: '标题。', example: '示例文本' })
  headline!: string

  @ApiProperty({ type: 'string', nullable: true, description: '主题名称。', example: '示例名称' })
  subjectName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '操作标签。', example: '示例文本' })
  actionLabel!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '客户名称。', example: '示例客户' })
  customerName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '供应商名称。', example: '示例供应商' })
  supplierName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '单据编号。', example: 'EXAMPLE-001' })
  documentNo!: string | null

  @ApiProperty({
    description: '关联。',
    type: () => FundTransactionSourceLinkDto,
    nullable: true,
  })
  link!: FundTransactionSourceView['link']

  @ApiProperty({ type: () => [FundTransactionSourceDetailDto], description: '详情。' })
  details!: readonly FundTransactionSourceDetailDto[]

  @ApiProperty({ type: 'boolean', description: '已解决。', example: true })
  resolved!: boolean
}

export class FundTransactionDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  entryId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' })
  batchId!: string

  @ApiProperty({ type: 'string' })
  batchNo!: string

  @ApiProperty({
    type: 'string',
    enum: ['BUSINESS', 'MANUAL_ADJUSTMENT', 'REVERSAL'],
  })
  batchKind!: FundPostingBatchKind

  @ApiProperty({ type: () => FundTransactionAccountDto })
  account!: FundTransactionAccountDto

  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS })
  accountTarget!: FundAccountTarget

  @ApiProperty({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  postingTypeId!: string

  @ApiProperty({ type: 'string' })
  postingTypeCode!: string

  @ApiProperty({ type: 'string' })
  postingTypeName!: string

  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' })
  businessCategory!: FundBusinessCategory

  @ApiProperty({ type: 'string', format: 'uuid', description: '业务来源标识。', example: '00000000-0000-4000-8000-000000000001' })
  businessSourceId!: string

  @ApiProperty({ type: 'string' })
  businessSourceCode!: string

  @ApiProperty({ type: 'string' })
  businessSourceName!: string

  @ApiProperty({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  direction!: FundEntryDirection

  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_STRATEGIES })
  amountStrategy!: FundAmountStrategy

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN })
  amount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN })
  balanceBefore!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN })
  balanceAfter!: string

  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d*$' })
  accountSequence!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN })
  businessAmount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true })
  userShareRateSnapshot!: string | null

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true })
  companyShareRateSnapshot!: string | null

  @ApiProperty({ type: 'string' })
  businessId!: string

  @ApiProperty({ type: 'string', nullable: true, description: '业务编号。', example: 'EXAMPLE-001' })
  businessNo!: string | null

  @ApiProperty({ type: 'string' })
  summary!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  businessOccurredAt!: string

  @ApiProperty({ type: 'string', enum: FUND_ADJUSTMENT_MODES, nullable: true })
  adjustmentMode!: FundAdjustmentMode | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  reversalOfBatchId!: string | null

  @ApiProperty({ type: 'string', enum: FUND_TRANSACTION_REVERSAL_STATUSES, description: '冲正状态。可选值：NONE=NONE；PARTIAL=PARTIAL；FULL=完整；NOT_APPLICABLE=NOT_APPLICABLE。', example: 'NONE' })
  reversalStatus!: FundTransactionReversalStatus

  @ApiProperty({ type: 'string', format: 'date-time' })
  postedAt!: string

  @ApiProperty({ type: () => FundTransactionSourceDto, nullable: true })
  source!: FundTransactionSourceView | null
}

/** 批次内的一条分录；id 与父行的 id 共用同一个 row-key 命名空间。 */
export class FundTransactionEntryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '条目标识。', example: '00000000-0000-4000-8000-000000000001' })
  entryId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '行编号。', example: 1 })
  lineNo!: number

  @ApiProperty({ type: () => FundTransactionAccountDto })
  account!: FundTransactionAccountDto

  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS, description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  accountTarget!: FundAccountTarget

  @ApiProperty({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  direction!: FundEntryDirection

  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_STRATEGIES, description: '金额策略。可选值：FULL_AMOUNT=完整金额；USER_SHARE=用户分成；COMPANY_REMAINDER=公司。', example: 'FULL_AMOUNT' })
  amountStrategy!: FundAmountStrategy

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '金额。', example: '100.00' })
  amount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之前。', example: '100.00' })
  balanceBefore!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之后。', example: '100.00' })
  balanceAfter!: string

  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d*$', description: '账户序号。', example: '1' })
  accountSequence!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' })
  postedAt!: string
}

export class FundTransactionSharesUserDto {
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null
}

/**
 * 分摊归属汇总：按批次全部分录统计，不受分录级筛选影响。
 * hasUser/hasCompany 的组合决定列表显示「分账 / 用户独担 / 公司独担」。
 */
export class FundTransactionSharesDto {
  @ApiProperty({ type: 'boolean', description: '是否用户。', example: true })
  hasUser!: boolean

  @ApiProperty({ type: 'boolean', description: '是否公司。', example: true })
  hasCompany!: boolean

  @ApiProperty({ type: () => FundTransactionSharesUserDto, nullable: true, description: '用户。' })
  user!: FundTransactionSharesUserDto | null
}

/**
 * 财务流水按批次分组：一个批次一行，entries 是展开后的分录明细。
 * 分页与 total 都以批次为单位。
 */
export class FundBatchGroupDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' })
  batchId!: string

  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' })
  batchNo!: string

  @ApiProperty({ type: 'string', enum: ['BUSINESS', 'MANUAL_ADJUSTMENT', 'REVERSAL'], description: '批次类别。可选值：BUSINESS=业务；MANUAL_ADJUSTMENT=手动调整；REVERSAL=冲正。', example: 'BUSINESS' })
  batchKind!: FundPostingBatchKind

  @ApiProperty({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  postingTypeId!: string

  @ApiProperty({ type: 'string', description: '入账类型编码。', example: 'EXAMPLE' })
  postingTypeCode!: string

  @ApiProperty({ type: 'string', description: '入账类型名称。', example: '示例名称' })
  postingTypeName!: string

  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' })
  businessCategory!: FundBusinessCategory

  @ApiProperty({ type: 'string', format: 'uuid', description: '业务来源标识。', example: '00000000-0000-4000-8000-000000000001' })
  businessSourceId!: string

  @ApiProperty({ type: 'string', description: '业务来源编码。', example: 'EXAMPLE' })
  businessSourceCode!: string

  @ApiProperty({ type: 'string', description: '业务来源名称。', example: '示例名称' })
  businessSourceName!: string

  @ApiProperty({ type: 'string', description: '业务标识。', example: '示例文本' })
  businessId!: string

  @ApiProperty({ type: 'string', nullable: true, description: '业务编号。', example: 'EXAMPLE-001' })
  businessNo!: string | null

  @ApiProperty({ type: 'string', description: '汇总。', example: '示例文本' })
  summary!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '业务金额。', example: '100.00' })
  businessAmount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true, description: '用户分成比例快照。', example: '100.00' })
  userShareRateSnapshot!: string | null

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true, description: '公司分成比例快照。', example: '100.00' })
  companyShareRateSnapshot!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '业务发生时间。', example: '2026-12-01T08:00:00.000Z' })
  businessOccurredAt!: string

  @ApiProperty({ type: 'string', enum: FUND_TRANSACTION_REVERSAL_STATUSES, description: '冲正状态。可选值：NONE=NONE；PARTIAL=PARTIAL；FULL=完整；NOT_APPLICABLE=NOT_APPLICABLE。', example: 'NONE' })
  reversalStatus!: FundTransactionReversalStatus

  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' })
  postedAt!: string

  @ApiProperty({ type: () => FundTransactionSourceDto, nullable: true, description: '数据来源。' })
  source!: FundTransactionSourceView | null

  @ApiProperty({ type: () => [FundTransactionEntryDto], description: '条目。' })
  entries!: readonly FundTransactionEntryDto[]

  @ApiProperty({ type: () => FundTransactionSharesDto })
  shares!: FundTransactionSharesDto
}

export class FundTransactionPageDto {
  @ApiProperty({ type: () => [FundBatchGroupDto], description: '当前页数据列表。' })
  items!: readonly FundBatchGroupDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

/**
 * 运营本人流水视图：来源说明随行返回，公司比例、内部批次/账户标识与
 * 规则金额策略不下发。
 */
export class FundSelfTransactionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '条目标识。', example: '00000000-0000-4000-8000-000000000001' })
  entryId!: string

  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' })
  batchNo!: string

  @ApiProperty({
    description: '批次类别。可选值：BUSINESS=业务；MANUAL_ADJUSTMENT=手动调整；REVERSAL=冲正。',
    example: 'BUSINESS',
    type: 'string',
    enum: ['BUSINESS', 'MANUAL_ADJUSTMENT', 'REVERSAL'],
  })
  batchKind!: FundPostingBatchKind

  @ApiProperty({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  postingTypeId!: string

  @ApiProperty({ type: 'string', description: '入账类型名称。', example: '示例名称' })
  postingTypeName!: string

  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' })
  businessCategory!: FundBusinessCategory

  @ApiProperty({ type: 'string', description: '业务来源名称。', example: '示例名称' })
  businessSourceName!: string

  @ApiProperty({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  direction!: FundEntryDirection

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '金额。', example: '100.00' })
  amount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之前。', example: '100.00' })
  balanceBefore!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之后。', example: '100.00' })
  balanceAfter!: string

  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d*$', description: '账户序号。', example: '1' })
  accountSequence!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '业务金额。', example: '100.00' })
  businessAmount!: string

  @ApiProperty({
    description: '用户分成比例快照。',
    example: '100.00',
    type: 'string',
    pattern: FUND_DECIMAL_OUTPUT_PATTERN,
    nullable: true,
  })
  userShareRateSnapshot!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '业务编号。', example: 'EXAMPLE-001' })
  businessNo!: string | null

  @ApiProperty({ type: 'string', description: '汇总。', example: '示例文本' })
  summary!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '业务发生时间。', example: '2026-12-01T08:00:00.000Z' })
  businessOccurredAt!: string

  @ApiProperty({ type: 'string', enum: FUND_TRANSACTION_REVERSAL_STATUSES, description: '冲正状态。可选值：NONE=NONE；PARTIAL=PARTIAL；FULL=完整；NOT_APPLICABLE=NOT_APPLICABLE。', example: 'NONE' })
  reversalStatus!: FundTransactionReversalStatus

  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' })
  postedAt!: string

  @ApiProperty({ type: () => FundTransactionSourceDto, nullable: true, description: '数据来源。' })
  source!: FundTransactionSourceView | null
}

export class FundSelfTransactionPageDto {
  @ApiProperty({ type: () => [FundSelfTransactionDto], description: '当前页数据列表。' })
  items!: readonly FundSelfTransactionDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

/** 本人流水出现过的业务类型，供筛选下拉使用。 */
export class FundSelfPostingTypeOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string
}

export class FundSelfPostingTypeOptionListDto {
  @ApiProperty({ type: () => [FundSelfPostingTypeOptionDto], description: '当前页数据列表。' })
  items!: readonly FundSelfPostingTypeOptionDto[]
}

export class FundPostingBatchEntryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '条目标识。', example: '00000000-0000-4000-8000-000000000001' })
  entryId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '行编号。', example: 1 })
  lineNo!: number

  @ApiProperty({ type: () => FundTransactionAccountDto })
  account!: FundTransactionAccountDto

  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS, description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' })
  accountTarget!: FundAccountTarget

  @ApiProperty({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  direction!: FundEntryDirection

  @ApiProperty({ type: 'string', enum: FUND_AMOUNT_STRATEGIES, description: '金额策略。可选值：FULL_AMOUNT=完整金额；USER_SHARE=用户分成；COMPANY_REMAINDER=公司。', example: 'FULL_AMOUNT' })
  amountStrategy!: FundAmountStrategy

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '金额。', example: '100.00' })
  amount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之前。', example: '100.00' })
  balanceBefore!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之后。', example: '100.00' })
  balanceAfter!: string

  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d*$', description: '账户序号。', example: '1' })
  accountSequence!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' })
  postedAt!: string
}

export class FundPostingBatchReversalDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' })
  batchId!: string

  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' })
  batchNo!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '金额。', example: '100.00' })
  amount!: string

  @ApiProperty({ type: 'string', description: '原因说明。', example: '示例原因' })
  reason!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '操作人用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  actorUserId!: string

  @ApiProperty({ type: 'string', description: '操作人显示名称。', example: '示例名称' })
  actorDisplayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '操作人头像地址。', example: '/api/example/content' })
  actorAvatarUrl!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' })
  postedAt!: string
}

export class FundPostingBatchReversalChainDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '原始批次标识。', example: '00000000-0000-4000-8000-000000000001' })
  originalBatchId!: string

  @ApiProperty({ type: 'string', description: '原始批次编号。', example: 'EXAMPLE-001' })
  originalBatchNo!: string

  @ApiProperty({ type: 'string', enum: ['NONE', 'PARTIAL', 'FULL'], description: '当前状态。可选值：NONE=NONE；PARTIAL=PARTIAL；FULL=完整。', example: 'NONE' })
  status!: 'NONE' | 'PARTIAL' | 'FULL'

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '原始金额。', example: '100.00' })
  originalAmount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '已冲正金额。', example: '100.00' })
  reversedAmount!: string

  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '剩余金额。', example: '100.00' })
  remainingAmount!: string

  @ApiProperty({ type: () => [FundPostingBatchReversalDto], description: '冲正。' })
  reversals!: readonly FundPostingBatchReversalDto[]
}

export class FundPostingBatchDetailDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' }) batchNo!: string
  @ApiProperty({
    description: '业务类别。可选值：BUSINESS=业务；MANUAL_ADJUSTMENT=手动调整；REVERSAL=冲正。',
    example: 'BUSINESS',
    type: 'string',
    enum: ['BUSINESS', 'MANUAL_ADJUSTMENT', 'REVERSAL'],
  }) kind!: FundPostingBatchKind
  @ApiProperty({ type: 'string', format: 'uuid', description: '入账类型标识。', example: '00000000-0000-4000-8000-000000000001' }) postingTypeId!: string
  @ApiProperty({ type: 'string', description: '入账类型编码。', example: 'EXAMPLE' }) postingTypeCode!: string
  @ApiProperty({ type: 'string', description: '入账类型名称。', example: '示例名称' }) postingTypeName!: string
  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES, description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' }) businessCategory!: FundBusinessCategory
  @ApiProperty({ type: 'string', format: 'uuid', description: '业务来源标识。', example: '00000000-0000-4000-8000-000000000001' }) businessSourceId!: string
  @ApiProperty({ type: 'string', description: '业务来源编码。', example: 'EXAMPLE' }) businessSourceCode!: string
  @ApiProperty({ type: 'string', description: '业务来源名称。', example: '示例名称' }) businessSourceName!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '规则版本标识。', example: '00000000-0000-4000-8000-000000000001' }) ruleVersionId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '规则修订。', example: 1 }) ruleRevision!: number
  @ApiProperty({ type: () => FundAccountUserDto, nullable: true, description: '用户。' }) user!: FundAccountUserDto | null
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '业务金额。', example: '100.00' }) businessAmount!: string
  @ApiProperty({ type: 'string', enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) currency!: 'CNY'
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true, description: '用户分成比例快照。', example: '100.00' }) userShareRateSnapshot!: string | null
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true, description: '公司分成比例快照。', example: '100.00' }) companyShareRateSnapshot!: string | null
  @ApiProperty({ type: 'string', description: '业务标识。', example: '示例文本' }) businessId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务编号。', example: 'EXAMPLE-001' }) businessNo!: string | null
  @ApiProperty({ type: 'string', description: '汇总。', example: '示例文本' }) summary!: string
  @ApiProperty({ type: 'object', additionalProperties: true, description: '元数据。' }) metadata!: Readonly<Record<string, string | number | boolean | null>>
  @ApiProperty({ type: 'string', format: 'date-time', description: '业务发生时间。', example: '2026-12-01T08:00:00.000Z' }) businessOccurredAt!: string
  @ApiProperty({ type: 'string', enum: FUND_ADJUSTMENT_MODES, nullable: true, description: '调整模式。可选值：USER_ONLY=用户仅；USER_AND_COMPANY_BY_SHARE=用户公司人分成。', example: 'USER_ONLY' }) adjustmentMode!: FundAdjustmentMode | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '冲正的批次标识。', example: '00000000-0000-4000-8000-000000000001' }) reversalOfBatchId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '冲正原因。', example: '示例原因' }) reversalReason!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '操作人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) actorUserId!: string | null
  @ApiProperty({ type: 'string', description: '申请标识。', example: '示例文本' }) requestId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '关联标识。', example: '示例文本' }) correlationId!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' }) postedAt!: string
  @ApiProperty({ type: () => [FundPostingBatchEntryDto], description: '条目。' }) entries!: readonly FundPostingBatchEntryDto[]
  @ApiProperty({ type: () => FundPostingBatchReversalChainDto }) reversalChain!: FundPostingBatchReversalChainDto
  @ApiProperty({ type: () => FundTransactionSourceDto, nullable: true, description: '数据来源。' }) source!: FundTransactionSourceView | null
}

export class FundPostingResultEntryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '条目标识。', example: '00000000-0000-4000-8000-000000000001' }) entryId!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '账户标识。', example: '00000000-0000-4000-8000-000000000001' }) accountId!: string
  @ApiProperty({ type: 'string', enum: FUND_ACCOUNT_TARGETS, description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' }) accountTarget!: FundAccountTarget
  @ApiProperty({ type: 'string', enum: FUND_ENTRY_DIRECTIONS, description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' }) direction!: FundEntryDirection
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '金额。', example: '100.00' }) amount!: string
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之前。', example: '100.00' }) balanceBefore!: string
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, description: '余额之后。', example: '100.00' }) balanceAfter!: string
  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d*$', description: '账户序号。', example: '1' }) accountSequence!: string
}

export class FundPostingResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' }) batchId!: string
  @ApiProperty({ type: 'string', description: '入账类型编码。', example: 'EXAMPLE' }) postingTypeCode!: string
  @ApiProperty({ type: 'string', enum: FUND_BUSINESS_CATEGORIES , description: '业务分类。可选值：REVENUE=收入；COST=费用；NEUTRAL=NEUTRAL；ADJUSTMENT=调整。', example: 'REVENUE' }) businessCategory!: FundBusinessCategory
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN , description: '业务金额。', example: '100.00' }) businessAmount!: string
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true , description: '用户分成比例快照。', example: '100.00' }) userShareRateSnapshot!: string | null
  @ApiProperty({ type: 'string', pattern: FUND_DECIMAL_OUTPUT_PATTERN, nullable: true , description: '公司分成比例快照。', example: '100.00' }) companyShareRateSnapshot!: string | null
  @ApiProperty({ type: () => [FundPostingResultEntryDto], description: '条目。' }) entries!: readonly FundPostingResultEntryDto[]
  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' }) postedAt!: string
  @ApiProperty({ type: 'boolean', description: '幂等重放。', example: true }) idempotentReplay!: boolean
}
