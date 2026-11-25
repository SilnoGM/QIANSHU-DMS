import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsString, IsUUID } from 'class-validator'

import { LoginRequestDto } from '../../auth/dto/login-request.dto'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export const MP_LOGIN_STATUSES = ['BOUND', 'UNBOUND'] as const
export type MpLoginStatus = (typeof MP_LOGIN_STATUSES)[number]

export class MpLoginRequestDto {
  @ApiProperty({
    type: 'string',
    minLength: 1,
    maxLength: 128,
    description: 'wx.login 返回的一次性 code，5 分钟内有效',
  })
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  code!: string
}

/** 复用 Web 登录的 username/password 校验；短密码交给认证服务统一映射为 INVALID_CREDENTIALS。 */
export class MpBindRequestDto extends LoginRequestDto {
  @ApiProperty({
    type: 'string',
    minLength: 1,
    maxLength: 128,
    description: 'wx.login 返回的一次性 code，5 分钟内有效',
  })
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  code!: string
}

export class MpBindingIdParamDto {
  @ApiProperty({ format: 'uuid' })
  @IsUUID('4')
  bindingId!: string
}

export class MpUserDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128 })
  username!: string

  @ApiProperty({ type: 'string', maxLength: 128 })
  displayName!: string

  @ApiProperty({ type: 'boolean' })
  mustChangePassword!: boolean

  @ApiProperty({ type: 'string', maxLength: 16, nullable: true })
  mobileE164!: string | null

  @ApiProperty({ type: 'string', maxLength: 254, nullable: true })
  email!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  avatarAssetId!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  lastLoginAt!: string | null
}

export class MpBindingDto {
  @ApiProperty({ type: 'string', format: 'uuid' })
  id!: string

  @ApiProperty({
    type: 'string',
    description: '仅保留前 4 位与后 4 位，完整 openid 不出接口',
  })
  maskedOpenid!: string

  @ApiProperty({ type: 'string', format: 'date-time' })
  boundAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  lastLoginAt!: string | null

  @ApiProperty({ type: 'boolean' })
  current!: boolean
}

export class MpMeDto {
  @ApiProperty({ type: MpUserDto })
  user!: MpUserDto

  @ApiProperty({ type: [String], uniqueItems: true })
  permissions!: string[]

  @ApiProperty({ type: [MpBindingDto] })
  bindings!: MpBindingDto[]

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true })
  currentBindingId!: string | null
}

export class MpLoginResponseDto {
  @ApiProperty({ enum: MP_LOGIN_STATUSES })
  status!: MpLoginStatus

  @ApiPropertyOptional({
    type: 'string',
    description: '仅 status=BOUND 时返回；调用方必须存入小程序本地存储',
  })
  token?: string

  @ApiPropertyOptional({ type: MpMeDto })
  me?: MpMeDto
}

export class MpBindResponseDto {
  @ApiProperty({ type: 'string' })
  token!: string

  @ApiProperty({ type: MpMeDto })
  me!: MpMeDto

  @ApiProperty({ type: 'boolean' })
  addedBinding!: boolean
}

export class MpBindingsResponseDto {
  @ApiProperty({ type: [MpBindingDto] })
  items!: MpBindingDto[]
}
