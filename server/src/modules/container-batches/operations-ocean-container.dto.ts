import { ApiProperty, ApiPropertyOptional, PickType } from '@nestjs/swagger'
import { ContainerBatchDto, ContainerBatchListQueryDto, ContainerLoadingItemDto } from './container-batch.dto'

/** 运营只接收整柜概览，不暴露原始文件、维护记录或其他销售员的行。 */
export class OperationsOceanContainerDto extends PickType(ContainerBatchDto, [
  'id', 'containerBatchNo', 'containerBatchName', 'loadingDate', 'warehouseValue',
  'itemCount', 'grossWeightKgTotal', 'volumeCaiTotal',
] as const) {
  @ApiProperty({ description: '存储的仓库标签，包含已停用的历史值。', example: '示例名称' }) warehouseName!: string
  @ApiProperty({ minimum: 0, description: '关联销售单由当前登录用户开出的装柜明细数。', example: 1 }) myItemCount!: number
  @ApiProperty({ minimum: 0, type: Number, description: '柜次内全部装柜明细，不受数据范围限制。', example: 1 }) declare itemCount: number
  @ApiProperty({ type: String, nullable: true, description: '毛重（千克），向上取整到 0.5 千克。SELF 统计当前用户明细合计，ALL 统计整柜合计；计入明细缺值时返回 null。', example: '3680.00' }) declare grossWeightKgTotal: string | null
  @ApiProperty({ type: String, nullable: true, description: '材积（cai）。SELF 统计当前用户明细合计，ALL 统计整柜合计；计入明细缺值时返回 null。', example: '3680.00' }) declare volumeCaiTotal: string | null
}

export class OperationsOceanContainerPageDto {
  @ApiProperty({ enum: ['SELF', 'ALL'], description: '柜次列表与明细读取实际使用的数据范围。可选值：SELF=本人；ALL=全部。', example: 'SELF' })
  dataScope!: 'SELF' | 'ALL'

  @ApiProperty({ type: [OperationsOceanContainerDto], description: '当前页数据列表。' }) items!: OperationsOceanContainerDto[]
  @ApiProperty({ minimum: 0, description: '符合条件的总记录数。', example: 1 }) total!: number
}

export class OperationsOceanContainerItemsQueryDto extends PickType(ContainerBatchListQueryDto, ['page', 'pageSize'] as const) {}

/** 个人装柜明细的读取白名单；来源订单引用与货件标识只用于既有权限下的详情读取和本人包装费用补报，不暴露采运维护或账单域。 */
export class OperationsOceanContainerLineDto extends PickType(ContainerLoadingItemDto, [
  'id', 'containerBatchId', 'version', 'lineNumber', 'oceanShippingMarkText', 'goodsName',
  'shipmentNo', 'shippingMark', 'salesOrderId', 'salesOrderNo', 'purchaseOrderId', 'purchaseOrderNo', 'recipientName', 'codAmountTwd',
  'warehouseReceiptReference', 'recipientPhone', 'recipientAddress', 'packageCount', 'packageUnit',
  'grossWeightKg', 'lengthCm', 'widthCm', 'heightCm', 'volumeCai', 'remark',
] as const) {
  @ApiPropertyOptional({ type: String, format: 'uuid', nullable: true, description: '关联货件唯一标识（UUID），用于本人明细发起包装费用补报；未关联货件或全部明细中的非本人行为空。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId?: string | null
}

export class OperationsOceanContainerLinePageDto {
  @ApiProperty({ type: [OperationsOceanContainerLineDto], description: '当前页数据列表。' }) items!: OperationsOceanContainerLineDto[]
  @ApiProperty({ minimum: 0, description: '符合条件的总记录数。', example: 1 }) total!: number
}

/** 全部柜次页读取整柜明细；mine 只用于前端逐行禁用操作，非本人行的 shipmentId 为空，不替代服务端写接口授权。 */
export class OperationsOceanContainerAllLineDto extends OperationsOceanContainerLineDto {
  @ApiProperty({ description: '关联销售单是否由当前登录用户开出。', example: true })
  mine!: boolean
}

export class OperationsOceanContainerAllLinePageDto {
  @ApiProperty({ type: [OperationsOceanContainerAllLineDto], description: '当前页数据列表。' }) items!: OperationsOceanContainerAllLineDto[]
  @ApiProperty({ minimum: 0 , description: '符合条件的总记录数。', example: 1 }) total!: number
}
