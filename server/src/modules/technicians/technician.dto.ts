import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import {
  ArrayMaxSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator'

import type { TechnicianKind } from '../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export const TECHNICIAN_KIND_VALUES = ['REPAIR', 'FORKLIFT'] as const

export class TechnicianListQueryDto {
  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES })
  @IsIn(TECHNICIAN_KIND_VALUES) kind!: TechnicianKind
}

export class TechnicianCreateDto {
  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES })
  @IsIn(TECHNICIAN_KIND_VALUES) kind!: TechnicianKind

  @ApiProperty({ maxLength: 20 })
  @IsString() @IsUnicodeCodePointLength(1, 20) name!: string

  @ApiProperty({ maxLength: 40, description: '省/州 + 城市，例如「台湾 台北市」，不含中国台湾。' })
  @IsString() @IsUnicodeCodePointLength(1, 40) area!: string

  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID() areaCountryRegionId!: string

  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID() areaProvinceStateId!: string

  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID() areaCityId!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 200, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 200) address?: string | null

  @ApiProperty({ maxLength: 24, description: '只允许数字、空格、加号、括号与连字符。' })
  @IsString() @IsUnicodeCodePointLength(6, 24) phone!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 40, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) lineId?: string | null

  @ApiPropertyOptional({ type: [String], maxItems: 6, default: [] })
  @IsOptional() @IsArray() @ArrayMaxSize(6) @IsString({ each: true }) specialties?: string[]

  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '名片/GoogleMap 截图媒体资产 id，由图片上传接口返回。' })
  @IsOptional() @IsUUID() profileImageMediaAssetId?: string | null

  @ApiPropertyOptional({ type: 'boolean', default: false, description: '是否在师傅名录姓名前显示星标。' })
  @IsOptional() @IsBoolean() isStarred?: boolean
}

/** PATCH 语义：字段缺省表示保持原值；kind 创建后不可修改。 */
export class TechnicianUpdateDto {
  @ApiPropertyOptional({ maxLength: 20 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 20) name?: string

  @ApiPropertyOptional({ maxLength: 40 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) area?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid' })
  @IsOptional() @IsUUID() areaCountryRegionId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid' })
  @IsOptional() @IsUUID() areaProvinceStateId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid' })
  @IsOptional() @IsUUID() areaCityId?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 200, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 200) address?: string | null

  @ApiPropertyOptional({ maxLength: 24 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(6, 24) phone?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 40, nullable: true })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) lineId?: string | null

  @ApiPropertyOptional({ type: [String], maxItems: 6 })
  @IsOptional() @IsArray() @ArrayMaxSize(6) @IsString({ each: true }) specialties?: string[]

  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '传 null 清除图片；缺省保持原图。' })
  @IsOptional() @IsUUID() profileImageMediaAssetId?: string | null

  @ApiPropertyOptional({ type: 'boolean', description: '是否星标；缺省保持原值。' })
  @IsOptional() @IsBoolean() isStarred?: boolean
}

export class TechnicianIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  @IsUUID('4') id!: string
}

export class TechnicianDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES })
  kind!: TechnicianKind

  @ApiProperty({ type: 'string' })
  name!: string

  @ApiProperty({ type: 'string' })
  area!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  areaCountryRegionId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  areaProvinceStateId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  areaCityId!: string | null

  @ApiProperty({ type: 'string', nullable: true })
  address!: string | null

  @ApiProperty({ type: 'string' })
  phone!: string

  @ApiProperty({ type: 'string', nullable: true })
  lineId!: string | null

  @ApiProperty({ type: [String] })
  specialties!: string[]

  @ApiProperty({ type: 'boolean', description: '是否在姓名前显示星标。' })
  isStarred!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '名片/GoogleMap 截图媒体资产 id。' })
  profileImageMediaAssetId!: string | null

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否可修改/删除该记录。' })
  canManage!: boolean

  @ApiProperty({ type: 'boolean', description: '记录是否由当前登录用户新增。' })
  isOwn!: boolean

  @ApiProperty({ type: 'string', format: 'date-time' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  updatedAt!: string
}

export class TechnicianListDto {
  @ApiProperty({ type: () => [TechnicianDto] })
  items!: TechnicianDto[]
}

export class TechnicianImageUploadDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  mediaAssetId!: string

  @ApiProperty({ type: 'string' })
  fileName!: string
}
