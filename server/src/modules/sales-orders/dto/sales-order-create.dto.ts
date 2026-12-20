import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsDefined,
  IsEnum,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateIf,
  ValidateNested,
} from 'class-validator'

import { SalesOrderLineType } from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

const AMOUNT_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u
const ACTUAL_UNIT_PRICE_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u
const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u

export class SalesOrderCustomerInputDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 24, description: '名称。', example: '示例名称' })
  @IsString()
  @IsUnicodeCodePointLength(1, 24)
  name!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '联系电话。', example: '13800000000' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  phone!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '国家地区标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('all')
  countryRegionId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '省份州省标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('all')
  provinceStateId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '城市标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('all')
  cityId!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 1000, description: '地址详情。', example: '示例地址' })
  @IsString()
  @IsUnicodeCodePointLength(1, 1000)
  addressDetail!: string

  @ApiPropertyOptional({ type: 'string', maxLength: 128, nullable: true, description: '客户 Facebook 名称，选填', example: '示例名称' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 128)
  fbName?: string | null

  @ApiPropertyOptional({ type: 'string', maxLength: 128, nullable: true, description: '客户 LINE 名称，选填', example: '示例名称' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 128)
  lineName?: string | null
}

export class SalesOrderLineInputDto {
  @ApiProperty({ enum: SalesOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  @IsEnum(SalesOrderLineType)
  lineType!: SalesOrderLineType

  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @ValidateIf((item: SalesOrderLineInputDto) => item.lineType === 'CATALOG')
  @IsUUID('4')
  productId?: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, required: false, description: '名称。', example: '示例名称' })
  @ValidateIf((item: SalesOrderLineInputDto) => item.lineType === 'CUSTOM')
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  name?: string

  @ApiProperty({
    example: '示例描述',
    type: 'string',
    maxLength: 1000,
    nullable: true,
    required: false,
    description: '行备注，选填；数据库产品行与临时产品行都可提交',
  })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 1000)
  description?: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    pattern: ACTUAL_UNIT_PRICE_PATTERN.source,
    description: '本单实际单价，非负且最多两位小数',
  })
  @IsString()
  @Matches(ACTUAL_UNIT_PRICE_PATTERN)
  actualUnitPriceAmount!: string

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 2_147_483_647, description: '数量。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  quantity!: number
}

export class SalesOrderIssuanceVoucherInputDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  mediaAssetId!: string
}

export class CreateSalesOrderRequestDto {
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' })
  @IsString()
  @Matches(DATE_PATTERN)
  orderDate!: string

  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' })
  @IsIn(['TWD', 'MYR'])
  currencyCode!: 'TWD' | 'MYR'

  @ApiProperty({ type: () => SalesOrderCustomerInputDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => SalesOrderCustomerInputDto)
  customer!: SalesOrderCustomerInputDto

  @ApiProperty({ type: () => [SalesOrderLineInputDto], minItems: 1, maxItems: 100 , description: '明细行。' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SalesOrderLineInputDto)
  lines!: SalesOrderLineInputDto[]

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source , description: '约定合计金额。', example: '3680.00' })
  @IsString()
  @Matches(AMOUNT_PATTERN)
  agreedTotalAmount!: string

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source , description: '定金应付金额。', example: '3680.00' })
  @IsString()
  @Matches(AMOUNT_PATTERN)
  depositDueAmount!: string

  @ApiProperty({ type: 'string', pattern: AMOUNT_PATTERN.source , description: '余额应付金额。', example: '3680.00' })
  @IsString()
  @Matches(AMOUNT_PATTERN)
  balanceDueAmount!: string

  @ApiProperty({ type: () => SalesOrderIssuanceVoucherInputDto })
  @IsDefined()
  @ValidateNested()
  @Type(() => SalesOrderIssuanceVoucherInputDto)
  issuanceVoucher!: SalesOrderIssuanceVoucherInputDto

  @ApiProperty({ type: 'string', maxLength: 1000, nullable: true , description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 1000)
  remark!: string | null

  @ApiPropertyOptional({
    example: true,
    type: 'boolean',
    default: false,
    description: '补发配件订单：创建后不发布销售订单提交通知；缺省为新订单',
  })
  @ValidateIf((_object: CreateSalesOrderRequestDto, value: unknown) =>
    value !== undefined)
  @IsBoolean()
  isReplacementParts?: boolean
}
