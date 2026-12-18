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
  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES, description: '业务类别。可选值：PACKAGING=包装；QUOTATION=报价；PAYMENT=付款。', example: 'PACKAGING' })
  @IsIn(TECHNICIAN_KIND_VALUES) kind!: TechnicianKind
}

export class TechnicianCreateDto {
  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES, description: '业务类别。可选值：REPAIR=REPAIR；FORKLIFT=FORKLIFT。', example: 'REPAIR' })
  @IsIn(TECHNICIAN_KIND_VALUES) kind!: TechnicianKind

  @ApiProperty({ maxLength: 20, description: '名称。', example: '示例名称' })
  @IsString() @IsUnicodeCodePointLength(1, 20) name!: string

  @ApiProperty({ maxLength: 40, description: '省/州 + 城市，例如「台湾 台北市」，不含中国台湾。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, 40) area!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '区域国家地区标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID() areaCountryRegionId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '区域省份州省标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID() areaProvinceStateId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '区域城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID() areaCityId!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 200, nullable: true, description: '地址。', example: '示例地址' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 200) address?: string | null

  @ApiProperty({ maxLength: 24, description: '只允许数字、空格、加号、括号与连字符。', example: '13800000000' })
  @IsString() @IsUnicodeCodePointLength(6, 24) phone!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 40, nullable: true, description: '行唯一标识。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) lineId?: string | null

  @ApiPropertyOptional({ type: [String], maxItems: 6, default: [], description: '专长。', example: ["示例文本"] })
  @IsOptional() @IsArray() @ArrayMaxSize(6) @IsString({ each: true }) specialties?: string[]

  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '名片/GoogleMap 截图媒体资产 id，由图片上传接口返回。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID() profileImageMediaAssetId?: string | null

  @ApiPropertyOptional({ type: 'boolean', default: false, description: '是否在师傅名录姓名前显示星标。', example: true })
  @IsOptional() @IsBoolean() isStarred?: boolean
}

/** PATCH 语义：字段缺省表示保持原值；kind 创建后不可修改。 */
export class TechnicianUpdateDto {
  @ApiPropertyOptional({ maxLength: 20, description: '名称。', example: '示例名称' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 20) name?: string

  @ApiPropertyOptional({ maxLength: 40, description: '区域。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) area?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '区域国家地区标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID() areaCountryRegionId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '区域省份州省标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID() areaProvinceStateId?: string

  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '区域城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID() areaCityId?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 200, nullable: true, description: '地址。', example: '示例地址' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 200) address?: string | null

  @ApiPropertyOptional({ maxLength: 24, description: '联系电话。', example: '13800000000' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(6, 24) phone?: string

  @ApiPropertyOptional({ type: 'string', maxLength: 40, nullable: true, description: '行唯一标识。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 40) lineId?: string | null

  @ApiPropertyOptional({ type: [String], maxItems: 6, description: '专长。', example: ["示例文本"] })
  @IsOptional() @IsArray() @ArrayMaxSize(6) @IsString({ each: true }) specialties?: string[]

  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '传 null 清除图片；缺省保持原图。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID() profileImageMediaAssetId?: string | null

  @ApiPropertyOptional({ type: 'boolean', description: '是否星标；缺省保持原值。', example: true })
  @IsOptional() @IsBoolean() isStarred?: boolean
}

export class TechnicianIdParamsDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4') id!: string
}

export class TechnicianDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ enum: TECHNICIAN_KIND_VALUES, description: '业务类别。可选值：REPAIR=REPAIR；FORKLIFT=FORKLIFT。', example: 'REPAIR' })
  kind!: TechnicianKind

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', description: '区域。', example: '示例文本' })
  area!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '区域国家地区标识。', example: '00000000-0000-4000-8000-000000000001' })
  areaCountryRegionId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '区域省份州省标识。', example: '00000000-0000-4000-8000-000000000001' })
  areaProvinceStateId!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '区域城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  areaCityId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '地址。', example: '示例地址' })
  address!: string | null

  @ApiProperty({ type: 'string', description: '联系电话。', example: '13800000000' })
  phone!: string

  @ApiProperty({ type: 'string', nullable: true, description: '行唯一标识。', example: '示例文本' })
  lineId!: string | null

  @ApiProperty({ type: [String], description: '专长。', example: ["示例文本"] })
  specialties!: string[]

  @ApiProperty({ type: 'boolean', description: '是否在姓名前显示星标。', example: true })
  isStarred!: boolean

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '名片/GoogleMap 截图媒体资产 id。', example: '00000000-0000-4000-8000-000000000001' })
  profileImageMediaAssetId!: string | null

  @ApiProperty({ type: 'boolean', description: '当前登录用户是否可修改/删除该记录。', example: true })
  canManage!: boolean

  @ApiProperty({ type: 'boolean', description: '记录是否由当前登录用户新增。', example: true })
  isOwn!: boolean

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class TechnicianListDto {
  @ApiProperty({ type: () => [TechnicianDto], description: '当前页数据列表。' })
  items!: TechnicianDto[]
}

export class TechnicianImageUploadDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  mediaAssetId!: string

  @ApiProperty({ type: 'string', description: '文件名。', example: 'example.png' })
  fileName!: string
}
