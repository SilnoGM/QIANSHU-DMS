import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsString, IsUUID } from 'class-validator'

import { LoginRequestDto } from '../../auth/dto/login-request.dto'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export const MP_LOGIN_STATUSES = ['BOUND', 'UNBOUND'] as const
export type MpLoginStatus = (typeof MP_LOGIN_STATUSES)[number]

export class MpLoginRequestDto {
  @ApiProperty({
    example: 'EXAMPLE',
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
    example: 'EXAMPLE',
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
  @ApiProperty({ format: 'uuid', description: '绑定标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  bindingId!: string
}

export class MpUserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'boolean', description: '必须变更密码。', example: true })
  mustChangePassword!: boolean

  @ApiProperty({ type: 'string', maxLength: 16, nullable: true, description: '手机E.164。', example: '13800000000' })
  mobileE164!: string | null

  @ApiProperty({ type: 'string', maxLength: 254, nullable: true, description: '邮箱地址。', example: 'example@example.com' })
  email!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '头像资产标识。', example: '00000000-0000-4000-8000-000000000001' })
  avatarAssetId!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后登录时间。', example: '2026-12-01T08:00:00.000Z' })
  lastLoginAt!: string | null
}

export class MpBindingDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    description: '仅保留前 4 位与后 4 位，完整 openid 不出接口',
  })
  maskedOpenid!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已绑定时间。', example: '2026-12-01T08:00:00.000Z' })
  boundAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后登录时间。', example: '2026-12-01T08:00:00.000Z' })
  lastLoginAt!: string | null

  @ApiProperty({ type: 'boolean', description: '当前。', example: true })
  current!: boolean
}

export class MpMeDto {
  @ApiProperty({ type: MpUserDto })
  user!: MpUserDto

  @ApiProperty({ type: [String], uniqueItems: true, description: '权限。', example: ["示例文本"] })
  permissions!: string[]

  @ApiProperty({ type: [MpBindingDto], description: '绑定。' })
  bindings!: MpBindingDto[]

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '当前绑定标识。', example: '00000000-0000-4000-8000-000000000001' })
  currentBindingId!: string | null
}

export class MpLoginResponseDto {
  @ApiProperty({ enum: MP_LOGIN_STATUSES, description: '当前状态。可选值：BOUND=已绑定；UNBOUND=UNBOUND。', example: 'BOUND' })
  status!: MpLoginStatus

  @ApiPropertyOptional({
    example: 'example-token',
    type: 'string',
    description: '仅 status=BOUND 时返回；调用方必须存入小程序本地存储',
  })
  token?: string

  @ApiPropertyOptional({ type: MpMeDto })
  me?: MpMeDto
}

export class MpBindResponseDto {
  @ApiProperty({ type: 'string', description: '访问令牌。', example: 'example-token' })
  token!: string

  @ApiProperty({ type: MpMeDto })
  me!: MpMeDto

  @ApiProperty({ type: 'boolean', description: '新增绑定。', example: true })
  addedBinding!: boolean
}

export class MpBindingsResponseDto {
  @ApiProperty({ type: [MpBindingDto], description: '当前页数据列表。' })
  items!: MpBindingDto[]
}
