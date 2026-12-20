import { ApiProperty } from '@nestjs/swagger'

import { CurrencyCatalogItemDto } from '../../currencies/dto/currency.dto'

export class ExchangeRateDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '币种标识。', example: '00000000-0000-4000-8000-000000000001' })
  currencyId!: string

  @ApiProperty({ type: 'string', example: '4.8', description: '外币单位数每人民币。' })
  foreignUnitsPerCny!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class ExchangeRateManagementItemDto {
  @ApiProperty({ type: () => CurrencyCatalogItemDto })
  currency!: CurrencyCatalogItemDto

  @ApiProperty({
    description: '当前比例。',
    type: () => ExchangeRateDto,
    nullable: true,
  })
  currentRate!: ExchangeRateDto | null
}

export class ExchangeRatePageDto {
  @ApiProperty({ type: () => [ExchangeRateManagementItemDto], description: '当前页数据列表。' })
  items!: ExchangeRateManagementItemDto[]

  @ApiProperty({ type: 'integer', minimum: 1 , description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100 , description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0 , description: '符合条件的总记录数。', example: 1 })
  total!: number
}
