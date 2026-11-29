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
  @ApiProperty({ maxLength: 120 })
  @IsString() @IsUnicodeCodePointLength(1, 120) title!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 240, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 240) subtitle?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) badgeText?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) ctaLabel?: string | null

  @ApiPropertyOptional({
    type: 'string',
    maxLength: 2048,
    nullable: true,
    description: 'http(s) 地址或站内 / 开头路由。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) linkUrl?: string | null

  @ApiPropertyOptional({ enum: ANNOUNCEMENT_THEME_VALUES, default: 'GREEN' })
  @IsOptional() @IsIn(ANNOUNCEMENT_THEME_VALUES) theme?: AnnouncementTheme

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, default: 0 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ default: true })
  @IsOptional() @IsBoolean() enabled?: boolean

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) startsAt?: string | null

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) endsAt?: string | null
}

/** PATCH 语义：字段缺省表示保持原值，显式 null 表示清空可空字段。 */
export class AnnouncementUpdateDto {
  @ApiPropertyOptional({ maxLength: 120 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) title?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 240, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 240) subtitle?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) badgeText?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 32, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 32) ctaLabel?: string | null

  @ApiPropertyOptional({
    type: 'string',
    maxLength: 2048,
    nullable: true,
    description: 'http(s) 地址或站内 / 开头路由。',
  })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) linkUrl?: string | null

  @ApiPropertyOptional({ enum: ANNOUNCEMENT_THEME_VALUES })
  @IsOptional() @IsIn(ANNOUNCEMENT_THEME_VALUES) theme?: AnnouncementTheme

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional()
  @IsOptional() @IsBoolean() enabled?: boolean

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) startsAt?: string | null

  @ApiPropertyOptional({ type: 'string', format: 'date-time', nullable: true })
  @IsOptional() @IsISO8601({ strict: true, strictSeparator: true }) endsAt?: string | null
}

export class AnnouncementIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') id!: string
}

export class AnnouncementDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  title!: string

  @ApiProperty({ type: 'string', nullable: true })
  subtitle!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  badgeText!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  ctaLabel!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  linkUrl!: string | null

  @ApiProperty({ enum: ANNOUNCEMENT_THEME_VALUES })
  theme!: AnnouncementTheme

  @ApiProperty({ type: 'integer' })
  sortOrder!: number

  @ApiProperty({ type: 'boolean' })
  enabled!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  startsAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  endsAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  updatedAt!: string
}

export class AnnouncementBannerDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  title!: string

  @ApiProperty({ type: 'string', nullable: true })
  subtitle!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  badgeText!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  ctaLabel!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  linkUrl!: string | null

  @ApiProperty({ enum: ANNOUNCEMENT_THEME_VALUES })
  theme!: AnnouncementTheme
}

export class AnnouncementActiveListDto {
  @ApiProperty({ type: () => [AnnouncementBannerDto] })
  items!: AnnouncementBannerDto[]
}

export class AnnouncementAdminListDto {
  @ApiProperty({ type: () => [AnnouncementDto] })
  items!: AnnouncementDto[]
}
