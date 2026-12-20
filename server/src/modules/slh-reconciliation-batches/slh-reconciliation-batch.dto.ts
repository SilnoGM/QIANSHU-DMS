import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { ArrayMaxSize, ArrayNotEmpty, IsArray, IsBoolean, IsIn, IsInt, IsOptional, IsString, IsUUID, Matches, Max, Min, ValidateNested } from 'class-validator'
import {
  PurchaseOrderFulfillmentStatus, PurchaseOrderPaymentStatus, PurchaseOrderStatus,
  SalesOrderFulfillmentStatus, SalesOrderPaymentStatus, SalesOrderStatus,
  ShipmentStorageClaimRequestStatus, ShipmentStorageLocationScope, ShipmentStorageStatus,
} from '../../generated/prisma/enums'
import { IsUnicodeCodePointLength } from '../auth/dto/unicode-code-point-length.validator'
import { PurchaseOrderSupplierDto } from '../purchase-orders/dto/purchase-order-response.dto'
import { SlhBillFindingDto, SlhBillLineDto, SlhBillListItemDto, SlhBillReconciliationStatusDto } from '../slh-bills/slh-bill.dto'

/** 批次状态（派生，不落列）：completed_at 为空即进行中。 */
export enum SlhReconciliationBatchStatusDto { IN_PROGRESS = 'IN_PROGRESS', COMPLETED = 'COMPLETED' }
/** 列表筛选取值；`all` 表示不加状态条件（顺序与工具栏一致，`all` 收尾）。 */
export enum SlhReconciliationBatchFilterDto { IN_PROGRESS = 'IN_PROGRESS', COMPLETED = 'COMPLETED', ALL = 'all' }
/** 匹配来源：与持久化枚举 slh_bill_line_match_source 一致。 */
export enum SlhBillLineMatchSourceDto { NAME = 'NAME', MARK = 'MARK' }
/** 问题单归因：请求只允许挂起四类，EXPLAINED 由可解释放行自动写入。 */
export enum SlhReconciliationIssueKindDto {
  LOADING_ITEM = 'LOADING_ITEM',
  SALES_AMOUNT = 'SALES_AMOUNT',
  MATCHING = 'MATCHING',
  EXPLAINED = 'EXPLAINED',
  OTHER = 'OTHER',
}
/** 问题单状态：OPEN 即挂起，完成批次时允许跳过该成员行。 */
export enum SlhReconciliationIssueStatusDto { OPEN = 'OPEN', RESOLVED = 'RESOLVED', CANCELLED = 'CANCELLED' }
/** 结算来源：手动确认结算或自动对账写入；只用于来源展示。 */
export enum SlhReconciliationSettlementOriginDto { MANUAL = 'MANUAL', AUTO = 'AUTO' }
const ISSUE_HELD_KIND_VALUES = [
  SlhReconciliationIssueKindDto.LOADING_ITEM,
  SlhReconciliationIssueKindDto.SALES_AMOUNT,
  SlhReconciliationIssueKindDto.MATCHING,
  SlhReconciliationIssueKindDto.OTHER,
] as const
/** 未匹配合格的原因码；与 slh-bill-line-matching 的原因码一一对应。 */
export enum SlhBillLineUnmatchedReasonDto {
  MISSING_CONTAINER_REFERENCE = 'MISSING_CONTAINER_REFERENCE',
  INVALID_CONTAINER_NAME = 'INVALID_CONTAINER_NAME',
  CONTAINER_NOT_FOUND = 'CONTAINER_NOT_FOUND',
  CONTAINER_AMBIGUOUS = 'CONTAINER_AMBIGUOUS',
  MISSING_SHIPPING_MARK = 'MISSING_SHIPPING_MARK',
  MARK_NOT_FOUND_IN_CONTAINER = 'MARK_NOT_FOUND_IN_CONTAINER',
  LOADING_ITEM_AMBIGUOUS = 'LOADING_ITEM_AMBIGUOUS',
  SHIPMENT_NOT_MATCHED = 'SHIPMENT_NOT_MATCHED',
  SHIPMENT_IN_STORAGE = 'SHIPMENT_IN_STORAGE',
  PURCHASE_SOURCE_MISSING = 'PURCHASE_SOURCE_MISSING',
  SALES_SOURCE_MISSING = 'SALES_SOURCE_MISSING',
}
const BATCH_FILTER_VALUES = [SlhReconciliationBatchFilterDto.IN_PROGRESS, SlhReconciliationBatchFilterDto.COMPLETED, SlhReconciliationBatchFilterDto.ALL] as const

export class SlhReconciliationBatchIdDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') id!: string
}

export class SlhReconciliationBatchListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SlhReconciliationBatchFilterDto, default: SlhReconciliationBatchFilterDto.IN_PROGRESS, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' }) @IsOptional() @IsIn(BATCH_FILTER_VALUES) status?: SlhReconciliationBatchFilterDto
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 弹窗候选账单的筛选取值；`all` 收尾，与工具栏顺序一致。 */
export enum SlhReconciliationBillGroupDto { SELECTABLE = 'SELECTABLE', BLOCKED = 'BLOCKED' }
/** 账单暂时不能发起对账的原因：决定「不可选」分组卡片上的说明。 */
export enum SlhReconciliationBillBlockReasonDto {
  IN_PROGRESS_BATCH = 'IN_PROGRESS_BATCH',
  NO_UNRECONCILED_LINES = 'NO_UNRECONCILED_LINES',
  NO_RECONCILABLE_LINES = 'NO_RECONCILABLE_LINES',
}

/** 弹窗第一步的候选账单列表：只列未完成对账且没有进行中批次的生效账单。 */
export class SlhReconciliationBatchCandidateQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 可选/不可选两组的分组查询：`group` 决定返回哪一组的当页数据，计数始终同时给出。 */
export class SlhReconciliationBillOptionQueryDto {
  @ApiProperty({ enum: SlhReconciliationBillGroupDto, description: '分组。可选值：SELECTABLE=可选；BLOCKED=阻塞。', example: 'SELECTABLE' }) @IsIn([SlhReconciliationBillGroupDto.SELECTABLE, SlhReconciliationBillGroupDto.BLOCKED]) group!: SlhReconciliationBillGroupDto
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 静默算可核对行数：按账单主键批量算当前页（上限 100），不改任何数据。 */
export class SlhReconciliationReconcilableCountsRequestDto {
  @ApiProperty({ type: [String], format: 'uuid', maxItems: 100, description: '需要统计当前可对账明细的账单；每次请求最多 100 个。', example: ["00000000-0000-4000-8000-000000000001"] })
  @IsArray() @ArrayNotEmpty() @ArrayMaxSize(100) @IsUUID('4', { each: true }) billIds!: string[]
}

export class SlhBillLineUnmatchedReasonCountDto {
  @ApiProperty({ enum: SlhBillLineUnmatchedReasonDto, description: '业务编码。可选值：MISSING_CONTAINER_REFERENCE=缺失柜次参考；INVALID_CONTAINER_NAME=柜次名称；CONTAINER_NOT_FOUND=柜次；CONTAINER_AMBIGUOUS=柜次；MISSING_SHIPPING_MARK=缺失发运唛头；MARK_NOT_FOUND_IN_CONTAINER=唛头入柜次；LOADING_ITEM_AMBIGUOUS=装柜明细；SHIPMENT_NOT_MATCHED=货件已匹配；SHIPMENT_IN_STORAGE=货件入寄仓；PURCHASE_SOURCE_MISSING=采购来源缺失；SALES_SOURCE_MISSING=销售来源缺失。', example: 'MISSING_CONTAINER_REFERENCE' }) code!: SlhBillLineUnmatchedReasonDto
  @ApiProperty({ description: '数量。', example: 1 }) count!: number
}

export class SlhReconciliationReconcilableCountsItemDto {
  @ApiProperty({ format: 'uuid', description: '账单标识。', example: '00000000-0000-4000-8000-000000000001' }) billId!: string
  @ApiProperty({ description: '当前匹配到合格柜次行的明细。', example: 1 }) reconcilableLineCount!: number
  @ApiProperty({
    example: 1,
    description: '未被进行中批次冻结的可匹配明细数，即账单列表列展示值；'
      + 'reconcilableLineCount 减该值即为进行中批次冻结的数量。',
  })
  unfrozenLineCount!: number
  @ApiProperty({ type: [String], format: 'uuid', description: '可对账明细 ID 列表；创建接口在冻结成员前进行比对。', example: ["00000000-0000-4000-8000-000000000001"] }) reconcilableLineIds!: string[]
  @ApiPropertyOptional({
    example: '00000000-0000-4000-8000-000000000001',
    type: 'string', format: 'uuid', nullable: true,
    description: '当前账单进行中的批次 ID；最多存在一个，供账单列表展示“继续对账”。',
  })
  inProgressBatchId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '进行中批次的编号，展示在账单状态旁。', example: 'EXAMPLE-001' }) inProgressBatchNo!: string | null
  @ApiProperty({ type: [SlhBillLineUnmatchedReasonCountDto], description: '剩余未对账明细当前无法对账的原因。' }) reasons!: SlhBillLineUnmatchedReasonCountDto[]
}

export class SlhReconciliationReconcilableCountsDto {
  @ApiProperty({ type: [SlhReconciliationReconcilableCountsItemDto], description: '当前页数据列表。' }) items!: SlhReconciliationReconcilableCountsItemDto[]
}

/** 弹窗卡片：账单基础信息 + 可核对行数（可选）或不能对账的原因（不可选）。 */
export class SlhReconciliationBillOptionDto extends SlhBillListItemDto {
  @ApiProperty({ description: '账单当前至少有一条可对账明细且没有进行中批次时为 true。', example: true }) selectable!: boolean
  @ApiProperty({ description: '可对账明细数量；账单不可选时为 0。', example: 1 }) reconcilableLineCount!: number
  @ApiProperty({ type: [String], format: 'uuid', description: '可对账明细 ID 列表；创建时回传用于比对冻结范围，避免范围被静默改变。', example: ["00000000-0000-4000-8000-000000000001"] }) reconcilableLineIds!: string[]
  @ApiPropertyOptional({ enum: SlhReconciliationBillBlockReasonDto, nullable: true, description: '可选时为 null。可选值：IN_PROGRESS_BATCH=入进度批次；NO_UNRECONCILED_LINES=编号未对账明细行；NO_RECONCILABLE_LINES=编号可对账明细行。', example: 'IN_PROGRESS_BATCH' }) blockReason?: SlhReconciliationBillBlockReasonDto | null
  @ApiProperty({ type: [SlhBillLineUnmatchedReasonCountDto], description: '阻塞原因为 NO_RECONCILABLE_LINES 时的原因摘要。' }) reasons!: SlhBillLineUnmatchedReasonCountDto[]
}

export class SlhReconciliationBillOptionCountsDto {
  @ApiProperty({ description: '当前存在可对账明细且没有进行中批次的账单。', example: 1 }) selectable!: number
  @ApiProperty({ description: '当前不可选择的账单列表。', example: 1 }) blocked!: number
}

export class SlhReconciliationBillOptionPageDto {
  @ApiProperty({ type: [SlhReconciliationBillOptionDto], description: '当前页数据列表。' }) items!: SlhReconciliationBillOptionDto[]
  @ApiProperty({ type: SlhReconciliationBillOptionCountsDto, description: '当前关键词下两组数量；包含当前分页分组。' }) counts!: SlhReconciliationBillOptionCountsDto
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
}

export class SlhReconciliationBatchCreateDto {
  @ApiProperty({ format: 'uuid', description: '待对账账单；创建事务内会重新匹配当前可对账明细。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') billId!: string
  @ApiPropertyOptional({
    example: ["00000000-0000-4000-8000-000000000001"],
    type: [String], format: 'uuid', maxItems: 1000,
    description: '用户看到并确认的可对账行 ID；仅与服务端匹配结果比较，存在差异时拒绝创建而非静默改变范围。',
  })
  @IsOptional() @IsArray() @ArrayMaxSize(1000) @IsUUID('4', { each: true }) reconcilableLineIds?: string[]
}

export class SlhReconciliationBatchBillDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ description: '账单名称。', example: '示例名称' }) billName!: string
  @ApiProperty({ type: 'string', description: '周期开始。', example: '示例文本' }) periodStart!: string
  @ApiProperty({ type: 'string', description: '周期结束。', example: '示例文本' }) periodEnd!: string
  @ApiProperty({ enum: SlhBillReconciliationStatusDto, description: '账单实时三态，仍由明细派生。可选值：PENDING=待处理；PARTIAL=PARTIAL；COMPLETED=已完成。', example: 'PENDING' }) reconciliationStatus!: SlhBillReconciliationStatusDto
  @ApiProperty({ description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ description: 'Reconciled line count of the bill; lineCount minus this is 本账单还剩多少行未核对.', example: 1 }) reconciledLineCount!: number
}

export class SlhReconciliationBatchListItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ description: '批次编号。', example: 'BATCH/20261201-01' }) batchNo!: string
  @ApiProperty({ enum: SlhReconciliationBatchStatusDto, description: '当前状态。可选值：IN_PROGRESS=入进度；COMPLETED=已完成。', example: 'IN_PROGRESS' }) status!: SlhReconciliationBatchStatusDto
  @ApiProperty({ type: SlhReconciliationBatchBillDto }) bill!: SlhReconciliationBatchBillDto
  @ApiProperty({ description: '本批次的成员行数量。', example: 1 }) memberCount!: number
  @ApiProperty({ description: '本批次中已对账的成员行数量。', example: 1 }) reconciledMemberCount!: number
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已完成时间。', example: '2026-12-01T08:00:00.000Z' }) completedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已完成人显示名称。', example: '示例名称' }) completedByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已完成人头像地址。', example: '/api/example/content' }) completedByAvatarUrl!: string | null
}

export class SlhReconciliationBatchStatusCountDto {
  @ApiProperty({ enum: SlhReconciliationBatchFilterDto, description: '当前状态。可选值：IN_PROGRESS=入进度；COMPLETED=已完成；all=全部。', example: 'IN_PROGRESS' }) status!: SlhReconciliationBatchFilterDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class SlhReconciliationBatchPageDto {
  @ApiProperty({ type: [SlhReconciliationBatchListItemDto], description: '当前页数据列表。' }) items!: SlhReconciliationBatchListItemDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({
    type: [SlhReconciliationBatchStatusCountDto],
    description: '同一关键词下的进行中、已完成与全部数量；与当前分页、状态筛选相互独立',
  }) statusCounts!: SlhReconciliationBatchStatusCountDto[]
}

/**
 * 匹配到的柜次装柜行：与账单行逐字段核对时用得到的列，外加串联来源链路的货件号。
 * 采购/销售订单本身不在这块里，见下面的来源摘要。
 */
export class SlhReconciliationMatchedItemDto {
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '海运发运唛头文本。', example: '示例文本' }) oceanShippingMarkText!: string | null
  @ApiProperty({ description: '商品名称。', example: '示例名称' }) goodsName!: string
  @ApiProperty({ description: '包装数量。', example: 1 }) packageCount!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '包装单位。', example: '示例文本' }) packageUnit!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '毛重量千克。', example: '示例文本' }) grossWeightKg!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '长度厘米。', example: '示例文本' }) lengthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '宽度厘米。', example: '示例文本' }) widthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '高度厘米。', example: '示例文本' }) heightCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '体积材积。', example: '示例文本' }) volumeCai!: string | null
  @ApiPropertyOptional({ type: Number, nullable: true, description: '计费体积材积。', example: 1 }) chargeableVolumeCai!: number | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '报关体积材积。', example: '示例文本' }) reportedVolumeCai!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'null 表示该柜次行不涉及代收货款，与账单行契约一致。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '收件人姓名。', example: '示例收件人' }) recipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '收件人电话。', example: '13800000000' }) recipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '收件人地址。', example: '示例收件地址' }) recipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) remark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '与该柜次行匹配的采购货件；无货件时为 null（冻结成员不会为 null）。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: Number, description: '装柜行版本号：页内修正代收/收货人时用于并发覆盖保护。', example: 1 }) version!: number
}

/**
 * 采购来源摘要：装柜行 → 货件 → 采购订单，与匹配合格判定同一条关系链。
 *
 * 本模块对外只要求 `slh-bills:reconcile`，这里是经确认后有意放开的采购域字段，
 * 只保留对账页当前展示的列；金额与供应商标签都与采购域同口径
 * （两位小数人民币、同一份字典解析），余下列（下单日期、类型、产品模式、备注等）不放进来。
 */
export class SlhReconciliationMatchedPurchaseOrderDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ enum: PurchaseOrderStatus, description: '订单状态。可选值：PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) orderStatus!: PurchaseOrderStatus
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) depositDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额', example: '3680.00' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额；未作废付款记录之和', example: '3680.00' }) paidAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额；采购金额 − 实际已付款', example: '3680.00' }) outstandingAmount!: string
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus, description: '履约状态。可选值：ORDERED=ORDERED；PREPARING=PREPARING；PARTIALLY_SHIPPED=已发运；SHIPPED=已发运；SIGNED=已签收。', example: 'ORDERED' }) fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ enum: PurchaseOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' }) paymentStatus!: PurchaseOrderPaymentStatus
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ type: () => PurchaseOrderSupplierDto }) supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ type: 'string', description: '采购人：采购订单创建人的显示名', example: '示例名称' }) creatorDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) creatorAvatarUrl!: string | null
}

/**
 * 销售来源摘要：采购订单上的销售来源，字段口径与销售域一致（四位小数订单币种金额）。
 * 实际已收款/实际待收款直接用销售域的聚合口径（未作废收款累加、待收＝约定总额 − 已收）。
 */
export class SlhReconciliationMatchedSalesOrderDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ type: Number, description: '销售订单版本号：页内修正金额时用于并发覆盖保护。', example: 1 }) version!: number
  @ApiProperty({ enum: SalesOrderStatus, description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' }) orderStatus!: SalesOrderStatus
  @ApiProperty({ type: 'string', description: '币种编码。', example: 'EXAMPLE' }) currencyCode!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) customerName!: string
  @ApiProperty({ type: 'string', description: '客户电话。', example: '13800000000' }) customerPhone!: string
  @ApiProperty({ type: 'string', description: '客户完整地址。', example: '示例地址' }) customerFullAddress!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额', example: '3680.00' }) agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额', example: '3680.00' }) depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额', example: '3680.00' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额', example: '3680.00' }) receivedAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额', example: '3680.00' }) outstandingAmount!: string
  /**
   * 在途表外收款（待发群/待确认/待入账）的合计与笔数：订单币种，不计入实际已收款。
   * 只供对账页提示「实际待收为什么偏高」，不改变该域既有的收/待收口径。
   */
  @ApiProperty({ type: 'string', description: '订单币种金额（两位小数）；三条在途表外收款申请之和', example: '3680.00' }) inFlightReceiptAmount!: string
  @ApiProperty({ type: 'number', description: '在途表外收款申请笔数（待发群/待确认/待入账）', example: 1 }) inFlightReceiptCount!: number
  @ApiProperty({ enum: SalesOrderFulfillmentStatus, description: '履约状态。可选值：PENDING=待处理；PREPARING=PREPARING；LAND_TRANSIT=到港在途；WAREHOUSE_ARRIVED=仓库已到达；SEA_TRANSIT=海运在途；SIGNED=已签收。', example: 'PENDING' }) fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus, description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' }) paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: 'string', description: '出单人显示名称。', example: '示例名称' }) issuerDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '出单人头像地址。', example: '/api/example/content' }) issuerAvatarUrl!: string | null
  /** 订单有效产品行：对账页修正销售金额时按行呈现，不改数量与产品，只允许调单价。 */
  @ApiProperty({ type: () => [SlhReconciliationSalesLineDto], description: '明细行。' }) lines!: SlhReconciliationSalesLineDto[]
}

/** 销售订单产品行摘要：行级修正的依据，金额口径与销售域一致（两位小数）。 */
export class SlhReconciliationSalesLineDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: Number, description: '行号。', example: 1 }) lineNumber!: number
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) productName!: string
  @ApiProperty({ type: Number, description: '数量。', example: 1 }) quantity!: number
  @ApiProperty({ type: 'string', description: '单位价格金额。', example: '3680.00' }) unitPriceAmount!: string
  @ApiProperty({ type: 'string', description: '行合计金额。', example: '3680.00' }) lineTotalAmount!: string
}

/** 调货记录里的人员引用：页面只展示姓名与头像，不暴露账号内部字段。 */
export class SlhReconciliationTransferPersonDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) displayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) avatarUrl!: string | null
}

/** 认领产品行：仅用于「1 行 / 1 件」的工具提示，不暴露源/目标行主键。 */
export class SlhReconciliationTransferLineDto {
  @ApiProperty({ type: Number, description: '行号。', example: 1 }) lineNumber!: number
  @ApiProperty({ type: 'string', description: '产品名称。', example: '示例产品' }) productName!: string
  @ApiProperty({ type: Number, description: '数量。', example: 1 }) quantity!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '产品匹配模式。', example: '示例文本' }) productMatchMode!: string | null
}

/** 单条装柜变更：变更 Tooltip 展示完整前后值（方案 B）。 */
export class SlhReconciliationTransferChangeDto {
  @ApiProperty({ type: Number, description: '行号。', example: 1 }) lineNumber!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '发运唛头。', example: '示例文本' }) shippingMark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '柜次批次名称。', example: '示例名称' }) containerBatchName!: string | null
  @ApiProperty({ type: 'boolean', description: '收款人已变更。', example: true }) recipientChanged!: boolean
  @ApiProperty({ type: 'boolean', description: '代收货款已变更。', example: true }) codChanged!: boolean
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之前收款人名称。', example: '示例名称' }) beforeRecipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之后收款人名称。', example: '示例名称' }) afterRecipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之前收款人电话。', example: '13800000000' }) beforeRecipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之后收款人电话。', example: '13800000000' }) afterRecipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之前收款人地址。', example: '示例地址' }) beforeRecipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之后收款人地址。', example: '示例地址' }) afterRecipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之前代收货款金额新台币。', example: '3680.00' }) beforeCodAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '之后代收货款金额新台币。', example: '3680.00' }) afterCodAmountTwd!: string | null
}

/** 调货申请摘要：只保留翻转卡与完整记录入口需要的行数、变更计数和审批信息。 */
export class SlhReconciliationTransferClaimRequestDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: ShipmentStorageClaimRequestStatus, description: '当前状态。可选值：PENDING=待处理；APPROVED=已通过；REJECTED=已驳回；WITHDRAWN=已撤回。', example: 'PENDING' }) status!: ShipmentStorageClaimRequestStatus
  @ApiProperty({ type: 'string', description: '目标销售订单编号。', example: 'EXAMPLE-001' }) targetSalesOrderNo!: string
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true, description: '申请人。' }) applicant!: SlhReconciliationTransferPersonDto | null
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true, description: '已审核人。' }) reviewedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '审核时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) reviewedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '驳回原因。', example: '示例原因' }) rejectReason!: string | null
  @ApiProperty({ type: Number, description: '行数量。', example: 1 }) lineCount!: number
  @ApiProperty({ type: Number, description: '合计数量。', example: 1 }) totalQuantity!: number
  @ApiProperty({ type: () => [SlhReconciliationTransferLineDto], description: '明细行。' }) lines!: SlhReconciliationTransferLineDto[]
  @ApiProperty({ type: () => [SlhReconciliationTransferChangeDto], description: '变更。' }) changes!: SlhReconciliationTransferChangeDto[]
  @ApiProperty({ type: Number, description: '收款人变更数量。', example: 1 }) recipientChangeCount!: number
  @ApiProperty({ type: Number, description: '代收货款变更数量。', example: 1 }) codChangeCount!: number
  @ApiProperty({ type: Number, description: '手动匹配数量。', example: 1 }) manualMatchCount!: number
  @ApiProperty({ type: 'string', description: '费用合计人民币。', example: '3680.00' }) costTotalCny!: string
}

/** 调货成本摘要：卡面只显示总额与原/现承担人，认领/释放拆分由完整记录展示。 */
export class SlhReconciliationTransferCostDto {
  @ApiProperty({ type: 'string', description: '合计费用人民币。', example: '3680.00' }) totalCostCny!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '认领金额人民币。', example: '3680.00' }) claimAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '放行金额人民币。', example: '3680.00' }) releaseAmountCny!: string | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferPersonDto, nullable: true, description: '原始Bearer。' }) originalBearer!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferPersonDto, nullable: true, description: '当前Bearer。' }) currentBearer!: SlhReconciliationTransferPersonDto | null
}

/**
 * 调货记录摘要：当前销售单对应的寄仓记录 + 最新已通过申请。
 * 只在甲 ≠ 乙的成员行下发；没有寄仓记录时为 null。
 */
export class SlhReconciliationTransferRecordDto {
  @ApiProperty({ format: 'uuid', description: '寄仓记录标识。', example: '00000000-0000-4000-8000-000000000001' }) storageRecordId!: string
  @ApiProperty({ enum: ShipmentStorageStatus, description: '当前状态。可选值：IN_STORAGE=入寄仓；RESERVED=RESERVED；CLAIMED=已认领；VOIDED=已作废。', example: 'IN_STORAGE' }) status!: ShipmentStorageStatus
  @ApiProperty({ enum: ShipmentStorageLocationScope, description: '位置范围。可选值：MAINLAND=MAINLAND；OVERSEAS=海外。', example: 'MAINLAND' }) locationScope!: ShipmentStorageLocationScope
  @ApiProperty({ type: 'string', description: '仓库标签。', example: '示例仓库' }) warehouseLabel!: string
  @ApiProperty({ type: 'string', description: '仓库值。', example: '示例文本' }) warehouseValue!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '发运唛头。', example: '示例文本' }) shippingMark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '柜次批次名称。', example: '示例名称' }) containerBatchName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已放行时间。', example: '2026-12-01T08:00:00.000Z' }) releasedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '放行原因。', example: '示例原因' }) releaseReason!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true, description: '已放行人。' }) releasedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '放行说明。', example: '示例文本' }) releaseNote!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferClaimRequestDto, nullable: true, description: '认领申请。' }) claimRequest!: SlhReconciliationTransferClaimRequestDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已认领时间。', example: '2026-12-01T08:00:00.000Z' }) claimedAt!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true, description: '已认领人。' }) claimedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferCostDto, nullable: true, description: '费用。' }) cost!: SlhReconciliationTransferCostDto | null
}

/** 成员行：账单明细行的全部字段 + 本批次的匹配依据、柜次侧可比字段、来源摘要与核对留痕。 */
export class SlhReconciliationBatchMemberDto extends SlhBillLineDto {
  @ApiProperty({ format: 'uuid', description: '成员行在本批次内的 ID。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '账单明细行 ID；对账接口接收这些 ID。', example: '00000000-0000-4000-8000-000000000001' }) lineId!: string
  @ApiProperty({ enum: SlhBillLineMatchSourceDto, description: '匹配来源。可选值：NAME=名称；MARK=唛头。', example: 'NAME' }) matchSource!: SlhBillLineMatchSourceDto
  @ApiProperty({ format: 'uuid', description: '已匹配装柜明细标识。', example: '00000000-0000-4000-8000-000000000001' }) matchedLoadingItemId!: string
  @ApiProperty({ type: 'string', description: '已匹配柜次批次名称。', example: '示例名称' }) matchedContainerBatchName!: string
  @ApiProperty({ type: Number, description: '已匹配装柜明细行编号。', example: 1 }) matchedLoadingItemLineNumber!: number
  @ApiProperty({ type: SlhReconciliationMatchedItemDto, description: '创建时匹配的柜次行，是各项字段比对的另一端。' }) matchedLoadingItem!: SlhReconciliationMatchedItemDto
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedPurchaseOrderDto, nullable: true, description: '从匹配柜次行可追溯到的采购来源；仅数据损坏时为 null。' }) purchaseOrder!: SlhReconciliationMatchedPurchaseOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedSalesOrderDto, nullable: true, description: '采购订单的销售来源；仅数据损坏时为 null。' }) salesOrder!: SlhReconciliationMatchedSalesOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedSalesOrderDto, nullable: true, description: '寄仓认领后的当前归属销售订单；归属不是销售单时为 null。' }) currentSalesOrder!: SlhReconciliationMatchedSalesOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferRecordDto, nullable: true, description: '当前寄仓到认领的转移摘要；非转移行或无寄仓记录时为 null。' }) transferRecord!: SlhReconciliationTransferRecordDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'null 表示本批次尚未对该行完成对账。', example: '2026-12-01T08:00:00.000Z' }) reconciledAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已对账人显示名称。', example: '示例名称' }) reconciledByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已对账人头像地址。', example: '/api/example/content' }) reconciledByAvatarUrl!: string | null
  /** 已核对行的有效结算来源：MANUAL 手动确认，AUTO 自动对账；未核对为 null。 */
  @ApiPropertyOptional({ enum: SlhReconciliationSettlementOriginDto, nullable: true, description: '结算来源。可选值：MANUAL=手动；AUTO=自动。', example: 'MANUAL' })
  settlementOrigin?: SlhReconciliationSettlementOriginDto | null
  /** 已通过「入账已核对项」完成资金入账与 COD 回填的时刻；未入账为 null。 */
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金已入账时间。', example: '2026-12-01T08:00:00.000Z' }) fundPostedAt?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '资金已入账人显示名称。', example: '示例名称' }) fundPostedByDisplayName?: string | null
  /** 当前 OPEN 问题单摘要；存在即为「已挂起」，完成批次时允许跳过这一行。 */
  @ApiPropertyOptional({ type: () => SlhReconciliationIssueSummaryDto, nullable: true, description: '问题。' }) issue?: SlhReconciliationIssueSummaryDto | null
}

/** 挂起问题单摘要：只在详情成员行与列表卡片里展示必要字段。 */
export class SlhReconciliationIssueSummaryDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: SlhReconciliationIssueKindDto, description: '业务类别。可选值：LOADING_ITEM=装柜明细；SALES_AMOUNT=销售金额；MATCHING=MATCHING；EXPLAINED=EXPLAINED；OTHER=其他。', example: 'LOADING_ITEM' }) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto, description: '当前状态。可选值：OPEN=OPEN；RESOLVED=已解决；CANCELLED=已取消。', example: 'OPEN' }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'string', description: '业务说明。', example: '示例描述' }) description!: string
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
}

export class SlhReconciliationBatchDetailDto extends SlhReconciliationBatchListItemDto {
  @ApiProperty({ type: [SlhReconciliationBatchMemberDto], description: '仅包含创建时匹配的明细；其他账单明细不会出现在这里。' }) members!: SlhReconciliationBatchMemberDto[]
  @ApiProperty({ description: '被未处理问题单挂起的成员，可跳过完成门禁。', example: 1 }) heldMemberCount!: number
  @ApiProperty({ description: '已由提前入账操作完成入账的成员；明细切换器会隐藏这些成员。', example: 1 }) postedMemberCount!: number
  @ApiProperty({ type: [SlhBillFindingDto], description: '导入时整张账单的发现项快照；页面保留属于本批次的项，但仍报告整张账单的计数。' }) findings!: SlhBillFindingDto[]
}

export enum SlhReconciliationSettlementAllocationTargetDto {
  ORIGIN_ORDER = 'ORIGIN_ORDER',
  CURRENT_ORDER = 'CURRENT_ORDER',
  COMPANY = 'COMPANY',
}

export enum SlhReconciliationSettlementAllocationSourceDto {
  BILL_CHARGE = 'BILL_CHARGE',
  FREIGHT = 'FREIGHT',
  COD_HANDLING = 'COD_HANDLING',
  COD = 'COD',
  PAYMENT_FEE = 'PAYMENT_FEE',
}

export class SlhReconciliationSettlementAllocationTargetInputDto {
  @ApiProperty({ type: 'string', maxLength: 100, description: '费用项 key：CHARGE:{chargeId} / FREIGHT / COD_HANDLING / COD / PAYMENT_FEE。', example: '示例文本' })
  @IsString() @IsUnicodeCodePointLength(1, 100) key!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto, description: '目标。可选值：ORIGIN_ORDER=来源订单；CURRENT_ORDER=当前订单；COMPANY=公司。', example: 'ORIGIN_ORDER' })
  @IsIn(Object.values(SlhReconciliationSettlementAllocationTargetDto)) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiPropertyOptional({ type: 'string', maxLength: 500, description: '手动调整入账目标时的原因。', example: '示例原因' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) reason?: string | null
}

export class SlhReconciliationSettlementAllocationDto {
  @ApiProperty({ type: 'string', description: '键。', example: '示例文本' }) key!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationSourceDto, description: '来源类型。可选值：BILL_CHARGE=账单费用；FREIGHT=运费；COD_HANDLING=代收货款处理；COD=代收货款；PAYMENT_FEE=付款费用。', example: 'BILL_CHARGE' }) sourceType!: SlhReconciliationSettlementAllocationSourceDto
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '费用类型。', example: '示例文本' }) chargeType!: string | null
  @ApiProperty({ type: 'string', description: '币种编码。', example: 'EXAMPLE' }) currencyCode!: string
  @ApiProperty({ type: 'string', description: '金额。', example: '3680.00' }) amount!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto, description: '默认目标。可选值：ORIGIN_ORDER=来源订单；CURRENT_ORDER=当前订单；COMPANY=公司。', example: 'ORIGIN_ORDER' }) defaultTarget!: SlhReconciliationSettlementAllocationTargetDto
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto, description: '目标。可选值：ORIGIN_ORDER=来源订单；CURRENT_ORDER=当前订单；COMPANY=公司。', example: 'ORIGIN_ORDER' }) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiProperty({ type: 'string', description: '已签收贡献人民币。', example: '示例文本' }) signedContributionCny!: string
  @ApiProperty({ type: 'boolean', description: '已覆盖。', example: true }) overridden!: boolean
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '原因说明。', example: '示例原因' }) reason!: string | null
}

export class SlhReconciliationSettlementAllocationPartyDto {
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto, description: '目标。可选值：ORIGIN_ORDER=来源订单；CURRENT_ORDER=当前订单；COMPANY=公司。', example: 'ORIGIN_ORDER' }) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单出单人显示名；公司目标或订单缺失时为 null。', example: '示例名称' }) issuerDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '出单人头像地址。', example: '/api/example/content' }) issuerAvatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '台币附加费金额新台币。', example: '3680.00' }) ntdSurchargeAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '应付金额人民币。', example: '3680.00' }) payableAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '结算金额人民币。', example: '3680.00' }) settlementAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售金额。', example: '3680.00' }) salesAmount!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '付款费用金额人民币。', example: '3680.00' }) paymentFeeAmountCny!: string | null
}

/** 结算结果状态：有效 / 已被后续结果取代（与持久化枚举 slh_reconciliation_settlement_status 一致）。 */
export enum SlhReconciliationSettlementStatusDto { ACTIVE = 'ACTIVE', SUPERSEDED = 'SUPERSEDED' }

/**
 * 结算汇率来源：弹窗只提供「系统当前汇率」与「账单内置汇率」两种基准；
 * 自动对账在两者都缺失时允许用户手动填写，按 MANUAL 落库。
 * 库侧复用账单域的 `slh_bill_rate_source` 枚举，三种取值均已在数据库中存在。
 */
export enum SlhReconciliationSettlementRateSourceDto {
  EMBEDDED = 'EMBEDDED',
  SYSTEM = 'SYSTEM',
  MANUAL = 'MANUAL',
}

/** 结算金额以十进制字符串传输：允许负号（结算金额可为负），最多 2 位小数。 */
const SETTLEMENT_AMOUNT_PATTERN = /^-?(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u
/** 汇率的契约精度是 4 位小数，按 30,4 收。 */
const SETTLEMENT_RATE_PATTERN = /^-?(?:0|[1-9]\d{0,25})(?:\.\d{1,4})?$/u

/**
 * 「界面上看到的」六个金额：服务端按来源重取汇率并重算，任一项与重算结果不一致即拒绝。
 * 账单侧三个原始列在本行不涉及时为 null，与账单行的存储口径一致。
 */
export class SlhReconciliationSettlementAmountsDto {
  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的代收货款台币；本行不涉及时为 null。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) codAmountTwd!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的 NTD 杂费；本行不涉及时为 null。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) ntdSurchargeAmountTwd!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的合计应付人民币；本行不涉及时为 null。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) payableAmountCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '（代收 − 杂费）÷ 汇率 − 合计应付，可为负；不可计算时为 null。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) settlementAmountCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '销售订单的约定总额（订单币种，两位小数）。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) salesAmount!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '销售金额 ÷ 汇率 × 金流费率，两位小数人民币；不可计算时为 null。', example: '100.00' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) paymentFeeAmountCny!: string | null
}

/** 确认结算：写入这一行的结算结果；提交标识由 `Idempotency-Key` 头给出。 */
export class SlhReconciliationSettlementCreateDto {
  @ApiProperty({ format: 'uuid', description: '批次成员行 id（详情里 members[].id）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') batchLineId!: string
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto, description: '用户在弹窗第一步选择的汇率来源。', example: 'EMBEDDED' })
  @IsIn([SlhReconciliationSettlementRateSourceDto.SYSTEM, SlhReconciliationSettlementRateSourceDto.EMBEDDED]) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string', pattern: SETTLEMENT_RATE_PATTERN.source, description: '界面上显示的汇率：服务端按来源重取当前值比对，不一致时要求重新确认。', example: '5.2000' })
  @IsString() @Matches(SETTLEMENT_RATE_PATTERN) rate!: string
  @ApiProperty({ type: SlhReconciliationSettlementAmountsDto, description: '界面上显示的六个金额：与服务端重算结果逐项比对。' })
  @ValidateNested() @Type(() => SlhReconciliationSettlementAmountsDto) amounts!: SlhReconciliationSettlementAmountsDto

  @ApiPropertyOptional({ type: () => [SlhReconciliationSettlementAllocationTargetInputDto], description: '财务逐项覆盖入账目标；未提交的项使用默认归属。' })
  @IsOptional() @IsArray() @ArrayMaxSize(200) @ValidateNested({ each: true }) @Type(() => SlhReconciliationSettlementAllocationTargetInputDto)
  allocationTargets?: SlhReconciliationSettlementAllocationTargetInputDto[]

  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '可解释差异备注：核对正确时说明为什么三方金额不一致，写入一条 EXPLAINED 问题单。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) differenceNote?: string | null
}

/** 结算结果：返回写入的这条记录，供前端刷新与提示。 */
export class SlhReconciliationSettlementDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ format: 'uuid', description: '批次行标识。', example: '00000000-0000-4000-8000-000000000001' }) batchLineId!: string
  @ApiProperty({ enum: SlhReconciliationSettlementStatusDto, description: '当前状态。可选值：ACTIVE=生效；SUPERSEDED=已被取代。', example: 'ACTIVE' }) status!: SlhReconciliationSettlementStatusDto
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto, description: '比例来源。可选值：EMBEDDED=内嵌；SYSTEM=系统；MANUAL=手动。', example: 'EMBEDDED' }) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string', description: '外币单位数每人民币。', example: '示例文本' }) foreignUnitsPerCny!: string
  @ApiProperty({ type: 'string', description: '付款费用比例。', example: '3680.00' }) paymentFeeRate!: string
  @ApiProperty({ enum: ['BACKFILL', 'NO_BACKFILL'], description: '本次结算是否生成代收销售收款；红字结算及其原始结算均为 NO_BACKFILL。可选值：BACKFILL=回填；NO_BACKFILL=编号回填。', example: 'BACKFILL' })
  codBackfillPolicy!: 'BACKFILL' | 'NO_BACKFILL'
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '代收货款回填原因。', example: '示例原因' }) codBackfillReason!: string | null
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationDto], description: '分摊。' }) allocations!: SlhReconciliationSettlementAllocationDto[]
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationPartyDto], description: '分摊相关方。' }) allocationParties!: SlhReconciliationSettlementAllocationPartyDto[]
}

/** 核对记录查询：按批次成员行取历史（同一行最多一条有效）。 */
export class SlhReconciliationSettlementListQueryDto {
  @ApiProperty({ format: 'uuid', description: '批次成员行 id（详情里 members[].id）。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') batchLineId!: string
}

/**
 * 核对记录：一条确认结算的完整留痕，供「查看核对记录」按卡片展示。
 * 金额与币种保持库里的成对关系；快照字段原样带出，便于不回表核对来源。
 */
export class SlhReconciliationSettlementRecordDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: SlhReconciliationSettlementStatusDto, description: 'ACTIVE 为当前有效，SUPERSEDED 为已被后续结果取代。', example: 'ACTIVE' }) status!: SlhReconciliationSettlementStatusDto
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto, description: '比例来源。可选值：EMBEDDED=内嵌；SYSTEM=系统；MANUAL=手动。', example: 'EMBEDDED' }) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string', description: '外币单位数每人民币。', example: '示例文本' }) foreignUnitsPerCny!: string
  @ApiProperty({ type: 'string', description: '付款费用比例。', example: '3680.00' }) paymentFeeRate!: string
  @ApiProperty({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) codAmountTwd!: string | null
  @ApiProperty({ type: 'string', description: '代收货款金额币种。', example: '3680.00' }) codAmountCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '台币附加费金额新台币。', example: '3680.00' }) ntdSurchargeAmountTwd!: string | null
  @ApiProperty({ type: 'string', description: '台币附加费币种。', example: '示例文本' }) ntdSurchargeCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '应付金额人民币。', example: '3680.00' }) payableAmountCny!: string | null
  @ApiProperty({ type: 'string', description: '应付币种。', example: '示例文本' }) payableCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '结算金额人民币。', example: '3680.00' }) settlementAmountCny!: string | null
  @ApiProperty({ type: 'string', description: '结算币种。', example: '示例文本' }) settlementCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '销售金额。', example: '3680.00' }) salesAmount!: string | null
  @ApiProperty({ type: 'string', description: '销售币种。', example: '示例文本' }) salesCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '付款费用金额人民币。', example: '3680.00' }) paymentFeeAmountCny!: string | null
  @ApiProperty({ type: 'string', description: '付款费用币种。', example: '3680.00' }) paymentFeeCurrency!: string
  @ApiProperty({ type: 'string', description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ type: 'string', description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string
  @ApiProperty({ type: 'string', description: '采购单号。', example: 'PO/20261201-0001' }) purchaseOrderNo!: string
  @ApiProperty({ type: 'string', description: '柜次批次编号。', example: 'EXAMPLE-001' }) containerBatchNo!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '仓库收款参考。', example: '示例文本' }) warehouseReceiptReference!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '唛头文字。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationDto], description: '分摊。' }) allocations!: SlhReconciliationSettlementAllocationDto[]
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationPartyDto], description: '分摊相关方。' }) allocationParties!: SlhReconciliationSettlementAllocationPartyDto[]
}

/** 核对记录列表：按时间倒序，最新一条在最前。 */
export class SlhReconciliationSettlementListDto {
  @ApiProperty({ type: [SlhReconciliationSettlementRecordDto], description: '当前页数据列表。' }) items!: SlhReconciliationSettlementRecordDto[]
}

/** 撤销核对：只清本行的核对留痕，结案由服务端在同一事务里作废有效结算记录。 */
export class SlhReconciliationRevertResultDto {
  @ApiProperty({ format: 'uuid', description: '批次行标识。', example: '00000000-0000-4000-8000-000000000001' }) batchLineId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '恒为 null：撤销后该行回到未核对。', example: '2026-12-01T08:00:00.000Z' }) reconciledAt!: null
}

/** 修正装柜：只允许代收货款与收货人三件，其他字段继续由采运维护。 */
export class SlhReconciliationLoadingItemFixDto {  @ApiProperty({ minimum: 1, description: '装柜行当前版本号，用于并发覆盖保护。', example: 1 }) @IsInt() @Min(1) expectedVersion!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 31, description: '代收货款台币；null 表示本行不涉及代收。', example: '3680.00' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 31) codAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 128, description: '收件人姓名。', example: '示例收件人' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientName?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 128, description: '收件人电话。', example: '13800000000' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientPhone?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 2000, description: '收件人地址。', example: '示例收件地址' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) recipientAddress?: string | null
  @ApiProperty({ type: 'string', maxLength: 500, description: '修正原因，写入审计与问题单解决说明。', example: '示例原因' })
  @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}

/** 修正装柜的结果：返回更新后的装柜行版本，页面据此判断是否需要重新加载。 */
export class SlhReconciliationLoadingItemFixResultDto {
  @ApiProperty({ format: 'uuid', description: '批次行标识。', example: '00000000-0000-4000-8000-000000000001' }) batchLineId!: string
  @ApiProperty({ type: Number, description: '装柜明细版本。', example: 1 }) loadingItemVersion!: number
}

/** 单行金额调整：只改单价，行总额由服务端按「单价 × 数量」重算。 */
export class SlhReconciliationSalesLineAdjustmentDto {
  @ApiProperty({ format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) @IsUUID('4') lineId!: string
  @ApiProperty({ type: 'string', pattern: '^(?:0|[1-9]\\d{0,25})(?:\\.\\d{1,2})?$', description: '目标单位价格金额。', example: '3680.00' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) targetUnitPriceAmount!: string
}

/** 修正销售金额：目标总额由服务端按三分量公式重算，客户端提交的是界面上看到的拆分。 */
export class SlhReconciliationSalesAmountAdjustDto {
  @ApiProperty({ minimum: 1, description: '销售订单当前版本号。', example: 1 }) @IsInt() @Min(1) salesOrderExpectedVersion!: number
  @ApiProperty({ type: [SlhReconciliationSalesLineAdjustmentDto], maxItems: 100, description: '目标行调整。' })
  @IsArray() @ArrayNotEmpty() @ArrayMaxSize(100) @ValidateNested({ each: true }) @Type(() => SlhReconciliationSalesLineAdjustmentDto)
  targetLineAdjustments!: SlhReconciliationSalesLineAdjustmentDto[]
  @ApiProperty({ type: 'string', description: '修正后的定金；默认保持原值。', example: '3680.00' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '修正后的尾款；必须等于新总额减定金。', example: '3680.00' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) balanceDueAmount!: string
  @ApiProperty({ type: 'string', maxLength: 500, description: '原因说明。', example: '示例原因' }) @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}

/** 单行金额变更快照：回答「改了哪一行、原来多少」。 */
export class SlhReconciliationSalesLineChangeDto {
  @ApiProperty({ format: 'uuid', description: '行唯一标识。', example: '00000000-0000-4000-8000-000000000001' }) lineId!: string
  @ApiProperty({ type: Number, description: '行号。', example: 1 }) lineNumber!: number
  @ApiProperty({ type: 'string', description: '旧单位价格金额。', example: '3680.00' }) oldUnitPriceAmount!: string
  @ApiProperty({ type: 'string', description: '新建单位价格金额。', example: '3680.00' }) newUnitPriceAmount!: string
  @ApiProperty({ type: 'string', description: '旧行合计金额。', example: '3680.00' }) oldLineTotalAmount!: string
  @ApiProperty({ type: 'string', description: '新建行合计金额。', example: '3680.00' }) newLineTotalAmount!: string
}

/** 修正销售金额的结果：三个分量与行级快照一并返回，供页面刷新与提示。 */
export class SlhReconciliationSalesAmountResultDto {
  @ApiProperty({ format: 'uuid', description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) orderNo!: string
  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' }) agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' }) depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' }) receivedAmount!: string
  @ApiProperty({ type: 'string', description: '入航班收款金额。', example: '3680.00' }) inFlightReceiptAmount!: string
  @ApiProperty({ type: 'string', description: '账单代收货款金额新台币。', example: '3680.00' }) billCodAmountTwd!: string
  @ApiProperty({ type: [SlhReconciliationSalesLineChangeDto], description: '行变更。' }) lineChanges!: SlhReconciliationSalesLineChangeDto[]
}

/** 挂起问题单：description 说明差异与后续处理方向。 */
export class SlhReconciliationIssueCreateDto {
  @ApiProperty({ enum: ISSUE_HELD_KIND_VALUES, description: '业务类别。可选值：LOADING_ITEM=装柜明细；SALES_AMOUNT=销售金额；MATCHING=MATCHING；OTHER=其他。', example: 'LOADING_ITEM' }) @IsIn(ISSUE_HELD_KIND_VALUES) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ type: 'string', maxLength: 1000, description: '业务说明。', example: '示例描述' }) @IsString() @IsUnicodeCodePointLength(1, 1000) description!: string
}

/** 取消问题单：误报或已线下处理时使用，原因可选。 */
export class SlhReconciliationIssueCancelDto {
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '原因说明。', example: '示例原因' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) reason?: string | null
}

/** 问题单列表筛选：状态与归因都可空，分页与批次列表一致。 */
export class SlhReconciliationIssueListQueryDto {
  @ApiPropertyOptional({ default: 1, description: '页码，从 1 开始。', example: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100, description: '每页返回条数。', example: 20 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SlhReconciliationIssueStatusDto, description: '当前状态。可选值：ACTIVE=生效；DISABLED=已停用。', example: 'ACTIVE' }) @IsOptional() @IsIn([SlhReconciliationIssueStatusDto.OPEN, SlhReconciliationIssueStatusDto.RESOLVED, SlhReconciliationIssueStatusDto.CANCELLED]) status?: SlhReconciliationIssueStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationIssueKindDto, description: '业务类别。可选值：PACKAGING=包装；QUOTATION=报价；PAYMENT=付款。', example: 'PACKAGING' }) @IsOptional() @IsIn([SlhReconciliationIssueKindDto.LOADING_ITEM, SlhReconciliationIssueKindDto.SALES_AMOUNT, SlhReconciliationIssueKindDto.MATCHING, SlhReconciliationIssueKindDto.EXPLAINED, SlhReconciliationIssueKindDto.OTHER]) kind?: SlhReconciliationIssueKindDto
  @ApiPropertyOptional({ maxLength: 128, description: '关键词。', example: '示例文本' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 问题单列表行：带批次、账单、行号与订单号，便于跨批次跟踪与通知定位。 */
export class SlhReconciliationIssueListItemDto {
  @ApiProperty({ format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) id!: string
  @ApiProperty({ enum: SlhReconciliationIssueKindDto, description: '业务类别。可选值：LOADING_ITEM=装柜明细；SALES_AMOUNT=销售金额；MATCHING=MATCHING；EXPLAINED=EXPLAINED；OTHER=其他。', example: 'LOADING_ITEM' }) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto, description: '当前状态。可选值：OPEN=OPEN；RESOLVED=已解决；CANCELLED=已取消。', example: 'OPEN' }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'string', description: '业务说明。', example: '示例描述' }) description!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '决议。', example: '示例文本' }) resolution!: string | null
  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' }) batchNo!: string
  @ApiProperty({ type: 'string', description: '顺联航账单编号。', example: 'CBILL/202612-01' }) slhBillNo!: string
  @ApiProperty({ type: 'string', description: '账单名称。', example: '示例名称' }) billName!: string
  @ApiProperty({ type: Number, description: '行号。', example: 1 }) lineNumber!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '匹配到的供装柜柜次名称；来源缺失时为 null。', example: '示例名称' }) containerBatchName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单行唛头；缺失时为 null。', example: 'EXAMPLE-001' }) shippingMarkText!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string', description: '创建人显示名称。', example: '示例名称' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '创建人头像地址。', example: '/api/example/content' }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) createdAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已解决人显示名称。', example: '示例名称' }) resolvedByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已解决人头像地址。', example: '/api/example/content' }) resolvedByAvatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '已解决时间。', example: '2026-12-01T08:00:00.000Z' }) resolvedAt!: string | null
}

/** 问题单状态计数：与当前关键词、归因筛选同口径，供状态切换器展示。 */
export class SlhReconciliationIssueStatusCountDto {
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto, description: '当前状态。可选值：OPEN=OPEN；RESOLVED=已解决；CANCELLED=已取消。', example: 'OPEN' }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '数量。', example: 1 }) count!: number
}

export class SlhReconciliationIssuePageDto {
  @ApiProperty({ type: [SlhReconciliationIssueListItemDto], description: '当前页数据列表。' }) items!: SlhReconciliationIssueListItemDto[]
  @ApiProperty({ description: '符合条件的总记录数。', example: 1 }) total!: number
  @ApiProperty({ description: '页码，从 1 开始。', example: 1 }) page!: number
  @ApiProperty({ description: '每页返回条数。', example: 1 }) pageSize!: number
  @ApiProperty({ type: [SlhReconciliationIssueStatusCountDto], description: '状态计数与当前关键词、归因筛选同口径，忽略状态筛选。' })
  statusCounts!: SlhReconciliationIssueStatusCountDto[]
}

/** 部分入账的订单组状态：预检只有 READY/SKIPPED，执行后 READY 变为 POSTED。 */
export enum SlhReconciliationPostGroupStatusDto {
  READY = 'READY',
  POSTED = 'POSTED',
  SKIPPED = 'SKIPPED',
}

/** 订单组不能先入账的原因；前端按码翻译。 */
export enum SlhReconciliationPostSkipReasonDto {
  SOURCE_MISSING = 'SOURCE_MISSING',
  NOT_ALL_RECONCILED = 'NOT_ALL_RECONCILED',
  HELD = 'HELD',
  ALREADY_POSTED = 'ALREADY_POSTED',
  ORDER_NOT_POSTABLE = 'ORDER_NOT_POSTABLE',
  /** 含已入账代收冲正：必须走「完成批次」并显式确认作废收款，不能在提前入账里静默处理。 */
  CORRECTION_REQUIRES_COMPLETE = 'CORRECTION_REQUIRES_COMPLETE',
}

/** 部分入账请求：dryRun 默认 true，只预检不写资金与 COD；执行显式传 false。 */
export class SlhReconciliationPostReconciledRequestDto {
  @ApiPropertyOptional({ default: true, description: 'true 时只返回预检结果，不写资金/收款；省略时按 true 处理。', example: true })
  @IsOptional() @IsBoolean() dryRun?: boolean
  @ApiPropertyOptional({ default: false, description: '确认作废已入账原行的代收回填收款（红字冲正）；批次含此类冲正时必填。', example: true })
  @IsOptional() @IsBoolean() acknowledgePostedCodReversal?: boolean
}

/** 完成批次请求：含已入账代收冲正时必须显式确认。 */
export class SlhReconciliationBatchCompleteDto {
  @ApiPropertyOptional({ default: false, description: '确认作废已入账原行的代收回填收款（红字冲正）；批次含此类冲正时必填。', example: true })
  @IsOptional() @IsBoolean() acknowledgePostedCodReversal?: boolean
}

/** 一个当前销售归属订单的部分入账结果。 */
export class SlhReconciliationPostGroupDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '销售订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: [String], description: '成员标识列表。', example: ["示例文本"] }) memberIds!: string[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '成员数量。', example: 1 }) memberCount!: number
  @ApiProperty({ type: [String], description: '组内成员的装柜唛头，按账单行顺序去重；缺失时不出现。', example: ["示例文本"] }) shippingMarkTexts!: string[]
  @ApiProperty({ type: 'string', description: '组内有效结算金额合计（CNY，两位小数）。', example: '3680.00' }) settlementAmountCny!: string
  @ApiProperty({ enum: SlhReconciliationPostGroupStatusDto, description: '当前状态。可选值：READY=就绪；POSTED=已入账；SKIPPED=已跳过。', example: 'READY' }) status!: SlhReconciliationPostGroupStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationPostSkipReasonDto, nullable: true, description: '原因说明。可选值：SOURCE_MISSING=来源缺失；NOT_ALL_RECONCILED=全部已对账；HELD=已挂起；ALREADY_POSTED=已经已入账；ORDER_NOT_POSTABLE=订单；CORRECTION_REQUIRES_COMPLETE=纠正需要。', example: 'SOURCE_MISSING' }) reason!: SlhReconciliationPostSkipReasonDto | null
}

/** 部分入账结果：执行时若所有成员都已入账，autoCompleted 为 true 并同步完成批次。 */
export class SlhReconciliationPostReconciledResultDto {
  @ApiProperty({ format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' }) batchId!: string
  @ApiProperty({ description: '试运行执行。', example: true }) dryRun!: boolean
  @ApiProperty({ type: [SlhReconciliationPostGroupDto], description: '分组。' }) groups!: SlhReconciliationPostGroupDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '就绪分组数量。', example: 1 }) readyGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '就绪成员数量。', example: 1 }) readyMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已入账分组数量。', example: 1 }) postedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已入账成员数量。', example: 1 }) postedMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已跳过分组数量。', example: 1 }) skippedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已跳过成员数量。', example: 1 }) skippedMemberCount!: number
  @ApiProperty({ description: '本次执行后所有成员均已入账，并已自动完成批次。', example: true }) autoCompleted!: boolean
}

/** 自动对账的订单组状态：预检只有 READY/SKIPPED，执行后 READY 变为 SETTLED。 */
export enum SlhReconciliationAutoGroupStatusDto {
  READY = 'READY',
  SETTLED = 'SETTLED',
  SKIPPED = 'SKIPPED',
}

/** 订单组跳过原因；前端按码翻译，不解析服务端文案。 */
export enum SlhReconciliationAutoSkipReasonDto {
  /** 当前销售归属、采购或销售来源缺失。 */
  SOURCE_MISSING = 'SOURCE_MISSING',
  /** 组内已有核对留痕或有效结算。 */
  ALREADY_RECONCILED = 'ALREADY_RECONCILED',
  /** 组内存在 OPEN 问题单。 */
  HELD = 'HELD',
  /** 销售订单不是台币。 */
  NON_TWD = 'NON_TWD',
  /** 销售订单状态不允许继续核对（草稿/已完成/取消/终止）。 */
  ORDER_STATUS_NOT_SETTLEABLE = 'ORDER_STATUS_NOT_SETTLEABLE',
  /** 保留旧枚举值以兼容既有契约；空代收现按 0 参与比较，自动对账不再产生该原因。 */
  COD_MISSING = 'COD_MISSING',
  /** 组内某行装柜代收与账单代收不相等。 */
  LINE_COD_MISMATCH = 'LINE_COD_MISMATCH',
  /** 组内账单代收合计与「实际待收 − 在途表外收款」不相等。 */
  AMOUNT_MISMATCH = 'AMOUNT_MISMATCH',
  /** 汇率或结算分摊计算失败。 */
  SETTLEMENT_FAILED = 'SETTLEMENT_FAILED',
  /** 组内含红字冲减行或代收不回填的原行，必须人工核对并选择冲减关系。 */
  CORRECTION_REQUIRES_MANUAL = 'CORRECTION_REQUIRES_MANUAL',
}

/**
 * 自动对账请求：dryRun 只预检不落库；系统汇率与账单内置汇率都缺失时，
 * 前端在预检后收集 manualRate 再提交执行，服务端按 MANUAL 冻结到结算记录。
 */
export class SlhReconciliationAutoReconcileRequestDto {
  @ApiPropertyOptional({ default: true, description: 'true 时只返回预检结果，不写结算记录；省略时按 true 处理。', example: true })
  @IsOptional() @IsBoolean() dryRun?: boolean

  @ApiPropertyOptional({ type: 'string', nullable: true, pattern: SETTLEMENT_RATE_PATTERN.source, description: '系统汇率与账单内置汇率都缺失时的手动汇率，最多四位小数。', example: '5.2000' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_RATE_PATTERN) manualRate?: string | null
}

/** 一个当前销售归属订单的自动核对结果。 */
export class SlhReconciliationAutoGroupDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '当前销售归属订单；来源缺失时为 null。', example: '00000000-0000-4000-8000-000000000001' }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单号。', example: 'SO/20261201-0001' }) salesOrderNo!: string | null
  @ApiProperty({ type: [String], description: '组内批次成员行 id，按批次行号顺序。', example: ["示例文本"] }) memberIds!: string[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '成员数量。', example: 1 }) memberCount!: number
  @ApiProperty({ type: [String], description: '组内成员的装柜唛头，按账单行顺序去重；缺失时不出现。', example: ["示例文本"] }) shippingMarkTexts!: string[]
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '组内账单代收合计（TWD，两位小数）；无法计算时为 null。', example: '3680.00' }) billCodAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '预期待收＝实际待收 − 在途表外收款（TWD，两位小数）；无法计算时为 null。', example: '3680.00' }) expectedOutstandingAmount!: string | null
  @ApiProperty({ enum: SlhReconciliationAutoGroupStatusDto, description: '当前状态。可选值：READY=就绪；SETTLED=已结算；SKIPPED=已跳过。', example: 'READY' }) status!: SlhReconciliationAutoGroupStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationAutoSkipReasonDto, nullable: true, description: '原因说明。可选值：SOURCE_MISSING=来源缺失；ALREADY_RECONCILED=已经已对账；HELD=已挂起；NON_TWD=非新台币；ORDER_STATUS_NOT_SETTLEABLE=订单状态可结算；COD_MISSING=代收货款缺失；LINE_COD_MISMATCH=行代收货款；AMOUNT_MISMATCH=金额；SETTLEMENT_FAILED=结算失败；CORRECTION_REQUIRES_MANUAL=纠正需要手动。', example: 'SOURCE_MISSING' }) reason!: SlhReconciliationAutoSkipReasonDto | null
  @ApiProperty({ type: [String], description: '执行时写入的结算记录 id；预检与跳过的组为空数组。', example: ["示例文本"] }) settlementIds!: string[]
}

/** 自动对账结果：预检返回 READY/SKIPPED，执行返回 SETTLED/SKIPPED。 */
export class SlhReconciliationAutoReconcileResultDto {
  @ApiProperty({ format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' }) batchId!: string
  @ApiProperty({ description: '本次请求是否为预检。', example: true }) dryRun!: boolean
  @ApiPropertyOptional({ enum: SlhReconciliationSettlementRateSourceDto, nullable: true, description: '本批次采用的汇率来源；需要手动汇率且未提供时为 null。', example: 'EMBEDDED' })
  rateSource!: SlhReconciliationSettlementRateSourceDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '本批次采用的汇率（四位小数）；未确定时为 null。', example: '3680.00' }) rate!: string | null
  @ApiProperty({ description: '系统汇率与账单内置汇率都缺失；需要前端收集 manualRate 后才能执行。', example: true }) rateRequired!: boolean
  @ApiProperty({ type: [SlhReconciliationAutoGroupDto], description: '分组。' }) groups!: SlhReconciliationAutoGroupDto[]
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已结算分组数量。', example: 1 }) settledGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已结算成员数量。', example: 1 }) settledMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已跳过分组数量。', example: 1 }) skippedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 , description: '已跳过成员数量。', example: 1 }) skippedMemberCount!: number
}
