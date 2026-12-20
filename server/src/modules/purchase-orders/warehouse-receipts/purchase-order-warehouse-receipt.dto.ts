import { ApiProperty } from '@nestjs/swagger'
import { ArrayMaxSize, ArrayMinSize, ArrayUnique, IsArray, IsInt, IsISO8601, IsOptional, IsString, IsUUID, Matches, Max, Min, ValidateIf } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class PurchaseOrderWarehouseReceiptRequestDto {
  @ApiProperty({ type: 'integer', minimum: 1, maximum: Number.MAX_SAFE_INTEGER , description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(Number.MAX_SAFE_INTEGER)
  expectedVersion!: number

  @ApiProperty({ type: 'array', items: { type: 'string', format: 'uuid' }, minItems: 1, maxItems: 1000, uniqueItems: true , description: '货件标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsArray()
  @ArrayMinSize(1)
  @ArrayMaxSize(1000)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  partIds!: string[]

  @ApiProperty({ type: 'string', format: 'date-time', required: false, description: '实际入仓时间；省略时使用服务器当前时间，不能早于发货或晚于当前时间。', example: '2026-12-01T08:00:00.000Z' })
  @ValidateIf((_object, value: unknown) => value !== undefined)
  @IsISO8601({ strict: true, strictSeparator: true })
  @Matches(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?(Z|[+-]\d{2}:\d{2})$/u)
  receivedAt?: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, required: false , description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  remark?: string | null
}
