import { ApiProperty } from '@nestjs/swagger'

/** 公开 Permission 目录只包含管理界面展示和授权选择所需的非敏感字段。 */
export class PermissionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: 'string', maxLength: 128 , description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ type: 'string', maxLength: 128 , description: '名称。', example: '示例名称' })
  name!: string

  @ApiProperty({ type: 'string', nullable: true , description: '业务说明。', example: '示例描述' })
  description!: string | null

  @ApiProperty({ type: 'boolean', description: '系统仅。', example: true })
  systemOnly!: boolean
}
