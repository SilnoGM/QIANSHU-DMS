import { ApiProperty } from '@nestjs/swagger'

export class CurrencyCatalogItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', minLength: 3, maxLength: 3, description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true, description: '英文名称。', example: '示例名称' })
  englishName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '符号。', example: '示例文本' })
  symbol!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 4, description: '最小单位。', example: 1 })
  minorUnit!: number

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '是否基础。', example: true })
  isBase!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number
}

export class CurrencyDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', minLength: 3, maxLength: 3, description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true, description: '英文名称。', example: '示例名称' })
  englishName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '符号。', example: '示例文本' })
  symbol!: string | null

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 4, description: '最小单位。', example: 1 })
  minorUnit!: number

  @ApiProperty({ type: 'boolean', description: '是否启用。', example: true })
  enabled!: boolean

  @ApiProperty({ type: 'boolean', description: '是否基础。', example: true })
  isBase!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  sortOrder!: number

  @ApiProperty({ type: 'boolean', description: '汇率比例已配置。', example: true })
  exchangeRateConfigured!: boolean

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class CurrencyPageDto {
  @ApiProperty({ type: () => [CurrencyDto], description: '当前页数据列表。' })
  items!: CurrencyDto[]

  @ApiProperty({ type: 'integer', minimum: 1 , description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100 , description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0 , description: '符合条件的总记录数。', example: 1 })
  total!: number
}
