import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, ArrayMinSize, IsArray, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min, ValidateNested } from 'class-validator'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import {
  INVOICE_REQUEST_BATCH_SETTLE_LIMIT,
  INVOICE_REQUEST_LINE_LIMIT,
  INVOICE_REQUEST_STATUS_VALUES,
  type InvoiceRequestStatusValue,
} from './invoice-request.contract'
import {
  INVOICE_ISSUED_SETTLE_VIEW_VALUES,
  INVOICE_REQUEST_STATUS_FILTER_VALUES,
  type InvoiceIssuedSettleView,
  type InvoiceRequestStatusFilterValue,
} from './invoice-request-list-filter'

// 台币金额与数量都是整数：金额用字符串传（仓库金额惯例），数量用整数。
const POSITIVE_INTEGER_PATTERN = /^[1-9]\d{0,15}$/u
const TAX_ID_PATTERN = /^\d{8}$/u
const NON_BLANK_PATTERN = /\S/u

export class InvoiceRequestIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class InvoiceRequestLineInputDto {
  @ApiProperty({ maxLength: 200, description: '品名，允许重复。', example: '示例产品' })
  @IsString() @Matches(NON_BLANK_PATTERN) @IsUnicodeCodePointLength(1, 200) productName!: string
  @ApiProperty({ type: 'integer', minimum: 1, maximum: 1_000_000, description: '数量。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) @Max(1_000_000) quantity!: number
  @ApiProperty({ type: 'string', pattern: '^[1-9]\\d{0,15}$', description: '整数台币单价。', example: '100' })
  @IsString() @Matches(POSITIVE_INTEGER_PATTERN) unitPrice!: string
}

/** 提交与重新提交共用同一份开票信息载荷；重新提交额外要求版本号。 */
export class InvoiceRequestSubmitDto {
  @ApiProperty({ maxLength: 200, description: '抬头名称（手填）。', example: '示例名称' })
  @IsString() @Matches(NON_BLANK_PATTERN) @IsUnicodeCodePointLength(1, 200) buyerName!: string
  @ApiProperty({ type: 'string', pattern: '^\\d{8}$', description: '统一编号，8 位数字。', example: '91110101' })
  @IsString() @Matches(TAX_ID_PATTERN) buyerTaxId!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '发票备注，会随开票信息复制给代开票方。', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) invoiceRemark?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '申请单备注，仅内部可见，不复制给代开票方。', example: '示例备注' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) internalRemark?: string | null
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '关联销售单标识；只能关联开票申请人本人出单的销售单，留空表示暂不关联。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') salesOrderId?: string | null
  @ApiProperty({ description: '寄送姓名（不设业务长度上限）。', example: '示例收件人' })
  @IsString() @Matches(NON_BLANK_PATTERN) recipientName!: string
  @ApiProperty({ description: '寄送电话，单值单行文本，不做格式校验。', example: '13800000000' })
  @IsString() @Matches(NON_BLANK_PATTERN) recipientPhone!: string
  @ApiProperty({ description: '寄送地址，不要求邮递区号。', example: '示例收件地址' })
  @IsString() @Matches(NON_BLANK_PATTERN) recipientAddress!: string
  @ApiProperty({ type: [InvoiceRequestLineInputDto], description: `明细行，1–${INVOICE_REQUEST_LINE_LIMIT} 行。` })
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(INVOICE_REQUEST_LINE_LIMIT) @ValidateNested({ each: true }) @Type(() => InvoiceRequestLineInputDto)
  lines!: InvoiceRequestLineInputDto[]
  /**
   * 票面含税总计。给了就以它为准、税额取 `总计 − 销售额`（5% 退化为 0.5 元容差校验）；
   * 省略则按销售额 × 5% 自动计算，与既有调用方完全兼容。
   */
  @ApiPropertyOptional({ type: 'string', pattern: '^[1-9]\\d{0,15}$', description: '票面含税总计（整数台币）。提供时税额 = 总计 − 销售额，且与 5% 的偏差不得超过 0.5 元。', example: '100' })
  @IsOptional() @IsString() @Matches(POSITIVE_INTEGER_PATTERN) totalAmount?: string | null
  @ApiPropertyOptional({ default: false, description: '确认「存在抬头、统编、营业税与总计完全一致的申请单」后继续提交。', example: true })
  @IsOptional() @Type(() => Boolean) @IsIn([true, false]) duplicateAcknowledged?: boolean
}

export class InvoiceRequestResubmitDto extends InvoiceRequestSubmitDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的单据版本号。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

/** 后补、改绑或清空开票申请的关联销售单；仅校验申请人出单人身份，不校验金额。 */
export class InvoiceRequestSalesOrderLinkDto {
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '关联销售单标识；为空表示清空关联；只能选择开票申请人本人出单的销售单。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional() @IsUUID('4') salesOrderId!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的单据版本号，用于乐观锁校验。', example: 1 })
  @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class InvoiceRequestReturnDto {
  @ApiProperty({ maxLength: 500, description: '退回原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @IsUnicodeCodePointLength(1, 500) reason!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class InvoiceRequestNotifyDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class InvoiceRequestCancelDto {
  @ApiProperty({ maxLength: 500, description: '取消原因，必填。', example: '示例原因' })
  @IsString() @Matches(NON_BLANK_PATTERN) @IsUnicodeCodePointLength(1, 500) reason!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class InvoiceRequestSettleDto {
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
  @ApiProperty({ format: 'uuid', description: '客户端展示时使用的汇率记录 id。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') exchangeRateId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端展示时使用的汇率版本号。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) exchangeRateVersion!: number
}

/** 批量结算的一项：只带单据与乐观锁版本，汇率整批共享一份。 */
export class InvoiceRequestBatchSettleItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端读到的单据版本号。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) expectedVersion!: number
}

export class InvoiceRequestBatchSettleDto {
  @ApiProperty({ type: [InvoiceRequestBatchSettleItemDto], description: `待结算单据，1–${INVOICE_REQUEST_BATCH_SETTLE_LIMIT} 张；同一 id 不能重复。` })
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(INVOICE_REQUEST_BATCH_SETTLE_LIMIT) @ValidateNested({ each: true }) @Type(() => InvoiceRequestBatchSettleItemDto)
  items!: InvoiceRequestBatchSettleItemDto[]
  @ApiProperty({ format: 'uuid', description: '客户端展示时使用的汇率记录 id。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') exchangeRateId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '客户端展示时使用的汇率版本号。', example: 1 }) @Type(() => Number) @IsInt() @Min(1) exchangeRateVersion!: number
}

export class InvoiceRequestBatchSettleItemResultDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '发票编号。', example: 'EXAMPLE-001' }) invoiceNo!: string
  @ApiProperty({ type: 'string', description: '该单入账成本（人民币，两位小数）。', example: '3680.00' }) settleAmountCny!: string
  @ApiProperty({ format: 'uuid', description: '资金入账批次标识。', example: '00000000-0000-4000-8000-000000000001' }) fundPostingBatchId!: string
}

export class InvoiceRequestBatchSettleResultDto {
  @ApiProperty({ type: [InvoiceRequestBatchSettleItemResultDto], description: '当前页数据列表。' }) items!: InvoiceRequestBatchSettleItemResultDto[]
  @ApiProperty({ type: 'string', description: '逐单向上取整后相加的合计（人民币，两位小数）。', example: '3680.00' }) totalAmountCny!: string
  @ApiProperty({ type: 'string', description: '本次整批共享并冻结的汇率（1 人民币 = 多少台币）。', example: '示例文本' }) foreignUnitsPerCny!: string
  @ApiProperty({ type: 'string', description: '结算时刻，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) settledAt!: string
}

export class InvoiceRequestListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: INVOICE_REQUEST_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(INVOICE_REQUEST_STATUS_FILTER_VALUES) status?: InvoiceRequestStatusFilterValue
  @ApiPropertyOptional({ maxLength: 128, description: '匹配申请单号、抬头、统编、备注或寄送姓名。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
  @ApiPropertyOptional({
    example: 'WAITING',
    enum: INVOICE_ISSUED_SETTLE_VIEW_VALUES,
    description: '仅对「已开出邮寄」有效的二级视图：WAITING=未满 120 小时，SETTLEABLE=已满 120 小时可结算。传入时强制按 ISSUED 过滤。',
  })
  @IsOptional() @IsIn(INVOICE_ISSUED_SETTLE_VIEW_VALUES) issuedView?: InvoiceIssuedSettleView
}

/** 计数查询与列表共用同一组筛选，只去掉分页（计数覆盖完整结果集，不是当前页）。 */
export class InvoiceRequestStatusCountsQueryDto {
  @ApiPropertyOptional({ enum: INVOICE_REQUEST_STATUS_FILTER_VALUES, default: 'ALL', description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' })
  @IsOptional() @IsIn(INVOICE_REQUEST_STATUS_FILTER_VALUES) status?: InvoiceRequestStatusFilterValue
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

export class InvoiceRequestStatusCountDto {
  @ApiProperty({ enum: INVOICE_REQUEST_STATUS_FILTER_VALUES, description: '字段值。可选值：PENDING_REVIEW=待处理审核；RETURNED=已退回；NOTIFIED=已通知；ISSUED=已开出；SETTLED=已结算；CANCELLED=已取消；ALL=全部。', example: 'PENDING_REVIEW' }) value!: InvoiceRequestStatusFilterValue
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class InvoiceRequestStatusCountsDto {
  @ApiProperty({ type: [InvoiceRequestStatusCountDto], description: '每个状态的数量，外加 ALL 的合计；当前关键词筛选生效，状态筛选不生效。' })
  statuses!: InvoiceRequestStatusCountDto[]
  @ApiProperty({ type: 'integer', description: '「已开出邮寄」中未满 120 小时（等待中）的数量；与可结算数量相加等于 ISSUED 计数。', example: 1 })
  issuedWaiting!: number
  @ApiProperty({ type: 'integer', description: '「已开出邮寄」中已满 120 小时（可结算）的数量。', example: 1 })
  issuedSettleable!: number
}

export class InvoiceRequestLineDto {
  @ApiProperty({ description: '行编号。', example: 1 }) lineNo!: number
  @ApiProperty({ description: '产品名称。', example: '示例产品' }) productName!: string
  @ApiProperty({ description: '数量。', example: 1 }) quantity!: number
  @ApiProperty({ type: 'string', description: '整数台币单价。', example: '3680.00' }) unitPrice!: string
  @ApiProperty({ type: 'string', description: '金额 = 数量 × 单价（服务端复算，不接受手填）。', example: '3680.00' }) amount!: string
}

export class InvoiceRequestHistoryDto {
  @ApiProperty({ description: '操作。', example: '示例文本' }) action!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '从状态。', example: '示例文本' }) fromStatus!: InvoiceRequestStatusValue | null
  @ApiProperty({ description: '至状态。', example: '示例文本' }) toStatus!: InvoiceRequestStatusValue
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '退回与取消必填。', example: '示例原因' }) reason!: string | null
  @ApiProperty({ description: '操作人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) actorUserId!: string
  @ApiProperty({ description: '操作人名称。', example: '示例名称' }) actorName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '操作人头像地址。', example: '/api/example/content' }) actorAvatarUrl!: string | null
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '代导入时的受益开票人；为空表示这一步由本人执行。' }) actingForUserId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '受益开票人姓名。', example: '示例名称' }) actingForName!: string | null
  @ApiProperty({ type: 'string', description: '开票申请历史的发生时间字段。', example: '2026-12-01T08:00:00.000Z' }) occurredAt!: string
}

export class InvoiceRequestDocumentDto {
  @ApiProperty({ format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) mediaAssetId!: string
  @ApiProperty({ description: '文件名。', example: 'example.png' }) fileName!: string
  @ApiProperty({ type: 'string', description: '开票申请单据的已上传时间字段。', example: '2026-12-01T08:00:00.000Z' }) uploadedAt!: string
}

export class InvoiceRequestListItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'integer', description: '乐观锁版本号；写动作必须回传它，冲突时服务端返回 STATE_CHANGED。', example: 1 }) version!: number
  @ApiProperty({ description: '发票编号。', example: 'EXAMPLE-001' }) invoiceNo!: string
  @ApiProperty({ enum: INVOICE_REQUEST_STATUS_FILTER_VALUES, description: '当前状态。可选值：PENDING_REVIEW=待处理审核；RETURNED=已退回；NOTIFIED=已通知；ISSUED=已开出；SETTLED=已结算；CANCELLED=已取消；ALL=全部。', example: 'PENDING_REVIEW' }) status!: InvoiceRequestStatusValue
  @ApiProperty({ description: '采购经办人名称。', example: '示例名称' }) buyerName!: string
  @ApiProperty({ description: '采购经办人税标识。', example: '00000000-0000-4000-8000-000000000001' }) buyerTaxId!: string
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '关联销售单标识；未关联为 null。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '关联销售单号；未关联为 null。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '关联销售单客户名称；未关联为 null。', example: '示例客户' }) salesOrderCustomerName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '关联销售单状态；未关联为 null。', example: 'COMPLETED' }) salesOrderStatus!: string | null
  @ApiProperty({ type: 'string', description: '销售金额。', example: '3680.00' }) salesAmount!: string
  @ApiProperty({ type: 'string', description: '税金额。', example: '3680.00' }) taxAmount!: string
  @ApiProperty({ type: 'string', description: '合计金额。', example: '3680.00' }) totalAmount!: string
  @ApiProperty({ description: '行数量。', example: 1 }) lineCount!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '首行品名，多行时以「等 N 项」收尾。', example: '示例文本' }) lineSummary!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '开票备注。', example: '示例备注' }) invoiceRemark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '内部备注。', example: '示例备注' }) internalRemark!: string | null
  @ApiProperty({ format: 'uuid', description: '创建人用户标识。', example: '00000000-0000-4000-8000-000000000001' }) creatorUserId!: string
  @ApiProperty({ description: '创建人名称。', example: '示例名称' }) creatorName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) creatorAvatarUrl!: string | null
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '代导入操作人；为空表示本人提交。' }) submittedOnBehalfByUserId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代导入操作人姓名。', example: '示例名称' }) submittedOnBehalfByName!: string | null
  @ApiProperty({ type: 'string', description: '申请日期（= 记录创建时间），ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) submittedAt!: string
  @ApiProperty({ type: 'string', description: '最近一次提交时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) lastSubmittedAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已通知时间。', example: '2026-12-01T08:00:00.000Z' }) notifiedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已退回时间。', example: '2026-12-01T08:00:00.000Z' }) returnedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '最近一次退回原因。', example: '示例原因' }) latestReturnReason!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '发票上传日期，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) documentUploadedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '可结算时刻（上传 + 120 小时），ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) settleableAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已结算时间。', example: '2026-12-01T08:00:00.000Z' }) settledAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '入账成本（人民币，两位小数）。', example: '3680.00' }) settleAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已取消时间。', example: '2026-12-01T08:00:00.000Z' }) cancelledAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '取消原因。', example: '示例原因' }) cancelReason!: string | null
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '发票照片；有值即可用单据详情的内容接口读取。', example: '00000000-0000-4000-8000-000000000001' }) documentMediaAssetId!: string | null
  @ApiProperty({ description: '收件人姓名。', example: '示例收件人' }) recipientName!: string
  @ApiProperty({ description: '收件人电话。', example: '13800000000' }) recipientPhone!: string
  @ApiProperty({ description: '收件人地址。', example: '示例收件地址' }) recipientAddress!: string
}

/** 财务详情页的全库疑似重复提示项；只下发识别单据所需的三个字段。 */
export class InvoiceRequestDuplicateSuspectDto {
  @ApiProperty({ description: '发票编号。', example: 'EXAMPLE-001' }) invoiceNo!: string
  @ApiProperty({ enum: INVOICE_REQUEST_STATUS_VALUES, description: '当前状态。可选值：PENDING_REVIEW=待处理审核；RETURNED=已退回；NOTIFIED=已通知；ISSUED=已开出；SETTLED=已结算；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) status!: InvoiceRequestStatusValue
  @ApiProperty({ type: 'string', description: '申请创建时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
}

export class InvoiceRequestDto extends InvoiceRequestListItemDto {
  @ApiPropertyOptional({
    example: true,
    description: '全库是否存在抬头、统编、营业税与总计完全一致的申请单；仅跨提交人权限的详情返回。',
  })
  duplicateSuspected?: boolean
  @ApiPropertyOptional({
    type: [InvoiceRequestDuplicateSuspectDto],
    description: '疑似重复的申请单，最多 5 条；仅跨提交人权限的详情返回，不阻断流程。',
  })
  duplicateSuspects?: InvoiceRequestDuplicateSuspectDto[]
  @ApiProperty({ type: [InvoiceRequestLineDto], description: '明细行。' }) lines!: InvoiceRequestLineDto[]
  @ApiProperty({ type: [InvoiceRequestHistoryDto], description: '历史。' }) history!: InvoiceRequestHistoryDto[]
  @ApiPropertyOptional({ type: InvoiceRequestDocumentDto, nullable: true, description: '单据。' }) document!: InvoiceRequestDocumentDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '结算时冻结的汇率（1 人民币 = 多少外币单位）。', example: '示例文本' }) foreignUnitsPerCnySnapshot!: string | null
  @ApiPropertyOptional({ type: 'integer', nullable: true, description: '汇率比例版本快照。', example: 1 }) exchangeRateVersionSnapshot!: number | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '汇率取数时刻，ISO 8601。', example: '3680.00' }) rateCapturedAt!: string | null
  @ApiPropertyOptional({ format: 'uuid', nullable: true, description: '资金入账批次标识。' }) fundPostingBatchId!: string | null
}

export class InvoiceRequestPageDto {
  @ApiProperty({ type: [InvoiceRequestListItemDto], description: '当前页数据列表。' }) items!: InvoiceRequestListItemDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}
