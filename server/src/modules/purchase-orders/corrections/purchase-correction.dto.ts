import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsInt,
  IsString,
  IsUUID,
  Min,
  ValidateNested,
} from 'class-validator'

import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'

const CORRECTION_STATUSES = ['PENDING_PAYMENT', 'PAID', 'CANCELLED'] as const

export class PurchaseCorrectionBlockerDto {
  @ApiProperty({ description: '业务编码。', example: 'EXAMPLE' }) code!: string
  @ApiProperty({ description: '消息内容。', example: '示例消息' }) message!: string
  @ApiProperty({ enum: ['SALES_ORDER', 'PURCHASE_ORDER', 'PURCHASE_ORDER_PART', 'PACKAGING_COST', 'RECONCILIATION_BATCH'], description: '目标类型。可选值：SALES_ORDER=销售订单；PURCHASE_ORDER=采购订单；PURCHASE_ORDER_PART=采购订单货件；PACKAGING_COST=包装费用；RECONCILIATION_BATCH=对账批次。', example: 'SALES_ORDER' })
  targetType!: 'SALES_ORDER' | 'PURCHASE_ORDER' | 'PURCHASE_ORDER_PART' | 'PACKAGING_COST' | 'RECONCILIATION_BATCH'
  @ApiProperty({ description: '目标标识。', example: '00000000-0000-4000-8000-000000000001' }) targetId!: string
}

export class PurchaseCorrectionPurchaseDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ description: '订单状态。', example: '示例文本' }) orderStatus!: string
  @ApiProperty({ description: '履约状态。', example: '示例文本' }) fulfillmentStatus!: string
  @ApiProperty({ description: '付款状态。', example: '示例文本' }) paymentStatus!: string
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
}

export class PurchaseCorrectionPaymentDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) purchaseOrderId!: string
  @ApiProperty({ description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string
  @ApiProperty({ description: '付款类型。', example: '示例文本' }) paymentType!: string
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) amount!: string
  @ApiProperty({ format: 'date-time', description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) paidAt!: string
  @ApiProperty({ type: 'string', nullable: true, description: '付款方式。', example: '示例文本' }) paymentMethod!: string | null
}

export class PurchaseCorrectionPackagingDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) purchaseOrderId!: string
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId!: string
  @ApiProperty({ description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string
  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' }) amount!: string
  @ApiProperty({ enum: CORRECTION_STATUSES, description: '当前状态。可选值：PENDING_PAYMENT=待处理付款；PAID=已付；CANCELLED=已取消。', example: 'PENDING_PAYMENT' }) status!: typeof CORRECTION_STATUSES[number]
}

export class PurchaseCorrectionReconciliationDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '批次编号。', example: 'BATCH/20261201-01' }) batchNo!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已完成时间。', example: '2026-12-01T08:00:00.000Z' }) completedAt!: string | null
}

export class PurchaseCorrectionContainerItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', nullable: true, description: '货件唯一标识（UUID）。' }) shipmentId!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号；历史货件未编号时为空。', example: 'SH/20261201-0001' })
  shipmentNo!: string | null
  @ApiProperty({ format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) containerBatchId!: string
  @ApiProperty({ description: '柜次批次编号。', example: 'EXAMPLE-001' }) containerBatchNo!: string
  @ApiProperty({ description: '装柜行存在收件人/COD 变更记录；纠正只解绑，不撤销变更历史。', example: true })
  hasChanges!: boolean
  @ApiProperty({ enum: ['DELETE', 'DETACH'], description: '签收纠正中无引用且无变更的装柜行直接删除，其余解绑。', example: 'DELETE' })
  action!: 'DELETE' | 'DETACH'
  @ApiProperty({ type: () => [PurchaseCorrectionReconciliationDto], description: '对账。' })
  reconciliations!: PurchaseCorrectionReconciliationDto[]
}

export class PurchaseCorrectionDeliveryReceiptDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
}

export class PurchaseCorrectionContextDto {
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string
  @ApiProperty({ description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string
  @ApiProperty({ description: '订单状态。', example: '示例文本' }) orderStatus!: string
  @ApiProperty({ description: '履约状态。', example: '示例文本' }) fulfillmentStatus!: string
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ description: '订单或任一货件已签收；纠正会撤销签收事实并软解除全部有效签收单。', example: true })
  signed!: boolean
  @ApiProperty({ type: () => [PurchaseCorrectionDeliveryReceiptDto], description: '交付收款。' })
  deliveryReceipts!: PurchaseCorrectionDeliveryReceiptDto[]
  @ApiProperty({ minimum: 0, description: '该销售单已有的有效收款笔数与金额；纠正不会退回客户收款。', example: 1 })
  salesPaymentCount!: number
  @ApiProperty({ description: '有效销售收款合计，保留原币种两位小数。', example: '3680.00' })
  salesPaidAmount!: string
  @ApiProperty({ minimum: 0, description: '销售单或采购单已有的对账结算记录数；大于 0 时阻断。', example: 1 })
  settlementCount!: number
  @ApiProperty({ type: () => [PurchaseCorrectionPurchaseDto], description: '采购订单。' })
  purchaseOrders!: PurchaseCorrectionPurchaseDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionPaymentDto], description: '付款。' })
  payments!: PurchaseCorrectionPaymentDto[]
  @ApiProperty({ description: '全部待反冲采购付款的 CNY 合计。', example: '3680.00' })
  totalPaymentAmount!: string
  @ApiProperty({ type: () => [PurchaseCorrectionPackagingDto], description: '包装费用。' })
  packagingCosts!: PurchaseCorrectionPackagingDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionContainerItemDto], description: '柜次明细。' })
  containerItems!: PurchaseCorrectionContainerItemDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionReconciliationDto], description: '已保留对账。' })
  preservedReconciliations!: PurchaseCorrectionReconciliationDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionBlockerDto], description: '阻塞项。' })
  blockers!: PurchaseCorrectionBlockerDto[]
  @ApiProperty({ description: '是否可应用。', example: true }) canApply!: boolean
}

export class PurchaseCorrectionSalesOrderIdDto {
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') salesOrderId!: string
}

export class PurchaseCorrectionOrderVersionDto {
  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') purchaseOrderId!: string
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
}

export class PurchaseCorrectionRequestDto {
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') salesOrderId!: string
  @ApiProperty({ minimum: 1, description: '期望销售订单版本。', example: 1 }) @IsInt() @Min(1) expectedSalesOrderVersion!: number
  @ApiProperty({ type: () => [PurchaseCorrectionOrderVersionDto], minItems: 1, maxItems: 50, description: '采购订单。' })
  @IsArray() @ArrayMinSize(1) @ArrayMaxSize(50) @ValidateNested({ each: true })
  @Type(() => PurchaseCorrectionOrderVersionDto)
  purchaseOrders!: PurchaseCorrectionOrderVersionDto[]
  @ApiProperty({ maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsString() @IsUnicodeCodePointLength(1, 500)
  reason!: string
  @ApiProperty({ maxLength: 64, description: '必须与销售单号完全一致。', example: 'EXAMPLE-001' })
  @IsString() @IsUnicodeCodePointLength(1, 64)
  confirmOrderNo!: string
}

export class PurchaseCorrectionCancelledOrderDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
}

export class PurchaseCorrectionResultDto {
  @ApiProperty({ format: 'uuid', description: '纠正标识。', example: '00000000-0000-4000-8000-000000000001' }) correctionId!: string
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string
  @ApiProperty({ description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string
  @ApiProperty({ description: '履约状态。', example: '示例文本' }) fulfillmentStatus!: string
  @ApiProperty({ description: '本次是否撤销了签收事实。', example: true })
  signed!: boolean
  @ApiProperty({ type: () => [PurchaseCorrectionDeliveryReceiptDto], description: '已解除交付收款。' })
  detachedDeliveryReceipts!: PurchaseCorrectionDeliveryReceiptDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionCancelledOrderDto], description: '已取消采购订单。' })
  cancelledPurchaseOrders!: PurchaseCorrectionCancelledOrderDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionPaymentDto], description: '已冲正付款。' })
  reversedPayments!: PurchaseCorrectionPaymentDto[]
  @ApiProperty({ description: '本次反冲的采购付款 CNY 合计。', example: '3680.00' })
  totalReversedAmount!: string
  @ApiProperty({ type: () => [PurchaseCorrectionPackagingDto], description: '已取消包装费用。' })
  cancelledPackagingCosts!: PurchaseCorrectionPackagingDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionContainerItemDto], description: '已删除柜次明细。' })
  deletedContainerItems!: PurchaseCorrectionContainerItemDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionContainerItemDto], description: '已解除柜次明细。' })
  detachedContainerItems!: PurchaseCorrectionContainerItemDto[]
  @ApiProperty({ type: () => [PurchaseCorrectionReconciliationDto], description: '已保留对账。' })
  preservedReconciliations!: PurchaseCorrectionReconciliationDto[]
}
