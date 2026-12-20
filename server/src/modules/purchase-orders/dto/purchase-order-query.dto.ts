import { ApiProperty, OmitType } from '@nestjs/swagger'
import { Transform } from 'class-transformer'
import {
  IsBoolean,
  IsEnum,
  IsIn,
  IsInt,
  IsOptional,
  IsString,
  Matches,
  Max,
  Min,
  ValidateIf,
} from 'class-validator'

import {
  PurchaseOrderFulfillmentStatus,
  PurchaseOrderPaymentStatus,
  type PurchaseOrderProductMode,
  PurchaseOrderStatus,
  PurchaseOrderType,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS,
  type PurchaseOrderSourceSalesOrderView,
} from '../domain/purchase-order-source-sales-order-view'

const UUID_V4_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u
const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u

export const PURCHASE_ORDER_PENDING_TASKS = [
  'AWAITING_REVIEW',
  'AWAITING_SHIPMENT',
  'AWAITING_WAREHOUSE',
  'AWAITING_PAYMENT',
] as const

export const PURCHASE_ORDER_REVIEW_VIEWS = ['PENDING_REVIEW', 'APPROVED', 'REJECTED', 'CANCELLED'] as const
export type PurchaseOrderReviewView = typeof PURCHASE_ORDER_REVIEW_VIEWS[number]

export type PurchaseOrderPendingTask = typeof PURCHASE_ORDER_PENDING_TASKS[number]

function optionalInteger(value: unknown): unknown {
  return typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value
}

class PurchaseOrderPageQueryDto {
  @ApiProperty({ type: 'integer', minimum: 1, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  page?: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, default: 20, required: false, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number
}

export class PurchaseOrderListQueryDto extends PurchaseOrderPageQueryDto {
  @ApiProperty({ enum: ['all', 'pending'], description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  @IsIn(['all', 'pending'])
  view!: 'all' | 'pending'

  @ApiProperty({
    example: '示例文本',
    type: 'string',
    description: '按采购单号、销售单号、客户名或采购唛头模糊搜索',
    maxLength: 128,
    required: false,
  })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '供应商值。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  supplierValue?: string

  @ApiProperty({ enum: PurchaseOrderType, required: false, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' })
  @IsOptional()
  @IsEnum(PurchaseOrderType)
  purchaseType?: PurchaseOrderType

  @ApiProperty({ enum: PurchaseOrderStatus, required: false, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' })
  @IsOptional()
  @IsEnum(PurchaseOrderStatus)
  orderStatus?: PurchaseOrderStatus

  @ApiProperty({ enum: PURCHASE_ORDER_REVIEW_VIEWS, required: false, description: '审核视图。可选值：PENDING_REVIEW=待处理审核；APPROVED=已通过；REJECTED=已驳回；CANCELLED=已取消。', example: 'PENDING_REVIEW' })
  @IsOptional()
  @IsIn(PURCHASE_ORDER_REVIEW_VIEWS)
  reviewView?: PurchaseOrderReviewView

  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, required: false, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  @IsOptional()
  @IsEnum(PurchaseOrderFulfillmentStatus)
  fulfillmentStatus?: PurchaseOrderFulfillmentStatus

  @ApiProperty({ enum: PurchaseOrderPaymentStatus, required: false, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  @IsOptional()
  @IsEnum(PurchaseOrderPaymentStatus)
  paymentStatus?: PurchaseOrderPaymentStatus

  @ApiProperty({ enum: PURCHASE_ORDER_PENDING_TASKS, required: false, description: '待处理。可选值：AWAITING_REVIEW=审核；AWAITING_SHIPMENT=货件；AWAITING_WAREHOUSE=仓库；AWAITING_PAYMENT=付款。', example: 'AWAITING_REVIEW' })
  @IsOptional()
  @IsIn(PURCHASE_ORDER_PENDING_TASKS)
  pendingTask?: PurchaseOrderPendingTask

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期从。', example: '2026-12-01' })
  @IsOptional()
  @Matches(DATE_PATTERN)
  orderDateFrom?: string

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期至。', example: '2026-12-01' })
  @IsOptional()
  @Matches(DATE_PATTERN)
  orderDateTo?: string
}

export class PurchaseOrderStatusCountsQueryDto extends OmitType(
  PurchaseOrderListQueryDto,
  ['page', 'pageSize', 'orderStatus', 'pendingTask', 'reviewView'] as const,
) {}

export class PurchaseOrderProductOptionsQueryDto extends PurchaseOrderPageQueryDto {
  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '供应商值。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  supplierValue!: string

  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '分类名称。', example: '示例名称' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  @Matches(/\S/u)
  categoryName?: string

  @ApiProperty({ type: 'string', maxLength: 64, required: false, description: '产品头部名称。', example: '示例名称' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  @Matches(/\S/u)
  productHeadName?: string

  @ApiProperty({
    example: true,
    type: 'boolean',
    required: false,
    description: '只看未分类产品；与 categoryName、productHeadName 互斥',
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => {
    if (value === 'true') return true
    if (value === 'false') return false
    return value
  })
  @IsBoolean()
  unclassified?: boolean
}

export const PURCHASE_ORDER_SOURCE_PRODUCT_MODES = [
  'CATALOG',
  'CUSTOM',
] as const

export type PurchaseOrderSourceProductMode = Exclude<
  PurchaseOrderProductMode,
  'MIXED'
>

class PurchaseOrderSourceProductFilterQueryDto {
  @ApiProperty({ enum: PURCHASE_ORDER_SOURCE_PRODUCT_MODES, description: '产品模式。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  @IsIn(PURCHASE_ORDER_SOURCE_PRODUCT_MODES)
  productMode!: PurchaseOrderSourceProductMode

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, required: false, description: '供应商值。', example: '示例文本' })
  @ValidateIf((query: PurchaseOrderSourceProductFilterQueryDto) => (
    query.productMode === 'CATALOG'
  ))
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  supplierValue?: string
}

export class PurchaseOrderSourceSalesOrdersQueryDto
  extends PurchaseOrderSourceProductFilterQueryDto {
  @ApiProperty({ enum: PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS, description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  @IsIn(PURCHASE_ORDER_SOURCE_SALES_ORDER_VIEWS)
  view!: PurchaseOrderSourceSalesOrderView

  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional()
  @Matches(UUID_V4_PATTERN)
  salesOrderId?: string

  @ApiProperty({ type: 'integer', minimum: 1, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  page?: number

  @ApiProperty({ type: 'integer', minimum: 1, maximum: 100, default: 20, required: false, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number
}

export class PurchaseOrderSourceSalesOrderLinesQueryDto
  extends PurchaseOrderSourceProductFilterQueryDto {}

export class PurchaseOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  purchaseOrderId!: string
}

export class PurchaseOrderSourceSalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  salesOrderId!: string
}

export class PurchaseOrderSourceSalesOrderLineImageParamDto
  extends PurchaseOrderSourceSalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  lineId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  productMediaId!: string
}

export class PurchaseOrderLineProductImageParamDto extends PurchaseOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  lineId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  productMediaId!: string
}

export class PurchaseOrderProductImageParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  productId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  productMediaId!: string
}

export class PurchaseOrderPaymentIdParamDto extends PurchaseOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '付款标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  paymentId!: string
}

export class PurchaseOrderDocumentIdParamDto extends PurchaseOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '单据标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(UUID_V4_PATTERN)
  documentId!: string
}
