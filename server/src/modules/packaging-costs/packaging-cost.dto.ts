import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, IsArray, IsDefined, IsIn, ValidateNested, IsEnum, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min } from 'class-validator'
import { PaymentRecipientAccountDto, PaymentRecipientAccountInputDto, PaymentRecipientProfileDto } from '../payment-recipients/payment-recipient.dto'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export enum PackagingCostStatusDto { PENDING_PAYMENT = 'PENDING_PAYMENT', PAID = 'PAID', CANCELLED = 'CANCELLED' }
export enum PackagingCostVendorDto { CHENGXIN = 'CHENGXIN', OTHER = 'OTHER' }
export enum PackagingCostImageKindDto { PACKAGING = 'PACKAGING', QUOTATION = 'QUOTATION', PAYMENT = 'PAYMENT' }
export class PackagingCostIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class PackagingCostImageParamsDto extends PackagingCostIdDto {
  @ApiProperty({ enum: PackagingCostImageKindDto, description: '业务类别。可选值：PACKAGING=包装；QUOTATION=报价；PAYMENT=付款。', example: 'PACKAGING' }) @IsEnum(PackagingCostImageKindDto) kind!: PackagingCostImageKindDto
}
export class PackagingCostListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: PackagingCostStatusDto, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' }) @IsOptional() @IsEnum(PackagingCostStatusDto) status?: PackagingCostStatusDto
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}
export class PackagingCostRequestCreateDto {
  @ApiPropertyOptional({ type: [PaymentRecipientAccountInputDto], minItems: 1, maxItems: 2, description: 'OTHER 时必填，仅支持 ALIPAY 或 WECHAT；CHENGXIN 时无需填写。' }) @IsOptional() @IsArray() @ArrayMaxSize(2) @ValidateNested({ each: true }) @Type(() => PaymentRecipientAccountInputDto) paymentRecipients?: PaymentRecipientAccountInputDto[]
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') shipmentId!: string
  @ApiProperty({ maxLength: 64, description: '来自 warehouse.packaging_type 的生效值。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) packagingType!: string
  @ApiProperty({ enum: PackagingCostVendorDto, description: '包装渠道。可选值：CHENGXIN=CHENGXIN；OTHER=其他。', example: 'CHENGXIN' }) @IsEnum(PackagingCostVendorDto) packagingVendor!: PackagingCostVendorDto
  @ApiProperty({ type: 'string', pattern: '^(0|[1-9]\\d{0,25})(\\.\\d{1,2})?$', description: '正数人民币金额，最多两位小数。', example: '3680.00' }) @IsString() @Matches(/^(0|[1-9]\d{0,25})(\.\d{1,2})?$/u) amount!: string
  @ApiProperty({ format: 'uuid', description: '包装图片媒体资产标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') packagingImageMediaAssetId!: string
  @ApiProperty({ format: 'uuid', description: '报价图片媒体资产标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') quotationImageMediaAssetId!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '业务备注。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
}
export class PackagingCostRequestUpdateAmountDto {
  @ApiProperty({ type: 'string', pattern: '^(0|[1-9]\\d{0,25})(\\.\\d{1,2})?$', description: '正数人民币金额，最多两位小数；仅待付款时可编辑。', example: '3680.00' }) @IsString() @Matches(/^(0|[1-9]\d{0,25})(\.\d{1,2})?$/u) amount!: string
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}
export class PackagingCostPaymentVoucherDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') mediaAssetId!: string
}
export class PackagingCostRequestPayDto {
  @ApiProperty({ format: 'uuid', description: '收款人账户标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') recipientAccountId!: string
  @ApiProperty({ minimum: 1, description: '收款人资料版本。', example: 1 }) @IsInt() @Min(1) recipientProfileVersion!: number
  @ApiProperty({ enum: ['ALIPAY', 'WECHAT'], description: '付款方式。可选值：ALIPAY=ALIPAY；WECHAT=WECHAT。', example: 'ALIPAY' }) @IsIn(['ALIPAY', 'WECHAT']) paymentMethod!: 'ALIPAY' | 'WECHAT'
  @ApiProperty({ type: () => PackagingCostPaymentVoucherDto }) @IsDefined() @ValidateNested() @Type(() => PackagingCostPaymentVoucherDto) voucher!: PackagingCostPaymentVoucherDto
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '业务备注。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}
export class PackagingCostPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}
export class PackagingCostImageDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ enum: ['image/jpeg', 'image/png', 'image/webp'], description: 'MIME 类型。可选值：image/jpeg=image/jpeg；image/png=image/png；image/webp=image/webp。', example: 'image/jpeg' }) mimeType!: string
  @ApiProperty({ description: '上传时的原始文件名。', example: 'example.png' }) originalFilename!: string
}
export class PackagingCostImageUploadDto extends PackagingCostImageDto {
  @ApiProperty({ enum: ['IMAGE'], description: '媒体类型。可选值：IMAGE=图片。', example: 'IMAGE' }) mediaType!: 'IMAGE'
  @ApiProperty({ type: 'string', description: '文件字节大小，使用整数字符串表示。', example: '示例文本' }) sizeBytes!: string
}
export class PackagingCostPaymentReceiptDto {
  @ApiProperty({ type: () => PaymentRecipientAccountDto, nullable: true, description: '收款人。' }) recipient!: PaymentRecipientAccountDto | null
  @ApiProperty({ type: () => PackagingCostImageDto, nullable: true, description: '凭证。' }) voucher!: PackagingCostImageDto | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
}
export class PackagingCostRequestDto {
  @ApiProperty({ type: () => PaymentRecipientProfileDto, nullable: true, description: '付款收款人资料。' }) paymentRecipientProfile!: PaymentRecipientProfileDto | null
  @ApiProperty({ type: () => PackagingCostPaymentReceiptDto, nullable: true, description: '付款收款。' }) paymentReceipt!: PackagingCostPaymentReceiptDto | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId!: string
  @ApiProperty({ description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string
  @ApiProperty({ description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string
  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) purchaseOrderId!: string
  @ApiProperty({ description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string
  @ApiProperty({ description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string
  @ApiProperty({ type: () => PackagingCostPersonDto }) owner!: PackagingCostPersonDto
  @ApiProperty({ description: '包装类型。', example: '示例文本' }) packagingType!: string
  @ApiProperty({ description: '包装类型名称。', example: '示例名称' }) packagingTypeName!: string
  @ApiProperty({ enum: PackagingCostVendorDto, description: '包装渠道。可选值：CHENGXIN=CHENGXIN；OTHER=其他。', example: 'CHENGXIN' }) packagingVendor!: PackagingCostVendorDto
  @ApiProperty({ description: '人民币金额，保留两位小数；待付款时可编辑，付款后不可修改。', example: '3680.00' }) amount!: string
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) currencyCode!: 'CNY'
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ enum: PackagingCostStatusDto, description: '当前状态。可选值：PENDING_PAYMENT=待处理付款；PAID=已付；CANCELLED=已取消。', example: 'PENDING_PAYMENT' }) status!: PackagingCostStatusDto
  @ApiProperty({ type: () => PackagingCostPersonDto }) submittedBy!: PackagingCostPersonDto
  @ApiProperty({ format: 'date-time', description: '提交时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiProperty({ type: () => PackagingCostPersonDto, nullable: true, description: '已付人。' }) paidBy!: PackagingCostPersonDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string | null
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: () => PackagingCostImageDto }) packagingImage!: PackagingCostImageDto
  @ApiProperty({ type: () => PackagingCostImageDto }) quotationImage!: PackagingCostImageDto
}
export class PackagingCostStatusCountsDto {
  @ApiProperty({ description: '待处理付款。', example: 1 }) PENDING_PAYMENT!: number
  @ApiProperty({ description: '已付。', example: 1 }) PAID!: number
  @ApiProperty({ description: '已取消。', example: 1 }) CANCELLED!: number
}
export class PackagingCostRequestPageDto {
  @ApiProperty({ type: [PackagingCostRequestDto], description: '当前页数据列表。' }) items!: PackagingCostRequestDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: () => PackagingCostStatusCountsDto }) statusCounts!: PackagingCostStatusCountsDto
}

export class PackagingCostShipmentIdDto {
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') shipmentId!: string
}
export class PackagingCostRequestSummaryDto {
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '包装类型名称。', example: '示例名称' }) packagingTypeName!: string
  @ApiProperty({ enum: PackagingCostVendorDto, description: '包装渠道。可选值：CHENGXIN=CHENGXIN；OTHER=其他。', example: 'CHENGXIN' }) packagingVendor!: PackagingCostVendorDto
  @ApiProperty({ description: '人民币金额，保留两位小数；待付款时可编辑，付款后不可修改。', example: '3680.00' }) amount!: string
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) currencyCode!: 'CNY'
  @ApiProperty({ enum: PackagingCostStatusDto, description: '当前状态。可选值：PENDING_PAYMENT=待处理付款；PAID=已付；CANCELLED=已取消。', example: 'PENDING_PAYMENT' }) status!: PackagingCostStatusDto
  @ApiProperty({ type: () => PackagingCostPersonDto }) submittedBy!: PackagingCostPersonDto
  @ApiProperty({ format: 'date-time', description: '提交时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiProperty({ type: () => PackagingCostPersonDto, nullable: true, description: '已付人。' }) paidBy!: PackagingCostPersonDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
}
export class PackagingCostShipmentContextDto {
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId!: string
  @ApiProperty({ type: 'string', nullable: true , description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true , description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ type: 'string', nullable: true , description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true , description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: () => PackagingCostPersonDto, nullable: true , description: '归属人。' }) owner!: PackagingCostPersonDto | null
  @ApiProperty({ type: [PackagingCostRequestSummaryDto], description: '该货件已有的申请列表，按 submittedAt 与 id 倒序排列。' }) existingRequests!: PackagingCostRequestSummaryDto[]
  @ApiProperty({ description: '符合条件。', example: true }) eligible!: boolean
  @ApiProperty({ type: 'string', enum: ['invalidShipment', 'noSalesSource', null], nullable: true , description: '不可用原因。可选值：invalidShipment=invalidShipment；noSalesSource=noSalesSource；null=null。', example: 'invalidShipment' }) unavailableReason!: 'invalidShipment' | 'noSalesSource' | null
}
