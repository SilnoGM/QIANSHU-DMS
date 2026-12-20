import {
  ApiProperty,
  ApiPropertyOptional,
} from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsEnum,
  IsInt,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  type ValidationArguments,
  ValidateBy,
  ValidateIf,
} from 'class-validator'

import {
  RegionLevel,
  type RegionLevel as RegionLevelValue,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export const RegionOwnStatus = {
  ENABLED: 'ENABLED',
  DISABLED: 'DISABLED',
} as const

export type RegionOwnStatus =
  (typeof RegionOwnStatus)[keyof typeof RegionOwnStatus]

export const RegionAvailability = {
  EFFECTIVE: 'EFFECTIVE',
  ANCESTOR_DISABLED: 'ANCESTOR_DISABLED',
} as const

export type RegionAvailability =
  (typeof RegionAvailability)[keyof typeof RegionAvailability]

export const RegionSortBy = {
  CODE: 'code',
  NAME: 'name',
  SORT_ORDER: 'sortOrder',
  UPDATED_AT: 'updatedAt',
} as const

export type RegionSortBy =
  (typeof RegionSortBy)[keyof typeof RegionSortBy]

export const RegionSortOrder = {
  ASC: 'asc',
  DESC: 'desc',
} as const

export type RegionSortOrder =
  (typeof RegionSortOrder)[keyof typeof RegionSortOrder]

/**
 * `ownStatus=DISABLED` 已能完整描述节点自身状态，不能再与“有效性”组合，
 * 否则查询语义会变成一个永远为空或互相矛盾的条件。
 */
function IsCompatibleRegionAvailability(): PropertyDecorator {
  return ValidateBy({
    name: 'isCompatibleRegionAvailability',
    validator: {
      validate(value: unknown, arguments_: ValidationArguments): boolean {
        if (value === undefined) {
          return true
        }

        const query = arguments_.object as RegionListQueryDto
        return query.ownStatus !== RegionOwnStatus.DISABLED
      },
      defaultMessage(): string {
        return '自身停用状态不能与可用性筛选同时使用'
      },
    },
  })
}

export class RegionIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '地区标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: '必须是有效的 UUID' })
  regionId!: string
}

export class RegionListQueryDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID(undefined, { message: '必须是有效的 UUID' })
  parentId?: string

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '查询条件。', example: '示例文本' })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须为 1 到 128 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  query?: string

  @ApiPropertyOptional({ type: 'string', minLength: 2, maxLength: 64, description: '业务编码。', example: 'EXAMPLE' })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(2, 64, { message: '长度必须为 2 到 64 个字符' })
  @Matches(/^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$/u, {
    message: '只能包含英文字母、数字、点、下划线和连字符',
  })
  code?: string

  @ApiPropertyOptional({
    description: '本人状态。可选值：ENABLED=是否启用；DISABLED=已停用。',
    example: 'ENABLED',
    type: 'string',
    enum: RegionOwnStatus,
  })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(RegionOwnStatus, { message: '必须是有效的自身状态' })
  ownStatus?: RegionOwnStatus

  @ApiPropertyOptional({
    description: '可用性。可选值：EFFECTIVE=生效；ANCESTOR_DISABLED=已停用。',
    example: 'EFFECTIVE',
    type: 'string',
    enum: RegionAvailability,
  })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(RegionAvailability, { message: '必须是有效的可用性状态' })
  @IsCompatibleRegionAvailability()
  availability?: RegionAvailability

  @ApiPropertyOptional({
    description: '页码，从 1 开始。',
    example: 1,
    type: 'integer',
    minimum: 1,
    default: 1,
  })
  @Type(() => Number)
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  page = 1

  @ApiPropertyOptional({
    description: '每页返回条数。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: 100,
    default: 20,
  })
  @Type(() => Number)
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(100, { message: '不能超过 100' })
  pageSize = 20

  @ApiPropertyOptional({
    description: '排序人。可选值：sortOrder=sortOrder；code=编码；name=名称；updatedAt=updatedAt。',
    example: 'sortOrder',
    type: 'string',
    enum: RegionSortBy,
  })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(RegionSortBy, { message: '必须是有效的排序字段' })
  sortBy?: RegionSortBy

  @ApiPropertyOptional({
    description: '排序值，用于接口约定的展示顺序。可选值：asc=asc；desc=desc。',
    example: 'asc',
    type: 'string',
    enum: RegionSortOrder,
  })
  @ValidateIf((_object: RegionListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(RegionSortOrder, { message: '必须是有效的排序方向' })
  sortOrder?: RegionSortOrder
}

export class RegionNavigationNodeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true , description: '上级标识。', example: '00000000-0000-4000-8000-000000000001' })
  parentId!: string | null

  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true , description: '英文名称。', example: '示例名称' })
  englishName!: string | null

  @ApiProperty({ type: 'string', enum: RegionLevel , description: '层级。可选值：COUNTRY_REGION=国家地区；PROVINCE_STATE=省份州省；CITY=城市。', example: 'COUNTRY_REGION' })
  level!: RegionLevelValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: () => [RegionNavigationNodeDto], description: '子级。' })
  children!: RegionNavigationNodeDto[]
}
