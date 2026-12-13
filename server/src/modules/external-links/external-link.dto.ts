import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsBoolean,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  Min,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

/** 首页外链图标由前端内置图标集渲染，服务端只接受固定键值，避免任意字符串进入模板。 */
export const EXTERNAL_LINK_ICON_KEYS = [
  'link',
  'file',
  'box',
  'megaphone',
  'chat',
  'currency',
  'truck',
  'building',
  'help',
  'image',
] as const

export type ExternalLinkIconKey = (typeof EXTERNAL_LINK_ICON_KEYS)[number]

export class ExternalLinkCreateDto {
  @ApiProperty({ maxLength: 60 })
  @IsString() @IsUnicodeCodePointLength(1, 60) name!: string

  @ApiProperty({ maxLength: 2048, description: '只允许 http(s) 地址。' })
  @IsString() @IsUnicodeCodePointLength(1, 2048) url!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 120, nullable: true, description: '首页卡片展示的说明文字；为空时回退到域名。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) description?: string | null

  @ApiProperty({ enum: EXTERNAL_LINK_ICON_KEYS, default: 'link' })
  @IsIn(EXTERNAL_LINK_ICON_KEYS) iconKey!: ExternalLinkIconKey

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, default: 0 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ default: true })
  @IsOptional() @IsBoolean() enabled?: boolean
}

/** PATCH 语义：字段缺省表示保持原值。 */
export class ExternalLinkUpdateDto {
  @ApiPropertyOptional({ maxLength: 60 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 60) name?: string

  @ApiPropertyOptional({ maxLength: 2048, description: '只允许 http(s) 地址。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) url?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 120, nullable: true, description: '首页卡片展示的说明文字；传 null 清空。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) description?: string | null

  @ApiPropertyOptional({ enum: EXTERNAL_LINK_ICON_KEYS })
  @IsOptional() @IsIn(EXTERNAL_LINK_ICON_KEYS) iconKey?: ExternalLinkIconKey

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional()
  @IsOptional() @IsBoolean() enabled?: boolean
}

export class ExternalLinkIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') id!: string
}

export class ExternalLinkDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string' })
  name!: string

  @ApiProperty({ type: 'string' })
  url!: string

  @ApiProperty({ type: 'string', nullable: true })
  description!: string | null

  @ApiProperty({ enum: EXTERNAL_LINK_ICON_KEYS })
  iconKey!: ExternalLinkIconKey

  @ApiProperty({ type: 'integer' })
  sortOrder!: number

  @ApiProperty({ type: 'boolean' })
  enabled!: boolean

  @ApiProperty({ type: 'string', format: 'date-time' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  updatedAt!: string
}

export class ExternalLinkActiveListDto {
  @ApiProperty({ type: () => [ExternalLinkDto] })
  items!: ExternalLinkDto[]
}

export class ExternalLinkAdminListDto {
  @ApiProperty({ type: () => [ExternalLinkDto] })
  items!: ExternalLinkDto[]
}
