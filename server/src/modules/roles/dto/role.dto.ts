import { ApiProperty } from '@nestjs/swagger'

/** Role 响应不返回 UserRole、审计或其他内部关系，只公开扁平权限 ID 快照。 */
export class RoleDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128 , description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', maxLength: 128 , description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true , description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'boolean', description: '是否系统。', example: true })
  isSystem!: boolean

  @ApiProperty({
    description: '权限标识列表。',
    example: ["00000000-0000-4000-8000-000000000001"],
    type: 'array',
    items: { type: 'string', format: 'uuid' },
    uniqueItems: true,
  })
  permissionIds!: string[]
}
