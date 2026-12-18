import { ApiPropertyOptional } from '@nestjs/swagger'
import { IsString, Matches, ValidateIf } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class UpdateUserRequestDto {
  @ApiPropertyOptional({ type: 'string', minLength: 1, maxLength: 128 , description: '展示名称。', example: '示例名称' })
  @ValidateIf((object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined
      || (
        object.email === undefined
        && object.mobileE164 === undefined
        && object.avatarUrl === undefined
        && object.issuerPrefix === undefined
        && object.remark === undefined
      ),
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  displayName?: string

  @ApiPropertyOptional({
    description: '邮箱地址。',
    example: 'example@example.com',
    type: 'string',
    minLength: 1,
    maxLength: 254,
    nullable: true,
  })
  @ValidateIf((_object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 254)
  email?: string | null

  @ApiPropertyOptional({
    description: '手机E.164。',
    example: '13800000000',
    type: 'string',
    minLength: 1,
    maxLength: 16,
    nullable: true,
  })
  @ValidateIf((_object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 16)
  mobileE164?: string | null

  @ApiPropertyOptional({
    description: '头像访问地址。',
    example: '/api/example/avatar',
    type: 'string',
    minLength: 1,
    maxLength: 2048,
    nullable: true,
  })
  @ValidateIf((_object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 2048)
  avatarUrl?: string | null

  @ApiPropertyOptional({
    example: '示例文本',
    type: 'string',
    minLength: 1,
    maxLength: 3,
    nullable: true,
    description: '出单人前缀；最多 3 个汉字',
  })
  @ValidateIf((_object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 3)
  @Matches(/^\p{Script=Han}{1,3}$/u, { message: '出单人前缀最多 3 个汉字' })
  issuerPrefix?: string | null

  @ApiPropertyOptional({
    description: '业务备注。',
    example: '示例备注',
    type: 'string',
    minLength: 1,
    maxLength: 2000,
    nullable: true,
  })
  @ValidateIf((_object: UpdateUserRequestDto, value: unknown) =>
    value !== undefined && value !== null,
  )
  @IsString()
  @IsUnicodeCodePointLength(1, 2000)
  remark?: string | null
}
