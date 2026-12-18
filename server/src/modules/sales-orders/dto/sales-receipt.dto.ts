import { MediaType, SalesOrderPaymentType } from '../../../generated/prisma/enums'
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsDefined, IsEnum, IsInt, IsOptional, IsString, IsUUID, Max, Min, ValidateNested } from 'class-validator'
import { SalesOrderPaymentRequestDto } from './sales-order-mutation.dto'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

export enum SalesReceiptStatusDto { PENDING_REVIEW = 'PENDING_REVIEW', PENDING_CONFIRM = 'PENDING_CONFIRM', PENDING_POSTING = 'PENDING_POSTING', APPROVED = 'APPROVED', REJECTED = 'REJECTED', CANCELLED = 'CANCELLED' }
export enum SalesReceiptViewDto { PENDING_REVIEW = 'PENDING_REVIEW', PENDING_CONFIRM = 'PENDING_CONFIRM', PENDING_POSTING = 'PENDING_POSTING', APPROVED = 'APPROVED', REJECTED = 'REJECTED', CANCELLED = 'CANCELLED', VOIDED = 'VOIDED' }
export class SalesReceiptRequestCreateDto extends SalesOrderPaymentRequestDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '已重新提交从标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') resubmittedFromId?: string | null
}
export class SalesReceiptIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class SalesReceiptOrderIdDto {
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') salesOrderId!: string
}
export class SalesReceiptOrderVoucherIdDto extends SalesReceiptOrderIdDto {
  @ApiProperty({ format: 'uuid', description: '申请标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') requestId!: string
}
export class SalesReceiptOrderRequestIdDto extends SalesReceiptOrderIdDto {
  @ApiProperty({ format: 'uuid', description: '申请标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') requestId!: string
}
export class SalesReceiptListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SalesReceiptViewDto, description: '财务视图，优先于 status；APPROVED 仅含未作废收款，VOIDED 仅含已通过后作废的收款', example: 'all' }) @IsOptional() @IsEnum(SalesReceiptViewDto) view?: SalesReceiptViewDto
  @ApiPropertyOptional({ enum: SalesReceiptStatusDto, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' }) @IsOptional() @IsEnum(SalesReceiptStatusDto) status?: SalesReceiptStatusDto
  @ApiPropertyOptional({ description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
  @ApiPropertyOptional({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) @IsOptional() @IsEnum({ TWD: 'TWD', MYR: 'MYR' }) currencyCode?: string
  @ApiPropertyOptional({ format: 'uuid', description: '账户归属人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsOptional() @IsUUID('4') accountOwnerUserId?: string
  @ApiPropertyOptional({ format: 'date-time', description: '已提交从。', example: '2026-12-01T08:00:00.000Z' }) @IsOptional() @IsString() submittedFrom?: string
  @ApiPropertyOptional({ format: 'date-time', description: '已提交至。', example: '2026-12-01T08:00:00.000Z' }) @IsOptional() @IsString() submittedTo?: string
}
export class SalesReceiptExpectedContextDto {
  @ApiProperty({ description: '订单版本。', example: 1 }) @IsInt() @Min(1) orderVersion!: number
  @ApiProperty({ format: 'uuid', description: '汇率比例标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') exchangeRateId!: string
  @ApiProperty({ description: '汇率比例版本。', example: 1 }) @IsInt() @Min(1) exchangeRateVersion!: number
  @ApiProperty({ format: 'uuid', description: '规则版本标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') ruleVersionId!: string
  @ApiProperty({ description: '用户分成比例。', example: '100.00' }) @IsString() userShareRate!: string
}
export class SalesReceiptRejectDto {
  @ApiProperty({ description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
  @ApiProperty({ maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}
/** 订单侧取消申请：原因必填，用于释放待审核额度并答复财务群。 */
export class SalesReceiptCancelDto {
  @ApiProperty({ description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
  @ApiProperty({ maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}
/** 发送水单与确认收到都只推进状态与证据，不写金额与备注。 */
export class SalesReceiptActionDto {
  @ApiProperty({ description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}
export class SalesReceiptApproveDto {
  @ApiProperty({ description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
  @ApiProperty({ type: () => SalesReceiptExpectedContextDto }) @IsDefined() @ValidateNested() @Type(() => SalesReceiptExpectedContextDto) expectedContext!: SalesReceiptExpectedContextDto
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) reason?: string | null
}
export class SalesReceiptPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '名称。', example: '示例名称' }) name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}
export class SalesReceiptOrderDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ description: '客户名称。', example: '示例客户' }) customerName!: string
  @ApiProperty({ description: '订单状态。', example: '示例文本' }) orderStatus!: string
}
export class SalesReceiptVoucherDto {
  /** 历史收款凭证可能仍是 DOCUMENT；新提交已收紧为 IMAGE。 */
  @ApiProperty({ enum: MediaType, description: '媒体类型。可选值：IMAGE=图片；VIDEO=视频；DOCUMENT=单据。', example: 'IMAGE' })
  mediaType!: MediaType
  @ApiProperty({ type: 'string', nullable: true, description: 'MIME 类型。', example: '示例文本' }) mimeType!: string | null
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '标题。', example: '示例标题' }) title!: string
}
export class SalesReceiptEntryDto {
  @ApiProperty({ description: '账户目标。', example: '示例文本' }) accountTarget!: string
  @ApiProperty({ description: '方向。', example: '示例文本' }) direction!: string
  @ApiProperty({ description: '金额。', example: '3680.00' }) amount!: string
}
export class SalesReceiptPostingDto {
  @ApiProperty({ format: 'uuid', description: '规则版本标识。', example: '00000000-0000-4000-8000-000000000001' }) ruleVersionId!: string
  @ApiProperty({ description: '规则修订快照。', example: 1 }) ruleRevisionSnapshot!: number
  @ApiProperty({ format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' }) batchId!: string
  @ApiProperty({ description: '业务金额。', example: '100.00' }) businessAmount!: string
  @ApiProperty({ nullable: true, type: 'string', description: '用户分成比例。', example: '3680.00' }) userShareRate!: string | null
  @ApiProperty({ nullable: true, type: 'string', description: '公司分成比例。', example: '3680.00' }) companyShareRate!: string | null
  @ApiProperty({ type: [SalesReceiptEntryDto], description: '条目。' }) entries!: SalesReceiptEntryDto[]
}
export class SalesReceiptPaymentDto {
  @ApiProperty({ type: 'string', nullable: true, format: 'uuid', description: '汇率比例标识。', example: '00000000-0000-4000-8000-000000000001' }) exchangeRateId!: string | null
  @ApiProperty({ type: 'number', nullable: true, description: '汇率比例版本快照。', example: 1 }) exchangeRateVersionSnapshot!: number | null
  @ApiProperty({ nullable: true, type: () => SalesReceiptPostingDto, description: '冲正。' }) reversal!: SalesReceiptPostingDto | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '来源。', example: '示例文本' }) origin!: string
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) voidedAt!: string | null
  @ApiProperty({ nullable: true, type: 'string', description: '作废原因。', example: '示例原因' }) voidReason!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'uuid', description: '资金入账批次标识。', example: '00000000-0000-4000-8000-000000000001' }) fundPostingBatchId!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'uuid', description: '资金冲正批次标识。', example: '00000000-0000-4000-8000-000000000001' }) fundReversalBatchId!: string | null
  @ApiProperty({ nullable: true, type: 'string', description: '外币单位数每人民币快照。', example: '示例文本' }) foreignUnitsPerCnySnapshot!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '汇率比例已拍摄时间。', example: '2026-12-01T08:00:00.000Z' }) exchangeRateCapturedAt!: string | null
  @ApiProperty({ nullable: true, type: () => SalesReceiptPostingDto, description: '入账。' }) posting!: SalesReceiptPostingDto | null
}
export class SalesReceiptRequestDetailDto {
  @ApiProperty({ type: 'string', nullable: true, format: 'uuid', description: '编号派发记录；接入编号前的历史申请为 null', example: '00000000-0000-4000-8000-000000000001' }) numberingIssuanceId!: string | null
  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: '销售收款编号；接入编号前的历史申请为 null', example: 'EXAMPLE-001' }) collectionNo!: string | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string
  @ApiProperty({ enum: SalesOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；PROGRESS=进度；INVOICE_TAX=开票税；BALANCE=余额；OTHER=其他；COD_BALANCE=代收货款余额。', example: 'DEPOSIT' }) paymentType!: SalesOrderPaymentType
  @ApiProperty({ description: '金额。', example: '3680.00' }) amount!: string
  @ApiProperty({ description: '币种编码。', example: 'EXAMPLE' }) currencyCode!: string
  @ApiProperty({ format: 'date-time', description: '已收时间。', example: '2026-12-01T08:00:00.000Z' }) receivedAt!: string
  @ApiProperty({ description: '付款方式。', example: '示例文本' }) paymentMethod!: string
  @ApiProperty({ description: '付款方式名称快照。', example: '示例文本' }) paymentMethodNameSnapshot!: string
  @ApiProperty({ nullable: true, type: 'string', description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ enum: SalesReceiptStatusDto, description: '当前状态。可选值：PENDING_REVIEW=待处理审核；PENDING_CONFIRM=待处理确认；PENDING_POSTING=待处理入账；APPROVED=已通过；REJECTED=已驳回；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) status!: SalesReceiptStatusDto
  @ApiProperty({ format: 'date-time', description: '提交时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiProperty({ description: '过流程：未发送企业微信水单，直接推进到待确认', example: true }) voucherSendSkipped!: boolean
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '凭证已发送时间。', example: '2026-12-01T08:00:00.000Z' }) voucherSentAt!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '已确认时间。', example: '2026-12-01T08:00:00.000Z' }) confirmedAt!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) reviewedAt!: string | null
  @ApiProperty({ nullable: true, type: 'string', description: '审核备注。', example: '示例备注' }) reviewRemark!: string | null
  @ApiProperty({ nullable: true, type: 'string', format: 'date-time', description: '已取消时间。', example: '2026-12-01T08:00:00.000Z' }) cancelledAt!: string | null
  @ApiProperty({ nullable: true, type: 'string', description: '取消原因。', example: '示例原因' }) cancelReason!: string | null
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ nullable: true, type: 'string', format: 'uuid', description: '已重新提交从标识。', example: '00000000-0000-4000-8000-000000000001' }) resubmittedFromId!: string | null
  @ApiProperty({ type: () => SalesReceiptOrderDto }) salesOrder!: SalesReceiptOrderDto
  @ApiProperty({ type: () => SalesReceiptPersonDto }) accountOwner!: SalesReceiptPersonDto
  @ApiProperty({ type: () => SalesReceiptPersonDto }) submittedBy!: SalesReceiptPersonDto
  @ApiProperty({ nullable: true, type: () => SalesReceiptPersonDto, description: '凭证已发送人。' }) voucherSentBy!: SalesReceiptPersonDto | null
  @ApiProperty({ nullable: true, type: () => SalesReceiptPersonDto, description: '已确认人。' }) confirmedBy!: SalesReceiptPersonDto | null
  @ApiProperty({ nullable: true, type: () => SalesReceiptPersonDto, description: '已审核人。' }) reviewedBy!: SalesReceiptPersonDto | null
  @ApiProperty({ nullable: true, type: () => SalesReceiptPersonDto, description: '已取消人。' }) cancelledBy!: SalesReceiptPersonDto | null
  @ApiProperty({ type: () => SalesReceiptVoucherDto }) voucher!: SalesReceiptVoucherDto
  @ApiProperty({ nullable: true, type: () => SalesReceiptPaymentDto, description: '已通过付款。' }) approvedPayment!: SalesReceiptPaymentDto | null
}
export class SalesReceiptStatusCountsDto {
  @ApiProperty({ description: '待处理审核。', example: 1 }) PENDING_REVIEW!: number
  @ApiProperty({ description: '待处理确认。', example: 1 }) PENDING_CONFIRM!: number
  @ApiProperty({ description: '待处理入账。', example: 1 }) PENDING_POSTING!: number
  @ApiProperty({ description: '已通过。', example: 1 }) APPROVED!: number
  @ApiProperty({ description: '已驳回。', example: 1 }) REJECTED!: number
  @ApiProperty({ description: '已取消。', example: 1 }) CANCELLED!: number
  @ApiProperty({ description: '已作废。', example: 1 }) VOIDED!: number
}
export class SalesReceiptRequestPageDto {
  @ApiProperty({ description: '订单全部待收的原币金额；跨币种财务队列为 null。', type: 'string', nullable: true, example: '3680.00' }) pendingAmount!: string | null
  @ApiProperty({ type: [SalesReceiptRequestDetailDto], description: '当前页数据列表。' }) items!: SalesReceiptRequestDetailDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: () => SalesReceiptStatusCountsDto }) statusCounts!: SalesReceiptStatusCountsDto
}
export class SalesReceiptApprovalContextDto {
  @ApiProperty({ type: () => SalesReceiptExpectedContextDto }) expectedContext!: SalesReceiptExpectedContextDto
  @ApiProperty({ description: '外币单位数每人民币。', example: '示例文本' }) foreignUnitsPerCny!: string
  @ApiProperty({ description: '业务金额。', example: '100.00' }) businessAmount!: string
  @ApiProperty({ type: 'string', nullable: true , description: '用户分成比例。', example: '3680.00' }) userShareRate!: string | null
  @ApiProperty({ type: 'string', nullable: true , description: '公司分成比例。', example: '3680.00' }) companyShareRate!: string | null
  @ApiProperty({ type: [SalesReceiptEntryDto], description: '条目。' }) entries!: SalesReceiptEntryDto[]
}
