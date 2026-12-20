import { Type } from 'class-transformer'
import {
  IsEnum,
  IsInt,
  IsString,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'
import { ApiPropertyOptional } from '@nestjs/swagger'

import {
  AuditEventType,
  type AuditEventType as AuditEventTypeValue,
  AuditOutcome,
  type AuditOutcome as AuditOutcomeValue,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export const AUDIT_PAGE_SIZE_MAXIMUM = 100
export const AUDIT_REQUEST_ID_MAXIMUM_LENGTH = 64

export class AuditEventListQueryDto {
  @ApiPropertyOptional({
    description: '页码，从 1 开始。',
    example: 1,
    type: 'integer',
    minimum: 1,
    default: 1,
  })
  @Type(() => Number)
  @ValidateIf((_object: AuditEventListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsInt()
  @Min(1)
  page?: number

  @ApiPropertyOptional({
    description: '每页返回条数。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: AUDIT_PAGE_SIZE_MAXIMUM,
    default: 20,
  })
  @Type(() => Number)
  @ValidateIf((_object: AuditEventListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsInt()
  @Min(1)
  @Max(AUDIT_PAGE_SIZE_MAXIMUM)
  pageSize?: number

  @ApiPropertyOptional({
    description: '申请标识。',
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string',
    minLength: 1,
    maxLength: AUDIT_REQUEST_ID_MAXIMUM_LENGTH,
  })
  @ValidateIf((_object: AuditEventListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, AUDIT_REQUEST_ID_MAXIMUM_LENGTH)
  requestId?: string

  @ApiPropertyOptional({
    description: '事件类型。',
    example: '示例文本',
    type: 'string',
    enum: Object.values(AuditEventType),
  })
  @ValidateIf((_object: AuditEventListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(AuditEventType)
  eventType?: AuditEventTypeValue

  @ApiPropertyOptional({
    description: '结果。可选值：SUCCESS=SUCCESS；FAILURE=失败。',
    example: 'SUCCESS',
    type: 'string',
    enum: [AuditOutcome.SUCCESS, AuditOutcome.FAILURE],
  })
  @ValidateIf((_object: AuditEventListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(AuditOutcome)
  outcome?: AuditOutcomeValue
}
