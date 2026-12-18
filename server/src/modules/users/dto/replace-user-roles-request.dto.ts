import { ApiProperty } from '@nestjs/swagger'
import { IsArray, IsUUID } from 'class-validator'

export class ReplaceUserRolesRequestDto {
  @ApiProperty({
    description: '角色标识列表。',
    example: ["00000000-0000-4000-8000-000000000001"],
    type: 'array',
    items: { type: 'string', format: 'uuid' },
  })
  @IsArray()
  @IsUUID('all', { each: true })
  roleIds!: string[]
}
