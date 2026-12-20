import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Max, Min } from 'class-validator'

import { NOTIFICATION_DOMAINS, type NotificationDomain } from './notification.types'

const STATUSES = ['all', 'unread', 'archived'] as const

export class NotificationInboxQueryDto {
  @ApiPropertyOptional({ enum: STATUSES, default: 'all', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional()
  @IsIn(STATUSES)
  status: (typeof STATUSES)[number] = 'all'

  @ApiPropertyOptional({ enum: NOTIFICATION_DOMAINS, description: '领域。可选值：SALES=销售；PURCHASE=采购；SHIPMENT=货件；FINANCE=FINANCE；INVOICE=开票；RECONCILIATION=对账；OPERATIONS=OPERATIONS；SYSTEM=系统。', example: 'SALES' })
  @IsOptional()
  @IsIn(NOTIFICATION_DOMAINS)
  domain?: NotificationDomain

  @ApiPropertyOptional({ type: 'integer', minimum: 1, default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page = 1

  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 100, default: 20, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize = 20
}

export class NotificationInboxNewQueryDto {
  @ApiPropertyOptional({ type: 'string', description: '游标。', example: '示例文本' })
  @IsOptional()
  @IsString()
  cursor?: string

  @ApiPropertyOptional({ type: 'integer', minimum: 1, maximum: 50, default: 20, description: '上限。', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit = 20
}

export class NotificationInboxReadAllDto {
  @ApiPropertyOptional({ enum: NOTIFICATION_DOMAINS, description: '领域。可选值：sales=销售；purchase=采购；shipment=货件；finance=finance；invoice=开票；reconciliation=对账；operations=operations；system=系统。', example: 'sales' })
  @IsOptional()
  @IsIn(NOTIFICATION_DOMAINS)
  domain?: NotificationDomain
}

export class NotificationInboxItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '事件类型。', example: '示例文本' }) eventType!: string
  @ApiProperty({ type: 'string', nullable: true, description: '领域。', example: '示例文本' }) domain!: string | null
  @ApiProperty({ description: '标题。', example: '示例标题' }) title!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '读取时间。', example: '2026-12-01T08:00:00.000Z' }) readAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已归档时间。', example: '2026-12-01T08:00:00.000Z' }) archivedAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
}

export class NotificationInboxDetailDto extends NotificationInboxItemDto {
  @ApiProperty({ description: '正文。', example: '示例文本' }) body!: string
  @ApiProperty({ type: 'string', nullable: true, description: '关联地址。', example: '/api/example/content' }) linkUrl!: string | null
}

export class NotificationInboxPageDto {
  @ApiProperty({ type: () => [NotificationInboxItemDto], description: '当前页数据列表。' }) items!: NotificationInboxItemDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class NotificationInboxUnreadCountDto {
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class NotificationInboxNewItemDto extends NotificationInboxDetailDto {}

export class NotificationInboxNewDto {
  @ApiProperty({ type: () => [NotificationInboxNewItemDto], description: '当前页数据列表。' }) items!: NotificationInboxNewItemDto[]
  @ApiProperty({ type: 'integer', description: '未读合计。', example: 1 }) unreadTotal!: number
  @ApiProperty({ description: '下一个游标。', example: '示例文本' }) nextCursor!: string
  @ApiProperty({ description: '是否更多。', example: true }) hasMore!: boolean
  @ApiProperty({ type: 'string', format: 'date-time', description: '服务端时间。', example: '2026-12-01T08:00:00.000Z' }) serverTime!: string
}

export class NotificationInboxReadAllResultDto {
  @ApiProperty({ type: 'integer', description: '更新。', example: 1 }) updated!: number
  @ApiProperty({ type: 'integer', description: '未读合计。', example: 1 }) unreadTotal!: number
}

export class NotificationInboxIdParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID() id!: string
}
