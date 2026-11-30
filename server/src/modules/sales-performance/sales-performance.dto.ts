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
  @ApiPropertyOptional({ enum: SALES_PERFORMANCE_PERIOD_VALUES, default: 'MONTH' })
  @IsOptional() @IsIn(SALES_PERFORMANCE_PERIOD_VALUES) period?: SalesPerformancePeriod

  @ApiPropertyOptional({
    type: 'integer',
    minimum: 1,
    maximum: SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT,
    default: SALES_PERFORMANCE_LEADERBOARD_DEFAULT_LIMIT,
  })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(SALES_PERFORMANCE_LEADERBOARD_MAX_LIMIT) limit?: number
}

export class SalesPerformanceTargetDto {
  @ApiProperty({ enum: ['MONTH', 'YEAR'] })
  periodType!: 'MONTH' | 'YEAR'

  @ApiProperty({ type: 'string', format: 'date', description: '周期首日，YYYY-MM-DD。' })
  periodStart!: string

  @ApiProperty({ type: 'string', description: '台币目标金额，两位小数。', example: '500000.00' })
  targetAmount!: string

  @ApiProperty({ enum: [SALES_PERFORMANCE_CURRENCY_CODE] })
  currencyCode!: typeof SALES_PERFORMANCE_CURRENCY_CODE
}

export class SalesPerformanceCurrentTargetsDto {
  @ApiProperty({ type: 'string', format: 'date' })
  monthStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  yearStart!: string

  @ApiProperty({ type: () => SalesPerformanceTargetDto, nullable: true, description: '当月目标；运营参与人为本人目标，持有 read-team 的只读角色为全部运营汇总。' })
  monthly!: SalesPerformanceTargetDto | null

  @ApiProperty({ type: () => SalesPerformanceTargetDto, nullable: true, description: '当年目标；运营参与人为本人目标，持有 read-team 的只读角色为全部运营汇总。' })
  annual!: SalesPerformanceTargetDto | null

  @ApiProperty({ type: 'string', description: '当月台币有效订单金额；团队视角为全部运营（含已禁用/离职）汇总。' })
  monthlyAchievedAmount!: string

  @ApiProperty({ type: 'string', description: '当年台币有效订单金额；团队视角为全部运营（含已禁用/离职）汇总。' })
  annualAchievedAmount!: string

  @ApiProperty({ type: 'string', nullable: true, description: '当月完成率，保留 1 位小数；无目标时为 null。' })
  monthlyProgressPercent!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '当年完成率，保留 1 位小数；无目标时为 null。' })
  annualProgressPercent!: string | null

  @ApiProperty({ type: 'boolean', description: '当前用户是否持有运营人员角色；true 时返回本人目标，false 且持有 read-team 时返回团队汇总。' })
  isParticipant!: boolean

  @ApiProperty({ type: 'boolean', description: '仅运营人员且当月无目标时为 true。' })
  shouldPromptMonthly!: boolean

  @ApiProperty({ type: 'boolean', description: '运营参与人当前月目标尚未设置，可自助新增；已存在目标后只能由管理员修改。' })
  monthlySelfEditable!: boolean

  @ApiProperty({ type: 'boolean', description: '运营参与人当前年度目标尚未设置，可自助新增；已存在目标后只能由管理员修改。' })
  annualSelfEditable!: boolean

  @ApiProperty({ type: () => SalesPerformanceTargetNoticeDto, nullable: true, description: '管理员调整目标后尚未确认的提醒；团队视角为 null。' })
  pendingTargetUpdate!: SalesPerformanceTargetNoticeDto | null
}

export class SalesPerformanceTargetNoticeChangeDto {
  @ApiProperty({ enum: ['MONTH', 'YEAR'] })
  periodType!: 'MONTH' | 'YEAR'

  @ApiProperty({ type: 'string', format: 'date', description: '周期首日，YYYY-MM-DD。' })
  periodStart!: string

  @ApiProperty({ type: 'string', nullable: true, description: '调整前金额；原先未设置时为 null。' })
  previousAmount!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '调整后金额；被清除时为 null。' })
  newAmount!: string | null
}

export class SalesPerformanceTargetNoticeDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '管理员每次调整递增；确认时必须回传。' })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time' })
  changedAt!: string

  @ApiProperty({ type: 'string', description: '执行调整的管理员姓名。' })
  changedByName!: string

  @ApiProperty({ type: () => [SalesPerformanceTargetNoticeChangeDto] })
  changes!: SalesPerformanceTargetNoticeChangeDto[]
}

export class SalesPerformanceTargetNoticeResponseDto {
  @ApiProperty({ type: () => SalesPerformanceTargetNoticeDto, nullable: true })
  notice!: SalesPerformanceTargetNoticeDto | null
}

export class SalesPerformanceTargetNoticeAckDto {
  @ApiProperty({ type: 'integer', minimum: 1 })
  @Type(() => Number) @IsInt() @Min(1) version!: number
}

export class SalesPerformanceTargetSelfUpdateDto {
  @ApiPropertyOptional({
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  monthlyTargetAmount?: string | null

  @ApiPropertyOptional({
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  annualTargetAmount?: string | null
}

export class SalesPerformanceMonthlyTargetInputDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 12 })
  @Type(() => Number) @IsInt() @Min(1) @Max(12) month!: number

  @ApiProperty({
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
    targetAmount!: string | null
}

export class SalesPerformanceTargetAdminUpdateDto {
  @ApiProperty({ type: 'integer', minimum: 2000, maximum: 2100, description: '目标所属自然年。' })
  @Type(() => Number) @IsInt() @Min(2000) @Max(2100) year!: number

  @ApiPropertyOptional({
    type: 'string',
    nullable: true,
    description: TARGET_AMOUNT_DESCRIPTION,
  })
  @IsOptional()
  @Matches(SALES_PERFORMANCE_TARGET_AMOUNT_PATTERN)
  annualTargetAmount?: string | null

  @ApiPropertyOptional({ type: () => [SalesPerformanceMonthlyTargetInputDto] })
  @IsOptional()
  @ValidateNested({ each: true })
  @Type(() => SalesPerformanceMonthlyTargetInputDto)
  monthlyTargets?: SalesPerformanceMonthlyTargetInputDto[]
}

export class SalesPerformanceTargetAdminListQueryDto {
  @ApiPropertyOptional({ type: 'integer', minimum: 2000, maximum: 2100, description: '默认当前自然年。' })
  @IsOptional() @Type(() => Number) @IsInt() @Min(2000) @Max(2100) year?: number

  @ApiPropertyOptional({ type: 'string', maxLength: 128 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string

  @ApiPropertyOptional({ default: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number

  @ApiPropertyOptional({ default: 20, maximum: 100 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
}

export class SalesPerformanceMonthlyTargetDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 12 })
  month!: number

  @ApiProperty({ type: 'string', nullable: true })
  targetAmount!: string | null

  @ApiProperty({ type: 'string', description: '该月台币有效订单金额，两位小数。' })
  achievedAmount!: string
}

export class SalesPerformanceAdminTargetUserDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  userId!: string

  @ApiProperty({ type: 'string' })
  displayName!: string

  @ApiProperty({ type: 'string' })
  username!: string

  @ApiProperty({ type: 'string', nullable: true })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  annualTargetAmount!: string | null

  @ApiProperty({ type: 'string', description: '该年度台币有效订单金额，两位小数。' })
  annualAchievedAmount!: string

  @ApiProperty({ type: () => [SalesPerformanceMonthlyTargetDto] })
  monthlyTargets!: SalesPerformanceMonthlyTargetDto[]
}

export class SalesPerformanceAdminTargetListDto {
  @ApiProperty({ type: 'integer' })
  year!: number

  @ApiProperty({ type: 'integer' })
  page!: number

  @ApiProperty({ type: 'integer' })
  pageSize!: number

  @ApiProperty({ type: 'integer' })
  total!: number

  @ApiProperty({ type: () => [SalesPerformanceAdminTargetUserDto] })
  items!: SalesPerformanceAdminTargetUserDto[]
}

export class SalesPerformanceTargetUserIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') userId!: string
}

export class SalesPerformanceLeaderboardItemDto {
  @ApiProperty({ type: 'integer', nullable: true, description: '未上榜时为 null。' })
  rank!: number | null

  @ApiProperty({ type: 'string', format: 'uuid' })
  userId!: string

  @ApiProperty({ type: 'string' })
  displayName!: string

  @ApiProperty({ type: 'string', nullable: true })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', description: '台币有效订单金额，两位小数。' })
  amount!: string

  @ApiProperty({ type: 'integer', minimum: 0 })
  orderCount!: number

  @ApiProperty({ type: 'boolean' })
  isCurrentUser!: boolean
}

export class SalesPerformanceLeaderboardDto {
  @ApiProperty({ enum: SALES_PERFORMANCE_PERIOD_VALUES })
  period!: SalesPerformancePeriod

  @ApiProperty({ type: 'string', format: 'date' })
  periodStart!: string

  @ApiProperty({ type: 'string', format: 'date' })
  periodEnd!: string

  @ApiProperty({ enum: [SALES_PERFORMANCE_CURRENCY_CODE] })
  currencyCode!: typeof SALES_PERFORMANCE_CURRENCY_CODE

  @ApiProperty({ type: 'integer', minimum: 0, description: '参与排行的运营人员总数。' })
  participantCount!: number

  @ApiProperty({ type: 'string', description: '全部参与人的台币业绩合计，两位小数。' })
  teamTotalAmount!: string

  @ApiProperty({ type: () => [SalesPerformanceLeaderboardItemDto] })
  items!: SalesPerformanceLeaderboardItemDto[]

  @ApiProperty({ type: () => SalesPerformanceLeaderboardItemDto, nullable: true })
  currentUser!: SalesPerformanceLeaderboardItemDto | null
}
