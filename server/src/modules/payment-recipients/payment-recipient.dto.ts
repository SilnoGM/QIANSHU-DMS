import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, IsArray, IsIn, IsInt, IsOptional, IsString, IsUUID, Max, Min, ValidateNested } from 'class-validator'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export const PAYMENT_RECIPIENT_METHODS = ['ALIPAY', 'WECHAT', 'BANK_TRANSFER'] as const
export type PaymentRecipientMethod = typeof PAYMENT_RECIPIENT_METHODS[number]
export class PaymentRecipientAccountInputDto {
  @ApiProperty({ enum: PAYMENT_RECIPIENT_METHODS, description: '付款方式。可选值：ALIPAY=ALIPAY；WECHAT=WECHAT；BANK_TRANSFER=银行调拨。', example: 'ALIPAY' }) @IsIn(PAYMENT_RECIPIENT_METHODS) paymentMethod!: PaymentRecipientMethod
  @ApiProperty({ maxLength: 128, description: '收件人姓名。', example: '示例收件人' }) @IsString() @IsUnicodeCodePointLength(1, 128) recipientName!: string
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '二维码媒体资产标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsOptional() @IsUUID('4') qrMediaAssetId?: string | null
  @ApiPropertyOptional({ type: 'string', maxLength: 128, nullable: true, description: '银行名称。', example: '示例名称' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) bankName?: string | null
  @ApiPropertyOptional({ type: 'string', maxLength: 128, nullable: true, description: '银行账户。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) bankAccount?: string | null
  @ApiPropertyOptional({ type: 'string', maxLength: 128, nullable: true, description: '银行分支。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) bankBranch?: string | null
}
export class PaymentRecipientAccountDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: PAYMENT_RECIPIENT_METHODS, description: '付款方式。可选值：ALIPAY=ALIPAY；WECHAT=WECHAT；BANK_TRANSFER=银行调拨。', example: 'ALIPAY' }) paymentMethod!: PaymentRecipientMethod
  @ApiProperty({ description: '收件人姓名。', example: '示例收件人' }) recipientName!: string
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '二维码媒体资产标识。', example: '00000000-0000-4000-8000-000000000001' }) qrMediaAssetId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '二维码内容地址。', example: '/api/example/content' }) qrContentUrl!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '银行名称。', example: '示例名称' }) bankName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '银行账户。', example: '示例文本' }) bankAccount!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '银行分支。', example: '示例文本' }) bankBranch!: string | null
}
export class PaymentRecipientProfileDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: [PaymentRecipientAccountDto], description: '账户。' }) accounts!: PaymentRecipientAccountDto[]
}
export class PaymentRecipientPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}
export class SupplierPaymentProfileDto {
  @ApiProperty({ description: '供应商值。', example: '示例文本' }) supplierValue!: string
  @ApiProperty({ description: '供应商名称。', example: '示例供应商' }) supplierName!: string
  @ApiProperty({ description: '供应商是否启用。', example: true }) supplierEnabled!: boolean
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: [PaymentRecipientAccountDto], description: '账户。' }) accounts!: PaymentRecipientAccountDto[]
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string | null
  @ApiProperty({ type: () => PaymentRecipientPersonDto, nullable: true, description: '更新人。' }) updatedBy!: PaymentRecipientPersonDto | null
}
export class SupplierPaymentProfileQueryDto {
  @ApiPropertyOptional({ type: Number, default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page: number = 1
  @ApiPropertyOptional({ type: Number, default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize: number = 20
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}
export class SupplierPaymentProfilePageDto {
  @ApiProperty({ type: [SupplierPaymentProfileDto], description: '当前页数据列表。' }) items!: SupplierPaymentProfileDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}
export class SupplierPaymentProfileSaveDto {
  @ApiProperty({ minimum: 0, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(0) @Max(Number.MAX_SAFE_INTEGER) expectedVersion!: number
  @ApiProperty({ type: [PaymentRecipientAccountInputDto], maxItems: 3, description: '账户。' }) @IsArray() @ArrayMaxSize(3) @ValidateNested({ each: true }) @Type(() => PaymentRecipientAccountInputDto) accounts!: PaymentRecipientAccountInputDto[]
}
export class SupplierPaymentProfileParamDto {
  @ApiProperty({ maxLength: 64, description: '供应商值。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) supplierValue!: string
}
export class PaymentRecipientImageParamDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class PaymentRecipientImageUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' }) mediaType!: 'IMAGE'
  @ApiProperty({ description: 'MIME 类型。', example: '示例文本' }) mimeType!: string
  @ApiProperty({ description: '文件大小（字节，十进制字符串）。', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
}

export class PackagingPaymentProfileDto {
  @ApiProperty({ enum: ['CHENGXIN'], description: '渠道。可选值：CHENGXIN=CHENGXIN。', example: 'CHENGXIN' }) vendor!: 'CHENGXIN'
  @ApiProperty({ description: '渠道名称。', example: '示例名称' }) vendorName!: string
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: [PaymentRecipientAccountDto], description: '账户。' }) accounts!: PaymentRecipientAccountDto[]
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true , description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string | null
  @ApiProperty({ type: () => PaymentRecipientPersonDto, nullable: true , description: '更新人。' }) updatedBy!: PaymentRecipientPersonDto | null
}
