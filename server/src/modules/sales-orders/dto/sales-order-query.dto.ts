import { ApiProperty, ApiPropertyOptional, OmitType } from '@nestjs/swagger'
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
} from 'class-validator'

import {
  SalesOrderFulfillmentStatus,
  SalesOrderPaymentStatus,
  SalesOrderStatus,
} from '../../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../../auth/dto/unicode-code-point-length.validator'
import {
  SALES_ORDER_LIST_STATUS_SELECTIONS,
  type SalesOrderListStatusSelection,
} from '../sales-order-list-selection.logic'

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/u

function optionalInteger(value: unknown): unknown {
  return typeof value === 'string' && /^\d+$/u.test(value) ? Number(value) : value
}

function optionalBoolean(value: unknown): unknown {
  if (value === 'true') return true
  if (value === 'false') return false
  return value
}

export class SalesOrderListQueryDto {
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

  /**
   * 列表视图与工具栏状态选择。二者必须同时出现；服务端据此生成单条 OR 谓词，
   * 不再让前端按状态拆成多次全量查询。
   */
  @ApiProperty({ enum: ['all', 'pending'], required: false, description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  @IsOptional()
  @IsIn(['all', 'pending'])
  view?: 'all' | 'pending'

  @ApiProperty({ enum: SALES_ORDER_LIST_STATUS_SELECTIONS, required: false, description: '状态。可选值：ALL=全部；PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；WAITING_PAYMENT=等待付款；AWAITING_PURCHASE_REVIEW=采购审核；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；CANCELLED=已取消；COMPLETED=已完成；TERMINATED=TERMINATED。', example: 'ALL' })
  @IsOptional()
  @IsIn(SALES_ORDER_LIST_STATUS_SELECTIONS)
  statusSelection?: SalesOrderListStatusSelection

  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ enum: ['TWD', 'MYR'], required: false, description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' })
  @IsOptional()
  @IsIn(['TWD', 'MYR'])
  currencyCode?: 'TWD' | 'MYR'

  /**
   * 待采购分桶：`AWAITING_PURCHASE_REVIEW` 只看采购审核中的订单，
   * `EXCLUDE_AWAITING_PURCHASE_REVIEW` 只看真正还有可采购余额的订单。
   * 缺省不做任何覆盖过滤，保持既有调用方的查询语义。
   */
  @ApiProperty({
    description: '采购挂起。可选值：AWAITING_PURCHASE_REVIEW=采购审核；EXCLUDE_AWAITING_PURCHASE_REVIEW=排除采购审核。',
    example: 'AWAITING_PURCHASE_REVIEW',
    enum: ['AWAITING_PURCHASE_REVIEW', 'EXCLUDE_AWAITING_PURCHASE_REVIEW'],
    required: false,
  })
  @IsOptional()
  @IsIn([
    'AWAITING_PURCHASE_REVIEW',
    'EXCLUDE_AWAITING_PURCHASE_REVIEW',
  ])
  purchaseHold?: 'AWAITING_PURCHASE_REVIEW' | 'EXCLUDE_AWAITING_PURCHASE_REVIEW'

  @ApiProperty({ type: 'string', format: 'uuid', required: false, description: '出单人用户标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsOptional()
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  issuerUserId?: string

  @ApiProperty({ enum: SalesOrderStatus, required: false, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' })
  @IsOptional()
  @IsEnum(SalesOrderStatus)
  orderStatus?: SalesOrderStatus

  @ApiProperty({ enum: SalesOrderFulfillmentStatus, required: false, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' })
  @IsOptional()
  @IsEnum(SalesOrderFulfillmentStatus)
  fulfillmentStatus?: SalesOrderFulfillmentStatus

  @ApiProperty({ enum: SalesOrderPaymentStatus, required: false, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' })
  @IsOptional()
  @IsEnum(SalesOrderPaymentStatus)
  paymentStatus?: SalesOrderPaymentStatus

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期从。', example: '2026-12-01' })
  @IsOptional()
  @Matches(DATE_PATTERN)
  orderDateFrom?: string

  @ApiProperty({ type: 'string', format: 'date', required: false, description: '订单日期至。', example: '2026-12-01' })
  @IsOptional()
  @Matches(DATE_PATTERN)
  orderDateTo?: string
}

export class SalesOrderStatusCountsQueryDto extends OmitType(
  SalesOrderListQueryDto,
  ['page', 'pageSize', 'orderStatus', 'fulfillmentStatus', 'purchaseHold', 'statusSelection', 'view'] as const,
) {
  @ApiProperty({ enum: ['all', 'pending'], description: '视图。可选值：all=全部；pending=待处理。', example: 'all' })
  @IsIn(['all', 'pending'])
  view!: 'all' | 'pending'
}

export class SalesOrderProductOptionsQueryDto {
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' })
  @IsIn(['TWD', 'MYR'])
  currencyCode!: 'TWD' | 'MYR'

  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '供应商值。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  @Matches(/\S/u)
  supplierValue!: string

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
  @Transform(({ value }: { value: unknown }) => optionalBoolean(value))
  @IsBoolean()
  unclassified?: boolean

  @ApiProperty({ type: 'integer', minimum: 1, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  page?: number

  @ApiProperty({
    description: '每页返回条数。',
    example: 20,
    type: 'integer',
    minimum: 1,
    maximum: 50,
    default: 20,
    required: false,
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  @Max(50)
  pageSize?: number
}

export class SalesOrderProductImageQueryDto {
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' })
  @IsIn(['TWD', 'MYR'])
  currencyCode!: 'TWD' | 'MYR'

  // 派生变体名必须进入白名单：全局 ValidationPipe 拒绝未声明的查询参数，
  // 而列表缩略图正是通过追加该参数复用同一条录单主图路由。
  @ApiPropertyOptional({ enum: ['thumb', 'poster'], description: '展示变体：thumb 为缩略图，poster 为视频封面。可选值：thumb=thumb；poster=poster。', example: 'thumb' })
  @IsOptional()
  @IsIn(['thumb', 'poster'])
  variant?: string
}

export class SalesOrderProductEditOptionsQueryDto {
  @ApiProperty({ type: 'string', maxLength: 128, required: false, description: '关键词。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 128)
  keyword?: string

  @ApiProperty({ type: 'string', minLength: 1, maxLength: 64, description: '供应商值。', example: '示例文本' })
  @IsString()
  @IsUnicodeCodePointLength(1, 64)
  @Matches(/\S/u)
  supplierValue!: string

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
  @Transform(({ value }: { value: unknown }) => optionalBoolean(value))
  @IsBoolean()
  unclassified?: boolean

  @ApiProperty({ type: 'integer', minimum: 1, default: 1, required: false, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  page?: number

  @ApiProperty({
    description: '每页返回条数。',
    example: 20,
    type: 'integer', minimum: 1, maximum: 50, default: 20, required: false,
  })
  @IsOptional()
  @Transform(({ value }: { value: unknown }) => optionalInteger(value))
  @IsInt()
  @Min(1)
  @Max(50)
  pageSize?: number
}

export class SalesOrderProductImageParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  productId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  productMediaId!: string
}

export class SalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  salesOrderId!: string
}

export class SalesOrderProductEditImageParamDto extends SalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  productId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  productMediaId!: string
}

export class SalesOrderLineProductImageParamDto extends SalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  lineId!: string

  @ApiProperty({ type: 'string', format: 'uuid', description: '产品媒体标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  productMediaId!: string
}

export class SalesOrderPaymentIdParamDto extends SalesOrderIdParamDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '付款标识。', example: '00000000-0000-4000-8000-000000000001' })
  @Matches(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/u)
  paymentId!: string
}

export class SalesOrderCalendarQueryDto {
  @ApiProperty({ type: 'string', example: '2026-11', description: '自然月，格式 YYYY-MM。' })
  @Matches(/^\d{4}-(?:0[1-9]|1[0-2])$/u)
    month!: string

  @ApiPropertyOptional({ type: 'string', format: 'date', example: '2026-11-29', description: '可选；传入时额外返回该日订单明细。' })
  @IsOptional()
  @Matches(/^\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])$/u)
    date?: string
}
