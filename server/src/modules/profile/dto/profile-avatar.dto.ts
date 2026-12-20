import { ApiProperty } from '@nestjs/swagger'
import { IsUUID } from 'class-validator'

export class ProfileAvatarUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  mediaAssetId!: string

  @ApiProperty({ maxLength: 2048 , description: '头像访问地址。', example: '/api/example/avatar' })
  avatarUrl!: string
}

export class ProfileAvatarParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  id!: string
}
