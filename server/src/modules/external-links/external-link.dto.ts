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
  @ApiProperty({ maxLength: 60, description: '名称。', example: '示例名称' })
  @IsString() @IsUnicodeCodePointLength(1, 60) name!: string

  @ApiProperty({ maxLength: 2048, description: '只允许 http(s) 地址。', example: 'https://example.com/resource' })
  @IsString() @IsUnicodeCodePointLength(1, 2048) url!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 120, nullable: true, description: '首页卡片展示的说明文字；为空时回退到域名。', example: '示例描述' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) description?: string | null

  @ApiProperty({ enum: EXTERNAL_LINK_ICON_KEYS, default: 'link', description: '图标键。可选值：link=关联；file=文件；box=box；megaphone=megaphone；chat=chat；currency=币种；truck=truck；building=building；help=help；image=图片。', example: 'link' })
  @IsIn(EXTERNAL_LINK_ICON_KEYS) iconKey!: ExternalLinkIconKey

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, default: 0, description: '排序值，用于接口约定的展示顺序。', example: 0 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ default: true, description: '是否启用。', example: true })
  @IsOptional() @IsBoolean() enabled?: boolean
}

/** PATCH 语义：字段缺省表示保持原值。 */
export class ExternalLinkUpdateDto {
  @ApiPropertyOptional({ maxLength: 60, description: '名称。', example: '示例名称' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 60) name?: string

  @ApiPropertyOptional({ maxLength: 2048, description: '只允许 http(s) 地址。', example: 'https://example.com/resource' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 2048) url?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 120, nullable: true, description: '首页卡片展示的说明文字；传 null 清空。', example: '示例描述' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 120) description?: string | null

  @ApiPropertyOptional({ enum: EXTERNAL_LINK_ICON_KEYS, description: '图标键。可选值：link=关联；file=文件；box=box；megaphone=megaphone；chat=chat；currency=币种；truck=truck；building=building；help=help；image=图片。', example: 'link' })
  @IsOptional() @IsIn(EXTERNAL_LINK_ICON_KEYS) iconKey?: ExternalLinkIconKey

  @ApiPropertyOptional({ type: 'integer', minimum: 0, maximum: 100000, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  @IsOptional() @Type(() => Number) @IsInt() @Min(0) @Max(100000) sortOrder?: number

  @ApiPropertyOptional({ description: '是否启用。', example: true })
  @IsOptional() @IsBoolean() enabled?: boolean
}

export class ExternalLinkIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') id!: string
}

export class ExternalLinkDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', description: '访问地址。', example: 'https://example.com/resource' })
  url!: string

  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ enum: EXTERNAL_LINK_ICON_KEYS, description: '图标键。可选值：link=关联；file=文件；box=box；megaphone=megaphone；chat=chat；currency=币种；truck=truck；building=building；help=help；image=图片。', example: 'link' })
  iconKey!: ExternalLinkIconKey

  @ApiProperty({ type: 'integer', description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class ExternalLinkActiveListDto {
  @ApiProperty({ type: () => [ExternalLinkDto], description: '当前页数据列表。' })
  items!: ExternalLinkDto[]
}

export class ExternalLinkAdminListDto {
  @ApiProperty({ type: () => [ExternalLinkDto], description: '当前页数据列表。' })
  items!: ExternalLinkDto[]
}
