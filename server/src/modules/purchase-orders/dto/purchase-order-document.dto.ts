import { ApiProperty } from '@nestjs/swagger'
import { IsIn, IsOptional, IsString, IsUUID } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class PurchaseOrderDocumentAttachRequestDto {
  @ApiProperty({ enum: ['ORDER_ISSUANCE_VOUCHER', 'DELIVERY_RECEIPT'], description: '单据类型。可选值：ORDER_ISSUANCE_VOUCHER=订单发出凭证；DELIVERY_RECEIPT=交付收款。', example: 'ORDER_ISSUANCE_VOUCHER' })
  @IsIn(['ORDER_ISSUANCE_VOUCHER', 'DELIVERY_RECEIPT'])
  documentType!: 'ORDER_ISSUANCE_VOUCHER' | 'DELIVERY_RECEIPT'

  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  mediaAssetId!: string

  @ApiProperty({ type: 'string', maxLength: 500, required: false, nullable: true, description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  remark?: string | null
}

export class PurchaseOrderDocumentUploadRequestDto {
  @ApiProperty({ type: 'string', enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' })
  readonly mediaType!: 'IMAGE'

  @ApiProperty({ type: 'string', format: 'binary', description: '文件。' })
  readonly file!: string
}

export class PurchaseOrderTemporaryDocumentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly mediaAssetId!: string

  @ApiProperty({ enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' })
  readonly mediaType!: 'IMAGE'

  @ApiProperty({ type: 'string', description: 'MIME 类型。', example: '示例文本' })
  readonly mimeType!: string

  @ApiProperty({ type: 'string', pattern: '^\\d+$', description: '文件大小（字节，十进制字符串）。', example: '1024' })
  readonly sizeBytes!: string

  @ApiProperty({ type: 'string', description: '上传时的原始文件名。', example: 'example.png' })
  readonly originalFilename!: string
}
