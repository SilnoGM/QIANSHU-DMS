import { ApiProperty } from '@nestjs/swagger'

import { UserStatus } from '../../../generated/prisma/enums'

export class AdminUserProfileDto {
  @ApiProperty({ type: 'string', maxLength: 254, nullable: true, description: '邮箱地址。', example: 'example@example.com' })
  email!: string | null

  @ApiProperty({ type: 'string', maxLength: 16, nullable: true, description: '手机E.164。', example: '13800000000' })
  mobileE164!: string | null

  @ApiProperty({ type: 'string', maxLength: 2048, nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', maxLength: 3, nullable: true, description: '出单人前缀；最多 3 个汉字', example: '示例文本' })
  issuerPrefix!: string | null

  @ApiProperty({ type: 'string', maxLength: 2000, nullable: true, description: '业务备注。', example: '示例备注' })
  remark!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}

export class UserDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '登录用户名。', example: 'example_user' })
  username!: string

  @ApiProperty({ type: 'string', maxLength: 128, description: '展示名称。', example: '示例名称' })
  displayName!: string

  @ApiProperty({ type: 'string', enum: [UserStatus.ACTIVE, UserStatus.DISABLED], description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  status!: UserStatus

  @ApiProperty({ type: 'boolean', description: '必须变更密码。', example: true })
  mustChangePassword!: boolean

  @ApiProperty({
    description: '角色标识列表。',
    example: ["00000000-0000-4000-8000-000000000001"],
    type: 'array',
    items: { type: 'string', format: 'uuid' },
    uniqueItems: true,
  })
  roleIds!: string[]

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '最后登录时间。', example: '2026-12-01T08:00:00.000Z' })
  lastLoginAt!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string

  @ApiProperty({ type: () => AdminUserProfileDto })
  profile!: AdminUserProfileDto
}

export class UserPageDto {
  @ApiProperty({ type: [UserDto], description: '当前页数据列表。' })
  items!: UserDto[]

  @ApiProperty({ type: 'integer', minimum: 1 , description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100 , description: '每页返回条数。', example: 1 })
  pageSize!: number

  @ApiProperty({ type: 'integer', minimum: 0 , description: '符合条件的总记录数。', example: 1 })
  total!: number
}
