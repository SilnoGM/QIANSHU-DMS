import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsBoolean, IsOptional, IsString, IsUUID, MaxLength } from 'class-validator'

export class AdAccountAssigneeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  displayName!: string
}

export class AdAccountDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '猎豹广告账户 ID（纯数字，不含 act_ 前缀）', example: '示例文本' })
  accountId!: string

  @ApiProperty({ type: 'string', description: '账户名称。', example: '示例名称' })
  accountName!: string

  @ApiProperty({
    example: 'SELF',
    type: 'string',
    enum: ['SELF', 'AUTHORIZED'],
    description: '账户来源：SELF 自开 / AUTHORIZED 第三方代理商授权',
  })
  accountSource!: 'SELF' | 'AUTHORIZED'

  @ApiProperty({ type: 'string', nullable: true, description: '开户主体（营业执照中文名称）', example: '示例文本' })
  companyCn!: string | null

  @ApiProperty({ type: 'integer', description: '账户状态。', example: 1 })
  accountStatus!: number

  @ApiProperty({ type: 'string', nullable: true, description: '账户状态文本。', example: '示例文本' })
  accountStatusText!: string | null

  @ApiProperty({ type: 'integer', nullable: true, description: '1 冻结 / 2 解冻；null 表示上游未返回', example: 1 })
  freeze!: number | null

  @ApiProperty({ type: 'integer', description: '停用原因。', example: 1 })
  disableReason!: number

  @ApiProperty({ type: 'string', description: '花费上限（USD）', example: '示例文本' })
  spendCap!: string

  @ApiProperty({ type: 'string', description: '已花费金额（USD）', example: '3680.00' })
  amountSpent!: string

  @ApiProperty({ type: 'string', nullable: true, description: '日限额（USD）；null 表示未设置', example: '示例文本' })
  dailySpendLimit!: string | null

  @ApiProperty({ type: 'string', description: '封户取款金额（USD）', example: '3680.00' })
  disabledTransferAmount!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '可用余额（USD）= 花费上限 - 已花费 - 封户取款；无花费上限账户为 null',
  })
  availableBalance!: string | null

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    nullable: true,
    description: '最近 7 个完整自然日的日均消耗（USD）；授权账户不提供日消耗，返回 null',
  })
  sevenDayAverage!: string | null

  @ApiProperty({
    example: 1,
    type: 'integer',
    nullable: true,
    description: '预计可持续天数；余额已耗尽为 0，无上限或零消耗为 null（前端显示「—」）',
  })
  sustainableDays!: number | null

  @ApiProperty({ type: 'boolean', description: '可用余额是否低于预警阈值', example: true })
  lowBalance!: boolean

  @ApiProperty({ type: 'number', description: '余额预警阈值（USD），与后端常量保持一致', example: 1 })
  balanceAlertThreshold!: number

  @ApiProperty({ type: 'boolean', description: '上游本次未返回该账户，数据为上次同步快照', example: true })
  vendorMissing!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', description: '账户创建时间', example: '2026-12-01T08:00:00.000Z' })
  createdTime!: string

  @ApiProperty({
    example: '2026-12-01T08:00:00.000Z',
    type: 'string',
    format: 'date-time',
    nullable: true,
    description: '猎豹侧数据刷新时间；授权账户没有该字段',
  })
  vendorUpdatedAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '本系统最近一次同步时间', example: '2026-12-01T08:00:00.000Z' })
  lastSyncedAt!: string

  @ApiProperty({ type: AdAccountAssigneeDto, nullable: true, description: '已分配用户。' })
  assignedUser!: AdAccountAssigneeDto | null
}

export class AdAccountListDto {
  @ApiProperty({ type: [AdAccountDto], description: '列表。' })
  list!: AdAccountDto[]
}

export class AdAccountBalanceAlertSummaryDto {
  @ApiProperty({ type: 'integer', description: '当前用户绑定账户中余额低于阈值的数量', example: 1 })
  mine!: number

  @ApiProperty({ type: 'integer', description: '全部账户中余额低于阈值的数量', example: 1 })
  all!: number

  @ApiProperty({ type: 'number', description: '余额预警阈值（USD）', example: 1 })
  threshold!: number
}

export class AssignableUsersQueryDto {
  @ApiPropertyOptional({ type: 'string', maxLength: 64, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @MaxLength(64)
  keyword?: string
}

export class AssignAdAccountRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID()
  userId!: string

  @ApiPropertyOptional({ type: 'boolean', description: '为 true 时允许抢占已绑定给其他用户的账户', example: true })
  @IsOptional()
  @IsBoolean()
  replace?: boolean
}

export class AdAccountAssignmentResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '已分配用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  assignedUserId!: string
}

export class AdAccountReleaseResultDto {
  @ApiProperty({ type: 'boolean', description: '已放行。', example: true })
  released!: boolean
}

export class SyncAdAccountsResultDto {
  @ApiProperty({ type: 'string', enum: ['completed', 'skipped'], description: '当前状态。可选值：completed=已完成；skipped=已跳过。', example: 'completed' })
  status!: 'completed' | 'skipped'

  @ApiPropertyOptional({ type: 'string', enum: ['disabled', 'already_running'], description: '原因说明。可选值：disabled=已停用；already_running=已经。', example: 'disabled' })
  reason?: 'disabled' | 'already_running'

  @ApiProperty({ type: 'boolean', description: '试运行执行。', example: true })
  dryRun!: boolean

  @ApiProperty({ type: 'integer', description: '账户。', example: 1 })
  accounts!: number

  @ApiProperty({ type: 'integer', description: '缺失。', example: 1 })
  missing!: number

  @ApiProperty({ type: 'integer', description: '支出行。', example: 1 })
  spendRows!: number

  @ApiProperty({ type: 'integer', description: '预警。', example: 1 })
  alerts!: number

  @ApiProperty({ type: 'integer', description: '重置。', example: 1 })
  resets!: number

  @ApiProperty({ type: 'boolean', description: '本轮日消耗是否成功拉取；false 表示只更新了账户主数据', example: true })
  spendSynced!: boolean

  @ApiProperty({ type: 'boolean', description: '本轮授权账户是否成功拉取；false 表示保留授权户上次快照', example: true })
  authorizedSynced!: boolean
}
