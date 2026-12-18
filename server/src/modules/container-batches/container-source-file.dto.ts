import { ApiProperty } from '@nestjs/swagger'
import { IsUUID } from 'class-validator'

export class ContainerSourceFileIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class ContainerSourceFileDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
  @ApiProperty({ enum: ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'], description: 'MIME 类型。可选值：application/vnd.openxmlformats-officedocument.spreadsheetml.sheet=application/vnd.openxmlformats-officedocument.spreadsheetml.sheet。', example: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }) mimeType!: string
  @ApiProperty({ description: '文件字节大小，使用整数字符串表示。', example: '示例文本' }) sizeBytes!: string
}
