import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import {
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Max,
  Min,
} from 'class-validator'

import {
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderPaymentType,
  PurchaseOrderStatus,
  PurchaseOrderType,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import { PurchaseOrderActorDto } from '../dto/purchase-order-response.dto'

export const PURCHASE_PAYMENT_RECORD_STATUSES = [
  'ALL',
  'ACTIVE',
  'VOIDED',
] as const

export type PurchasePaymentRecordStatus =
  (typeof PURCHASE_PAYMENT_RECORD_STATUSES)[number]

export class PurchasePaymentListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number

  @ApiPropertyOptional({ default: 20, maximum: 200, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(200)
  pageSize?: number

  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiPropertyOptional({
    example: 'ACTIVE',
    enum: PURCHASE_PAYMENT_RECORD_STATUSES,
    default: 'ALL',
    description: '全部、有效或已作废付款记录。',
  })
  @IsOptional()
  @IsIn(PURCHASE_PAYMENT_RECORD_STATUSES)
  status?: PurchasePaymentRecordStatus
}

export class PurchasePaymentRecordDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  purchaseOrderId!: string

  @ApiProperty({
    format: 'uuid',
    nullable: true,
    description: '历史付款可能未关联应付款。',
  })
  payableId!: string | null

  @ApiProperty({ description: '订单编号。', example: 'SO/20261201-0001' })
  orderNo!: string

  @ApiProperty({ format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' })
  orderDate!: string

  @ApiProperty({ description: '供应商名称。', example: '示例供应商' })
  supplierName!: string

  @ApiProperty({ enum: PurchaseOrderType, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' })
  purchaseType!: PurchaseOrderType

  @ApiProperty({ enum: PurchaseOrderStatus, description: '订单状态。可选值：PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消。', example: 'PENDING_REVIEW' })
  orderStatus!: PurchaseOrderStatus

  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' })
  fulfillmentStatus!: PurchaseOrderFulfillmentStatus

  @ApiProperty({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' })
  salesOrderNo!: string | null

  @ApiProperty({ enum: PurchaseOrderPaymentType, description: '付款类型。可选值：DEPOSIT=定金；BALANCE=余额；OTHER=其他。', example: 'DEPOSIT' })
  paymentType!: PurchaseOrderPaymentType

  @ApiProperty({ description: '人民币金额，保留两位小数。', example: '3680.00' })
  amount!: string

  @ApiProperty({ format: 'date-time', description: '付款时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  paidAt!: string

  @ApiProperty({ description: '付款方式。', example: '示例文本' })
  paymentMethod!: string

  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' })
  remark!: string | null

  @ApiProperty({ type: () => PurchaseOrderActorDto })
  createdBy!: PurchaseOrderActorDto

  @ApiProperty({ format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  createdAt!: string

  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' })
  voidedAt!: string | null

  @ApiProperty({ type: () => PurchaseOrderActorDto, nullable: true, description: '已作废人。' })
  voidedBy!: PurchaseOrderActorDto | null

  @ApiProperty({ type: 'string', nullable: true, description: '作废原因。', example: '示例原因' })
  voidReason!: string | null
}

export class PurchasePaymentRecordPageDto {
  @ApiProperty({ type: [PurchasePaymentRecordDto], description: '当前页数据列表。' })
  items!: PurchasePaymentRecordDto[]

  @ApiProperty({ description: '付款记录总数，不是采购订单数。', example: 1 })
  total!: number

  @ApiProperty({ description: '页码，从 1 开始。', example: 1 })
  page!: number

  @ApiProperty({ description: '每页返回条数。', example: 1 })
  pageSize!: number
}
