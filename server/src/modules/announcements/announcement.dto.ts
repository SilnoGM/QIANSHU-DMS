import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsISO8601,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  Min,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import type { AnnouncementTheme } from '../../generated/prisma/enums'

export const ANNOUNCEMENT_THEME_VALUES = ['GREEN', 'BLUE', 'PURPLE', 'AMBER'] as const

export class AnnouncementCreateDto {
  @ApiProperty({ maxLength: 120, description: '标题。', example: '示例标题' })
  @IsString() @IsUnicodeCodePointLength(1, 120) title!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 240, nullable: true, description: '副标题。', example: '示例标题' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 240) subtitle?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true, description: '徽标文本。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) badgeText?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true, description: '按钮文案标签。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) ctaLabel?: string | null

  @ApiPropertyOptional({
    example: '/api/example/content',
    type: 'string',
    maxLength: 2048,
    nullable: true,
    description: 'http(s) 地址或站内 / 开头路由。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) linkUrl?: string | null

  @ApiPropertyOptional({ enum: ANNOUNCEMENT_THEME_VALUES, default: 'GREEN', description: '主题。可选值：GREEN=GREEN；BLUE=BLUE；PURPLE=PURPLE；AMBER=AMBER。', example: 'GREEN' })
  @IsOptional() @IsIn(ANNOUNCEMENT_THEME_VALUES) theme?: AnnouncementTheme

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, default: 0, description: '排序值，用于接口约定的展示顺序。', example: 0 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ default: true, description: '是否启用。', example: true })
  @IsOptional() @IsBoolean() enabled?: boolean

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true, description: '开始时间。', example: '2026-12-01T08:00:00.000Z' })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) startsAt?: string | null

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true, description: '结束时间。', example: '2026-12-01T08:00:00.000Z' })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) endsAt?: string | null
}

/** PATCH 语义：字段缺省表示保持原值，显式 null 表示清空可空字段。 */
export class AnnouncementUpdateDto {
  @ApiPropertyOptional({ maxLength: 120, description: '标题。', example: '示例标题' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) title?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 240, nullable: true, description: '副标题。', example: '示例标题' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 240) subtitle?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true, description: '徽标文本。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) badgeText?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true, description: '按钮文案标签。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) ctaLabel?: string | null

  @ApiPropertyOptional({
    example: '/api/example/content',
    type: 'string',
    maxLength: 2048,
    nullable: true,
    description: 'http(s) 地址或站内 / 开头路由。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) linkUrl?: string | null

  @ApiPropertyOptional({ enum: ANNOUNCEMENT_THEME_VALUES, description: '主题。可选值：GREEN=GREEN；BLUE=BLUE；PURPLE=PURPLE；AMBER=AMBER。', example: 'GREEN' })
  @IsOptional() @IsIn(ANNOUNCEMENT_THEME_VALUES) theme?: AnnouncementTheme

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ description: '是否启用。', example: true })
  @IsOptional() @IsBoolean() enabled?: boolean

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true, description: '开始时间。', example: '2026-12-01T08:00:00.000Z' })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) startsAt?: string | null

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true, description: '结束时间。', example: '2026-12-01T08:00:00.000Z' })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) endsAt?: string | null
}

export class AnnouncementIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') id!: string
}

export class AnnouncementDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '标题。', example: '示例标题' })
  title!: string

  @ApiProperty({ type: 'string', nullable: true, description: '副标题。', example: '示例标题' })
  subtitle!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '徽标文本。', example: '示例文本' })
  badgeText!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '按钮文案标签。', example: '示例文本' })
  ctaLabel!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '关联地址。', example: '/api/example/content' })
  linkUrl!: string | null

  @ApiProperty({ enum: ANNOUNCEMENT_THEME_VALUES, description: '主题。可选值：GREEN=GREEN；BLUE=BLUE；PURPLE=PURPLE；AMBER=AMBER。', example: 'GREEN' })
  theme!: AnnouncementTheme

  @ApiProperty({ type: 'integer', description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '开始时间。', example: '2026-12-01T08:00:00.000Z' })
  startsAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '结束时间。', example: '2026-12-01T08:00:00.000Z' })
  endsAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class AnnouncementBannerDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '标题。', example: '示例标题' })
  title!: string

  @ApiProperty({ type: 'string', nullable: true, description: '副标题。', example: '示例标题' })
  subtitle!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '徽标文本。', example: '示例文本' })
  badgeText!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '按钮文案标签。', example: '示例文本' })
  ctaLabel!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '关联地址。', example: '/api/example/content' })
  linkUrl!: string | null

  @ApiProperty({ enum: ANNOUNCEMENT_THEME_VALUES, description: '主题。可选值：GREEN=GREEN；BLUE=BLUE；PURPLE=PURPLE；AMBER=AMBER。', example: 'GREEN' })
  theme!: AnnouncementTheme
}

export class AnnouncementActiveListDto {
  @ApiProperty({ type: () => [AnnouncementBannerDto], description: '当前页数据列表。' })
  items!: AnnouncementBannerDto[]
}

export class AnnouncementAdminListDto {
  @ApiProperty({ type: () => [AnnouncementDto], description: '当前页数据列表。' })
  items!: AnnouncementDto[]
}
