import { PaymentRecipientProfileDto } from '../../payment-recipients/payment-recipient.dto'
import { ApiProperty } from '@nestjs/swagger'

import {
  MediaType,
  PurchaseOrderDocumentType,
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderLineType,
  PurchaseOrderPaymentStatus,
  PurchaseOrderPaymentType,
  PurchaseOrderProductMode,
  PurchaseOrderStatus,
  PurchaseOrderStatusDimension,
  PurchaseOrderType,
  SalesOrderFulfillmentStatus,
  SalesOrderLineType,
  SalesOrderPaymentStatus,
  SalesOrderStatus,
} from '../../../generated/prisma/enums'
import {
  PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS,
  type PurchaseOrderSourceSalesOrderView,
} from '../domain/purchase-order-source-sales-order-view'
import { PurchaseOrderChangeSummaryDto, PurchaseOrderDocumentSummaryDto, PurchaseOrderPaymentRecordSummaryDto } from './purchase-order-record-summary.dto'

export class PurchaseOrderActorDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) readonly avatarUrl!: string | null
}

export class PurchaseOrderSupplierDto {
  @ApiProperty({ enum: ['DICTIONARY', 'CUSTOM_TEXT'], description: '数据来源。可选值：DICTIONARY=字典；CUSTOM_TEXT=自定义文本。', example: 'DICTIONARY' })
  readonly source!: 'DICTIONARY' | 'CUSTOM_TEXT'
  @ApiProperty({ type: 'string', nullable: true, description: '字段值。', example: '示例文本' }) readonly value!: string | null
  @ApiProperty({ type: 'string', description: '展示名称或标签。', example: '示例文本' }) readonly label!: string
  @ApiProperty({ type: 'string', nullable: true, description: '色调。', example: '示例文本' }) readonly tone!: string | null
  @ApiProperty({ type: 'boolean', nullable: true, description: '已知。', example: true }) readonly known!: boolean | null
  @ApiProperty({ type: 'boolean', nullable: true, description: '生效是否启用。', example: true })
  readonly effectiveEnabled!: boolean | null
}

export class PurchaseOrderAmountsDto {
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly lineSubtotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly paidAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly outstandingAmount!: string
}

export class PurchaseOrderSourceSalesOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ type: 'string', maxLength: 3, nullable: true, description: '销售订单出单人前缀；最多 3 个汉字', example: '示例文本' }) readonly issuerPrefix!: string | null
}

export class PurchaseOrderLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ enum: PurchaseOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' }) readonly lineType!: PurchaseOrderLineType
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly productId!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '来源销售订单行标识。', example: '00000000-0000-4000-8000-000000000001' })
  readonly sourceSalesOrderLineId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '产品属性。' })
  readonly productAttributes!: readonly Record<string, unknown>[]
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
  @ApiProperty({ type: 'string', description: '参考成本快照；历史记录可能保留四位小数', example: '3680.00' }) readonly referencePurchaseUnitPriceAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly actualPurchaseUnitPriceAmount!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly lineTotalAmount!: string
}

export class PurchaseOrderPaymentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: PurchaseOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；BALANCE=余额；OTHER=其他。', example: 'DEPOSIT' })
  readonly paymentType!: PurchaseOrderPaymentType
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly amount!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly paidAt!: string
  @ApiProperty({ type: 'string', description: '付款方式。', example: '示例文本' }) readonly paymentMethod!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly createdBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  readonly voidedAt!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已作废人。' })
  readonly voidedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', nullable: true, description: '作废原因。', example: '示例原因' }) readonly voidReason!: string | null
}

export class PurchaseOrderDocumentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', format: 'uuid', description: '媒体资产唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly mediaAssetId!: string
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '付款标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly paymentId!: string | null
  @ApiProperty({ enum: PurchaseOrderDocumentType, description: '单据类型。可选值：PAYMENT_VOUCHER=付款凭证；ORDER_ISSUANCE_VOUCHER=订单发出凭证；DELIVERY_RECEIPT=交付收款。', example: 'PAYMENT_VOUCHER' })
  readonly documentType!: PurchaseOrderDocumentType
  @ApiProperty({ type: 'string', nullable: true, description: '标题。', example: '示例标题' }) readonly title!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: 'string', description: '上传时的原始文件名。', example: 'example.png' }) readonly originalFilename!: string
  @ApiProperty({ type: 'string', nullable: true, description: 'MIME 类型。', example: '示例文本' }) readonly mimeType!: string | null
  @ApiProperty({ enum: MediaType, description: '媒体类型。可选值：IMAGE=图片；VIDEO=视频；DOCUMENT=单据。', example: 'IMAGE' }) readonly mediaType!: MediaType
  @ApiProperty({ type: 'string', nullable: true, description: '文件大小（字节，十进制字符串）。', example: '示例文本' }) readonly sizeBytes!: string | null
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly createdBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已解除时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly detachedAt!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已解除人。' })
  readonly detachedBy!: PurchaseOrderActorDto | null
}

export class PurchaseOrderStatusHistoryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: PurchaseOrderStatusDimension, description: '维度。可选值：ORDER=订单；FULFILLMENT=履约；PAYMENT=付款。', example: 'ORDER' })
  readonly dimension!: PurchaseOrderStatusDimension
  @ApiProperty({ type: 'string', description: '从状态。', example: '示例文本' }) readonly fromStatus!: string
  @ApiProperty({ type: 'string', description: '至状态。', example: '示例文本' }) readonly toStatus!: string
  @ApiProperty({ type: 'string', nullable: true, description: '原因说明。', example: '示例原因' }) readonly reason!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly changedBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' }) readonly changedAt!: string
}

export class PurchaseOrderAmountRevisionLineChangeDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' })
  readonly oldUnitPriceAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' })
  readonly newUnitPriceAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' })
  readonly oldLineTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' })
  readonly newLineTotalAmount!: string
}

export class PurchaseOrderAmountRevisionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '旧行小计金额。', example: '3680.00' }) readonly oldLineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '旧采购合计金额。', example: '3680.00' }) readonly oldPurchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '旧定金应付金额。', example: '3680.00' }) readonly oldDepositDueAmount!: string
  @ApiProperty({ type: 'string', description: '旧余额应付金额。', example: '3680.00' }) readonly oldBalanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '新建行小计金额。', example: '3680.00' }) readonly newLineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '新建采购合计金额。', example: '3680.00' }) readonly newPurchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '新建定金应付金额。', example: '3680.00' }) readonly newDepositDueAmount!: string
  @ApiProperty({ type: 'string', description: '新建余额应付金额。', example: '3680.00' }) readonly newBalanceDueAmount!: string
  @ApiProperty({ type: () => [PurchaseOrderAmountRevisionLineChangeDto], description: '行变更。' })
  readonly lineChanges!: readonly PurchaseOrderAmountRevisionLineChangeDto[]
  @ApiProperty({ type: 'string', description: '原因说明。', example: '示例原因' }) readonly reason!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly changedBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' }) readonly changedAt!: string
}

export class PurchaseOrderListImageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class PurchaseOrderLinePreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: () => PurchaseOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: PurchaseOrderListImageDto | null
}

export class PurchaseOrderLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [PurchaseOrderLinePreviewDto], description: '预览。' })
  readonly previews!: readonly PurchaseOrderLinePreviewDto[]
}

export class PurchaseOrderReviewSummaryDto {
  @ApiProperty({ enum: ['APPROVED', 'REJECTED'], description: '决议。可选值：APPROVED=已通过；REJECTED=已驳回。', example: 'APPROVED' }) readonly decision!: 'APPROVED' | 'REJECTED'
  @ApiProperty({ type: 'string', format: 'date-time', description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly reviewedAt!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly reviewedBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', nullable: true, description: '原因说明。', example: '示例原因' }) readonly reason!: string | null
}

export class PurchaseOrderRejectionDto {
  @ApiProperty({ type: 'string', format: 'date-time', description: '已驳回时间。', example: '2026-12-01T08:00:00.000Z' }) readonly rejectedAt!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly rejectedBy!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', description: '原因说明。', example: '示例原因' }) readonly reason!: string
}

export class PurchaseOrderListItemDto {
  @ApiProperty({ type: () => PurchaseOrderReviewSummaryDto, nullable: true, description: '审核结果（通过或驳回）；无对应记录时为 null' })
  readonly reviewSummary!: PurchaseOrderReviewSummaryDto | null
  @ApiProperty({ type: () => PurchaseOrderRejectionDto, nullable: true, description: '审核驳回详情；手工取消或未驳回时为 null' })
  readonly rejection!: PurchaseOrderRejectionDto | null
  @ApiProperty({ type: () => PurchaseOrderPaymentRecordSummaryDto }) readonly paymentRecordSummary!: PurchaseOrderPaymentRecordSummaryDto
  @ApiProperty({ type: () => PurchaseOrderDocumentSummaryDto }) readonly documentSummary!: PurchaseOrderDocumentSummaryDto
  @ApiProperty({ type: () => PurchaseOrderChangeSummaryDto }) readonly changeSummary!: PurchaseOrderChangeSummaryDto
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: PurchaseOrderType, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' }) readonly purchaseType!: PurchaseOrderType
  @ApiProperty({ enum: PurchaseOrderProductMode, description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义；MIXED=MIXED。', example: 'CATALOG' })
  readonly productMode!: PurchaseOrderProductMode
  @ApiProperty({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) readonly salesOrderNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '客户名称。', example: '示例客户' }) readonly customerName!: string | null
  @ApiProperty({ type: () => PurchaseOrderSupplierDto }) readonly supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly createdBy!: PurchaseOrderActorDto
  @ApiProperty({ type: () => PurchaseOrderLineSummaryDto })
  readonly lineSummary!: PurchaseOrderLineSummaryDto
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) readonly currencyCode!: 'CNY'
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly paidAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly outstandingAmount!: string
  @ApiProperty({ enum: PurchaseOrderStatus, description: '订单状态。可选值：PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly orderStatus!: PurchaseOrderStatus
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  readonly fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ enum: PurchaseOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  readonly paymentStatus!: PurchaseOrderPaymentStatus
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: [String], description: '按货件顺序返回已派发的货件唛头；待审核新单和无货件历史订单为空数组', example: ["示例文本"] })
  readonly shippingMarks!: readonly string[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '采购单货件总数，包含待审核及已取消货件', example: 1 })
  readonly partCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已发运货件数量。', example: 1 }) readonly shippedPartCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理货件数量。', example: 1 }) readonly pendingPartCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已确认入仓的有效货件数', example: 1 }) readonly warehouseReceivedPartCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已发货但尚未入仓的有效货件数', example: 1 }) readonly pendingWarehousePartCount!: number
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) readonly version!: number
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly updatedAt!: string
}

export class PurchaseOrderPartItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单行标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderLineId!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
}

export class PurchaseOrderPartDto {
  @ApiProperty({ enum: ['PENDING_REVIEW', 'ACTIVE', 'CANCELLED'], description: '当前状态。可选值：PENDING_REVIEW=待处理审核；ACTIVE=生效；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly status!: 'PENDING_REVIEW' | 'ACTIVE' | 'CANCELLED'
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true, maxLength: 64, description: 'SHIPMENT_NO 派发的永久货件编号；未补号历史货件为空', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '货件编号。', example: 1 }) readonly partNumber!: number
  @ApiProperty({ type: 'string', nullable: true, maxLength: 72, description: '审核前为空；单货件使用基础唛头，多货件追加货件序号', example: 'EXAMPLE-001' }) readonly shippingMarkText!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, description: '按货件内产品别名或产品名、数量、出单前缀和客户名生成的后缀', required: false, example: '示例文本' }) readonly shippingMarkSuffix?: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已发运时间。', example: '2026-12-01T08:00:00.000Z' }) readonly shippedAt!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '已发运人标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly shippedById!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '货件已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly shipmentRecordedAt!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '货件备注。', example: '示例备注' }) readonly shipmentRemark!: string | null
  @ApiProperty({ type: 'string', maxLength: 100, nullable: true, description: '货件物流单号；未填写或历史未记录时为空', example: 'EXAMPLE-001' }) readonly trackingNo!: string | null
  @ApiProperty({ type: 'string', maxLength: 64, nullable: true, description: 'mainland.warehouse 的稳定 value；历史未记录时为空', example: '示例文本' }) readonly destinationWarehouseValue!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已发运人。' }) readonly shippedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '仓库实际收货时间，不代表库存记账', example: '2026-12-01T08:00:00.000Z' }) readonly warehouseReceivedAt!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '仓库已收人标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly warehouseReceivedById!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '仓库已记录时间。', example: '2026-12-01T08:00:00.000Z' }) readonly warehouseRecordedAt!: string | null
  @ApiProperty({ type: 'string', maxLength: 500, nullable: true, description: '仓库备注。', example: '示例备注' }) readonly warehouseRemark!: string | null
  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '仓库已收人。' }) readonly warehouseReceivedBy!: PurchaseOrderActorDto | null
  @ApiProperty({ type: () => [PurchaseOrderPartItemDto], description: '当前页数据列表。' }) readonly items!: readonly PurchaseOrderPartItemDto[]
}

export class PurchaseOrderDetailDto extends PurchaseOrderListItemDto {
  @ApiProperty({ type: () => PaymentRecipientProfileDto, nullable: true, description: '付款收款人资料。' }) readonly paymentRecipientProfile!: PaymentRecipientProfileDto | null
  @ApiProperty({ type: () => [PurchaseOrderPartDto], description: '货件。' }) readonly parts!: readonly PurchaseOrderPartDto[]
  @ApiProperty({ type: () => PurchaseOrderSourceSalesOrderDto, nullable: true, description: '来源销售订单。' })
  readonly sourceSalesOrder!: PurchaseOrderSourceSalesOrderDto | null
  @ApiProperty({ type: () => PurchaseOrderAmountsDto }) readonly amounts!: PurchaseOrderAmountsDto
  @ApiProperty({ type: () => [PurchaseOrderLineDto], description: '明细行。' }) readonly lines!: readonly PurchaseOrderLineDto[]
  @ApiProperty({ type: () => [PurchaseOrderPaymentDto], description: '付款。' })
  readonly payments!: readonly PurchaseOrderPaymentDto[]
  @ApiProperty({ type: () => [PurchaseOrderDocumentDto], description: '单据。' })
  readonly documents!: readonly PurchaseOrderDocumentDto[]
  @ApiProperty({ type: () => [PurchaseOrderStatusHistoryDto], description: '状态历史。' })
  readonly statusHistory!: readonly PurchaseOrderStatusHistoryDto[]
  @ApiProperty({ type: () => [PurchaseOrderAmountRevisionDto], description: '金额修订。' })
  readonly amountRevisions!: readonly PurchaseOrderAmountRevisionDto[]
}

export class PurchaseOrderCurrencySummaryDto {
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) readonly currencyCode!: 'CNY'
  @ApiProperty({ type: 'integer', minimum: 1, description: '订单数量。', example: 1 }) readonly orderCount!: number
  @ApiProperty({ type: 'string', description: '参考小计金额。', example: '3680.00' }) readonly referenceSubtotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly paidAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly outstandingAmount!: string
}

export class PurchaseOrderPageDto {
  @ApiProperty({ type: () => [PurchaseOrderListItemDto], description: '当前页数据列表。' })
  readonly items!: readonly PurchaseOrderListItemDto[]
  @ApiProperty({ type: () => [PurchaseOrderCurrencySummaryDto], description: '汇总人币种。' })
  readonly summariesByCurrency!: readonly PurchaseOrderCurrencySummaryDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export const PURCHASE_ORDER_STATUS_COUNT_VALUES = [
  'ALL',
  'PENDING_REVIEW',
  'CONFIRMED',
  'COMPLETED',
  'CANCELLED',
  'REJECTED',
  'AWAITING_REVIEW',
  'AWAITING_SHIPMENT',
  'AWAITING_WAREHOUSE',
  'AWAITING_PAYMENT',
] as const

export class PurchaseOrderStatusCountItemDto {
  @ApiProperty({ enum: PURCHASE_ORDER_STATUS_COUNT_VALUES, description: '字段值。可选值：ALL=全部；PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消；REJECTED=已驳回；AWAITING_REVIEW=审核；AWAITING_SHIPMENT=货件；AWAITING_WAREHOUSE=仓库；AWAITING_PAYMENT=付款。', example: 'ALL' })
  readonly value!: typeof PURCHASE_ORDER_STATUS_COUNT_VALUES[number]

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly count!: number
}

export class PurchaseOrderStatusCountsDto {
  @ApiProperty({ enum: ['all', 'pending'], description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  readonly view!: 'all' | 'pending'

  @ApiProperty({ type: () => [PurchaseOrderStatusCountItemDto], description: '当前页数据列表。' })
  readonly items!: readonly PurchaseOrderStatusCountItemDto[]
}

export class PurchaseOrderProductImageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class PurchaseOrderProductOptionDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '产品编号。', example: 'P0001' }) readonly productNo!: string
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'string', nullable: true, description: '分类名称。', example: '示例名称' }) readonly categoryName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品头部名称。', example: '示例名称' }) readonly productHeadName!: string | null
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '属性。' })
  readonly attributes!: readonly Record<string, unknown>[]
  @ApiProperty({ type: 'string', description: '供应商值。', example: '示例文本' }) readonly supplierValue!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '产品成本按四舍五入转为两位采购参考价', example: '3680.00' }) readonly referencePurchaseUnitPriceAmount!: string
  @ApiProperty({ enum: ['CNY'], description: '币种编码。可选值：CNY=人民币。', example: 'CNY' }) readonly currencyCode!: 'CNY'
  @ApiProperty({ type: () => PurchaseOrderProductImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: PurchaseOrderProductImageDto | null
}

export class PurchaseOrderProductOptionHeadDto {
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
}

export class PurchaseOrderProductOptionCategoryDto {
  @ApiProperty({ type: 'string', description: '名称。', example: '示例名称' }) readonly name!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: () => [PurchaseOrderProductOptionHeadDto], description: '产品头部列表。' })
  readonly productHeads!: readonly PurchaseOrderProductOptionHeadDto[]
}

export class PurchaseOrderProductOptionsDto {
  @ApiProperty({ type: () => [PurchaseOrderProductOptionDto], description: '当前页数据列表。' })
  readonly items!: readonly PurchaseOrderProductOptionDto[]
  @ApiProperty({ type: () => [PurchaseOrderProductOptionCategoryDto], description: '分类。' })
  readonly categories!: readonly PurchaseOrderProductOptionCategoryDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '未分类数量。', example: 1 }) readonly unclassifiedCount!: number
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

export class PurchaseOrderSourceSalesOrderListImageDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '内容访问地址。', example: '/api/example/content' }) readonly contentUrl!: string
}

export class PurchaseOrderSourceSalesOrderLinePreviewDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly lineId!: string
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: () => PurchaseOrderSourceSalesOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: PurchaseOrderSourceSalesOrderListImageDto | null
}

export class PurchaseOrderSourceSalesOrderLineSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '行数量。', example: 1 }) readonly lineCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '合计数量。', example: 1 }) readonly totalQuantity!: number
  @ApiProperty({ type: () => [PurchaseOrderSourceSalesOrderLinePreviewDto], description: '预览。' })
  readonly previews!: readonly PurchaseOrderSourceSalesOrderLinePreviewDto[]
}

export class PurchaseOrderSourceSalesOrderListItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ type: () => PurchaseOrderActorDto }) readonly issuer!: PurchaseOrderActorDto
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ type: 'string', description: '销售合计金额。', example: '3680.00' }) readonly salesTotalAmount!: string
  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' }) readonly orderStatus!: SalesOrderStatus
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  readonly fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  readonly paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: () => PurchaseOrderSourceSalesOrderLineSummaryDto })
  readonly lineSummary!: PurchaseOrderSourceSalesOrderLineSummaryDto
}

export class PurchaseOrderSourceSalesOrderViewCountItemDto {
  @ApiProperty({ enum: PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS, description: '字段值。可选值：UNPURCHASED=UNPURCHASED；PARTIALLY_PURCHASED=已采购。', example: 'UNPURCHASED' })
  readonly value!: PurchaseOrderSourceSalesOrderView

  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 })
  readonly count!: number
}

export class PurchaseOrderSourceSalesOrdersDto {
  @ApiProperty({ enum: PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS, description: '视图。可选值：UNPURCHASED=UNPURCHASED；PARTIALLY_PURCHASED=已采购。', example: 'UNPURCHASED' })
  readonly view!: PurchaseOrderSourceSalesOrderView
  @ApiProperty({ type: () => [PurchaseOrderSourceSalesOrderViewCountItemDto], description: '数量。' })
  readonly counts!: readonly PurchaseOrderSourceSalesOrderViewCountItemDto[]
  @ApiProperty({ type: () => [PurchaseOrderSourceSalesOrderListItemDto], description: '当前页数据列表。' })
  readonly items!: readonly PurchaseOrderSourceSalesOrderListItemDto[]
  @ApiProperty({ type: 'integer', description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', description: '符合条件的总记录数。', example: 1 }) readonly total!: number
}

/**
 * 销售来源中已经形成有效采购单的明细快照。
 *
 * 金额与备注必须读取采购明细保存时的事实，不能用当前产品成本或销售明细说明
 * 回填，否则历史采购核对会随主数据变化而漂移。
 */
export class PurchaseOrderSourcePurchasedLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '参考成本快照；历史记录可能保留四位小数', example: '3680.00' }) readonly referencePurchaseUnitPriceAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly actualPurchaseUnitPriceAmount!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) readonly lineTotalAmount!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
}

export class PurchaseOrderSourceSalesOrderLineDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'integer', description: '行号。', example: 1 }) readonly lineNumber!: number
  @ApiProperty({ enum: SalesOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' }) readonly lineType!: SalesOrderLineType
  @ApiProperty({ type: 'string', format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly productId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '产品编号。', example: 'P0001' }) readonly productNo!: string | null
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) readonly productName!: string
  @ApiProperty({ type: 'array', items: { type: 'object', additionalProperties: true }, description: '产品属性。' })
  readonly productAttributes!: readonly Record<string, unknown>[]
  @ApiProperty({ type: 'string', nullable: true, description: '业务说明。', example: '示例描述' }) readonly description!: string | null
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly quantity!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已采购数量。', example: 1 }) readonly purchasedQuantity!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已通过寄仓调货认领覆盖的数量', example: 1 }) readonly claimedQuantity!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '剩余数量。', example: 1 }) readonly remainingQuantity!: number
  @ApiProperty({ type: () => [PurchaseOrderSourcePurchasedLineDto], description: '已采购明细行。' })
  readonly purchasedLines!: readonly PurchaseOrderSourcePurchasedLineDto[]
}

export class PurchaseOrderSourceSalesOrderLinesDto {
  @ApiProperty({ type: () => PurchaseOrderSourceSalesOrderDto })
  readonly salesOrder!: PurchaseOrderSourceSalesOrderDto
  @ApiProperty({ type: () => [PurchaseOrderSourceSalesOrderLineDto], description: '当前页数据列表。' })
  readonly items!: readonly PurchaseOrderSourceSalesOrderLineDto[]
}
