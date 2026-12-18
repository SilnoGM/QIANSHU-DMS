import { ApiProperty } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, ArrayMinSize, IsArray, IsBoolean, IsInt, IsString, IsUUID, Matches, Max, Min, ValidateIf, ValidateNested } from 'class-validator'
import { PurchaseOrderType } from '../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import { PURCHASE_SHIPMENT_VIEWS, PurchaseShipmentContainerBatchDto, type PurchaseShipmentView } from '../purchase-orders/shipments/purchase-shipment.dto'
import type { ReferenceField } from './import-matching'

export class ContainerImportLoadGroupMemberDto {
  @ApiProperty({ format: 'uuid', description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId!: string
  @ApiProperty({ type: String, nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ description: '是否主要。', example: true }) isPrimary!: boolean
}
export class ContainerImportLoadGroupDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '主要货件标识。', example: '00000000-0000-4000-8000-000000000001' }) primaryShipmentId!: string
  @ApiProperty({ type: () => [ContainerImportLoadGroupMemberDto], description: '成员。' }) members!: ContainerImportLoadGroupMemberDto[]
}

export class ContainerImportCandidateDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: String, nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ type: String, nullable: true, description: '跟踪编号。', example: 'EXAMPLE-001' }) trackingNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '仓库值。', example: '示例文本' }) warehouseValue!: string | null
  @ApiProperty({ description: '商品名称。', example: '示例名称' }) goodsName!: string
  @ApiProperty({ type: String, nullable: true, description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '销售订单客户名；库存采购为空。按采购域口径随 purchase-orders:read 返回。', example: '示例客户' }) customerName!: string | null
  @ApiProperty({ enum: PurchaseOrderType, description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' }) purchaseType!: PurchaseOrderType
  @ApiProperty({ enum: PURCHASE_SHIPMENT_VIEWS.filter(value => value !== 'ALL'), description: '视图状态。可选值：PENDING_REVIEW=待处理审核；AWAITING_SHIPMENT=货件；SHIPPED=已发运；WAREHOUSE_RECEIVED=仓库已收；CONTAINER_LOADED=柜次已装柜；SEA_EXPRESS_DISPATCHED=海运快运已发出；DELIVERED=已签收；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) viewStatus!: Exclude<PurchaseShipmentView, 'ALL'>
  @ApiProperty({ type: String, format: 'date-time', nullable: true, description: '仓库已收时间。', example: '2026-12-01T08:00:00.000Z' }) warehouseReceivedAt!: string | null
  @ApiProperty({ type: () => PurchaseShipmentContainerBatchDto, nullable: true, description: '货件当前所在柜次；未装柜为空。' }) containerBatch!: PurchaseShipmentContainerBatchDto | null
  @ApiProperty({ type: () => ContainerImportLoadGroupDto, nullable: true, description: '同票装柜合并组；导入会自动归一到主货件。' }) loadGroup!: ContainerImportLoadGroupDto | null
  @ApiProperty({ enum: ['shippingMarkText', 'trackingNo', 'shipmentNo'], isArray: true, description: '该候选命中的精确标识字段。', example: ["shippingMarkText"] }) matchFields!: ReferenceField[]
  @ApiProperty({ description: '符合条件。', example: true }) eligible!: boolean
  @ApiProperty({ type: String, nullable: true, description: '不符合条件原因。', example: '示例原因' }) ineligibleReason!: string | null
}
export class ContainerImportRowDto {
  @ApiProperty({ description: '行键。', example: '示例文本' }) rowKey!: string
  @ApiProperty({ description: '来源工作表名称。', example: '示例名称' }) sourceSheetName!: string
  @ApiProperty({ description: '来源行编号。', example: 1 }) sourceRowNumber!: number
  @ApiProperty({ type: String, nullable: true, description: '柜次批次名称。', example: '示例名称' }) containerBatchName!: string | null
  @ApiProperty({ type: String, nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiProperty({ type: String, nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) oceanShippingMarkText!: string | null
  @ApiProperty({ description: '商品名称。', example: '示例名称' }) goodsName!: string
  @ApiProperty({ description: '包装数量。', example: 1 }) packageCount!: number
  @ApiProperty({ type: String, nullable: true, description: '包装单位。', example: '示例文本' }) packageUnit!: string | null
  @ApiProperty({ type: String, nullable: true, description: '毛重量千克。', example: '示例文本' }) grossWeightKg!: string | null
  @ApiProperty({ type: String, nullable: true, description: '长度厘米。', example: '示例文本' }) lengthCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '宽度厘米。', example: '示例文本' }) widthCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '高度厘米。', example: '示例文本' }) heightCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '报关体积材积。', example: '示例文本' }) reportedVolumeCai!: string | null
  @ApiProperty({ type: String, nullable: true, description: '体积材积。', example: '示例文本' }) volumeCai!: string | null
  @ApiProperty({ type: Number, nullable: true, description: '计费体积材积。', example: 1 }) chargeableVolumeCai!: number | null
  @ApiProperty({ type: String, nullable: true, description: '收件人姓名。', example: '示例收件人' }) recipientName!: string | null
  @ApiProperty({ type: String, nullable: true, description: '收件人电话。', example: '13800000000' }) recipientPhone!: string | null
  @ApiProperty({ type: String, nullable: true, description: '收件人地址。', example: '示例收件地址' }) recipientAddress!: string | null
  @ApiProperty({ type: String, nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiProperty({ type: String, nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ type: [String], description: '错误。', example: ["示例文本"] }) errors!: string[]
  @ApiProperty({ type: [String], description: '警告。', example: ["示例文本"] }) warnings!: string[]
  @ApiProperty({ type: [ContainerImportCandidateDto], description: '候选。' }) candidates!: ContainerImportCandidateDto[]
  @ApiProperty({ type: String, nullable: true, format: 'uuid', description: '已匹配货件标识。', example: '00000000-0000-4000-8000-000000000001' }) matchedShipmentId!: string | null
  @ApiProperty({ enum: ['MATCHED', 'AMBIGUOUS', 'UNMATCHED', 'INVALID', 'SKIPPED'], description: '匹配状态。可选值：MATCHED=已匹配；AMBIGUOUS=AMBIGUOUS；UNMATCHED=未匹配；INVALID=INVALID；SKIPPED=已跳过。', example: 'MATCHED' }) matchStatus!: 'MATCHED' | 'AMBIGUOUS' | 'UNMATCHED' | 'INVALID' | 'SKIPPED'
  @ApiProperty({ type: String, nullable: true, description: '匹配原因。', example: '示例原因' }) matchReason!: string | null
}
export class ContainerImportPreviewDto {
  @ApiProperty({ format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) containerBatchId!: string
  @ApiProperty({ description: '柜次批次名称。', example: '示例名称' }) containerBatchName!: string
  @ApiProperty({ description: '柜次批次编号。', example: 'EXAMPLE-001' }) containerBatchNo!: string
  @ApiProperty({ description: '仓库值。', example: '示例文本' }) warehouseValue!: string
  @ApiProperty({ description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) expectedVersion!: number
  @ApiProperty({ format: 'uuid', description: '来源文件标识。', example: '00000000-0000-4000-8000-000000000001' }) sourceFileId!: string
  @ApiProperty({ description: '来源文件名。', example: '示例名称' }) sourceFilename!: string
  @ApiProperty({ description: '来源哈希。', example: '示例文本' }) sourceHash!: string
  @ApiProperty({ description: '所有源行按来源标识或海运唛头已存在。', example: true }) alreadyImported!: boolean
  @ApiProperty({ type: [ContainerImportRowDto], description: '行。' }) rows!: ContainerImportRowDto[]
  @ApiProperty({ type: [String], description: '警告。', example: ["示例文本"] }) warnings!: string[]
}
export class ContainerImportSelectionDto {
  @ApiProperty({ maxLength: 64, description: '行键。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) rowKey!: string
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @ValidateIf((_object, value) => value !== null) @IsUUID('4') shipmentId!: string | null
}
export class ContainerImportConfirmDto {
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
  @ApiProperty({ format: 'uuid', description: '来源文件标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') sourceFileId!: string
  @ApiProperty({ pattern: '^[a-f0-9]{64}$', description: '来源哈希。', example: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' }) @IsString() @Matches(/^[a-f0-9]{64}$/u) sourceHash!: string
  @ApiProperty({ description: '显式确认待处理未匹配行将在无货件关联的情况下导入；已存在行会跳过。', example: true }) @IsBoolean() allowUnmatched!: boolean
  @ApiProperty({ type: [ContainerImportSelectionDto], minItems: 1, maxItems: 2000, description: '行。' }) @IsArray() @ArrayMinSize(1) @ArrayMaxSize(2000) @ValidateNested({ each: true }) @Type(() => ContainerImportSelectionDto) rows!: ContainerImportSelectionDto[]
}
export class ContainerImportResultDto {
  @ApiProperty({ format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) containerBatchId!: string
  @ApiProperty({ description: '已导入数量。', example: 1 }) importedCount!: number
  @ApiProperty({ description: '已跳过数量。', example: 1 }) skippedCount!: number
  @ApiProperty({ description: '未匹配数量。', example: 1 }) unmatchedCount!: number
  @ApiProperty({ description: '已重放。', example: true }) replayed!: boolean
}
