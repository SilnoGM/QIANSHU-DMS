import {
  ApiExtraModels,
  ApiProperty,
} from '@nestjs/swagger'

import {
  NUMBERING_RESET_POLICIES,
  type NumberingResetPolicy,
} from '../rule-engine'
import {
  ApiNumberingRuleSegments,
  NumberingDateSegmentInputDto,
  NumberingFixedSegmentInputDto,
  NumberingRandomSegmentInputDto,
  NumberingSeparatorSegmentInputDto,
  NumberingSequenceSegmentInputDto,
  type NumberingRuleSegmentInput,
} from './numbering-segment.dto'
import {
  NumberingRulePurpose,
  NumberingRuleStatus,
  type NumberingRuleStatus as NumberingRuleStatusValue,
} from './numbering-management.dto'

export const NUMBERING_TIME_ZONE = 'Asia/Shanghai' as const

export const NumberingStatisticsSource = {
  ACTIVE: 'ACTIVE',
  DRAFT: 'DRAFT',
} as const

export type NumberingStatisticsSource =
  (typeof NumberingStatisticsSource)[keyof typeof NumberingStatisticsSource]

export const NumberingPeriodStatus = {
  AVAILABLE: 'AVAILABLE',
  EXHAUSTED: 'EXHAUSTED',
} as const

export type NumberingPeriodStatus =
  (typeof NumberingPeriodStatus)[keyof typeof NumberingPeriodStatus]

export const NumberingRuleVersionStatus = {
  DRAFT: 'DRAFT',
  ACTIVE: 'ACTIVE',
  RETIRED: 'RETIRED',
} as const

export type NumberingRuleVersionStatus =
  (typeof NumberingRuleVersionStatus)[keyof typeof NumberingRuleVersionStatus]

const DECIMAL_PATTERN = '^(?:0|[1-9]\\d*)$'

@ApiExtraModels(
  NumberingFixedSegmentInputDto,
  NumberingDateSegmentInputDto,
  NumberingSeparatorSegmentInputDto,
  NumberingSequenceSegmentInputDto,
  NumberingRandomSegmentInputDto,
)
export class NumberingRuleConfigResponseDto {
  @ApiProperty({ type: 'string', enum: NUMBERING_RESET_POLICIES, description: '重置策略。可选值：NEVER=NEVER；YEARLY=YEARLY；MONTHLY=月度；DAILY=每日。', example: 'NEVER' })
  resetPolicy!: NumberingResetPolicy

  @ApiProperty({
    description: '时区。可选值：Asia/Shanghai=上海时区。',
    example: 'Asia/Shanghai',
    type: 'string',
    enum: [NUMBERING_TIME_ZONE],
    default: NUMBERING_TIME_ZONE,
  })
  readonly timezone: typeof NUMBERING_TIME_ZONE = NUMBERING_TIME_ZONE

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 64, description: '最大输出长度。', example: 1 })
  maxOutputLength!: number

  @ApiNumberingRuleSegments()
  segments!: NumberingRuleSegmentInput[]
}

export class NumberingRuleStatisticsDto {
  @ApiProperty({ type: 'string', enum: NumberingStatisticsSource, description: '统计来源。可选值：ACTIVE=生效；DRAFT=草稿。', example: 'ACTIVE' })
  statisticsSource!: NumberingStatisticsSource

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 16, description: '周期键。', example: '示例文本' })
  periodKey!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '容量。', example: '1' })
  capacity!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '已使用数量。', example: '1' })
  usedCount!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '剩余数量。', example: '1' })
  remainingCount!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '生命周期已使用数量。', example: '1' })
  lifetimeUsedCount!: string

  @ApiProperty({
    description: '下一个序号值。',
    example: '1',
    type: 'string',
    pattern: DECIMAL_PATTERN,
    nullable: true,
  })
  nextSequenceValue!: string | null

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, nullable: true, description: '下一个编号预览。', example: '示例文本' })
  nextNumberPreview!: string | null

  @ApiProperty({ type: 'boolean', description: '下一个编号确定性。', example: true })
  nextNumberDeterministic!: boolean

  @ApiProperty({ type: 'string', enum: NumberingPeriodStatus, description: '周期状态。可选值：AVAILABLE=可用；EXHAUSTED=EXHAUSTED。', example: 'AVAILABLE' })
  periodStatus!: NumberingPeriodStatus

  @ApiProperty({ type: 'string', format: 'date-time', description: '作为的。', example: '2026-12-01T08:00:00.000Z' })
  asOf!: string
}

export class NumberingRuleVersionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '修订。', example: 1 })
  revision!: number

  @ApiProperty({ type: 'string', enum: NumberingRuleVersionStatus, description: '当前状态。可选值：DRAFT=草稿；ACTIVE=生效；RETIRED=RETIRED。', example: 'DRAFT' })
  status!: NumberingRuleVersionStatus

  @ApiProperty({ type: NumberingRuleConfigResponseDto })
  config!: NumberingRuleConfigResponseDto

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '容量。', example: '1' })
  capacity!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已发布时间。', example: '2026-12-01T08:00:00.000Z' })
  publishedAt!: string | null
}

export class NumberingRuleListItemDto {
  @ApiProperty({ type: 'string', enum: NumberingRulePurpose, description: '用途。可选值：BUSINESS=业务；SHIPPING_MARK=发运唛头。', example: 'BUSINESS' })
  purpose!: NumberingRulePurpose

  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '规则编码。', example: 'EXAMPLE' })
  ruleCode!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'string', enum: NumberingRuleStatus, description: '当前状态。可选值：DRAFT=草稿；ENABLED=是否启用；DISABLED=已停用。', example: 'DRAFT' })
  status!: NumberingRuleStatusValue

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'integer', minimum: 1, nullable: true, description: '生效修订。', example: 1 })
  activeRevision!: number | null

  @ApiProperty({ type: 'integer', minimum: 1, nullable: true, description: '草稿修订。', example: 1 })
  draftRevision!: number | null

  @ApiProperty({ type: NumberingRuleVersionDto })
  displayVersion!: NumberingRuleVersionDto

  @ApiProperty({ type: NumberingRuleStatisticsDto })
  statistics!: NumberingRuleStatisticsDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class NumberingRuleDetailDto {
  @ApiProperty({ type: 'string', enum: NumberingRulePurpose, description: '用途。可选值：BUSINESS=业务；SHIPPING_MARK=发运唛头。', example: 'BUSINESS' })
  purpose!: NumberingRulePurpose

  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '规则编码。', example: 'EXAMPLE' })
  ruleCode!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'string', enum: NumberingRuleStatus, description: '当前状态。可选值：DRAFT=草稿；ENABLED=是否启用；DISABLED=已停用。', example: 'DRAFT' })
  status!: NumberingRuleStatusValue

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: NumberingRuleVersionDto, nullable: true, description: '生效版本。' })
  activeVersion!: NumberingRuleVersionDto | null

  @ApiProperty({ type: NumberingRuleVersionDto, nullable: true, description: '草稿版本。' })
  draftVersion!: NumberingRuleVersionDto | null

  @ApiProperty({ type: NumberingRuleStatisticsDto })
  statistics!: NumberingRuleStatisticsDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class PreviewNumberingRuleResponseDto {
  @ApiProperty({ type: NumberingRuleConfigResponseDto })
  normalizedConfig!: NumberingRuleConfigResponseDto

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 16, description: '周期键。', example: '示例文本' })
  periodKey!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '容量。', example: '1' })
  capacity!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '已使用数量。', example: '1' })
  usedCount!: string

  @ApiProperty({ type: 'string', pattern: DECIMAL_PATTERN, description: '剩余数量。', example: '1' })
  remainingCount!: string

  @ApiProperty({
    description: '下一个序号值。',
    example: '1',
    type: 'string',
    pattern: DECIMAL_PATTERN,
    nullable: true,
  })
  nextSequenceValue!: string | null

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, nullable: true, description: '下一个编号预览。', example: '示例文本' })
  nextNumberPreview!: string | null

  @ApiProperty({ type: 'boolean', description: '下一个编号确定性。', example: true })
  nextNumberDeterministic!: boolean

  @ApiProperty({ type: 'string', enum: NumberingPeriodStatus, description: '周期状态。可选值：AVAILABLE=可用；EXHAUSTED=EXHAUSTED。', example: 'AVAILABLE' })
  periodStatus!: NumberingPeriodStatus

  @ApiProperty({
    description: '采样。',
    example: ["示例文本"],
    type: 'array',
    items: { type: 'string', minLength: 1, maxLength: 64 },
    maxItems: 5,
  })
  samples!: string[]

  @ApiProperty({ type: 'string', format: 'date-time', description: '作为的。', example: '2026-12-01T08:00:00.000Z' })
  asOf!: string
}

export class NumberingIssuanceDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '规则修订。', example: 1 })
  ruleRevision!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 16, description: '周期键。', example: '示例文本' })
  periodKey!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '已生成编号。', example: '3680.00' })
  generatedNumber!: string

  @ApiProperty({
    description: '序号值。',
    example: '1',
    type: 'string',
    pattern: DECIMAL_PATTERN,
    nullable: true,
  })
  sequenceValue!: string | null

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '消费者编码。', example: 'EXAMPLE' })
  consumerCode!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已开出时间。', example: '2026-12-01T08:00:00.000Z' })
  issuedAt!: string
}

export class NumberingRulePurposeCountDto {
  @ApiProperty({ type: 'string', enum: ['ALL', 'BUSINESS', 'SHIPPING_MARK'], description: '字段值。可选值：ALL=全部；BUSINESS=业务；SHIPPING_MARK=发运唛头。', example: 'ALL' })
  value!: 'ALL' | NumberingRulePurpose

  @ApiProperty({ type: 'integer', minimum: 0, maximum: Number.MAX_SAFE_INTEGER, description: '数量。', example: 1 })
  count!: number
}

export class NumberingRulePageDto {
  @ApiProperty({
    type: [NumberingRulePurposeCountDto], minItems: 3, maxItems: 3,
    description: '按 keyword/status 统计，固定顺序 ALL/BUSINESS/SHIPPING_MARK，不受用途和分页影响',
  })
  purposeCounts!: NumberingRulePurposeCountDto[]

  @ApiProperty({ type: [NumberingRuleListItemDto], description: '当前页数据列表。' })
  items!: NumberingRuleListItemDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class NumberingRuleVersionPageDto {
  @ApiProperty({ type: [NumberingRuleVersionDto], description: '当前页数据列表。' })
  items!: NumberingRuleVersionDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class NumberingIssuancePageDto {
  @ApiProperty({ type: [NumberingIssuanceDto], description: '当前页数据列表。' })
  items!: NumberingIssuanceDto[]

  @ApiProperty({ type: 'integer', minimum: 1 , description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100 , description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0 , description: '符合条件的总记录数。', example: 1 })
  total!: number
}
