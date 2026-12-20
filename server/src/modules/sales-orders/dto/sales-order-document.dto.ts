import { ApiProperty } from '@nestjs/swagger'
import { IsOptional, IsString, IsUUID } from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class SalesOrderDocumentUploadRequestDto {
  @ApiProperty({ type: 'string', enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' })
  readonly mediaType!: 'IMAGE'

  /**
   * 可选的凭证用途。出单凭证、收款凭证与签收单共用本入口，且全部只允许图片；
   * 用途只决定对象池与业务归属，对象键一旦物化不可改写。缺省＝出单凭证。
   */
  @ApiProperty({
    description: '用途。可选值：PAYMENT_VOUCHER=付款凭证；DELIVERY_RECEIPT=交付收款。',
    example: 'PAYMENT_VOUCHER',
    type: 'string',
    enum: ['PAYMENT_VOUCHER', 'DELIVERY_RECEIPT'],
    required: false,
  })
  readonly purpose?: 'PAYMENT_VOUCHER' | 'DELIVERY_RECEIPT'

  @ApiProperty({ type: 'string', format: 'binary', description: '文件。' })
  readonly file!: string
}

export class SalesOrderTemporaryDocumentDto {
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

export class SalesOrderDeliveryReceiptRequestDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  mediaAssetId!: string

  @ApiProperty({ type: 'string', maxLength: 500, nullable: true , description: '业务备注。', example: '示例备注' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 500)
  remark!: string | null
}

export class SalesOrderDocumentIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  salesOrderId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '单据标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  documentId!: string
}
