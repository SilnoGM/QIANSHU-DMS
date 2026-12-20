import { ApiProperty } from '@nestjs/swagger'

import {
  DictionaryTone,
  type DictionaryTone as DictionaryToneValue,
} from '../../../generated/prisma/enums'

export class DictionaryTypeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', minLength: 3, maxLength: 64, description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 2_147_483_647, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '明细数量。', example: 1 })
  itemCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '是否启用明细数量。', example: 1 })
  enabledItemCount!: number

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class DictionaryItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '字典类型标识。', example: '00000000-0000-4000-8000-000000000001' })
  dictionaryTypeId!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '字段值。', example: '示例文本' })
  value!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '展示名称或标签。', example: '示例文本' })
  label!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'string', enum: DictionaryTone, description: '色调。可选值：DEFAULT=默认；PRIMARY=主要；SUCCESS=SUCCESS；WARNING=WARNING；DANGER=DANGER；INFO=信息。', example: 'DEFAULT' })
  tone!: DictionaryToneValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 2_147_483_647, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class DictionaryTypePageDto {
  @ApiProperty({ type: [DictionaryTypeDto], description: '当前页数据列表。' })
  items!: DictionaryTypeDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class DictionaryItemPageDto {
  @ApiProperty({ type: [DictionaryItemDto], description: '当前页数据列表。' })
  items!: DictionaryItemDto[]

  @ApiProperty({ type: 'integer', minimum: 1, description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class DictionaryCatalogItemDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '字段值。', example: '示例文本' })
  value!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '展示名称或标签。', example: '示例文本' })
  label!: string

  @ApiProperty({ type: 'string', enum: DictionaryTone, description: '色调。可选值：DEFAULT=默认；PRIMARY=主要；SUCCESS=SUCCESS；WARNING=WARNING；DANGER=DANGER；INFO=信息。', example: 'DEFAULT' })
  tone!: DictionaryToneValue

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '生效是否启用。', example: true })
  effectiveEnabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 2_147_483_647, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number
}

export class DictionaryCatalogDto {
  @ApiProperty({ type: 'string', minLength: 3, maxLength: 64, description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: [DictionaryCatalogItemDto], description: '当前页数据列表。' })
  items!: DictionaryCatalogItemDto[]
}

export class DictionaryCatalogBatchDto {
  @ApiProperty({ type: [DictionaryCatalogDto], description: '字典。' })
  dictionaries!: DictionaryCatalogDto[]

  @ApiProperty({
    description: '缺失编码列表。',
    example: ["示例文本"],
    type: 'array',
    items: { type: 'string', minLength: 3, maxLength: 64 },
  })
  missingCodes!: string[]
}
