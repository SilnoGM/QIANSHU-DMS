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
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') id!: string
}
export class ContainerLoadingItemIdDto extends ContainerBatchIdDto {
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') itemId!: string
}
export class ContainerBatchListQueryDto {
  @ApiPropertyOptional({ maxLength: 128 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) search?: string
  @ApiPropertyOptional({ maxLength: 64 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 64) warehouseValue?: string
  @ApiPropertyOptional({ type: Number, default: 1, minimum: 1, maximum: 1_000_000 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(1_000_000) page = 1
  @ApiPropertyOptional({ type: Number, default: 20, minimum: 1, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize = 20
}
/** 柜次列表额外支持按绑定状态与对账状态筛选；单柜明细列表没有这两个维度，因此不放进基础查询 DTO。 */
export class ContainerBatchPageQueryDto extends ContainerBatchListQueryDto {
  @ApiPropertyOptional({ enum: ContainerBindingFilterDto, default: ContainerBindingFilterDto.ALL, description: 'Binding state derived from loading lines. FULL requires at least one line and no unbound line; PARTIAL requires both; NONE covers every batch without a bound line, including empty batches.' })
  @IsOptional() @IsIn(CONTAINER_BINDING_FILTER_VALUES) bindingState?: ContainerBindingFilterDto

  @ApiPropertyOptional({ enum: ContainerReconciliationFilterDto, default: ContainerReconciliationFilterDto.ALL, description: 'Reconciliation state derived from loading lines. A line counts as reconciled only when it is a member of a completed reconciliation batch. FULL requires at least one line and no unreconciled line; PARTIAL requires both; NONE covers every batch without a reconciled line, including empty batches.' })
  @IsOptional() @IsIn(CONTAINER_RECONCILIATION_FILTER_VALUES) reconciliationState?: ContainerReconciliationFilterDto
}
class ContainerBatchFieldsDto {
  @ApiProperty({ maxLength: 32, example: '0917柜' }) @IsString() @IsUnicodeCodePointLength(1, 32) containerBatchName!: string
  @ApiProperty({ maxLength: 64, description: 'Effective stable value of mainland.warehouse.' }) @IsString() @IsUnicodeCodePointLength(1, 64) warehouseValue!: string
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
}
export class ContainerBatchCreateDto extends ContainerBatchFieldsDto {
  @ApiProperty({ type: String, format: 'uuid', description: 'Required source XLSX uploaded by the current user before creation.' }) @IsUUID('4') sourceFileId!: string
}
export class ContainerBatchUpdateDto extends ContainerBatchFieldsDto {
  @ApiPropertyOptional({ type: String, format: 'uuid', nullable: true }) @IsOptional() @IsUUID('4') sourceFileId?: string | null
  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
}
export class ContainerLoadingItemCreateDto {
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientName?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 128 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientPhone?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 2000 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) recipientAddress?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 31 }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 31) codAmountTwd?: string | null
  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) expectedVersion!: number
  @ApiPropertyOptional({ type: String, format: 'uuid', nullable: true }) @IsOptional() @IsUUID('4') shipmentId?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 128, nullable: true }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) oceanShippingMarkText?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) warehouseReceiptReference?: string | null
  @ApiProperty({ maxLength: 255 }) @IsString() @IsUnicodeCodePointLength(1, 255) goodsName!: string
  @ApiProperty({ minimum: 1, maximum: 1_000_000 }) @IsInt() @Min(1) @Max(1_000_000) packageCount!: number
  @ApiPropertyOptional({ type: String, maxLength: 32, nullable: true }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 32) packageUnit?: string | null
  @ApiPropertyOptional({ type: String, maxLength: 500, nullable: true }) @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 500) remark?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: 'Positive total row weight in kg; decimal(18,2), rounded up to the next 0.5 kg. Never multiplied by packageCount.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) grossWeightKg?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: 'Positive per-package length in cm; decimal(18,2), matching the bill table record precision.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) lengthCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: 'Positive per-package width in cm; decimal(18,2), matching the bill table record precision.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) widthCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 19, description: 'Positive per-package height in cm; decimal(18,2), matching the bill table record precision.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 19) heightCm?: string | null
  @ApiPropertyOptional({ type: String, nullable: true, maxLength: 25, description: 'Non-negative source row volume recorded at two decimals; decimal(24,2). The raw source cell stays in sourceData.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 25) reportedVolumeCai?: string | null
}
export class ContainerLoadingItemUpdateDto extends ContainerLoadingItemCreateDto {
  @ApiProperty({ minimum: 1 }) @IsInt() @Min(1) @Max(2_147_483_647) itemExpectedVersion!: number
}
export class ContainerBatchDto {
  @ApiProperty() itemCount!: number
  @ApiProperty({ description: 'Loading lines already bound to a shipment; unbound lines stay at 0 and are counted in itemCount.' }) boundItemCount!: number
  @ApiProperty({ description: 'Loading lines reconciled by a completed reconciliation batch; the source of the container-level reconciliation state.' }) reconciledItemCount!: number
  @ApiProperty() shipmentCount!: number
  @ApiProperty() packageCountTotal!: number
  @ApiProperty({ type: String, nullable: true }) grossWeightKgTotal!: string | null
  @ApiProperty({ type: String, nullable: true }) volumeCaiTotal!: string | null
  @ApiProperty({ type: Number, nullable: true }) chargeableVolumeCaiTotal!: number | null
  @ApiProperty({ format: 'uuid' }) createdById!: string
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() containerBatchNo!: string
  @ApiProperty() containerBatchName!: string
  @ApiProperty({ type: String, format: 'date' }) loadingDate!: string
  @ApiProperty({ minimum: 1 }) sequenceInDay!: number
  @ApiProperty() warehouseValue!: string
  @ApiProperty({ type: String, format: 'uuid', nullable: true }) sourceFileId!: string | null
  @ApiProperty({ type: String, nullable: true }) remark!: string | null
  @ApiProperty({ minimum: 1 }) version!: number
  @ApiProperty({ type: String, format: 'date-time' }) createdAt!: string
  @ApiProperty({ type: String, format: 'date-time' }) updatedAt!: string
}
export class ContainerBindingCountDto {
  @ApiProperty({ enum: ContainerBindingFilterDto }) value!: ContainerBindingFilterDto
  @ApiProperty({ minimum: 0 }) count!: number
}
export class ContainerReconciliationCountDto {
  @ApiProperty({ enum: ContainerReconciliationFilterDto }) value!: ContainerReconciliationFilterDto
  @ApiProperty({ minimum: 0 }) count!: number
}
export class ContainerBatchPageDto {
  @ApiProperty({ type: [ContainerBatchDto] }) items!: ContainerBatchDto[]
  @ApiProperty() total!: number
  @ApiProperty({ type: [ContainerBindingCountDto], description: 'Counts per binding tab under the current search and warehouse filters; both binding and reconciliation filters are ignored so the numbers stay stable across the mutually exclusive status tabs.' }) bindingCounts!: ContainerBindingCountDto[]
  @ApiProperty({ type: [ContainerReconciliationCountDto], description: 'Counts per reconciliation tab under the current search and warehouse filters; both binding and reconciliation filters are ignored so the numbers stay stable across the mutually exclusive status tabs.' }) reconciliationCounts!: ContainerReconciliationCountDto[]
}
export class ContainerLoadingItemDto {
  @ApiProperty({ type: String, nullable: true }) shipmentNo!: string | null
  @ApiProperty({ type: String, nullable: true }) shippingMark!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true }) purchaseOrderId!: string | null
  @ApiProperty({ type: String, nullable: true }) purchaseOrderNo!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true }) salesOrderId!: string | null
  @ApiProperty({ type: String, nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: String, format: 'uuid', nullable: true, description: '货件当前归属销售单；与采购来源销售单可能不同（货物对换/寄仓调货）' }) ownerSalesOrderId!: string | null
  @ApiProperty({ type: String, nullable: true, description: '货件当前归属销售单编号；无归属时为空' }) ownerSalesOrderNo!: string | null
  @ApiProperty({ type: String, nullable: true }) ownerCustomerName!: string | null
  @ApiProperty({ type: String, nullable: true }) recipientName!: string | null
  @ApiProperty({ type: String, nullable: true }) recipientPhone!: string | null
  @ApiProperty({ type: String, nullable: true }) recipientAddress!: string | null
  @ApiProperty({ type: String, nullable: true }) codAmountTwd!: string | null
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ format: 'uuid' }) containerBatchId!: string
  @ApiProperty({ type: String, format: 'uuid', nullable: true }) shipmentId!: string | null
  @ApiProperty() lineNumber!: number
  @ApiProperty({ type: String, nullable: true }) oceanShippingMarkText!: string | null
  @ApiProperty({ type: String, nullable: true }) warehouseReceiptReference!: string | null
  @ApiProperty() goodsName!: string
  @ApiProperty({ type: Number, minimum: 1 }) packageCount!: number
  @ApiProperty({ type: String, nullable: true }) packageUnit!: string | null
  @ApiProperty({ type: String, nullable: true }) remark!: string | null
  @ApiProperty() version!: number
  @ApiProperty({ type: String, nullable: true }) grossWeightKg!: string | null
  @ApiProperty({ type: String, nullable: true }) lengthCm!: string | null
  @ApiProperty({ type: String, nullable: true }) widthCm!: string | null
  @ApiProperty({ type: String, nullable: true }) heightCm!: string | null
  @ApiProperty({ type: String, nullable: true, description: 'Calculated row volume using the shared 28316 divisor, rounded to two decimals; decimal(24,2); null when dimensions are incomplete.' }) volumeCai!: string | null
  @ApiProperty({ type: Number, nullable: true, minimum: 0.5, maximum: 2_147_483_647, description: 'Exact row volume rounded up to the next 0.5 cai, used as the billable quantity when pricing by volume.' }) chargeableVolumeCai!: number | null
  @ApiProperty({ type: String, nullable: true }) reportedVolumeCai!: string | null
  @ApiProperty({ type: String, nullable: true, description: 'Calculated row volume minus reported source volume; null when either is missing.' }) volumeDifferenceCai!: string | null
  @ApiProperty({ enum: ContainerLoadingItemReconciliationStatusDto, nullable: true, description: 'Reconciliation state of this line; RECONCILED only when a completed reconciliation batch covers it. Null when the response path does not load reconciliation members (create/update).' }) reconciliationStatus!: ContainerLoadingItemReconciliationStatusDto | null
}
export class ContainerLoadingItemPageDto {
  @ApiProperty({ type: [ContainerLoadingItemDto] }) items!: ContainerLoadingItemDto[]
  @ApiProperty() total!: number
}
