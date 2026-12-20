import { ApiProperty } from '@nestjs/swagger'
import { ArrayUnique, IsArray, IsUUID } from 'class-validator'

export class ReplaceRolePermissionsRequestDto {
  @ApiProperty({
    description: '权限标识列表。',
    example: ["00000000-0000-4000-8000-000000000001"],
    type: 'array',
    items: { type: 'string', format: 'uuid' },
    uniqueItems: true,
  })
  @IsArray()
  @ArrayUnique()
  @IsUUID('all', { each: true })
  permissionIds!: string[]
}
