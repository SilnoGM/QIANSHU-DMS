import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsString, IsUUID, Matches, Max, Min, ValidateIf } from 'class-validator'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export const SHIPPING_MARK_AVAILABILITIES = ['AVAILABLE', 'UNBOUND', 'SUPPLIER_UNAVAILABLE', 'RULE_MISSING', 'WRONG_PURPOSE', 'RULE_DISABLED', 'NO_ACTIVE_VERSION'] as const
export type ShippingMarkAvailability = typeof SHIPPING_MARK_AVAILABILITIES[number]

export class ShippingMarkOptionsQueryDto {
  @ApiPropertyOptional({ type: 'integer', default: 1, minimum: 1, maximum: 1_000_000, description: '页码，从 1 开始。', example: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(1_000_000)
  page = 1

  @ApiPropertyOptional({ type: 'integer', default: 20, minimum: 1, maximum: 100, description: '每页返回条数。', example: 20 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize = 20

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '关键词。', example: '示例文本' })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  @Matches(/\S/u)
  keyword?: string
}

export class ShippingMarkBindingQueryDto extends ShippingMarkOptionsQueryDto {
  @ApiPropertyOptional({ type: 'string', enum: ['BOUND', 'UNBOUND'], description: '绑定状态。可选值：BOUND=已绑定；UNBOUND=UNBOUND。', example: 'BOUND' })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsIn(['BOUND', 'UNBOUND'])
  bindingStatus?: 'BOUND' | 'UNBOUND'
}

export class ShippingMarkSupplierParamDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '供应商值。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  @Matches(/^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/u)
  supplierValue!: string
}

export class SaveShippingMarkBindingDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '规则标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID()
  ruleId!: string

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 2_147_483_646, description: '首次设置为 0，改绑传当前版本；不接受隐式覆盖。', example: 1 })
  @IsInt()
  @Min(0)
  @Max(2_147_483_646)
  expectedVersion!: number
}

export class ShippingMarkRuleSummaryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', description: '规则编码。', example: 'EXAMPLE' })
  ruleCode!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', enum: ['BUSINESS', 'SHIPPING_MARK'], description: '用途。可选值：BUSINESS=业务；SHIPPING_MARK=发运唛头。', example: 'BUSINESS' })
  purpose!: 'BUSINESS' | 'SHIPPING_MARK'

  @ApiProperty({ type: 'string', enum: ['DRAFT', 'ENABLED', 'DISABLED'], description: '当前状态。可选值：DRAFT=草稿；ENABLED=是否启用；DISABLED=已停用。', example: 'DRAFT' })
  status!: 'DRAFT' | 'ENABLED' | 'DISABLED'

  @ApiProperty({ type: 'integer', nullable: true, description: '生效修订。', example: 1 })
  activeRevision!: number | null
}

export class ShippingMarkRuleResolutionDto {
  @ApiProperty({ type: () => ShippingMarkRuleSummaryDto, nullable: true, description: '规则。' })
  rule!: ShippingMarkRuleSummaryDto | null

  @ApiProperty({ type: 'string', enum: SHIPPING_MARK_AVAILABILITIES, description: '可用性。可选值：AVAILABLE=可用；UNBOUND=UNBOUND；SUPPLIER_UNAVAILABLE=供应商不可用；RULE_MISSING=规则缺失；WRONG_PURPOSE=用途；RULE_DISABLED=规则已停用；NO_ACTIVE_VERSION=编号生效版本。', example: 'AVAILABLE' })
  availability!: ShippingMarkAvailability
}

export class ShippingMarkBindingDto extends ShippingMarkRuleResolutionDto {
  @ApiProperty({ type: 'string', description: '供应商值。', example: '示例文本' })
  supplierValue!: string

  @ApiProperty({ type: 'string', description: '供应商标签。', example: '示例文本' })
  supplierLabel!: string

  @ApiProperty({ type: 'boolean', description: '供应商是否启用。', example: true })
  supplierEnabled!: boolean

  @ApiProperty({ type: 'integer', minimum: 0, description: '未绑定时为 0。', example: 1 })
  version!: number

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string | null
}

export class ShippingMarkOptionsPageDto {
  @ApiProperty({ type: () => ShippingMarkRuleSummaryDto, isArray: true, description: '当前页数据列表。' })
  items!: ShippingMarkRuleSummaryDto[]

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 })
  total!: number
}

export class ShippingMarkBindingPageDto {
  @ApiProperty({ type: () => ShippingMarkBindingDto, isArray: true , description: '当前页数据列表。' })
  items!: ShippingMarkBindingDto[]

  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 })
  total!: number

  @ApiProperty({ type: () => ShippingMarkRuleResolutionDto, description: '固定 CUSTOM_MARK；不受供应商搜索或分页影响。' })
  customRule!: ShippingMarkRuleResolutionDto
}
