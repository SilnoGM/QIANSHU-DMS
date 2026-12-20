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
  ValidateIf,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export const ExchangeRateStatusFilter = {
  CONFIGURED: 'CONFIGURED',
  UNCONFIGURED: 'UNCONFIGURED',
} as const

export type ExchangeRateStatusFilter =
  (typeof ExchangeRateStatusFilter)[keyof typeof ExchangeRateStatusFilter]

export class ExchangeRateIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '汇率比例标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID(undefined, { message: '必须是有效的 UUID' })
  exchangeRateId!: string
}

export class ExchangeRateListQueryDto {
  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '查询条件。', example: '示例文本' })
  @ValidateIf((_object: ExchangeRateListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须为 1 到 128 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  query?: string

  @ApiPropertyOptional({ type: 'string', enum: ExchangeRateStatusFilter, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @ValidateIf((_object: ExchangeRateListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(ExchangeRateStatusFilter, { message: '必须是有效的配置状态' })
  status?: ExchangeRateStatusFilter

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
}
