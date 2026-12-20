import { ApiProperty } from '@nestjs/swagger'
import { IsBoolean, IsString } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class PasswordResetRequestDto {
  @ApiProperty({
    description: '新建密码。',
    example: 'ExamplePass123!',
    type: 'string',
    format: 'password',
    minLength: 8,
    maxLength: 20,
    writeOnly: true,
  })
  @IsString()
  @IsUnicodeCodePointLength(8, 20)
  newPassword!: string

  @ApiProperty({ type: 'boolean', description: '必须变更密码。', example: true })
  @IsBoolean()
  mustChangePassword!: boolean
}
