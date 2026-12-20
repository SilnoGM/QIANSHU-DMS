import { ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsEnum,
  IsInt,
  IsString,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import {
  UserStatus,
  type UserStatus as UserStatusValue,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class UserListQueryDto {
  @ApiPropertyOptional({ type: 'integer', minimum: 1, default: 1, description: '页码，从 1 开始。', example: 1 })
  @Type(() => Number)
  @IsInt()
  @Min(1)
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
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize = 20

  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128, description: '登录用户名。', example: 'example_user' })
  @ValidateIf((_object: UserListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  username?: string

  @ApiPropertyOptional({
    description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。',
    example: 'ACTIVE',
    type: 'string',
    enum: [UserStatus.ACTIVE, UserStatus.DISABLED],
  })
  @ValidateIf((_object: UserListQueryDto, value: unknown) =>
    value !== undefined,
  )
  @IsEnum(UserStatus)
  status?: UserStatusValue
}
