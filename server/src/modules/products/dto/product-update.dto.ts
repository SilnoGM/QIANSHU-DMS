import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Transform, Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsEnum,
  IsIn,
  IsInt,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator'

import { ProductStatus } from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  ProductAttributeInputDto,
  ProductMyrSalePriceInputDto,
  ProductPurchaseCostInputDto,
  ProductTwdSalePriceInputDto,
} from './product-create.dto'

const MAX_INT32 = 2_147_483_647

export class ProductIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4', { message: 'productId 必须是 UUID v4' })
  productId!: string
}

/** 列表启停专用请求：只允许状态与乐观锁版本，复用产品更新事务。 */
export class UpdateProductStatusRequestDto {
  @ApiProperty({ type: 'string', enum: ProductStatus, description: '当前状态。可选值：ACTIVE=生效；INACTIVE=INACTIVE。', example: 'ACTIVE' })
  @IsEnum(ProductStatus, { message: '产品状态不在白名单内' })
  status!: ProductStatus

  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(MAX_INT32, { message: '不能超过 2147483647' })
  expectedVersion!: number
}

/** 批量设置报表统计：单事务全有或全无；已处于目标状态的产品跳过。 */
export class BatchUpdateProductReportStatisticsRequestDto {
  @ApiProperty({
    example: ["00000000-0000-4000-8000-000000000001"],
    type: [String],
    format: 'uuid',
    minItems: 1,
    maxItems: 50,
    description: '待批量设置的产品 id，1–50 个且不能重复。',
  })
  @IsArray({ message: '必须选择产品' })
  @ArrayMinSize(1, { message: '至少选择 1 个产品' })
  @ArrayMaxSize(50, { message: '一次最多设置 50 个产品' })
  @ArrayUnique({ message: 'productIds 不能重复' })
  @IsUUID('4', { each: true, message: 'productIds 必须是 UUID v4' })
  readonly productIds!: readonly string[]

  @ApiProperty({
    example: true,
    type: 'boolean',
    description: 'true 表示不参与报表统计（不进入销售报表、采购报表等产品排行）；false 表示参与。',
  })
  @IsBoolean({ message: 'excludeFromSalesReport 必须是布尔值' })
  readonly excludeFromSalesReport!: boolean
}

/** 产品级默认别名：管理员维护，null 表示清除并回退产品名。 */
export class UpdateProductDefaultAliasRequestDto {
  @ApiProperty({
    description: '默认别名。',
    example: '示例文本',
    type: 'string',
    nullable: true,
    minLength: 1,
    maxLength: 36,
  })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim().normalize('NFC') : value)
  @ValidateIf((_object: UpdateProductDefaultAliasRequestDto, value: unknown) =>
    value !== null)
  @IsString({ message: '必须是字符串或 null' })
  @IsUnicodeCodePointLength(1, 36, { message: '默认别名长度必须为 1 到 36 个字符' })
  @Matches(/\S/u, { message: '默认别名不能为空白文本' })
  @Matches(/^[^\p{Cc}×]+$/u, { message: '默认别名不能包含控制字符或 ×' })
  defaultAlias!: string | null

  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(MAX_INT32, { message: '不能超过 2147483647' })
  expectedVersion!: number
}

export class MoveProductRequestDto {  @ApiProperty({ type: 'string', enum: ['up', 'down'], description: '方向。可选值：up=up；down=down。', example: 'up' })
  @IsIn(['up', 'down'], { message: 'direction 必须是 up 或 down' })
  direction!: 'up' | 'down'
}

/**
 * 产品编辑只暴露本阶段获准修改的业务字段。媒体、编号、审计字段和 version
 * 不在 DTO 中，因此会被全局 whitelist 直接拒绝，防止调用方越过业务边界。
 */
export class UpdateProductRequestDto {
  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128 , description: '名称。', example: '示例名称' })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim().normalize('NFC') : value)
  @ValidateIf((object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined
    || (
      object.status === undefined
      && object.supplierValue === undefined
      && object.categoryName === undefined
      && object.productHeadName === undefined
      && object.twdSalePrice === undefined
      && object.myrSalePrice === undefined
      && object.purchaseCost === undefined
      && object.attributes === undefined
      && object.remark === undefined
      && object.excludeFromShippingMark === undefined
      && object.excludeFromSalesReport === undefined
    ),
  )
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 128, { message: '长度必须为 1 到 128 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  name?: string

  @ApiPropertyOptional({
    description: '分类名称。',
    example: '示例名称',
    type: 'string',
    nullable: true,
    minLength: 1,
    maxLength: 64,
  })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim().normalize('NFC') : value)
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined && value !== null)
  @IsString({ message: '必须是字符串或 null' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  categoryName?: string | null

  @ApiPropertyOptional({
    description: '产品头部名称。',
    example: '示例名称',
    type: 'string',
    nullable: true,
    minLength: 1,
    maxLength: 64,
  })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim().normalize('NFC') : value)
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined && value !== null)
  @IsString({ message: '必须是字符串或 null' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  productHeadName?: string | null

  @ApiPropertyOptional({ type: 'string', enum: ProductStatus , description: '当前状态。可选值：ACTIVE=生效；INACTIVE=INACTIVE。', example: 'ACTIVE' })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @IsEnum(ProductStatus, { message: '产品状态不在白名单内' })
  status?: ProductStatus

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 64 , description: '供应商值。', example: '示例文本' })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value)
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @IsString({ message: '必须是字符串' })
  @IsUnicodeCodePointLength(1, 64, { message: '长度必须为 1 到 64 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  supplierValue?: string

  @ApiPropertyOptional({ type: () => ProductTwdSalePriceInputDto })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @ValidateNested()
  @Type(() => ProductTwdSalePriceInputDto)
  twdSalePrice?: ProductTwdSalePriceInputDto

  @ApiPropertyOptional({ type: () => ProductMyrSalePriceInputDto })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @ValidateNested()
  @Type(() => ProductMyrSalePriceInputDto)
  myrSalePrice?: ProductMyrSalePriceInputDto

  @ApiPropertyOptional({ type: () => ProductPurchaseCostInputDto })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @ValidateNested()
  @Type(() => ProductPurchaseCostInputDto)
  purchaseCost?: ProductPurchaseCostInputDto

  @ApiPropertyOptional({
    description: '属性。',
    type: () => ProductAttributeInputDto,
    isArray: true,
    maxItems: 50,
  })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @IsArray({ message: '必须是数组' })
  @ArrayMaxSize(50, { message: '不能超过 50 项' })
  @ValidateNested({ each: true })
  @Type(() => ProductAttributeInputDto)
  attributes?: ProductAttributeInputDto[]

  @ApiPropertyOptional({
    description: '业务备注。',
    example: '示例备注',
    type: 'string',
    nullable: true,
    maxLength: 512,
  })
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim().normalize('NFC') : value)
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined && value !== null)
  @IsString({ message: '必须是字符串或 null' })
  @IsUnicodeCodePointLength(1, 512, { message: '长度必须为 1 到 512 个字符' })
  @Matches(/\S/u, { message: '不能为空白文本' })
  remark?: string | null

  @ApiPropertyOptional({
    example: true,
    type: 'boolean',
    description: '为 true 时该产品的采购行不进入货件唛头后缀',
  })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @IsBoolean({ message: '必须是布尔值' })
  excludeFromShippingMark?: boolean

  @ApiPropertyOptional({
    example: true,
    type: 'boolean',
    description: '为 true 时该产品不参与报表统计（不进入销售报表、采购报表等产品排行）',
  })
  @ValidateIf((_object: UpdateProductRequestDto, value: unknown) =>
    value !== undefined)
  @IsBoolean({ message: '必须是布尔值' })
  excludeFromSalesReport?: boolean

  @ApiProperty({ type: 'integer', minimum: 1, maximum: MAX_INT32 , description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt({ message: '必须是整数' })
  @Min(1, { message: '不能小于 1' })
  @Max(MAX_INT32, { message: '不能超过 2147483647' })
  expectedVersion!: number
}
