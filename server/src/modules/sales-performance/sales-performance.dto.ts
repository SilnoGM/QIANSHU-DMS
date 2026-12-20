import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateNested,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import {
  SALES_PERFORMANCE_CURRENCY_CODE,
  SALES_PERFORMANCE_LEADERBOARD_DEFAULT_LIMIT,
  SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT,
  SALES_PERFORMANCE_PERIOD_VALUES,
  SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN,
  type SalesPerformancePeriod,
} from './sales-performance.contract'

const TARGET_AMOUNT_DESCRIPTION = '台币目标金额，最多 12 位整数、2 位小数，必须大于 0；传 null 表示清除该周期目标。'

export class SalesPerformanceLeaderboardQueryDto {
  @ApiPropertyOptional({ enum: SALES_PERFORMANCE_PERIOD_VALUES, default: 'MONTH', description: '周期。可选值：MONTH=月份；YEAR=年份。', example: 'MONTH' })
  @IsOptional() @IsIn(SALES_PERFORMANCE_PERIOD_VALUES) period?: SalesPerformancePeriod

  @ApiPropertyOptional({
    description: '上限。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT,
    default: SALES_PERFORMANCE_LEADERBOARD_DEFAULT_LIMIT,
  })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT) limit?: number
}

export class SalesPerformanceTargetDto {
  @ApiProperty({ enum: ['MONTH', 'YEAR'], description: '周期类型。可选值：MONTH=月份；YEAR=年份。', example: 'MONTH' })
  periodType!: 'MONTH' | 'YEAR'

  @ApiProperty({ type: 'string', format: 'date', description: '周期首日，YYYY-MM-DD。', example: '2026-12-01' })
  periodStart!: string

  @ApiProperty({ type: 'string', description: '台币目标金额，两位小数。', example: '500000.00' })
  targetAmount!: string

  @ApiProperty({ enum: [SALES_PERFORMANCE_CURRENCY_CODE], description: '币种编码。可选值：TWD=新台币。', example: 'TWD' })
  currencyCode!: typeof SALES_PERFORMANCE_CURRENCY_CODE
}

export class SalesPerformanceCurrentTargetsDto {
  @ApiProperty({ type: 'string', format: 'date', description: '月份开始。', example: '2026-12-01' })
  monthStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '年份开始。', example: '2026-12-01' })
  yearStart!: string

  @ApiProperty({ type: () => SalesPerformanceTargetDto, nullable: true, description: '当月目标；运营参与人为本人目标，持有 read-team 的只读角色为全部运营汇总。' })
  monthly!: SalesPerformanceTargetDto | null

  @ApiProperty({ type: () => SalesPerformanceTargetDto, nullable: true, description: '当年目标；运营参与人为本人目标，持有 read-team 的只读角色为全部运营汇总。' })
  annual!: SalesPerformanceTargetDto | null

  @ApiProperty({ type: 'string', description: '当月台币有效订单金额；团队视角为全部运营（含已禁用/离职）汇总。', example: '3680.00' })
  monthlyAchievedAmount!: string

  @ApiProperty({ type: 'string', description: '当年台币有效订单金额；团队视角为全部运营（含已禁用/离职）汇总。', example: '3680.00' })
  annualAchievedAmount!: string

  @ApiProperty({ type: 'string', nullable: true, description: '当月完成率，保留 1 位小数；无目标时为 null。', example: '示例文本' })
  monthlyProgressPercent!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当年完成率，保留 1 位小数；无目标时为 null。', example: '示例文本' })
  annualProgressPercent!: string | null

  @ApiProperty({ type: 'boolean', description: '当前用户是否持有运营人员角色；true 时返回本人目标，false 且持有 read-team 时返回团队汇总。', example: true })
  isParticipant!: boolean

  @ApiProperty({ type: 'boolean', description: '仅运营人员且当月无目标时为 true。', example: true })
  shouldPromptMonthly!: boolean

  @ApiProperty({ type: 'boolean', description: '运营参与人当前月目标尚未设置，可自助新增；已存在目标后只能由管理员修改。', example: true })
  monthlySelfEditable!: boolean

  @ApiProperty({ type: 'boolean', description: '运营参与人当前年度目标尚未设置，可自助新增；已存在目标后只能由管理员修改。', example: true })
  annualSelfEditable!: boolean

  @ApiProperty({ type: () => SalesPerformanceTargetNoticeDto, nullable: true, description: '管理员调整目标后尚未确认的提醒；团队视角为 null。' })
  pendingTargetUpdate!: SalesPerformanceTargetNoticeDto | null
}

export class SalesPerformanceTargetNoticeChangeDto {
  @ApiProperty({ enum: ['MONTH', 'YEAR'], description: '周期类型。可选值：MONTH=月份；YEAR=年份。', example: 'MONTH' })
  periodType!: 'MONTH' | 'YEAR'

  @ApiProperty({ type: 'string', format: 'date', description: '周期首日，YYYY-MM-DD。', example: '2026-12-01' })
  periodStart!: string

  @ApiProperty({ type: 'string', nullable: true, description: '调整前金额；原先未设置时为 null。', example: '3680.00' })
  previousAmount!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '调整后金额；被清除时为 null。', example: '3680.00' })
  newAmount!: string | null
}

export class SalesPerformanceTargetNoticeDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '管理员每次调整递增；确认时必须回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' })
  changedAt!: string

  @ApiProperty({ type: 'string', description: '执行调整的管理员姓名。', example: '示例名称' })
  changedByName!: string

  @ApiProperty({ type: () => [SalesPerformanceTargetNoticeChangeDto], description: '变更。' })
  changes!: SalesPerformanceTargetNoticeChangeDto[]
}

export class SalesPerformanceTargetNoticeResponseDto {
  @ApiProperty({ type: () => SalesPerformanceTargetNoticeDto, nullable: true, description: '通知。' })
  notice!: SalesPerformanceTargetNoticeDto | null
}

export class SalesPerformanceTargetNoticeAckDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) version!: number
}

export class SalesPerformanceTargetSelfUpdateDto {
  @ApiPropertyOptional({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  monthlyTargetAmount?: string | null

  @ApiPropertyOptional({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  annualTargetAmount?: string | null
}

export class SalesPerformanceMonthlyTargetInputDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 12, description: '月份。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) @Max(12) month!: number

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
    targetAmount!: string | null
}

export class SalesPerformanceTargetAdminUpdateDto {
  @ApiProperty({ type: 'integer', minimum: 2000, maximum: 2100, description: '目标所属自然年。', example: 1 })
  @Type(() => Number) @IsInt() @Min(2000) @Max(2100) year!: number

  @ApiPropertyOptional({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  annualTargetAmount?: string | null

  @ApiPropertyOptional({ type: () => [SalesPerformanceMonthlyTargetInputDto], description: '月度目标。' })
  @IsOptional()
  @ValidateNested({ each: true })
  @Type(() => SalesPerformanceMonthlyTargetInputDto)
  monthlyTargets?: SalesPerformanceMonthlyTargetInputDto[]
}

export class SalesPerformanceTargetAdminListQueryDto {
  @ApiPropertyOptional({ type: 'integer', minimum: 2000, maximum: 2100, description: '默认当前自然年。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(2000) @Max(2100) year?: number

  @ApiPropertyOptional({ type: 'string', maxLength: 128, description: '关键词。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string

  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
}

export class SalesPerformanceMonthlyTargetDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 12, description: '月份。', example: 1 })
  month!: number

  @ApiProperty({ type: 'string', nullable: true, description: '目标金额。', example: '3680.00' })
  targetAmount!: string | null

  @ApiProperty({ type: 'string', description: '该月台币有效订单金额，两位小数。', example: '3680.00' })
  achievedAmount!: string
}

export class SalesPerformanceAdminTargetUserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '年度目标金额。', example: '3680.00' })
  annualTargetAmount!: string | null

  @ApiProperty({ type: 'string', description: '该年度台币有效订单金额，两位小数。', example: '3680.00' })
  annualAchievedAmount!: string

  @ApiProperty({ type: () => [SalesPerformanceMonthlyTargetDto], description: '月度目标。' })
  monthlyTargets!: SalesPerformanceMonthlyTargetDto[]
}

export class SalesPerformanceAdminTargetListDto {
  @ApiProperty({ type: 'integer', description: '年份。', example: 1 })
  year!: number

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 })
  total!: number

  @ApiProperty({ type: () => [SalesPerformanceAdminTargetUserDto], description: '当前页数据列表。' })
  items!: SalesPerformanceAdminTargetUserDto[]
}

export class SalesPerformanceTargetUserIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') userId!: string
}

export class SalesPerformanceLeaderboardItemDto {
  @ApiProperty({ type: 'integer', nullable: true, description: '未上榜时为 null。', example: 1 })
  rank!: number | null

  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  userId!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', description: '台币有效订单金额，两位小数。', example: '3680.00' })
  amount!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  orderCount!: number

  @ApiProperty({ type: 'boolean', description: '是否当前用户。', example: true })
  isCurrentUser!: boolean
}

export class SalesPerformanceLeaderboardDto {
  @ApiProperty({ enum: SALES_PERFORMANCE_PERIOD_VALUES , description: '周期。可选值：MONTH=月份；YEAR=年份。', example: 'MONTH' })
  period!: SalesPerformancePeriod

  @ApiProperty({ type: 'string', format: 'date', description: '周期开始。', example: '2026-12-01' })
  periodStart!: string

  @ApiProperty({ type: 'string', format: 'date', description: '周期结束。', example: '2026-12-01' })
  periodEnd!: string

  @ApiProperty({ enum: [SALES_PERFORMANCE_CURRENCY_CODE], description: '币种编码。可选值：TWD=新台币。', example: 'TWD' })
  currencyCode!: typeof SALES_PERFORMANCE_CURRENCY_CODE

  @ApiProperty({ type: 'integer', minimum: 0, description: '参与排行的运营人员总数。', example: 1 })
  participantCount!: number

  @ApiProperty({ type: 'string', description: '全部参与人的台币业绩合计，两位小数。', example: '3680.00' })
  teamTotalAmount!: string

  @ApiProperty({ type: () => [SalesPerformanceLeaderboardItemDto], description: '当前页数据列表。' })
  items!: SalesPerformanceLeaderboardItemDto[]

  @ApiProperty({ type: () => SalesPerformanceLeaderboardItemDto, nullable: true , description: '当前用户。' })
  currentUser!: SalesPerformanceLeaderboardItemDto | null
}
