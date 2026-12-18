import { PaymentRecipientAccountDto, PaymentRecipientProfileDto } from '../../payment-recipients/payment-recipient.dto'
import { PurchaseOrderPaymentVoucherInputDto } from '../dto/purchase-order-mutation.dto'
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsInt, IsOptional, IsString, IsUUID, Max, Min, ValidateNested, IsDefined, IsArray, ArrayMinSize } from 'class-validator'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export class PurchasePayableIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class PurchasePayableListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 200, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(200) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}
export class PurchasePayablePayDto {
  @ApiProperty({ format: 'uuid', description: '收款人账户标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') recipientAccountId!: string
  @ApiProperty({ minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '收款人资料版本。', example: 1 }) @IsInt() @Min(1) @Max(Number.MAX_SAFE_INTEGER) recipientProfileVersion!: number
  @ApiProperty({ type: () => PurchaseOrderPaymentVoucherInputDto }) @IsDefined() @ValidateNested() @Type(() => PurchaseOrderPaymentVoucherInputDto) voucher!: PurchaseOrderPaymentVoucherInputDto
  @ApiProperty({ minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(Number.MAX_SAFE_INTEGER) expectedVersion!: number
  @ApiProperty({ maxLength: 64, description: '生效的 payment.method 字典值。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) paymentMethod!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '业务备注。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) remark?: string | null
}
export class PurchasePayablePersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}
export class PurchasePayableVoucherDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '内容访问地址。', example: '/api/example/content' }) contentUrl!: string
  @ApiProperty({ type: 'string', nullable: true, description: '标题。', example: '示例标题' }) title!: string | null
}
export class PurchasePayableReceiptDto {
  @ApiProperty({ type: () => PaymentRecipientAccountDto, nullable: true, description: '收款人。' }) recipient!: PaymentRecipientAccountDto | null
  @ApiProperty({ type: () => PurchasePayableVoucherDto, nullable: true, description: '凭证。' }) voucher!: PurchasePayableVoucherDto | null
}
export class PurchasePayableDto {
  @ApiProperty({ type: () => PurchasePayableReceiptDto, nullable: true, description: '付款收款。' }) paymentReceipt!: PurchasePayableReceiptDto | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: ['DEPOSIT', 'BALANCE'], description: '付款类型。可选值：DEPOSIT=定金；BALANCE=余额。', example: 'DEPOSIT' }) paymentType!: 'DEPOSIT' | 'BALANCE'
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) dueAmount!: string
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) paidAmount!: string
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) remainingAmount!: string
  @ApiProperty({ enum: ['PENDING_PAYMENT', 'PAID', 'NO_PAYMENT', 'CANCELLED'], description: '当前状态。可选值：PENDING_PAYMENT=待处理付款；PAID=已付；NO_PAYMENT=编号付款；CANCELLED=已取消。', example: 'PENDING_PAYMENT' }) status!: 'PENDING_PAYMENT' | 'PAID' | 'NO_PAYMENT' | 'CANCELLED'
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string | null
  @ApiProperty({ type: () => PurchasePayablePersonDto, nullable: true, description: '已付人。' }) paidBy!: PurchasePayablePersonDto | null
}
export class PurchasePayableOrderDto {
  @ApiProperty({ type: () => PaymentRecipientProfileDto, nullable: true, description: '付款收款人资料。' }) paymentRecipientProfile!: PaymentRecipientProfileDto | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) orderDate!: string
  @ApiProperty({ enum: ['SALES_LINKED', 'STOCK'], description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' }) purchaseType!: 'SALES_LINKED' | 'STOCK'
  @ApiProperty({ description: '供应商名称。', example: '示例供应商' }) supplierName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) purchaseTotalAmount!: string
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) currencyCode!: 'CNY'
  @ApiProperty({ enum: ['USER', 'COMPANY'], description: '账户归属人类型。可选值：USER=用户；COMPANY=公司。', example: 'USER' }) accountOwnerType!: 'USER' | 'COMPANY'
  @ApiProperty({ type: () => PurchasePayablePersonDto, nullable: true, description: '归属人。' }) owner!: PurchasePayablePersonDto | null
  /** 已按「【货件唛头】后缀」拼好；列表与对账单图片直接使用，不再各自拼接。 */
  @ApiProperty({ type: [String], description: '格式化后的货件唛头，最多返回 6 个；排除已取消货件与空唛头。', example: ["示例文本"] }) shippingMarks!: string[]
  @ApiProperty({ description: '历史销售级唛头（前缀加客户后缀）；权威唛头以各货件渲染后的 shippingMarks 为准。', example: '示例文本' }) shippingMarkSuffix!: string
  @ApiProperty({ description: '生效货件数量，用于折叠剩余唛头。', example: 1 }) shippingMarkCount!: number
  @ApiProperty({ type: [PurchasePayableDto], description: '当前页数据列表。' }) items!: PurchasePayableDto[]
}
export class PurchasePayableOrderPageDto {
  @ApiProperty({ type: [PurchasePayableOrderDto], description: '当前页数据列表。' }) items!: PurchasePayableOrderDto[]
  @ApiProperty({ description: '采购订单分组总数，不是分期行数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}

export class PurchasePayableVoucherIdDto extends PurchasePayableIdDto {
  @ApiProperty({ format: 'uuid', description: '单据标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') documentId!: string
}
export class PurchasePayableVoucherUploadRequestDto {
  @ApiProperty({ enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' }) mediaType!: 'IMAGE'
  @ApiProperty({ type: 'string', format: 'binary', description: '文件。' }) file!: unknown
}
export class PurchasePayableVoucherUploadDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' }) mediaType!: 'IMAGE'
  @ApiProperty({ description: 'MIME 类型。', example: '示例文本' }) mimeType!: string
  @ApiProperty({ description: '文件大小（字节，十进制字符串）。', example: '示例文本' }) sizeBytes!: string
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
}

export class PurchasePayableBatchSupplierDto {
  @ApiProperty({ description: '字段值。', example: '示例文本' }) value!: string
  @ApiProperty({ description: '展示名称或标签。', example: '示例文本' }) label!: string
}
export class PurchasePayableBatchSuppliersDto {
  @ApiProperty({ type: [PurchasePayableBatchSupplierDto], description: '当前页数据列表。' }) items!: PurchasePayableBatchSupplierDto[]
}
export class PurchasePayableBatchOrdersQueryDto {
  @ApiProperty({ maxLength: 64, description: '供应商值。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) supplierValue!: string
}
export class PurchasePayableBatchOrdersDto {
  @ApiProperty({ type: [PurchasePayableOrderDto], description: '当前页数据列表。' }) items!: PurchasePayableOrderDto[]
}
export class PurchasePayableBatchItemDto {
  @ApiProperty({ format: 'uuid', description: '应付标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') payableId!: string
  @ApiProperty({ minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(Number.MAX_SAFE_INTEGER) expectedVersion!: number
  @ApiProperty({ type: () => PurchaseOrderPaymentVoucherInputDto }) @IsDefined() @ValidateNested() @Type(() => PurchaseOrderPaymentVoucherInputDto) voucher!: PurchaseOrderPaymentVoucherInputDto
}
export class PurchasePayableBatchPayDto extends PurchasePayableBatchOrdersQueryDto {
  @ApiProperty({ format: 'uuid', description: '收款人账户标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') recipientAccountId!: string
  @ApiProperty({ minimum: 1, maximum: Number.MAX_SAFE_INTEGER, description: '收款人资料版本。', example: 1 }) @IsInt() @Min(1) @Max(Number.MAX_SAFE_INTEGER) recipientProfileVersion!: number
  @ApiProperty({ maxLength: 64, description: '付款方式。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) paymentMethod!: string
  @ApiProperty({ type: [PurchasePayableBatchItemDto], minItems: 1, description: '当前页数据列表。' }) @IsArray() @ArrayMinSize(1) @ValidateNested({ each: true }) @Type(() => PurchasePayableBatchItemDto) items!: PurchasePayableBatchItemDto[]
}
export class PurchasePayableBatchResultDto {
  @ApiProperty({ type: [String], format: 'uuid', description: '订单标识列表。', example: ["00000000-0000-4000-8000-000000000001"] }) orderIds!: string[]
  @ApiProperty({ minimum: 1 , description: '付款数量。', example: 1 }) paymentCount!: number
}
