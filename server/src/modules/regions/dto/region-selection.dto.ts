import {
  ApiProperty,
  ApiPropertyOptional,
} from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsInt,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import {
  RegionLevel,
  type RegionLevel as RegionLevelValue,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class RegionOptionsQueryDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: RegionOptionsQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: '必须是有效的 UUID' })
  parentId?: string
}

export class RegionSearchQueryDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '查询条件。', example: '示例文本' })
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须为 1 到 128 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  query!: string

  @ApiPropertyOptional({
    description: '上限。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: 50,
    default: 20,
  })
  @Type(() => Number)
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(50, { message: '不能超过 50' })
  limit = 20
}

export class RegionCityIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: '必须是有效的 UUID' })
  cityId!: string
}

export class RegionOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  parentId!: string | null

  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true, description: '英文名称。', example: '示例名称' })
  englishName!: string | null

  @ApiProperty({ type: 'string', enum: RegionLevel, description: '层级。可选值：COUNTRY_REGION=国家地区；PROVINCE_STATE=省份州省；CITY=城市。', example: 'COUNTRY_REGION' })
  level!: RegionLevelValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: 'boolean', description: '是否子级。', example: true })
  hasChildren!: boolean
}

export class RegionPathNodeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  parentId!: string | null

  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true, description: '英文名称。', example: '示例名称' })
  englishName!: string | null

  @ApiProperty({ type: 'string', enum: RegionLevel, description: '层级。可选值：COUNTRY_REGION=国家地区；PROVINCE_STATE=省份州省；CITY=城市。', example: 'COUNTRY_REGION' })
  level!: RegionLevelValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: 'boolean', description: '是否子级。', example: true })
  hasChildren!: boolean
}

export class RegionPathDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  cityId!: string

  @ApiProperty({
    description: '路径。',
    type: () => [RegionPathNodeDto],
    minItems: 3,
    maxItems: 3,
  })
  path!: [
    RegionPathNodeDto,
    RegionPathNodeDto,
    RegionPathNodeDto,
  ]
}

export class RegionSearchItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  cityId!: string

  @ApiProperty({
    description: '路径。',
    type: () => [RegionPathNodeDto],
    minItems: 3,
    maxItems: 3,
  })
  path!: [
    RegionPathNodeDto,
    RegionPathNodeDto,
    RegionPathNodeDto,
  ]
}

export class RegionSearchResponseDto {
  @ApiProperty({ type: () => [RegionSearchItemDto], description: '当前页数据列表。' })
  items!: RegionSearchItemDto[]

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 50 , description: '上限。', example: 1 })
  limit!: number

  @ApiProperty({ type: 'boolean', description: '是否更多。', example: true })
  hasMore!: boolean
}
