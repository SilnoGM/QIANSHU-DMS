import { ApiProperty } from '@nestjs/swagger'

export class AuthUserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'boolean', description: '必须变更密码。', example: true })
  mustChangePassword!: boolean
}

export class AuthSessionDto {
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '最后活跃时间。', example: '2026-12-01T08:00:00.000Z' })
  lastActivityAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '空闲到期时间。', example: '2026-12-01T08:00:00.000Z' })
  idleExpiresAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '绝对到期时间。', example: '2026-12-01T08:00:00.000Z' })
  absoluteExpiresAt!: string
}

/**
 * 前端恢复身份所需的完整、非敏感快照。
 *
 * Session id、Cookie、token、Hash 与密码均不属于响应模型；permissions 的去重与
 * 排序由读取实时权限的业务服务保证，Schema 使用 uniqueItems 固化无重复契约。
 */
export class AuthContextDto {
  @ApiProperty({ type: AuthUserDto })
  user!: AuthUserDto

  @ApiProperty({
    description: '权限。',
    example: ["示例文本"],
    type: 'array',
    items: { type: 'string' },
    uniqueItems: true,
  })
  permissions!: string[]

  @ApiProperty({ type: AuthSessionDto })
  session!: AuthSessionDto
}
