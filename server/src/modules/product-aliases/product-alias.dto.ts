import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import {
  IsOptional,
  IsString,
  IsUUID,
  Matches,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

const PRODUCT_IDS_PATTERN = /^[0-9a-fA-F-]+(?:,[0-9a-fA-F-]+)*$/u
const ALIAS_ALLOWED_PATTERN = /^[^\p{Cc}×]+$/u

export class ProductAliasProductParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  productId!: string
}

export class ProductAliasListQueryDto {
  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    description: '逗号分隔的产品 UUID，最多 100 个；省略时返回本人全部别名',
  })
  @IsOptional()
  @IsString()
  @Matches(PRODUCT_IDS_PATTERN)
  @Transform(({ value }: { value: unknown }) => (
    typeof value === 'string' && value.trim() === '' ? undefined : value
  ))
  productIds?: string
}

export class UpsertProductAliasDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 36, description: '别名。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 36)
  @Matches(ALIAS_ALLOWED_PATTERN)
  alias!: string
}

export class ProductAliasDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productId!: string

  @ApiProperty({ type: 'string', description: '别名。', example: '示例文本' })
  readonly alias!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly updatedAt!: string
}

export class ProductAliasListDto {
  @ApiProperty({ type: () => [ProductAliasDto], description: '当前页数据列表。' })
  readonly items!: readonly ProductAliasDto[]
}
