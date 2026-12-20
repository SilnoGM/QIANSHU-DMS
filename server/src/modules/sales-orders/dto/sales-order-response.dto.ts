import { ApiProperty } from '@nestjs/swagger'

import {
  MediaType,
  SalesOrderDocumentType,
  SalesOrderFulfillmentStatus,
  SalesOrderLineType,
  SalesOrderPaymentStatus,
  SalesOrderPaymentType,
  SalesOrderStatus,
  SalesOrderStatusDimension,
  UserStatus,
} from '../../../generated/prisma/enums'

export class SalesOrderActorDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' })
  readonly displayName!: string

  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' })
  readonly avatarUrl!: string | null
}

export class SalesOrderRegionSnapshotDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '业务编码。', example: 'EXAMPLE' })
  readonly code!: string

  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  readonly name!: string
}

export class SalesOrderCustomerDto {
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' })
  readonly name!: string

  @ApiProperty({ type: 'string', description: '联系电话。', example: '13800000000' })
  readonly phone!: string

  @ApiProperty({ type: 'string', nullable: true, description: 'Facebook名称。', example: '示例名称' })
  readonly fbName!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '行名称。', example: '示例名称' })
  readonly lineName!: string | null

  @ApiProperty({ type: () => SalesOrderRegionSnapshotDto })
  readonly countryRegion!: SalesOrderRegionSnapshotDto

  @ApiProperty({ type: () => SalesOrderRegionSnapshotDto })
  readonly provinceState!: SalesOrderRegionSnapshotDto

  @ApiProperty({ type: () => SalesOrderRegionSnapshotDto })
  readonly city!: SalesOrderRegionSnapshotDto

  @ApiProperty({ type: 'string', description: '地址详情。', example: '示例地址' })
  readonly addressDetail!: string

  @ApiProperty({ type: 'string', description: '完整地址。', example: '示例地址' })
  readonly fullAddress!: string
}

export class SalesOrderAmountsDto {
  @ApiProperty({ type: 'string', description: '行小计金额。', example: '3680.00' })
  readonly lineSubtotalAmount!: string

  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' })
  readonly agreedTotalAmount!: string

  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' })
  readonly depositDueAmount!: string

  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' })
  readonly balanceDueAmount!: string

  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' })
  readonly receivedAmount!: string

  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' })
  readonly outstandingAmount!: string
}

export class SalesOrderLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'integer', description: '行号。', example: 1 })
  readonly lineNumber!: number

  @ApiProperty({ enum: SalesOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  readonly lineType!: SalesOrderLineType

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productId!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' })
  readonly productNo!: string | null

  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' })
  readonly productName!: string

  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '产品属性。' })
  readonly productAttributes!: readonly Record<string, unknown>[]

  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' })
  readonly description!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '标准单位价格金额。', example: '3680.00' })
  readonly standardUnitPriceAmount!: string | null

  @ApiProperty({ type: 'string', description: '实际单位价格金额。', example: '3680.00' })
  readonly actualUnitPriceAmount!: string

  @ApiProperty({ type: 'integer', description: '数量。', example: 1 })
  readonly quantity!: number

  @ApiProperty({ type: 'string', description: '行合计金额。', example: '3680.00' })
  readonly lineTotalAmount!: string
}

export class SalesOrderPaymentDto {
  @ApiProperty({ enum: ['LEGACY', 'REVIEWED', 'COD_SETTLEMENT'], description: '来源。可选值：LEGACY=历史；REVIEWED=已审核；COD_SETTLEMENT=代收货款结算。', example: 'LEGACY' }) readonly origin!: 'LEGACY' | 'REVIEWED' | 'COD_SETTLEMENT'
  @ApiProperty({ type: 'string', nullable: true, format: 'uuid', description: '资金入账批次标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly fundPostingBatchId!: string | null
  @ApiProperty({ type: 'string', nullable: true, format: 'uuid', description: '资金冲正批次标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly fundReversalBatchId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '外币单位数每人民币快照。', example: '示例文本' }) readonly foreignUnitsPerCnySnapshot!: string | null
  @ApiProperty({ type: 'string', nullable: true, format: 'date-time', description: '汇率比例已拍摄时间。', example: '2026-12-01T08:00:00.000Z' }) readonly exchangeRateCapturedAt!: string | null

  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ enum: SalesOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；PROGRESS=进度；INVOICE_TAX=开票税；BALANCE=余额；OTHER=其他；COD_BALANCE=代收货款余额。', example: 'DEPOSIT' })
  readonly paymentType!: SalesOrderPaymentType

  @ApiProperty({ type: 'string', description: '金额。', example: '3680.00' })
  readonly amount!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '已收时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly receivedAt!: string

  @ApiProperty({ type: 'string', nullable: true, description: '付款方式。', example: '示例文本' })
  readonly paymentMethod!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' })
  readonly remark!: string | null

  @ApiProperty({ type: () => SalesOrderActorDto })
  readonly createdBy!: SalesOrderActorDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly voidedAt!: string | null

  @ApiProperty({ type: () => SalesOrderActorDto, nullable: true, description: '已作废人。' })
  readonly voidedBy!: SalesOrderActorDto | null

  @ApiProperty({ type: 'string', nullable: true, description: '作废原因。', example: '示例原因' })
  readonly voidReason!: string | null

  /** 代收回填收款没有收款凭证文件（凭证即对应的结算记录），此时为 null。 */
  @ApiProperty({ type: () => SalesOrderDocumentDto, nullable: true, description: '凭证。' })
  readonly voucher!: Readonly<Record<string, unknown>> | null
}

export class SalesOrderDocumentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly mediaAssetId!: string

  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '付款标识。', example: '00000000-0000-4000-8000-000000000001' })
  readonly paymentId!: string | null

  @ApiProperty({ enum: SalesOrderDocumentType, description: '单据类型。可选值：ORDER_ISSUANCE_VOUCHER=订单发出凭证；PAYMENT_VOUCHER=付款凭证；DELIVERY_RECEIPT=交付收款。', example: 'ORDER_ISSUANCE_VOUCHER' })
  readonly documentType!: SalesOrderDocumentType

  @ApiProperty({ type: 'string', nullable: true, description: '标题。', example: '示例标题' })
  readonly title!: string | null

  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' })
  readonly remark!: string | null

  @ApiProperty({ type: 'string', description: '上传时的原始文件名。', example: 'example.png' })
  readonly originalFilename!: string

  @ApiProperty({ type: 'string', nullable: true, description: 'MIME 类型。', example: '示例文本' })
  readonly mimeType!: string | null

  @ApiProperty({ enum: MediaType, description: '媒体类型。可选值：IMAGE=图片；VIDEO=视频；DOCUMENT=单据。', example: 'IMAGE' })
  readonly mediaType!: MediaType

  @ApiProperty({ type: 'string', nullable: true, description: '文件大小（字节，十进制字符串）。', example: '示例文本' })
  readonly sizeBytes!: string | null

  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' })
  readonly contentUrl!: string

  @ApiProperty({ type: () => SalesOrderActorDto })
  readonly createdBy!: SalesOrderActorDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已解除时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly detachedAt!: string | null

  @ApiProperty({ type: () => SalesOrderActorDto, nullable: true, description: '已解除人。' })
  readonly detachedBy!: SalesOrderActorDto | null
}

export class SalesOrderStatusHistoryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ enum: SalesOrderStatusDimension, description: '维度。可选值：ORDER=订单；FULFILLMENT=履约；PAYMENT=付款；CUSTOMER=客户；SALES_INFO=销售信息。', example: 'ORDER' })
  readonly dimension!: SalesOrderStatusDimension

  @ApiProperty({ type: 'string', description: '从状态。', example: '示例文本' })
  readonly fromStatus!: string

  @ApiProperty({ type: 'string', description: '至状态。', example: '示例文本' })
  readonly toStatus!: string

  @ApiProperty({ type: 'string', nullable: true, description: '原因说明。', example: '示例原因' })
  readonly reason!: string | null

  @ApiProperty({ type: () => SalesOrderActorDto })
  readonly changedBy!: SalesOrderActorDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly changedAt!: string
}

export class SalesOrderAmountRevisionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '旧行小计金额。', example: '3680.00' }) readonly oldLineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '旧约定合计金额。', example: '3680.00' }) readonly oldAgreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '旧定金应付金额。', example: '3680.00' }) readonly oldDepositDueAmount!: string
  @ApiProperty({ type: 'string', description: '旧余额应付金额。', example: '3680.00' }) readonly oldBalanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '新建行小计金额。', example: '3680.00' }) readonly newLineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '新建约定合计金额。', example: '3680.00' }) readonly newAgreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '新建定金应付金额。', example: '3680.00' }) readonly newDepositDueAmount!: string
  @ApiProperty({ type: 'string', description: '新建余额应付金额。', example: '3680.00' }) readonly newBalanceDueAmount!: string

  @ApiProperty({ type: 'string', description: '原因说明。', example: '示例原因' })
  readonly reason!: string

  @ApiProperty({ type: () => SalesOrderActorDto })
  readonly changedBy!: SalesOrderActorDto

  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly changedAt!: string
}

export const SALES_ORDER_COMPLETION_HOLD_REASONS = [
  'PAYMENT_INCOMPLETE',
  'RECONCILIATION_IN_PROGRESS',
  'AWAITING_RECONCILIATION_COVERAGE',
] as const

/**
 * 待对账订单停留在「待对账」的原因（完成判定见自动状态服务：已签收 + 已付清 +
 * 全部归属对账成员行均已核对且已入账）。
 * - PAYMENT_INCOMPLETE：未签收或未付清；
 * - AWAITING_RECONCILIATION_COVERAGE：尚未被任何顺联航对账批次成员行覆盖；
 * - RECONCILIATION_IN_PROGRESS：已被批次覆盖，但仍有归属成员行未核对入账。
 * `pendingBatchCount` / `unreconciledMemberCount` 为兼容字段，恒为 0。
 */
export class SalesOrderCompletionHoldDto {
  @ApiProperty({ enum: SALES_ORDER_COMPLETION_HOLD_REASONS, description: '原因说明。可选值：PAYMENT_INCOMPLETE=等待收齐款项；RECONCILIATION_IN_PROGRESS=对账中，尚有明细未核对入账；AWAITING_RECONCILIATION_COVERAGE=等待账单对账。', example: 'PAYMENT_INCOMPLETE' })
  readonly reason!: typeof SALES_ORDER_COMPLETION_HOLD_REASONS[number]

  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理批次数量。', example: 1 })
  readonly pendingBatchCount!: number

  @ApiProperty({ type: 'integer', minimum: 0, description: '未对账成员数量。', example: 1 })
  readonly unreconciledMemberCount!: number
}

export const SALES_ORDER_PURCHASE_HOLD_REASONS = [
  'AWAITING_PURCHASE_REVIEW',
] as const

/**
 * 待采购订单停留在「采购审核中」的原因：有效采购（含审核中）已占满全部待采购
 * 数量，订单无法继续采购，但要等采购审核通过才会进入备货中。
 */
export class SalesOrderPurchaseHoldDto {
  @ApiProperty({ enum: SALES_ORDER_PURCHASE_HOLD_REASONS, description: '原因说明。可选值：AWAITING_PURCHASE_REVIEW=采购审核。', example: 'AWAITING_PURCHASE_REVIEW' })
  readonly reason!: typeof SALES_ORDER_PURCHASE_HOLD_REASONS[number]

  @ApiProperty({ type: 'integer', minimum: 1, description: '待处理审核订单数量。', example: 1 })
  readonly pendingReviewOrderCount!: number
}

export class SalesOrderDetailDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ type: () => SalesOrderActorDto }) readonly issuer!: SalesOrderActorDto
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: string
  @ApiProperty({ type: () => SalesOrderCustomerDto }) readonly customer!: SalesOrderCustomerDto
  @ApiProperty({ type: () => SalesOrderAmountsDto }) readonly amounts!: SalesOrderAmountsDto
  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' }) readonly orderStatus!: SalesOrderStatus
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' }) readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' }) readonly paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: () => SalesOrderCompletionHoldDto, nullable: true, description: '完成挂起。' })
  readonly completionHold!: SalesOrderCompletionHoldDto | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: 'boolean', description: '补发配件订单：创建时不发布销售订单提交通知', example: true })
  readonly isReplacementParts!: boolean
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: () => [SalesOrderLineDto], description: '明细行。' }) readonly lines!: readonly SalesOrderLineDto[]
  @ApiProperty({ type: () => [SalesOrderPaymentDto], description: '付款。' }) readonly payments!: readonly SalesOrderPaymentDto[]
  @ApiProperty({ type: () => [SalesOrderDocumentDto], description: '单据。' }) readonly documents!: readonly SalesOrderDocumentDto[]
  @ApiProperty({ type: () => [SalesOrderStatusHistoryDto], description: '状态历史。' }) readonly statusHistory!: readonly SalesOrderStatusHistoryDto[]
  @ApiProperty({ type: () => [SalesOrderAmountRevisionDto], description: '金额修订。' }) readonly amountRevisions!: readonly SalesOrderAmountRevisionDto[]
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly updatedAt!: string
}

export class SalesOrderListImageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class SalesOrderLinePreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: () => SalesOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: SalesOrderListImageDto | null
}

export class SalesOrderLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '目录数量。', example: 1 }) readonly catalogCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '自定义数量。', example: 1 }) readonly customCount!: number
  @ApiProperty({ type: () => [SalesOrderLinePreviewDto], description: '预览。' })
  readonly previews!: readonly SalesOrderLinePreviewDto[]
}

export class SalesOrderDocumentPreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: SalesOrderDocumentType, description: '单据类型。可选值：ORDER_ISSUANCE_VOUCHER=订单发出凭证；PAYMENT_VOUCHER=付款凭证；DELIVERY_RECEIPT=交付收款。', example: 'ORDER_ISSUANCE_VOUCHER' })
  readonly documentType!: SalesOrderDocumentType
  @ApiProperty({ type: 'string', nullable: true, description: '标题。', example: '示例标题' }) readonly title!: string | null
  @ApiProperty({ enum: MediaType, description: '媒体类型。可选值：IMAGE=图片；VIDEO=视频；DOCUMENT=单据。', example: 'IMAGE' }) readonly mediaType!: MediaType
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class SalesOrderDocumentSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '图片数量。', example: 1 }) readonly imageCount!: number
  @ApiProperty({ type: () => [SalesOrderDocumentPreviewDto], description: '预览。' })
  readonly previews!: readonly SalesOrderDocumentPreviewDto[]
}

export class SalesOrderCurrencySummaryDto {
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '订单数量。', example: 1 }) readonly orderCount!: number
  @ApiProperty({ type: 'string', description: '标准小计金额。', example: '3680.00' }) readonly standardSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' }) readonly agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' }) readonly outstandingAmount!: string
}

export class SalesOrderIssuerOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ enum: UserStatus, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' }) readonly status!: UserStatus
}

export class SalesOrderIssuerOptionsDto {
  @ApiProperty({ type: () => [SalesOrderIssuerOptionDto], description: '当前页数据列表。' })
  readonly items!: readonly SalesOrderIssuerOptionDto[]
}

export class SalesOrderListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ type: () => SalesOrderActorDto }) readonly issuer!: SalesOrderActorDto
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ type: 'string', description: '客户电话。', example: '13800000000' }) readonly customerPhone!: string
  @ApiProperty({ type: 'string', description: '客户省份州省名称。', example: '示例地区' }) readonly customerProvinceStateName!: string
  @ApiProperty({ type: 'string', description: '客户城市名称。', example: '示例地区' }) readonly customerCityName!: string
  @ApiProperty({ type: 'string', description: '客户完整地址。', example: '示例地址' }) readonly customerFullAddress!: string
  @ApiProperty({ type: 'string', description: '标准小计金额。', example: '3680.00' }) readonly standardSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '行小计金额。', example: '3680.00' }) readonly lineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' }) readonly agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' }) readonly outstandingAmount!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: 'boolean', description: '补发配件订单：创建时不发布销售订单提交通知', example: true })
  readonly isReplacementParts!: boolean
  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' }) readonly orderStatus!: SalesOrderStatus
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' }) readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' }) readonly paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: () => SalesOrderCompletionHoldDto, nullable: true, description: '完成挂起。' })
  readonly completionHold!: SalesOrderCompletionHoldDto | null
  @ApiProperty({ type: () => SalesOrderPurchaseHoldDto, nullable: true, description: '采购挂起。' })
  readonly purchaseHold!: SalesOrderPurchaseHoldDto | null
  @ApiProperty({ type: 'integer', minimum: 0, description: '生效采购订单数量。', example: 1 })
  readonly activePurchaseOrderCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '付款记录数量。', example: 1 }) readonly paymentRecordCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '有效付款记录数量。', example: 1 }) readonly validPaymentRecordCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理收款申请数量。', example: 1 }) readonly pendingReceiptRequestCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '状态变更记录数量。', example: 1 }) readonly statusChangeRecordCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '金额变更记录数量。', example: 1 }) readonly amountChangeRecordCount!: number
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: () => SalesOrderLineSummaryDto })
  readonly lineSummary!: SalesOrderLineSummaryDto
  @ApiProperty({ type: () => SalesOrderDocumentSummaryDto })
  readonly documentSummary!: SalesOrderDocumentSummaryDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly updatedAt!: string
}

export class SalesOrderPageDto {
  @ApiProperty({ type: () => [SalesOrderListItemDto], description: '当前页数据列表。' }) readonly items!: readonly SalesOrderListItemDto[]
  @ApiProperty({ type: () => [SalesOrderCurrencySummaryDto], description: '汇总人币种。' })
  readonly summariesByCurrency!: readonly SalesOrderCurrencySummaryDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export const SALES_ORDER_STATUS_COUNT_VALUES = [
  'ALL',
  'CONFIRMED',
  'PENDING_RECONCILIATION',
  'CANCELLED',
  'COMPLETED',
  'TERMINATED',
  'PENDING',
  'AWAITING_PURCHASE_REVIEW',
  'PREPARING',
  'LAND_TRANSIT',
  'WAREHOUSE_ARRIVED',
  'SEA_TRANSIT',
  'WAITING_PAYMENT',
] as const

export class SalesOrderStatusCountItemDto {
  @ApiProperty({ enum: SALES_ORDER_STATUS_COUNT_VALUES, description: '字段值。可选值：ALL=全部；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；CANCELLED=已取消；COMPLETED=已完成；TERMINATED=TERMINATED；PENDING=待处理；AWAITING_PURCHASE_REVIEW=采购审核；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；WAITING_PAYMENT=等待付款。', example: 'ALL' })
  readonly value!: typeof SALES_ORDER_STATUS_COUNT_VALUES[number]

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly count!: number
}

export class SalesOrderStatusCountsDto {
  @ApiProperty({ enum: ['all', 'pending'], description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  readonly view!: 'all' | 'pending'

  @ApiProperty({ type: () => [SalesOrderStatusCountItemDto], description: '当前页数据列表。' })
  readonly items!: readonly SalesOrderStatusCountItemDto[]
}

export class SalesOrderProductOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '产品编号。', example: 'P0001' }) readonly productNo!: string
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '分类名称。', example: '示例名称' }) readonly categoryName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品头部名称。', example: '示例名称' }) readonly productHeadName!: string | null
  @ApiProperty({ type: 'string', description: '供应商值。', example: '示例文本' }) readonly supplierValue!: string
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '属性。' }) readonly attributes!: readonly Record<string, unknown>[]
  @ApiProperty({ type: 'string', nullable: true, description: '标准单位价格金额。', example: '3680.00' }) readonly standardUnitPriceAmount!: string | null
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: string
  @ApiProperty({
    description: '主图片。',
    nullable: true,
    type: 'object',
    properties: {
      id: { type: 'string', format: 'uuid', description: '资源唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' },
      contentUrl: { type: 'string', description: '内容访问地址。', example: '/api/example/content' },
    },
    required: ['id', 'contentUrl'],
  })
  readonly mainImage!: {
    readonly id: string
    readonly contentUrl: string
  } | null
}

export class SalesOrderProductOptionHeadDto {
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
}

export class SalesOrderProductOptionCategoryDto {
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: () => [SalesOrderProductOptionHeadDto], description: '产品头部列表。' })
  readonly productHeads!: readonly SalesOrderProductOptionHeadDto[]
}

export class SalesOrderProductOptionsDto {
  @ApiProperty({ type: () => [SalesOrderProductOptionDto], description: '当前页数据列表。' })
  readonly items!: readonly SalesOrderProductOptionDto[]
  @ApiProperty({ type: () => [SalesOrderProductOptionCategoryDto], description: '分类。' })
  readonly categories!: readonly SalesOrderProductOptionCategoryDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '未分类数量。', example: 1 }) readonly unclassifiedCount!: number
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export class SalesOrderProductEditContextOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: 'TWD' | 'MYR'
  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' }) readonly orderStatus!: SalesOrderStatus
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  readonly paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
}

export class SalesOrderProductEditAmountsDto {
  @ApiProperty({ type: 'string', description: '行小计金额。', example: '3680.00' }) readonly lineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' }) readonly agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '已付金额。', example: '3680.00' }) readonly paidAmount!: string
  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' }) readonly outstandingAmount!: string
}

export class SalesOrderProductEditExistingLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ enum: SalesOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' }) readonly lineType!: SalesOrderLineType
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly productId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '供应商值。', example: '示例文本' }) readonly supplierValue!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '标准单位价格金额。', example: '3680.00' })
  readonly standardUnitPriceAmount!: string | null
  @ApiProperty({ type: 'string', description: '实际单位价格金额。', example: '3680.00' }) readonly actualUnitPriceAmount!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: 'string', description: '行合计金额。', example: '3680.00' }) readonly lineTotalAmount!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '生效已采购数量。', example: 1 })
  readonly activePurchasedQuantity!: number
  @ApiProperty({ type: 'boolean', description: '是否可减少。', example: true }) readonly canDecrease!: boolean
  @ApiProperty({ type: () => SalesOrderListImageDto, nullable: true, required: true, description: '主图片。' })
  readonly mainImage!: SalesOrderListImageDto | null
}

export class SalesOrderProductEditContextDto {
  @ApiProperty({ type: () => SalesOrderProductEditContextOrderDto })
  readonly salesOrder!: SalesOrderProductEditContextOrderDto
  @ApiProperty({ type: () => SalesOrderProductEditAmountsDto })
  readonly amounts!: SalesOrderProductEditAmountsDto
  @ApiProperty({ type: () => [SalesOrderProductEditExistingLineDto], description: '现有明细行。' })
  readonly existingLines!: readonly SalesOrderProductEditExistingLineDto[]
  @ApiProperty({ type: 'integer', minimum: 0, maximum: 100, description: '可用行容量。', example: 1 })
  readonly availableLineCapacity!: number
}

export class SalesOrderProductsUpdateResultDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly salesOrderId!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '前一个版本。', example: 1 })
  readonly previousVersion!: number

  @ApiProperty({ type: 'integer', minimum: 2, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  readonly version!: number

  @ApiProperty({ type: 'array', items: { type: 'string', format: 'uuid' }, description: '新增行标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  readonly addedLineIds!: readonly string[]

  @ApiProperty({ type: 'array', items: { type: 'string', format: 'uuid' }, description: '更新行标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  readonly updatedLineIds!: readonly string[]

  @ApiProperty({ type: 'array', items: { type: 'string', format: 'uuid' }, description: '已移除行标识列表。', example: ["00000000-0000-4000-8000-000000000001"] })
  readonly removedLineIds!: readonly string[]

  @ApiProperty({ type: 'string', description: '金额差值。', example: '3680.00' })
  readonly amountDelta!: string

  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus

  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  readonly paymentStatus!: SalesOrderPaymentStatus

  @ApiProperty({ type: 'boolean', description: '定金已减少。', example: true }) readonly depositReduced!: boolean

  @ApiProperty({ type: () => SalesOrderProductEditAmountsDto })
  readonly amounts!: SalesOrderProductEditAmountsDto
}

export class SalesOrderEditSalesInfoDto {
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' })
  readonly orderDate!: string

  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' })
  readonly remark!: string | null
}

/**
 * 编辑弹窗的统一读取模型：客户页签与销售信息页签共用，只要求 `sales-orders:update`。
 * 产品页签仍通过独立的 `product-edit-context` 懒加载，避免把产品资格带进本接口。
 */
export class SalesOrderEditContextDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly salesOrderId!: string

  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' })
  readonly orderNo!: string

  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  readonly version!: number

  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' })
  readonly orderStatus!: SalesOrderStatus

  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus

  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  readonly paymentStatus!: SalesOrderPaymentStatus

  @ApiProperty({ type: () => SalesOrderCustomerDto })
  readonly customer!: SalesOrderCustomerDto

  @ApiProperty({ type: () => SalesOrderEditSalesInfoDto })
  readonly salesInfo!: SalesOrderEditSalesInfoDto
}

export class SalesOrderCalendarSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', description: 'TWD 销售额，两位小数。', example: '3680.00' })
  readonly salesAmount!: string

  @ApiProperty({ type: 'string', description: 'TWD 平均客单价，两位小数。', example: '示例文本' })
  readonly averageOrderValue!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '销售额同比（本月累计较去年同月整月累计）百分比，两位小数；去年同月为 0 或查询未来月时为 null。',
  })
  readonly salesAmountYearOverYearPercent!: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '销售额环比（本月累计较上月整月累计）百分比，两位小数；上月为 0 或查询未来月时为 null。',
  })
  readonly salesAmountMonthOverMonthPercent!: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '销售额较上月同期（本月累计较上月 1 日到同日累计）百分比，两位小数；上月同期为 0 或查询未来月时为 null。',
  })
  readonly salesAmountPreviousMonthSamePeriodPercent!: string | null
}

export class SalesOrderCalendarTodayComparisonDto {
  @ApiProperty({ type: 'string', format: 'date', description: '当前业务日期。', example: '2026-12-01' })
  readonly date!: string

  @ApiProperty({
    example: '2026-12-01',
    type: 'string',
    format: 'date',
    nullable: true,
    description: '上月同日；上月不存在该日时为 null。',
  })
  readonly previousMonthDate!: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '今天销售额较上月同日的变化率，两位小数；上月无同日或基数为 0 时为 null。',
  })
  readonly salesAmountMonthOverMonthPercent!: string | null
}

export class SalesOrderCalendarDayDto {
  @ApiProperty({ type: 'string', format: 'date', description: '日期，YYYY-MM-DD。', example: '2026-12-01' })
  readonly date!: string

  @ApiProperty({ type: 'integer', minimum: 0, description: '订单数量。', example: 1 })
  readonly orderCount!: number

  @ApiProperty({ type: 'string', description: 'TWD 销售额，两位小数。', example: '3680.00' })
  readonly salesAmount!: string
}

export class SalesOrderCalendarDayComparisonDto {
  @ApiProperty({ type: 'string', format: 'date', description: '被对比的日期。', example: '2026-12-01' })
  readonly date!: string

  @ApiProperty({ type: 'string', format: 'date', description: '前一日；月初 1 号取上月最后一天。', example: '2026-12-01' })
  readonly previousDayDate!: string

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '销售额较前一日变化率，两位小数；前一日基数为 0 时为 null。',
  })
  readonly salesAmountDayOverDayPercent!: string | null

  @ApiProperty({
    example: '2026-12-01',
    type: 'string',
    format: 'date',
    nullable: true,
    description: '上月同日；上月不存在该日时为 null。',
  })
  readonly previousMonthSameDayDate!: string | null

  @ApiProperty({
    example: '3680.00',
    type: 'string',
    nullable: true,
    description: '销售额较上月同日变化率，两位小数；上月无同日或基数为 0 时为 null。',
  })
  readonly salesAmountPreviousMonthSameDayPercent!: string | null
}

export class SalesOrderCalendarOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' })
  readonly orderNo!: string

  @ApiProperty({ type: 'string', description: '出单人姓名。', example: '示例名称' })
  readonly issuerName!: string

  @ApiProperty({
    example: '/api/example/content',
    type: 'string',
    nullable: true,
    description: '出单人头像地址；未设置头像时为 null。',
  })
  readonly issuerAvatarUrl!: string | null

  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' })
  readonly customerName!: string

  @ApiProperty({ type: 'string', format: 'date-time', description: '发生时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly occurredAt!: string

  @ApiProperty({ type: 'string', description: 'TWD 订单金额，两位小数。', example: '3680.00' })
  readonly amount!: string
}

export class SalesOrderCalendarDto {
  @ApiProperty({ type: 'string', example: '2026-11', description: '月份。' })
  readonly month!: string

  @ApiProperty({ enum: ['TWD'], description: '币种编码。可选值：TWD=新台币。', example: 'TWD' })
  readonly currencyCode!: 'TWD'

  @ApiProperty({ type: () => SalesOrderCalendarSummaryDto })
  readonly summary!: SalesOrderCalendarSummaryDto

  @ApiProperty({ type: () => [SalesOrderCalendarDayDto], description: '天数。' })
  readonly days!: SalesOrderCalendarDayDto[]

  @ApiProperty({
    type: () => [SalesOrderCalendarDayComparisonDto],
    description: '可对比日期的单日涨跌幅；当前月只到今天，已结束月份覆盖整月，未来月份为空数组。',
  })
  readonly dayComparisons!: SalesOrderCalendarDayComparisonDto[]

  @ApiProperty({ type: 'string', format: 'date', nullable: true , description: '已选日期。', example: '2026-12-01' })
  readonly selectedDate!: string | null

  @ApiProperty({
    type: () => SalesOrderCalendarTodayComparisonDto,
    nullable: true,
    description: '仅查询当前业务月时返回；其他月份为 null。',
  })
  readonly todayComparison!: SalesOrderCalendarTodayComparisonDto | null

  @ApiProperty({ type: () => [SalesOrderCalendarOrderDto], description: '订单。' })
  readonly orders!: SalesOrderCalendarOrderDto[]
}
