import { ApiPropertyOptional } from '@nestjs/swagger'
import { Transform, Type } from 'class-transformer'
import {
  IsBoolean,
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
import { ProductStatus } from '../../../generated/prisma/enums'

export class ProductListQueryDto {
  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 128,
    description: '产品名称或产品编号，不区分大小写的包含匹配',
  })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value)
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须为 1 到 128 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  keyword?: string

  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 64,
    description: '精确供应商字典 raw value，不执行 trim 或大小写转换',
  })
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  supplierValue?: string

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '产品分类 ID 精确匹配',
  })
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID('4', { message: 'categoryId 必须是 UUID v4' })
  categoryId?: string

  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    format: 'uuid',
    description: '产品头 ID 精确匹配',
  })
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsUUID('4', { message: 'productHeadId 必须是 UUID v4' })
  productHeadId?: string

  @ApiPropertyOptional({
    example: 'ACTIVE',
    type: 'string',
    enum: ProductStatus,
    description: '产品状态精确匹配',
  })
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(ProductStatus, { message: '产品状态不在白名单内' })
  status?: ProductStatus

  @ApiPropertyOptional({
    example: true,
    type: 'boolean',
    description: '只看未分类产品（分类与产品头都为空）',
  })
  @Transform(({ value }: { value: unknown }) => {
    if (value === true || value === 'true') return true
    if (value === false || value === 'false') return false
    return value
  })
  @ValidateIf((_object: ProductListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsBoolean({ message: '必须是布尔值' })
  unclassified?: boolean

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
