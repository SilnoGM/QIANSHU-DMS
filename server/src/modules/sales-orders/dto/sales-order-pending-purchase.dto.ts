import { ApiProperty } from '@nestjs/swagger'

import { SalesOrderLineType } from '../../../generated/prisma/client'
import { SalesOrderListImageDto } from './sales-order-response.dto'

export class SalesOrderPendingPurchaseProductDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '销售订单明细 ID', example: '00000000-0000-4000-8000-000000000001' })
  readonly id!: string

  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' })
  readonly productName!: string

  @ApiProperty({ enum: SalesOrderLineType, description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  readonly lineType!: SalesOrderLineType

  @ApiProperty({ type: 'integer', minimum: 1, description: '剩余数量。', example: 1 })
  readonly remainingQuantity!: number

  @ApiProperty({ type: () => SalesOrderListImageDto, nullable: true, description: '主图片。' })
  readonly mainImage!: SalesOrderListImageDto | null
}

export class SalesOrderPendingPurchaseProductsDto {
  @ApiProperty({ type: () => SalesOrderPendingPurchaseProductDto, isArray: true , description: '当前页数据列表。' })
  readonly items!: SalesOrderPendingPurchaseProductDto[]
}
