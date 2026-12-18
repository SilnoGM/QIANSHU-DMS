import { ApiProperty } from '@nestjs/swagger'

export class CurrentUserProfileDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '用户唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  userId!: string

  @ApiProperty({ type: 'string', maxLength: 254, nullable: true , description: '邮箱地址。', example: 'example@example.com' })
  email!: string | null

  @ApiProperty({ type: 'string', maxLength: 16, nullable: true , description: '手机E.164。', example: '13800000000' })
  mobileE164!: string | null

  @ApiProperty({ type: 'string', maxLength: 2048, nullable: true , description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string | null

  @ApiProperty({ type: 'string', maxLength: 3, nullable: true, description: '出单人前缀；最多 3 个汉字', example: '示例文本' })
  issuerPrefix!: string | null

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  updatedAt!: string
}
