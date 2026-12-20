import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, IsString, IsUUID, Max, Min } from 'class-validator'
import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'

/**
 * 柜次列表的绑定状态筛选取值：由装柜明细行汇总派生。
 * `ALL` 是「全部柜次」，不要与前端展示态 `ALL`（完全绑定）混用。
 */
export enum ContainerBindingFilterDto { ALL = 'ALL', FULL = 'FULL', PARTIAL = 'PARTIAL', NONE = 'NONE' }
const CONTAINER_BINDING_FILTER_VALUES = [ContainerBindingFilterDto.ALL, ContainerBindingFilterDto.FULL, ContainerBindingFilterDto.PARTIAL, ContainerBindingFilterDto.NONE] as const

/**
 * 柜次列表的对账状态筛选取值：由装柜明细行汇总派生，口径为「批次完成才算已对账」。
 * `ALL` 是「全部柜次」，不要与前端展示态 `ALL`（全部对账）混用。
 */
export enum ContainerReconciliationFilterDto { ALL = 'ALL', FULL = 'FULL', PARTIAL = 'PARTIAL', NONE = 'NONE' }
const CONTAINER_RECONCILIATION_FILTER_VALUES = [ContainerReconciliationFilterDto.ALL, ContainerReconciliationFilterDto.FULL, ContainerReconciliationFilterDto.PARTIAL, ContainerReconciliationFilterDto.NONE] as const

/** 装柜明细行的对账状态：二态；`null` 表示响应未加载对账关系（创建/更新返回）。 */
export enum ContainerLoadingItemReconciliationStatusDto { PENDING = 'PENDING', RECONCILED = 'RECONCILED' }

export class ContainerBatchIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}
export class ContainerLoadingItemIdDto extends ContainerBatchIdDto {
  @ApiProperty({ format: 'uuid', description: '明细标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') itemId!: string
}
export class ContainerBatchListQueryDto {
  @ApiPropertyOptional({ maxLength: 128, description: '搜索关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) search?: string
  @ApiPropertyOptional({ maxLength: 64, description: '仓库值。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 64) warehouseValue?: string
  @ApiPropertyOptional({ type: Number, default: 1, minimum: 1, maximum: 1_000_000, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(1_000_000) page = 1
  @ApiPropertyOptional({ type: Number, default: 20, minimum: 1, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize = 20
}
/** 柜次列表额外支持按绑定状态与对账状态筛选；单柜明细列表没有这两个维度，因此不放进基础查询 DTO。 */
export class ContainerBatchPageQueryDto extends ContainerBatchListQueryDto {
  @ApiPropertyOptional({ enum: ContainerBindingFilterDto, default: ContainerBindingFilterDto.ALL, description: '绑定州省。可选值：ALL=全部；FULL=完整；PARTIAL=PARTIAL；NONE=NONE。', example: 'ALL' })
  @IsOptional() @IsIn(CONTAINER_BINDING_FILTER_VALUES) bindingState?: ContainerBindingFilterDto

  @ApiPropertyOptional({ enum: ContainerReconciliationFilterDto, default: ContainerReconciliationFilterDto.ALL, description: '对账州省。可选值：ALL=全部；FULL=完整；PARTIAL=PARTIAL；NONE=NONE。', example: 'ALL' })
  @IsOptional() @IsIn(CONTAINER_RECONCILIATION_FILTER_VALUES) reconciliationState?: ContainerReconciliationFilterDto
}
class ContainerBatchFieldsDto {
  @ApiProperty({ maxLength: 32, example: '0917柜', description: '柜次批次名称。' }) @IsString() @IsUnicodeCodePointLength(1, 32) containerBatchName!: string
  @ApiProperty({ maxLength: 64, description: 'mainland.warehouse 的生效稳定值。', example: '示例文本' }) @IsString() @IsUnicodeCodePointLength(1, 64) warehouseValue!: string
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true, description: '业务备注。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
}
export class ContainerBatchCreateDto extends ContainerBatchFieldsDto {
  @ApiProperty({ type: String, format: 'uuid', description: '创建前由当前用户上传的源 XLSX 文件。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') sourceFileId!: string
}
export class ContainerBatchUpdateDto extends ContainerBatchFieldsDto {
  @ApiPropertyOptional({ type: String, format: 'uuid', nullable: true, description: '来源文件标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsOptional() @IsUUID('4') sourceFileId?: string | null
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
}
export class ContainerLoadingItemCreateDto {
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128, description: '收件人姓名。', example: '示例收件人' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientName?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128, description: '收件人电话。', example: '13800000000' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientPhone?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 2000, description: '收件人地址。', example: '示例收件地址' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) recipientAddress?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 31, description: '代收货款金额新台币。', example: '3680.00' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 31) codAmountTwd?: string | null
  @ApiProperty({ minimum: 1, description: '客户端读取到的版本号，用于乐观锁校验。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
  @ApiPropertyOptional({ type: String, format: 'uuid', nullable: true, description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsOptional() @IsUUID('4') shipmentId?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 128, nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) oceanShippingMarkText?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true, description: '仓库收款参考。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) warehouseReceiptReference?: string | null
  @ApiProperty({ maxLength: 255, description: '商品名称。', example: '示例名称' }) @IsString() @IsUnicodeCodePointLength(1, 255) goodsName!: string
  @ApiProperty({ minimum: 1, maximum: 1_000_000, description: '包装数量。', example: 1 }) @IsInt() @Min(1) @Max(1_000_000) packageCount!: number
  @ApiPropertyOptional({ type: String, maxLength: 32, nullable: true, description: '包装单位。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 32) packageUnit?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true, description: '业务备注。', example: '示例备注' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: '行总重量（千克），正数，decimal(18,2)，向上取整到 0.5 千克；不乘以包装件数。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) grossWeightKg?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: '单件长度（厘米），正数，decimal(18,2)，与账单表记录精度一致。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) lengthCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: '单件宽度（厘米），正数，decimal(18,2)，与账单表记录精度一致。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) widthCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: '单件高度（厘米），正数，decimal(18,2)，与账单表记录精度一致。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) heightCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 25, description: '报关源行体积，非负，保留两位小数（decimal(24,2)）；原始单元格保留在 sourceData 中。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 25) reportedVolumeCai?: string | null
}
export class ContainerLoadingItemUpdateDto extends ContainerLoadingItemCreateDto {
  @ApiProperty({ minimum: 1, description: '明细期望版本。', example: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) itemExpectedVersion!: number
}
export class ContainerBatchDto {
  @ApiProperty({ description: '明细数量。', example: 1 }) itemCount!: number
  @ApiProperty({ description: '已绑定货件的装柜明细数；未绑定行计入 itemCount，本字段保持为 0。', example: 1 }) boundItemCount!: number
  @ApiProperty({ description: '已被已完成对账批次覆盖的装柜明细数，是柜次对账状态的来源。', example: 1 }) reconciledItemCount!: number
  @ApiProperty({ description: '货件数量。', example: 1 }) shipmentCount!: number
  @ApiProperty({ description: '包装数量合计。', example: 1 }) packageCountTotal!: number
  @ApiProperty({ type: String, nullable: true, description: '毛重量千克合计。', example: '3680.00' }) grossWeightKgTotal!: string | null
  @ApiProperty({ type: String, nullable: true, description: '体积材积合计。', example: '3680.00' }) volumeCaiTotal!: string | null
  @ApiProperty({ type: Number, nullable: true, description: '计费体积材积合计。', example: 1 }) chargeableVolumeCaiTotal!: number | null
  @ApiProperty({ format: 'uuid', description: '创建人标识。', example: '00000000-0000-4000-8000-000000000001' }) createdById!: string
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '柜次批次编号。', example: 'EXAMPLE-001' }) containerBatchNo!: string
  @ApiProperty({ description: '柜次批次名称。', example: '示例名称' }) containerBatchName!: string
  @ApiProperty({ type: String, format: 'date', description: '装柜日期。', example: '2026-12-01' }) loadingDate!: string
  @ApiProperty({ minimum: 1, description: '序号入日。', example: 1 }) sequenceInDay!: number
  @ApiProperty({ description: '仓库值。', example: '示例文本' }) warehouseValue!: string
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '来源文件标识。', example: '00000000-0000-4000-8000-000000000001' }) sourceFileId!: string | null
  @ApiProperty({ type: String, nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ minimum: 1, description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: String, format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: String, format: 'date-time', description: '更新时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) updatedAt!: string
}
export class ContainerBindingCountDto {
  @ApiProperty({ enum: ContainerBindingFilterDto, description: '字段值。可选值：ALL=全部；FULL=完整；PARTIAL=PARTIAL；NONE=NONE。', example: 'ALL' }) value!: ContainerBindingFilterDto
  @ApiProperty({ minimum: 0, description: '数量。', example: 1 }) count!: number
}
export class ContainerReconciliationCountDto {
  @ApiProperty({ enum: ContainerReconciliationFilterDto, description: '字段值。可选值：ALL=全部；FULL=完整；PARTIAL=PARTIAL；NONE=NONE。', example: 'ALL' }) value!: ContainerReconciliationFilterDto
  @ApiProperty({ minimum: 0, description: '数量。', example: 1 }) count!: number
}
export class ContainerBatchPageDto {
  @ApiProperty({ type: [ContainerBatchDto], description: '当前页数据列表。' }) items!: ContainerBatchDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ type: [ContainerBindingCountDto], description: '当前搜索与仓库筛选下各绑定页签的数量；忽略绑定与对账筛选项，保证互斥状态页签数量稳定。' }) bindingCounts!: ContainerBindingCountDto[]
  @ApiProperty({ type: [ContainerReconciliationCountDto], description: '当前搜索与仓库筛选下各对账页签的数量；忽略绑定与对账筛选项，保证互斥状态页签数量稳定。' }) reconciliationCounts!: ContainerReconciliationCountDto[]
}
export class ContainerLoadingItemDto {
  @ApiProperty({ type: String, nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '发运唛头。', example: '示例文本' }) shippingMark!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) purchaseOrderId!: string | null
  @ApiProperty({ type: String, nullable: true, description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string | null
  @ApiProperty({ type: String, nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '货件当前归属销售单；与采购来源销售单可能不同（货物对换/寄仓调货）', example: '00000000-0000-4000-8000-000000000001' }) ownerSalesOrderId!: string | null
  @ApiProperty({ type: String, nullable: true, description: '货件当前归属销售单编号；无归属时为空', example: 'EXAMPLE-001' }) ownerSalesOrderNo!: string | null
  @ApiProperty({ type: String, nullable: true, description: '归属人客户名称。', example: '示例名称' }) ownerCustomerName!: string | null
  @ApiProperty({ type: String, nullable: true, description: '收件人姓名。', example: '示例收件人' }) recipientName!: string | null
  @ApiProperty({ type: String, nullable: true, description: '收件人电话。', example: '13800000000' }) recipientPhone!: string | null
  @ApiProperty({ type: String, nullable: true, description: '收件人地址。', example: '示例收件地址' }) recipientAddress!: string | null
  @ApiProperty({ type: String, nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '柜次批次唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) containerBatchId!: string
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '货件唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) shipmentId!: string | null
  @ApiProperty({ description: '行号。', example: 1 }) lineNumber!: number
  @ApiProperty({ type: String, nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) oceanShippingMarkText!: string | null
  @ApiProperty({ type: String, nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiProperty({ description: '商品名称。', example: '示例名称' }) goodsName!: string
  @ApiProperty({ type: Number, minimum: 1, description: '包装数量。', example: 1 }) packageCount!: number
  @ApiProperty({ type: String, nullable: true, description: '包装单位。', example: '示例文本' }) packageUnit!: string | null
  @ApiProperty({ type: String, nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiProperty({ description: '乐观锁版本号；写操作按接口要求回传。', example: 1 }) version!: number
  @ApiProperty({ type: String, nullable: true, description: '毛重量千克。', example: '示例文本' }) grossWeightKg!: string | null
  @ApiProperty({ type: String, nullable: true, description: '长度厘米。', example: '示例文本' }) lengthCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '宽度厘米。', example: '示例文本' }) widthCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '高度厘米。', example: '示例文本' }) heightCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: '按共享除数 28316 计算的行动体积，保留两位小数（decimal(24,2)）；尺寸不完整时为 null。', example: '示例文本' }) volumeCai!: string | null
  @ApiProperty({ type: Number, nullable: true, minimum: 0.5, maximum: 2_147_483_647, description: '行精确体积向上取整到 0.5 材积，按体积计价时作为计费数量。', example: 1 }) chargeableVolumeCai!: number | null
  @ApiProperty({ type: String, nullable: true, description: '报关体积材积。', example: '示例文本' }) reportedVolumeCai!: string | null
  @ApiProperty({ type: String, nullable: true, description: '计算所得行体积减报关源体积；任一缺失时为 null。', example: '示例文本' }) volumeDifferenceCai!: string | null
  @ApiProperty({ enum: ContainerLoadingItemReconciliationStatusDto, nullable: true, description: '本行对账状态；仅当被已完成对账批次覆盖时为 RECONCILED。创建/更新响应未加载对账成员时为 null。可选值：PENDING=待处理；RECONCILED=已对账。', example: 'PENDING' }) reconciliationStatus!: ContainerLoadingItemReconciliationStatusDto | null
}
export class ContainerLoadingItemPageDto {
  @ApiProperty({ type: [ContainerLoadingItemDto], description: '当前页数据列表。' }) items!: ContainerLoadingItemDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
}
