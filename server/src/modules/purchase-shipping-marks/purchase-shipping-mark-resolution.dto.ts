import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsIn, Validate, ValidatorConstraint, type ValidationArguments, type ValidatorConstraintInterface } from 'class-validator'

import { isNormalizableDictionaryItemValue } from '../dictionaries/dictionary.normalizer'
import { NumberingRuleConfigResponseDto } from '../numbering/dto/numbering-response.dto'
import { SHIPPING_MARK_AVAILABILITIES, type ShippingMarkAvailability } from './shipping-mark-binding.dto'

@ValidatorConstraint({ name: 'shippingMarkSupplierForProductMode', async: false })
class ShippingMarkSupplierForProductMode implements ValidatorConstraintInterface {
  validate(value: unknown, arguments_: ValidationArguments): boolean {
    const { productMode } = arguments_.object as { productMode?: unknown }
    return productMode === 'CUSTOM'
      ? value === undefined
      : productMode === 'CATALOG' && isNormalizableDictionaryItemValue(value)
  }

  defaultMessage(): string {
    return 'supplierValue must be a stable dictionary value for CATALOG and absent for CUSTOM'
  }
}

export class PurchaseOrderShippingMarkResolutionQueryDto {
  @ApiProperty({ type: 'string', enum: ['CATALOG', 'CUSTOM'], description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  @IsIn(['CATALOG', 'CUSTOM'])
  productMode!: 'CATALOG' | 'CUSTOM'

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 64, description: 'CATALOG 必填供应商稳定 value；CUSTOM 禁止传入。', example: '示例文本' })
  @Validate(ShippingMarkSupplierForProductMode)
  supplierValue?: string
}

export class PurchaseOrderShippingMarkResolutionDto {
  @ApiProperty({ type: 'string', enum: ['CATALOG', 'CUSTOM'], description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  productMode!: 'CATALOG' | 'CUSTOM'

  @ApiProperty({ type: 'string', enum: ['SUPPLIER_BINDING', 'CUSTOM_RULE'], description: '匹配来源。可选值：SUPPLIER_BINDING=供应商绑定；CUSTOM_RULE=自定义规则。', example: 'SUPPLIER_BINDING' })
  matchSource!: 'SUPPLIER_BINDING' | 'CUSTOM_RULE'

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true , description: '规则标识。', example: '00000000-0000-4000-8000-000000000001' })
  ruleId!: string | null

  @ApiProperty({ type: 'string', nullable: true , description: '规则编码。', example: 'EXAMPLE' })
  ruleCode!: string | null

  @ApiProperty({ type: 'string', nullable: true , description: '名称。', example: '示例名称' })
  name!: string | null

  @ApiProperty({ type: 'integer', minimum: 1, nullable: true , description: '生效修订。', example: 1 })
  activeRevision!: number | null

  @ApiProperty({ type: NumberingRuleConfigResponseDto, nullable: true, description: '唛头规则当前生效配置；停用时仍可核对，不回退草稿。缺少生效版本或用途不符时为 null。' })
  activeConfig!: NumberingRuleConfigResponseDto | null

  @ApiProperty({ type: 'string', enum: SHIPPING_MARK_AVAILABILITIES , description: '可用性。可选值：AVAILABLE=可用；UNBOUND=UNBOUND；SUPPLIER_UNAVAILABLE=供应商不可用；RULE_MISSING=规则缺失；WRONG_PURPOSE=用途；RULE_DISABLED=规则已停用；NO_ACTIVE_VERSION=编号生效版本。', example: 'AVAILABLE' })
  availability!: ShippingMarkAvailability

  @ApiProperty({ type: 'string', description: '安全状态提示；AVAILABLE 不代表已预留容量或派发编号。', example: '示例消息' })
  message!: string

  @ApiProperty({ type: 'string', nullable: true, pattern: '^[0-9a-f]{64}$', minLength: 64, maxLength: 64, description: 'AVAILABLE 时返回场景摘要，其他状态为 null；不作为客户端指定规则的凭据。', example: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' })
  resolutionToken!: string | null
}
