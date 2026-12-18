import { Type } from 'class-transformer'
import { IsArray, IsInt, IsOptional, IsString, IsUUID, Max, Min, ValidateNested } from 'class-validator'
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

export class ContainerSwapContextQueryDto {
  @ApiProperty({ format: 'uuid', description: '左货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  leftShipmentId!: string

  @ApiProperty({ format: 'uuid', description: '右货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  rightShipmentId!: string
}

export class ContainerSwapLineInputDto {
  @ApiProperty({ format: 'uuid', description: '装柜明细标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  loadingItemId!: string

  @ApiProperty({ minimum: 1, maximum: 2_147_483_647, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 })
  @IsInt()
  @Min(1)
  @Max(2_147_483_647)
  expectedVersion!: number

  @ApiProperty({
    example: '3680.00',
    type: String,
    nullable: true,
    maxLength: 31,
    description: '由采运人员逐行手工填写的代收金额；null 表示无代收。不随对方货件自动复制。',
  })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(1, 31)
  codAmountTwd?: string | null
}

export class ContainerSwapRequestDto {
  @ApiProperty({ format: 'uuid', description: '左货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  leftShipmentId!: string

  @ApiProperty({ format: 'uuid', description: '右货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  @IsUUID('4')
  rightShipmentId!: string

  @ApiProperty({ type: [ContainerSwapLineInputDto], description: '左明细行。' })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ContainerSwapLineInputDto)
  leftLines!: ContainerSwapLineInputDto[]

  @ApiProperty({ type: [ContainerSwapLineInputDto], description: '右明细行。' })
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => ContainerSwapLineInputDto)
  rightLines!: ContainerSwapLineInputDto[]

  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true, description: '说明。', example: '示例文本' })
  @IsOptional()
  @IsString()
  @IsUnicodeCodePointLength(0, 500)
  note?: string | null
}

export class ContainerSwapItemDto {
  @ApiProperty({ enum: ['CATALOG', 'CUSTOM'], description: '行类型。可选值：CATALOG=目录；CUSTOM=自定义。', example: 'CATALOG' })
  lineType!: 'CATALOG' | 'CUSTOM'

  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '产品唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  productId!: string | null

  @ApiProperty({ description: '产品名称。', example: '示例产品' })
  productName!: string

  @ApiProperty({ description: '数量。', example: 1 })
  quantity!: number
}

export class ContainerSwapLineDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  containerBatchId!: string

  @ApiProperty({ description: '行号。', example: 1 })
  lineNumber!: number

  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 })
  version!: number

  @ApiProperty({ description: '商品名称。', example: '示例名称' })
  goodsName!: string

  @ApiProperty({ type: String, nullable: true, description: '海运发运唛头文本。', example: '示例文本' })
  oceanShippingMarkText!: string | null

  @ApiProperty({ type: String, nullable: true, description: '收件人姓名。', example: '示例收件人' })
  recipientName!: string | null

  @ApiProperty({ type: String, nullable: true, description: '收件人电话。', example: '13800000000' })
  recipientPhone!: string | null

  @ApiProperty({ type: String, nullable: true, description: '收件人地址。', example: '示例收件地址' })
  recipientAddress!: string | null

  @ApiProperty({ type: String, nullable: true, description: '代收货款金额新台币。', example: '3680.00' })
  codAmountTwd!: string | null

  @ApiProperty({ type: String, nullable: true, description: '业务备注。', example: '示例备注' })
  remark!: string | null

  @ApiProperty({ type: String, nullable: true, description: '按对方货件合并/复制后的收件人；null 表示无值。', example: '示例名称' })
  afterRecipientName!: string | null

  @ApiProperty({ type: String, nullable: true, description: '之后收款人电话。', example: '13800000000' })
  afterRecipientPhone!: string | null

  @ApiProperty({ type: String, nullable: true, description: '之后收款人地址。', example: '示例地址' })
  afterRecipientAddress!: string | null

  @ApiProperty({ type: String, nullable: true, description: '之后备注。', example: '示例备注' })
  afterRemark!: string | null
}

export class ContainerSwapShipmentDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  id!: string

  @ApiProperty({ type: String, nullable: true, description: '货件编号。', example: 'SH/20261201-0001' })
  shipmentNo!: string | null

  @ApiProperty({ type: String, nullable: true, description: '发运唛头。', example: '示例文本' })
  shippingMark!: string | null

  @ApiProperty({ format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  purchaseOrderId!: string

  @ApiProperty({ description: '采购单号。', example: 'PO/20261201-0001' })
  purchaseOrderNo!: string

  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  salesOrderId!: string | null

  @ApiProperty({ type: String, nullable: true, description: '销售单号。', example: 'SO/20261201-0001' })
  salesOrderNo!: string | null

  @ApiProperty({ type: String, nullable: true, description: '客户名称。', example: '示例客户' })
  customerName!: string | null

  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' })
  containerBatchId!: string | null

  @ApiProperty({ type: String, nullable: true, description: '柜次批次编号。', example: 'EXAMPLE-001' })
  containerBatchNo!: string | null

  @ApiProperty({ type: String, nullable: true, description: '柜次批次名称。', example: '示例名称' })
  containerBatchName!: string | null

  @ApiProperty({ type: [ContainerSwapItemDto], description: '当前页数据列表。' })
  items!: ContainerSwapItemDto[]

  @ApiProperty({ type: [ContainerSwapLineDto], description: '柜次装柜明细。' })
  containerLoadingItems!: ContainerSwapLineDto[]
}

export class ContainerSwapErrorDto {
  @ApiProperty({ description: '业务编码。', example: 'EXAMPLE' })
  code!: string

  @ApiProperty({ description: '消息内容。', example: '示例消息' })
  message!: string
}

export class ContainerSwapContextDto {
  @ApiProperty({ type: ContainerSwapShipmentDto })
  left!: ContainerSwapShipmentDto

  @ApiProperty({ type: ContainerSwapShipmentDto })
  right!: ContainerSwapShipmentDto

  @ApiProperty({ type: [ContainerSwapErrorDto], description: '错误。' })
  errors!: ContainerSwapErrorDto[]

  @ApiProperty({ description: '是否可调换。', example: true })
  canSwap!: boolean
}

export class ContainerSwapResultDto {
  @ApiProperty({ format: 'uuid', description: '左货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  leftShipmentId!: string

  @ApiProperty({ format: 'uuid', description: '右货件标识。', example: '00000000-0000-4000-8000-000000000001' })
  rightShipmentId!: string

  @ApiProperty({ description: '已变更行数量。', example: 1 })
  changedLineCount!: number

  @ApiProperty({ description: '已重放。', example: true })
  replayed!: boolean
}
