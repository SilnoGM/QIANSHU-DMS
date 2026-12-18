import { ApiProperty } from '@nestjs/swagger'
import { PurchaseOrderDocumentType, PurchaseOrderPaymentType } from '../../../generated/prisma/enums'

export class PurchaseOrderPaymentTypeSummaryDto {
  @ApiProperty({ enum: PurchaseOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；BALANCE=余额；OTHER=其他。', example: 'DEPOSIT' }) readonly paymentType!: PurchaseOrderPaymentType
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '该类型有效付款合计，两位小数十进制字符串', example: '3680.00' }) readonly amount!: string
}

export class PurchaseOrderPaymentRecordSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '全部付款记录数，包含已作废记录；仅用于历史记录入口', example: 1 }) readonly totalCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: () => [PurchaseOrderPaymentTypeSummaryDto], description: '人类型。' }) readonly byType!: readonly PurchaseOrderPaymentTypeSummaryDto[]
}

export class PurchaseOrderDocumentTypeSummaryDto {
  @ApiProperty({ enum: PurchaseOrderDocumentType, description: '单据类型。可选值：PAYMENT_VOUCHER=付款凭证；ORDER_ISSUANCE_VOUCHER=订单发出凭证；DELIVERY_RECEIPT=交付收款。', example: 'PAYMENT_VOUCHER' }) readonly documentType!: PurchaseOrderDocumentType
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
}

export class PurchaseOrderDocumentSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) readonly count!: number
  @ApiProperty({ type: () => [PurchaseOrderDocumentTypeSummaryDto], description: '人类型。' }) readonly byType!: readonly PurchaseOrderDocumentTypeSummaryDto[]
}

export class PurchaseOrderLatestChangeDto {
  @ApiProperty({ enum: ['STATUS', 'AMOUNT'], description: '业务类别。可选值：STATUS=状态；AMOUNT=金额。', example: 'STATUS' }) readonly kind!: 'STATUS' | 'AMOUNT'
  @ApiProperty({ type: 'string', format: 'date-time', description: '已变更时间。', example: '2026-12-01T08:00:00.000Z' }) readonly changedAt!: string
  @ApiProperty({ type: 'string', nullable: true, description: '原因说明。', example: '示例原因' }) readonly reason!: string | null
}

export class PurchaseOrderChangeSummaryDto {
  @ApiProperty({ type: 'integer', minimum: 0 , description: '状态数量。', example: 1 }) readonly statusCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '金额数量。', example: 1 }) readonly amountCount!: number
  @ApiProperty({ type: () => PurchaseOrderLatestChangeDto, nullable: true , description: '最新。' }) readonly latest!: PurchaseOrderLatestChangeDto | null
}
