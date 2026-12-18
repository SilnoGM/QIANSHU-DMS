import { ApiProperty } from '@nestjs/swagger'

import {
  RegionLevel,
  type RegionLevel as RegionLevelValue,
} from '../../../generated/prisma/enums'

export class RegionDto {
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

  @ApiProperty({ type: 'string', nullable: true, description: '来源名称。', example: '示例名称' })
  sourceName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '来源编码。', example: 'EXAMPLE' })
  sourceCode!: string | null

  @ApiProperty({ type: 'string', description: '行政区划类型。', example: '示例文本' })
  administrativeType!: string

  @ApiProperty({ type: 'string', enum: RegionLevel, description: '层级。可选值：COUNTRY_REGION=国家地区；PROVINCE_STATE=省份州省；CITY=城市。', example: 'COUNTRY_REGION' })
  level!: RegionLevelValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class RegionPageDto {
  @ApiProperty({ type: () => [RegionDto], description: '当前页数据列表。' })
  items!: RegionDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class RegionMutationResultDto {
  @ApiProperty({ type: () => RegionDto })
  region!: RegionDto

  @ApiProperty({ type: 'integer', minimum: 0 , description: '受影响数量。', example: 1 })
  affectedCount!: number
}
