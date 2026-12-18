import { ApiProperty } from '@nestjs/swagger'
import { IsString, Matches } from 'class-validator'

const UUID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/iu

export class NotificationContentMediaUploadDto {
  @ApiProperty({ format: 'uuid', description: '资产标识。', example: '00000000-0000-4000-8000-000000000001' }) assetId!: string
  @ApiProperty({ enum: ['image/jpeg', 'image/png', 'image/webp'], description: 'MIME 类型。可选值：image/jpeg=image/jpeg；image/png=image/png；image/webp=image/webp。', example: 'image/jpeg' }) mimeType!: string
  @ApiProperty({ type: 'string', description: '字节数（BigInt 以字符串传输）', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ type: 'integer', description: '宽度。', example: 1 }) width!: number
  @ApiProperty({ type: 'integer', description: '高度。', example: 1 }) height!: number
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
}

export class NotificationContentFileUploadDto {
  @ApiProperty({ format: 'uuid', description: '资产标识。', example: '00000000-0000-4000-8000-000000000001' }) assetId!: string
  @ApiProperty({ description: 'MIME 类型。', example: '示例文本' }) mimeType!: string
  @ApiProperty({ type: 'string', description: '字节数（BigInt 以字符串传输）', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
}

export class NotificationContentMediaParamDto {
  @ApiProperty({ format: 'uuid', description: '资产标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsString() @Matches(UUID_PATTERN) assetId!: string
}
