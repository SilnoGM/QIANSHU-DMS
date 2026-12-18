import { ApiProperty } from '@nestjs/swagger'
import { IsBoolean, IsInt, Max, Min } from 'class-validator'

/** 开票自动托管设置最后修改人。 */
export class InvoiceAutoReviewSettingActorDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) readonly avatarUrl!: string | null
}

/** 开票审核自动托管设置。 */
export class InvoiceAutoReviewSettingDto {
  @ApiProperty({ type: 'boolean', description: '开启后仅对此后提交或重新提交的开票申请生效。', example: true })
  readonly enabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 1, description: '设置版本，更新时必须回传。', example: 1 })
  readonly version!: number

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly updatedAt!: string | null

  @ApiProperty({ type: InvoiceAutoReviewSettingActorDto, nullable: true, description: '更新人。' })
  readonly updatedBy!: InvoiceAutoReviewSettingActorDto | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '扫描任务最近一次运行的数据库时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly lastScanAt!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理与处理中的任务数。', example: 1 })
  readonly pendingJobCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '已转人工的失败任务数。', example: 1 })
  readonly failedJobCount!: number
}

/** 开票审核自动托管设置更新请求。 */
export class InvoiceAutoReviewSettingUpdateRequestDto {
  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  @IsBoolean()
  enabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number
}
