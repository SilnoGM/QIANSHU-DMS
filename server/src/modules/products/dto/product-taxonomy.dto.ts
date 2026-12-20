import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import {
  IsIn,
  IsString,
  IsUUID,
  Matches,
  ValidateIf,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

function normalizeName(value: unknown): unknown {
  return typeof value === 'string' ? value.trim().normalize('NFC') : value
}

function normalizeSupplierValue(value: unknown): unknown {
  return typeof value === 'string' ? value.trim() : value
}

export class ProductTaxonomyCategoryIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '分类标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4', { message: 'categoryId 必须是 UUID v4' })
  categoryId!: string
}

export class ProductTaxonomyHeadIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品头部标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4', { message: 'productHeadId 必须是 UUID v4' })
  productHeadId!: string
}

export class ProductTaxonomyCategoryListQueryDto {
  @ApiProperty({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 64,
    description: '供应商字典 raw value；分类必须按供应商作用域读取',
  })
  @Transform(({ value }: { value: unknown }) => normalizeSupplierValue(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  supplierValue!: string
}

export class ProductTaxonomyOptionsQueryDto {
  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 64,
    description: '按供应商过滤；省略时返回全部供应商的分类',
  })
  @ValidateIf((_object: ProductTaxonomyOptionsQueryDto, value: unknown) =>
    value !== undefined)
  @Transform(({ value }: { value: unknown }) => normalizeSupplierValue(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  supplierValue?: string
}

export class ProductTaxonomyHeadOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number
}

export class ProductTaxonomyCategoryOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '供应商值。', example: '示例文本' })
  readonly supplierValue!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: () => [ProductTaxonomyHeadOptionDto], description: '产品头部列表。' })
  readonly productHeads!: readonly ProductTaxonomyHeadOptionDto[]
}

export class ProductTaxonomyOptionsDto {
  @ApiProperty({ type: () => [ProductTaxonomyCategoryOptionDto], description: '分类。' })
  readonly categories!: readonly ProductTaxonomyCategoryOptionDto[]
}

export class ProductTaxonomyHeadListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '产品数量。', example: 1 })
  readonly productCount!: number
}

export class ProductTaxonomyCategoryListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '供应商值。', example: '示例文本' })
  readonly supplierValue!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '产品数量。', example: 1 })
  readonly productCount!: number

  @ApiProperty({ type: () => [ProductTaxonomyHeadListItemDto], description: '产品头部列表。' })
  readonly productHeads!: readonly ProductTaxonomyHeadListItemDto[]
}

export class ProductTaxonomyCategoryListDto {
  @ApiProperty({ type: () => [ProductTaxonomyCategoryListItemDto], description: '当前页数据列表。' })
  readonly items!: readonly ProductTaxonomyCategoryListItemDto[]
}

export class CreateProductTaxonomyCategoryRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '供应商值。', example: '示例文本' })
  @Transform(({ value }: { value: unknown }) => normalizeSupplierValue(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  supplierValue!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '名称。', example: '示例名称' })
  @Transform(({ value }: { value: unknown }) => normalizeName(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  name!: string
}

export class RenameProductTaxonomyCategoryRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '名称。', example: '示例名称' })
  @Transform(({ value }: { value: unknown }) => normalizeName(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  name!: string
}

export class CreateProductHeadRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '分类标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4', { message: 'categoryId 必须是 UUID v4' })
  categoryId!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '名称。', example: '示例名称' })
  @Transform(({ value }: { value: unknown }) => normalizeName(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  name!: string
}

export class RenameProductHeadRequestDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '名称。', example: '示例名称' })
  @Transform(({ value }: { value: unknown }) => normalizeName(value))
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  name!: string
}

export class MoveProductTaxonomyItemRequestDto {
  @ApiProperty({ type: 'string', enum: ['up', 'down'], description: '方向。可选值：up=up；down=down。', example: 'up' })
  @IsIn(['up', 'down'], { message: 'direction 必须是 up 或 down' })
  direction!: 'up' | 'down'
}

export class ProductTaxonomyTreeHeadDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '产品数量。', example: 1 })
  readonly productCount!: number
}

export class ProductTaxonomyTreeCategoryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', maxLength: 64, description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '排序值，用于接口约定的展示顺序。', example: 1 })
  readonly sortOrder!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '产品数量。', example: 1 })
  readonly productCount!: number

  @ApiProperty({ type: () => [ProductTaxonomyTreeHeadDto], description: '产品头部列表。' })
  readonly productHeads!: readonly ProductTaxonomyTreeHeadDto[]
}

export class ProductTaxonomyTreeSupplierDto {
  @ApiProperty({ type: 'string', maxLength: 64, description: '供应商值。', example: '示例文本' })
  readonly supplierValue!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '产品数量。', example: 1 })
  readonly productCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '未分类数量。', example: 1 })
  readonly unclassifiedCount!: number

  @ApiProperty({ type: () => [ProductTaxonomyTreeCategoryDto], description: '分类。' })
  readonly categories!: readonly ProductTaxonomyTreeCategoryDto[]
}

export class ProductTaxonomyTreeDto {
  @ApiProperty({ type: () => [ProductTaxonomyTreeSupplierDto], description: '供应商。' })
  readonly suppliers!: readonly ProductTaxonomyTreeSupplierDto[]

  @ApiProperty({ type: 'integer', minimum: 0 , description: '合计产品。', example: 1 })
  readonly totalProducts!: number

  @ApiProperty({ type: 'integer', minimum: 0 , description: '未分类数量。', example: 1 })
  readonly unclassifiedCount!: number
}
