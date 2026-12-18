import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsInt,
  IsOptional,
  IsString,
  IsUUID,
  Matches,
  Max,
  Min,
  ValidateNested,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import { SalesOrderLineInputDto } from './sales-order-create.dto'

const ACTUAL_UNIT_PRICE_PATTERN = /^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u

export class SalesOrderExistingLineTargetDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  lineId!: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 128, description: '名称。', example: '示例名称' })
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  name!: string

  @ApiProperty({ type: 'string', maxLength: 1000, nullable: true, description: '业务说明。', example: '示例描述' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 1000)
  description!: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    pattern: ACTUAL_UNIT_PRICE_PATTERN.source,
    description: '既有销售明细修改后的本单售价，非负且最多两位小数',
  })
  @IsString()
  @Matches(ACTUAL_UNIT_PRICE_PATTERN)
  actualUnitPriceAmount!: string

  @ApiProperty({ type: 'integer', minimum: 0, maximum: 2_147_483_647, description: '期望数量。', example: 1 })
  @IsInt()
  @Min(0)
  @Max(2_147_483_647)
  desiredQuantity!: number
}

export class SalesOrderProductsUpdateRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 2_147_483_647 , description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  expectedVersion!: number

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 500 , description: '原因说明。', example: '示例原因' })
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  reason!: string

  @ApiProperty({ type: 'boolean', description: '确认定金减少。', example: true })
  @IsBoolean()
  confirmDepositReduction!: boolean

  @ApiProperty({ type: () => [SalesOrderExistingLineTargetDto], minItems: 1, maxItems: 100 , description: '现有明细行。' })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SalesOrderExistingLineTargetDto)
  existingLines!: SalesOrderExistingLineTargetDto[]

  @ApiProperty({ type: () => [SalesOrderLineInputDto], maxItems: 100 , description: '新建明细行。' })
  @IsArray()
  @ArrayMaxSize(100)
  @ValidateNested({ each: true })
  @Type(() => SalesOrderLineInputDto)
  newLines!: SalesOrderLineInputDto[]
}
