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
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') id!: string
}

export class SlhReconciliationBatchListQueryDto {
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SlhReconciliationBatchFilterDto, default: SlhReconciliationBatchFilterDto.IN_PROGRESS }) @IsOptional() @IsIn(BATCH_FILTER_VALUES) status?: SlhReconciliationBatchFilterDto
  @ApiPropertyOptional({ maxLength: 128, description: 'Matches batch number, bill number or bill name.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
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
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: 'Matches bill number, source file name or container batch name.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 可选/不可选两组的分组查询：`group` 决定返回哪一组的当页数据，计数始终同时给出。 */
export class SlhReconciliationBillOptionQueryDto {
  @ApiProperty({ enum: SlhReconciliationBillGroupDto }) @IsIn([SlhReconciliationBillGroupDto.SELECTABLE, SlhReconciliationBillGroupDto.BLOCKED]) group!: SlhReconciliationBillGroupDto
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ maxLength: 128, description: 'Matches bill number, source file name or container batch name.' }) @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 静默算可核对行数：按账单主键批量算当前页（上限 100），不改任何数据。 */
export class SlhReconciliationReconcilableCountsRequestDto {
  @ApiProperty({ type: [String], format: 'uuid', maxItems: 100, description: 'Bills whose currently reconcilable lines are counted. At most 100 per request.' })
  @IsArray() @ArrayNotEmpty() @ArrayMaxSize(100) @IsUUID('4', { each: true }) billIds!: string[]
}

export class SlhBillLineUnmatchedReasonCountDto {
  @ApiProperty({ enum: SlhBillLineUnmatchedReasonDto }) code!: SlhBillLineUnmatchedReasonDto
  @ApiProperty() count!: number
}

export class SlhReconciliationReconcilableCountsItemDto {
  @ApiProperty({ format: 'uuid' }) billId!: string
  @ApiProperty({ description: 'Lines that currently match a qualified container row.' }) reconcilableLineCount!: number
  @ApiProperty({
    description: 'Matchable lines that no batch in progress has frozen: what the bill list column shows. '
      + 'reconcilableLineCount minus this value is what the in-progress batch froze.',
  })
  unfrozenLineCount!: number
  @ApiProperty({ type: [String], format: 'uuid', description: 'Reconcilable line ids; the create endpoint compares them before freezing members.' }) reconcilableLineIds!: string[]
  @ApiPropertyOptional({
    type: 'string', format: 'uuid', nullable: true,
    description: 'Batch in progress on this bill. At most one by construction; the bill list needs its id to offer 继续对账 instead of 开始对账.',
  })
  inProgressBatchId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'Number of that in-progress batch, shown next to the bill status.' }) inProgressBatchNo!: string | null
  @ApiProperty({ type: [SlhBillLineUnmatchedReasonCountDto], description: 'Why the remaining unreconciled lines cannot be reconciled right now.' }) reasons!: SlhBillLineUnmatchedReasonCountDto[]
}

export class SlhReconciliationReconcilableCountsDto {
  @ApiProperty({ type: [SlhReconciliationReconcilableCountsItemDto] }) items!: SlhReconciliationReconcilableCountsItemDto[]
}

/** 弹窗卡片：账单基础信息 + 可核对行数（可选）或不能对账的原因（不可选）。 */
export class SlhReconciliationBillOptionDto extends SlhBillListItemDto {
  @ApiProperty({ description: 'True when the bill currently has at least one reconcilable line and no batch in progress.' }) selectable!: boolean
  @ApiProperty({ description: 'Reconcilable line count; 0 when the bill cannot be selected.' }) reconcilableLineCount!: number
  @ApiProperty({ type: [String], format: 'uuid', description: 'Reconcilable line ids; echoed back on create so the frozen scope is compared instead of silently changed.' }) reconcilableLineIds!: string[]
  @ApiPropertyOptional({ enum: SlhReconciliationBillBlockReasonDto, nullable: true, description: 'Null when selectable.' }) blockReason?: SlhReconciliationBillBlockReasonDto | null
  @ApiProperty({ type: [SlhBillLineUnmatchedReasonCountDto], description: 'Reason summary when the block reason is NO_RECONCILABLE_LINES.' }) reasons!: SlhBillLineUnmatchedReasonCountDto[]
}

export class SlhReconciliationBillOptionCountsDto {
  @ApiProperty({ description: 'Bills that currently have reconcilable lines and no batch in progress.' }) selectable!: number
  @ApiProperty({ description: 'Bills that cannot be selected right now.' }) blocked!: number
}

export class SlhReconciliationBillOptionPageDto {
  @ApiProperty({ type: [SlhReconciliationBillOptionDto] }) items!: SlhReconciliationBillOptionDto[]
  @ApiProperty({ type: SlhReconciliationBillOptionCountsDto, description: 'Counts of both groups under the current keyword; the paged group is included.' }) counts!: SlhReconciliationBillOptionCountsDto
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
}

export class SlhReconciliationBatchCreateDto {
  @ApiProperty({ format: 'uuid', description: 'Bill to reconcile. Its currently reconcilable lines are matched again inside the create transaction.' }) @IsUUID('4') billId!: string
  @ApiPropertyOptional({
    type: [String], format: 'uuid', maxItems: 1000,
    description: 'Line ids the user saw as reconcilable. Compared with the server-side match only: any difference rejects the create instead of silently changing the scope.',
  })
  @IsOptional() @IsArray() @ArrayMaxSize(1000) @IsUUID('4', { each: true }) reconcilableLineIds?: string[]
}

export class SlhReconciliationBatchBillDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() slhBillNo!: string
  @ApiProperty() billName!: string
  @ApiProperty({ type: 'string' }) periodStart!: string
  @ApiProperty({ type: 'string' }) periodEnd!: string
  @ApiProperty({ enum: SlhBillReconciliationStatusDto, description: 'Live tri-state of the bill, still derived from its lines.' }) reconciliationStatus!: SlhBillReconciliationStatusDto
  @ApiProperty() lineCount!: number
  @ApiProperty({ description: 'Reconciled line count of the bill; lineCount minus this is 本账单还剩多少行未核对.' }) reconciledLineCount!: number
}

export class SlhReconciliationBatchListItemDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty() batchNo!: string
  @ApiProperty({ enum: SlhReconciliationBatchStatusDto }) status!: SlhReconciliationBatchStatusDto
  @ApiProperty({ type: SlhReconciliationBatchBillDto }) bill!: SlhReconciliationBatchBillDto
  @ApiProperty({ description: 'Member line count of this batch.' }) memberCount!: number
  @ApiProperty({ description: 'Members already reconciled in this batch.' }) reconciledMemberCount!: number
  @ApiProperty({ type: 'string' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) completedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) completedByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) completedByAvatarUrl!: string | null
}

export class SlhReconciliationBatchStatusCountDto {
  @ApiProperty({ enum: SlhReconciliationBatchFilterDto }) status!: SlhReconciliationBatchFilterDto
  @ApiProperty({ type: 'integer', minimum: 0 }) count!: number
}

export class SlhReconciliationBatchPageDto {
  @ApiProperty({ type: [SlhReconciliationBatchListItemDto] }) items!: SlhReconciliationBatchListItemDto[]
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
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
  @ApiPropertyOptional({ type: 'string', nullable: true }) warehouseReceiptReference!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) oceanShippingMarkText!: string | null
  @ApiProperty() goodsName!: string
  @ApiProperty() packageCount!: number
  @ApiPropertyOptional({ type: 'string', nullable: true }) packageUnit!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) grossWeightKg!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) lengthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) widthCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) heightCm!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) volumeCai!: string | null
  @ApiPropertyOptional({ type: Number, nullable: true }) chargeableVolumeCai!: number | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) reportedVolumeCai!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'Null means this container row does not involve COD, matching the bill line contract.' }) codAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) recipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) recipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) recipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) remark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'Purchase part matched to this container row; null when the row has no shipment (never for frozen members).' }) shipmentNo!: string | null
  @ApiProperty({ type: Number, description: '装柜行版本号：页内修正代收/收货人时用于并发覆盖保护。' }) version!: number
}

/**
 * 采购来源摘要：装柜行 → 货件 → 采购订单，与匹配合格判定同一条关系链。
 *
 * 本模块对外只要求 `slh-bills:reconcile`，这里是经确认后有意放开的采购域字段，
 * 只保留对账页当前展示的列；金额与供应商标签都与采购域同口径
 * （两位小数人民币、同一份字典解析），余下列（下单日期、类型、产品模式、备注等）不放进来。
 */
export class SlhReconciliationMatchedPurchaseOrderDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'string' }) orderNo!: string
  @ApiProperty({ enum: PurchaseOrderStatus }) orderStatus!: PurchaseOrderStatus
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额' }) purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额' }) depositDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额；未作废付款记录之和' }) paidAmount!: string
  @ApiProperty({ type: 'string', pattern: '^\\d+\\.\\d{2}$', description: '两位小数的人民币金额；采购金额 − 实际已付款' }) outstandingAmount!: string
  @ApiProperty({ enum: PurchaseOrderFulfillmentStatus }) fulfillmentStatus!: PurchaseOrderFulfillmentStatus
  @ApiProperty({ enum: PurchaseOrderPaymentStatus }) paymentStatus!: PurchaseOrderPaymentStatus
  @ApiPropertyOptional({ type: 'string', nullable: true }) shippingMarkText!: string | null
  @ApiProperty({ type: () => PurchaseOrderSupplierDto }) supplier!: PurchaseOrderSupplierDto
  @ApiProperty({ type: 'string', description: '采购人：采购订单创建人的显示名' }) creatorDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) creatorAvatarUrl!: string | null
}

/**
 * 销售来源摘要：采购订单上的销售来源，字段口径与销售域一致（四位小数订单币种金额）。
 * 实际已收款/实际待收款直接用销售域的聚合口径（未作废收款累加、待收＝约定总额 − 已收）。
 */
export class SlhReconciliationMatchedSalesOrderDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'string' }) orderNo!: string
  @ApiProperty({ type: Number, description: '销售订单版本号：页内修正金额时用于并发覆盖保护。' }) version!: number
  @ApiProperty({ enum: SalesOrderStatus }) orderStatus!: SalesOrderStatus
  @ApiProperty({ type: 'string' }) currencyCode!: string
  @ApiProperty({ type: 'string' }) customerName!: string
  @ApiProperty({ type: 'string' }) customerPhone!: string
  @ApiProperty({ type: 'string' }) customerFullAddress!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额' }) agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额' }) depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额' }) receivedAmount!: string
  @ApiProperty({ type: 'string', description: '四位小数的订单币种金额' }) outstandingAmount!: string
  /**
   * 在途表外收款（待发群/待确认/待入账）的合计与笔数：订单币种，不计入实际已收款。
   * 只供对账页提示「实际待收为什么偏高」，不改变该域既有的收/待收口径。
   */
  @ApiProperty({ type: 'string', description: '订单币种金额（两位小数）；三条在途表外收款申请之和' }) inFlightReceiptAmount!: string
  @ApiProperty({ type: 'number', description: '在途表外收款申请笔数（待发群/待确认/待入账）' }) inFlightReceiptCount!: number
  @ApiProperty({ enum: SalesOrderFulfillmentStatus }) fulfillmentStatus!: SalesOrderFulfillmentStatus
  @ApiProperty({ enum: SalesOrderPaymentStatus }) paymentStatus!: SalesOrderPaymentStatus
  @ApiProperty({ type: 'string' }) issuerDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) issuerAvatarUrl!: string | null
  /** 订单有效产品行：对账页修正销售金额时按行呈现，不改数量与产品，只允许调单价。 */
  @ApiProperty({ type: () => [SlhReconciliationSalesLineDto] }) lines!: SlhReconciliationSalesLineDto[]
}

/** 销售订单产品行摘要：行级修正的依据，金额口径与销售域一致（两位小数）。 */
export class SlhReconciliationSalesLineDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: Number }) lineNumber!: number
  @ApiProperty({ type: 'string' }) productName!: string
  @ApiProperty({ type: Number }) quantity!: number
  @ApiProperty({ type: 'string' }) unitPriceAmount!: string
  @ApiProperty({ type: 'string' }) lineTotalAmount!: string
}

/** 调货记录里的人员引用：页面只展示姓名与头像，不暴露账号内部字段。 */
export class SlhReconciliationTransferPersonDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ type: 'string' }) displayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) avatarUrl!: string | null
}

/** 认领产品行：仅用于「1 行 / 1 件」的工具提示，不暴露源/目标行主键。 */
export class SlhReconciliationTransferLineDto {
  @ApiProperty({ type: Number }) lineNumber!: number
  @ApiProperty({ type: 'string' }) productName!: string
  @ApiProperty({ type: Number }) quantity!: number
  @ApiPropertyOptional({ type: 'string', nullable: true }) productMatchMode!: string | null
}

/** 单条装柜变更：变更 Tooltip 展示完整前后值（方案 B）。 */
export class SlhReconciliationTransferChangeDto {
  @ApiProperty({ type: Number }) lineNumber!: number
  @ApiPropertyOptional({ type: 'string', nullable: true }) shippingMark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) containerBatchName!: string | null
  @ApiProperty({ type: 'boolean' }) recipientChanged!: boolean
  @ApiProperty({ type: 'boolean' }) codChanged!: boolean
  @ApiPropertyOptional({ type: 'string', nullable: true }) beforeRecipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) afterRecipientName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) beforeRecipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) afterRecipientPhone!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) beforeRecipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) afterRecipientAddress!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) beforeCodAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) afterCodAmountTwd!: string | null
}

/** 调货申请摘要：只保留翻转卡与完整记录入口需要的行数、变更计数和审批信息。 */
export class SlhReconciliationTransferClaimRequestDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: ShipmentStorageClaimRequestStatus }) status!: ShipmentStorageClaimRequestStatus
  @ApiProperty({ type: 'string' }) targetSalesOrderNo!: string
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true }) applicant!: SlhReconciliationTransferPersonDto | null
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true }) reviewedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) reviewedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) rejectReason!: string | null
  @ApiProperty({ type: Number }) lineCount!: number
  @ApiProperty({ type: Number }) totalQuantity!: number
  @ApiProperty({ type: () => [SlhReconciliationTransferLineDto] }) lines!: SlhReconciliationTransferLineDto[]
  @ApiProperty({ type: () => [SlhReconciliationTransferChangeDto] }) changes!: SlhReconciliationTransferChangeDto[]
  @ApiProperty({ type: Number }) recipientChangeCount!: number
  @ApiProperty({ type: Number }) codChangeCount!: number
  @ApiProperty({ type: Number }) manualMatchCount!: number
  @ApiProperty({ type: 'string' }) costTotalCny!: string
}

/** 调货成本摘要：卡面只显示总额与原/现承担人，认领/释放拆分由完整记录展示。 */
export class SlhReconciliationTransferCostDto {
  @ApiProperty({ type: 'string' }) totalCostCny!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) claimAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) releaseAmountCny!: string | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferPersonDto, nullable: true }) originalBearer!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferPersonDto, nullable: true }) currentBearer!: SlhReconciliationTransferPersonDto | null
}

/**
 * 调货记录摘要：当前销售单对应的寄仓记录 + 最新已通过申请。
 * 只在甲 ≠ 乙的成员行下发；没有寄仓记录时为 null。
 */
export class SlhReconciliationTransferRecordDto {
  @ApiProperty({ format: 'uuid' }) storageRecordId!: string
  @ApiProperty({ enum: ShipmentStorageStatus }) status!: ShipmentStorageStatus
  @ApiProperty({ enum: ShipmentStorageLocationScope }) locationScope!: ShipmentStorageLocationScope
  @ApiProperty({ type: 'string' }) warehouseLabel!: string
  @ApiProperty({ type: 'string' }) warehouseValue!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) shipmentNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) shippingMark!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) containerBatchName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) releasedAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) releaseReason!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true }) releasedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) releaseNote!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferClaimRequestDto, nullable: true }) claimRequest!: SlhReconciliationTransferClaimRequestDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) claimedAt!: string | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferPersonDto, nullable: true }) claimedBy!: SlhReconciliationTransferPersonDto | null
  @ApiPropertyOptional({ type: SlhReconciliationTransferCostDto, nullable: true }) cost!: SlhReconciliationTransferCostDto | null
}

/** 成员行：账单明细行的全部字段 + 本批次的匹配依据、柜次侧可比字段、来源摘要与核对留痕。 */
export class SlhReconciliationBatchMemberDto extends SlhBillLineDto {
  @ApiProperty({ format: 'uuid', description: 'Member row id inside this batch.' }) id!: string
  @ApiProperty({ format: 'uuid', description: 'Bill line id; the reconcile endpoint takes these ids.' }) lineId!: string
  @ApiProperty({ enum: SlhBillLineMatchSourceDto }) matchSource!: SlhBillLineMatchSourceDto
  @ApiProperty({ format: 'uuid' }) matchedLoadingItemId!: string
  @ApiProperty({ type: 'string' }) matchedContainerBatchName!: string
  @ApiProperty({ type: Number }) matchedLoadingItemLineNumber!: number
  @ApiProperty({ type: SlhReconciliationMatchedItemDto, description: 'Container row matched at creation time; the other side of every field comparison.' }) matchedLoadingItem!: SlhReconciliationMatchedItemDto
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedPurchaseOrderDto, nullable: true, description: 'Purchase source reachable from the matched container row; null only for damaged data.' }) purchaseOrder!: SlhReconciliationMatchedPurchaseOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedSalesOrderDto, nullable: true, description: 'Sales source of the purchase order; null only for damaged data.' }) salesOrder!: SlhReconciliationMatchedSalesOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationMatchedSalesOrderDto, nullable: true, description: 'Current owned sales order after storage claim; null when ownership is not a sales order.' }) currentSalesOrder!: SlhReconciliationMatchedSalesOrderDto | null
  @ApiPropertyOptional({ type: () => SlhReconciliationTransferRecordDto, nullable: true, description: 'Current storage-to-claim transfer summary; null for non-transferred rows or when no storage record exists.' }) transferRecord!: SlhReconciliationTransferRecordDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: 'Null means this batch has not reconciled the line yet.' }) reconciledAt!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) reconciledByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) reconciledByAvatarUrl!: string | null
  /** 已核对行的有效结算来源：MANUAL 手动确认，AUTO 自动对账；未核对为 null。 */
  @ApiPropertyOptional({ enum: SlhReconciliationSettlementOriginDto, nullable: true })
  settlementOrigin?: SlhReconciliationSettlementOriginDto | null
  /** 已通过「入账已核对项」完成资金入账与 COD 回填的时刻；未入账为 null。 */
  @ApiPropertyOptional({ type: 'string', nullable: true }) fundPostedAt?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) fundPostedByDisplayName?: string | null
  /** 当前 OPEN 问题单摘要；存在即为「已挂起」，完成批次时允许跳过这一行。 */
  @ApiPropertyOptional({ type: () => SlhReconciliationIssueSummaryDto, nullable: true }) issue?: SlhReconciliationIssueSummaryDto | null
}

/** 挂起问题单摘要：只在详情成员行与列表卡片里展示必要字段。 */
export class SlhReconciliationIssueSummaryDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: SlhReconciliationIssueKindDto }) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'string' }) description!: string
  @ApiProperty({ type: 'string' }) createdByDisplayName!: string
  @ApiProperty({ type: 'string' }) createdAt!: string
}

export class SlhReconciliationBatchDetailDto extends SlhReconciliationBatchListItemDto {
  @ApiProperty({ type: [SlhReconciliationBatchMemberDto], description: 'Only the lines matched at creation time; other bill lines never appear here.' }) members!: SlhReconciliationBatchMemberDto[]
  @ApiProperty({ description: 'Members held by an open issue; they are allowed to skip the completion gate.' }) heldMemberCount!: number
  @ApiProperty({ description: 'Members already funded by the partial posting action; the detail switcher hides them.' }) postedMemberCount!: number
  @ApiProperty({ type: [SlhBillFindingDto], description: 'Import-time findings snapshot of the whole bill; the page keeps the ones belonging to this batch but still reports the bill-wide count.' }) findings!: SlhBillFindingDto[]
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
  @ApiProperty({ type: 'string', maxLength: 100, description: '费用项 key：CHARGE:{chargeId} / FREIGHT / COD_HANDLING / COD / PAYMENT_FEE。' })
  @IsString() @IsUnicodeCodePointLength(1, 100) key!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto })
  @IsIn(Object.values(SlhReconciliationSettlementAllocationTargetDto)) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiPropertyOptional({ type: 'string', maxLength: 500, description: '手动调整入账目标时的原因。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) reason?: string | null
}

export class SlhReconciliationSettlementAllocationDto {
  @ApiProperty({ type: 'string' }) key!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationSourceDto }) sourceType!: SlhReconciliationSettlementAllocationSourceDto
  @ApiPropertyOptional({ type: 'string', nullable: true }) chargeType!: string | null
  @ApiProperty({ type: 'string' }) currencyCode!: string
  @ApiProperty({ type: 'string' }) amount!: string
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto }) defaultTarget!: SlhReconciliationSettlementAllocationTargetDto
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto }) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiProperty({ type: 'string' }) signedContributionCny!: string
  @ApiProperty({ type: 'boolean' }) overridden!: boolean
  @ApiPropertyOptional({ type: 'string', nullable: true }) reason!: string | null
}

export class SlhReconciliationSettlementAllocationPartyDto {
  @ApiProperty({ enum: SlhReconciliationSettlementAllocationTargetDto }) target!: SlhReconciliationSettlementAllocationTargetDto
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '销售单出单人显示名；公司目标或订单缺失时为 null。' }) issuerDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) issuerAvatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) codAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) ntdSurchargeAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) payableAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) settlementAmountCny!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) salesAmount!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) paymentFeeAmountCny!: string | null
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
  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的代收货款台币；本行不涉及时为 null。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) codAmountTwd!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的 NTD 杂费；本行不涉及时为 null。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) ntdSurchargeAmountTwd!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '账单行的合计应付人民币；本行不涉及时为 null。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) payableAmountCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '（代收 − 杂费）÷ 汇率 − 合计应付，可为负；不可计算时为 null。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) settlementAmountCny!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '销售订单的约定总额（订单币种，两位小数）。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) salesAmount!: string | null

  @ApiProperty({ type: 'string', nullable: true, pattern: SETTLEMENT_AMOUNT_PATTERN.source, description: '销售金额 ÷ 汇率 × 金流费率，两位小数人民币；不可计算时为 null。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_AMOUNT_PATTERN) paymentFeeAmountCny!: string | null
}

/** 确认结算：写入这一行的结算结果；提交标识由 `Idempotency-Key` 头给出。 */
export class SlhReconciliationSettlementCreateDto {
  @ApiProperty({ format: 'uuid', description: '批次成员行 id（详情里 members[].id）。' }) @IsUUID('4') batchLineId!: string
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto, description: '用户在弹窗第一步选择的汇率来源。' })
  @IsIn([SlhReconciliationSettlementRateSourceDto.SYSTEM, SlhReconciliationSettlementRateSourceDto.EMBEDDED]) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string', pattern: SETTLEMENT_RATE_PATTERN.source, description: '界面上显示的汇率：服务端按来源重取当前值比对，不一致时要求重新确认。' })
  @IsString() @Matches(SETTLEMENT_RATE_PATTERN) rate!: string
  @ApiProperty({ type: SlhReconciliationSettlementAmountsDto, description: '界面上显示的六个金额：与服务端重算结果逐项比对。' })
  @ValidateNested() @Type(() => SlhReconciliationSettlementAmountsDto) amounts!: SlhReconciliationSettlementAmountsDto

  @ApiPropertyOptional({ type: () => [SlhReconciliationSettlementAllocationTargetInputDto], description: '财务逐项覆盖入账目标；未提交的项使用默认归属。' })
  @IsOptional() @IsArray() @ArrayMaxSize(200) @ValidateNested({ each: true }) @Type(() => SlhReconciliationSettlementAllocationTargetInputDto)
  allocationTargets?: SlhReconciliationSettlementAllocationTargetInputDto[]

  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500, description: '可解释差异备注：核对正确时说明为什么三方金额不一致，写入一条 EXPLAINED 问题单。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) differenceNote?: string | null
}

/** 结算结果：返回写入的这条记录，供前端刷新与提示。 */
export class SlhReconciliationSettlementDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ format: 'uuid' }) batchLineId!: string
  @ApiProperty({ enum: SlhReconciliationSettlementStatusDto }) status!: SlhReconciliationSettlementStatusDto
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto }) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string' }) foreignUnitsPerCny!: string
  @ApiProperty({ type: 'string' }) paymentFeeRate!: string
  @ApiProperty({ enum: ['BACKFILL', 'NO_BACKFILL'], description: 'Whether this settlement generated a COD sales receipt. Red-line settlements and their originals are NO_BACKFILL.' })
  codBackfillPolicy!: 'BACKFILL' | 'NO_BACKFILL'
  @ApiPropertyOptional({ type: 'string', nullable: true }) codBackfillReason!: string | null
  @ApiProperty({ type: 'string' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationDto] }) allocations!: SlhReconciliationSettlementAllocationDto[]
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationPartyDto] }) allocationParties!: SlhReconciliationSettlementAllocationPartyDto[]
}

/** 核对记录查询：按批次成员行取历史（同一行最多一条有效）。 */
export class SlhReconciliationSettlementListQueryDto {
  @ApiProperty({ format: 'uuid', description: '批次成员行 id（详情里 members[].id）。' }) @IsUUID('4') batchLineId!: string
}

/**
 * 核对记录：一条确认结算的完整留痕，供「查看核对记录」按卡片展示。
 * 金额与币种保持库里的成对关系；快照字段原样带出，便于不回表核对来源。
 */
export class SlhReconciliationSettlementRecordDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: SlhReconciliationSettlementStatusDto, description: 'ACTIVE 为当前有效，SUPERSEDED 为已被后续结果取代。' }) status!: SlhReconciliationSettlementStatusDto
  @ApiProperty({ enum: SlhReconciliationSettlementRateSourceDto }) rateSource!: SlhReconciliationSettlementRateSourceDto
  @ApiProperty({ type: 'string' }) foreignUnitsPerCny!: string
  @ApiProperty({ type: 'string' }) paymentFeeRate!: string
  @ApiProperty({ type: 'string', nullable: true }) codAmountTwd!: string | null
  @ApiProperty({ type: 'string' }) codAmountCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) ntdSurchargeAmountTwd!: string | null
  @ApiProperty({ type: 'string' }) ntdSurchargeCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) payableAmountCny!: string | null
  @ApiProperty({ type: 'string' }) payableCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) settlementAmountCny!: string | null
  @ApiProperty({ type: 'string' }) settlementCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) salesAmount!: string | null
  @ApiProperty({ type: 'string' }) salesCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) paymentFeeAmountCny!: string | null
  @ApiProperty({ type: 'string' }) paymentFeeCurrency!: string
  @ApiProperty({ type: 'string' }) slhBillNo!: string
  @ApiProperty({ type: 'string' }) salesOrderNo!: string
  @ApiProperty({ type: 'string' }) purchaseOrderNo!: string
  @ApiProperty({ type: 'string' }) containerBatchNo!: string
  @ApiProperty({ type: 'string', nullable: true }) shipmentNo!: string | null
  @ApiProperty({ type: 'string', nullable: true }) warehouseReceiptReference!: string | null
  @ApiProperty({ type: 'string', nullable: true }) shippingMarkText!: string | null
  @ApiProperty({ type: 'string' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationDto] }) allocations!: SlhReconciliationSettlementAllocationDto[]
  @ApiProperty({ type: () => [SlhReconciliationSettlementAllocationPartyDto] }) allocationParties!: SlhReconciliationSettlementAllocationPartyDto[]
}

/** 核对记录列表：按时间倒序，最新一条在最前。 */
export class SlhReconciliationSettlementListDto {
  @ApiProperty({ type: [SlhReconciliationSettlementRecordDto] }) items!: SlhReconciliationSettlementRecordDto[]
}

/** 撤销核对：只清本行的核对留痕，结案由服务端在同一事务里作废有效结算记录。 */
export class SlhReconciliationRevertResultDto {
  @ApiProperty({ format: 'uuid' }) batchLineId!: string
  @ApiProperty({ type: 'string', nullable: true, description: '恒为 null：撤销后该行回到未核对。' }) reconciledAt!: null
}

/** 修正装柜：只允许代收货款与收货人三件，其他字段继续由采运维护。 */
export class SlhReconciliationLoadingItemFixDto {  @ApiProperty({ minimum: 1, description: '装柜行当前版本号，用于并发覆盖保护。' }) @IsInt() @Min(1) expectedVersion!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 31, description: '代收货款台币；null 表示本行不涉及代收。' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 31) codAmountTwd?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 128 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientName?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 128 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 128) recipientPhone?: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 2000 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(0, 2000) recipientAddress?: string | null
  @ApiProperty({ type: 'string', maxLength: 500, description: '修正原因，写入审计与问题单解决说明。' })
  @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}

/** 修正装柜的结果：返回更新后的装柜行版本，页面据此判断是否需要重新加载。 */
export class SlhReconciliationLoadingItemFixResultDto {
  @ApiProperty({ format: 'uuid' }) batchLineId!: string
  @ApiProperty({ type: Number }) loadingItemVersion!: number
}

/** 单行金额调整：只改单价，行总额由服务端按「单价 × 数量」重算。 */
export class SlhReconciliationSalesLineAdjustmentDto {
  @ApiProperty({ format: 'uuid' }) @IsUUID('4') lineId!: string
  @ApiProperty({ type: 'string', pattern: '^(?:0|[1-9]\\d{0,25})(?:\\.\\d{1,2})?$' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) targetUnitPriceAmount!: string
}

/** 修正销售金额：目标总额由服务端按三分量公式重算，客户端提交的是界面上看到的拆分。 */
export class SlhReconciliationSalesAmountAdjustDto {
  @ApiProperty({ minimum: 1, description: '销售订单当前版本号。' }) @IsInt() @Min(1) salesOrderExpectedVersion!: number
  @ApiProperty({ type: [SlhReconciliationSalesLineAdjustmentDto], maxItems: 100 })
  @IsArray() @ArrayNotEmpty() @ArrayMaxSize(100) @ValidateNested({ each: true }) @Type(() => SlhReconciliationSalesLineAdjustmentDto)
  targetLineAdjustments!: SlhReconciliationSalesLineAdjustmentDto[]
  @ApiProperty({ type: 'string', description: '修正后的定金；默认保持原值。' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '修正后的尾款；必须等于新总额减定金。' })
  @IsString() @Matches(/^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$/u) balanceDueAmount!: string
  @ApiProperty({ type: 'string', maxLength: 500 }) @IsString() @IsUnicodeCodePointLength(1, 500) reason!: string
}

/** 单行金额变更快照：回答「改了哪一行、原来多少」。 */
export class SlhReconciliationSalesLineChangeDto {
  @ApiProperty({ format: 'uuid' }) lineId!: string
  @ApiProperty({ type: Number }) lineNumber!: number
  @ApiProperty({ type: 'string' }) oldUnitPriceAmount!: string
  @ApiProperty({ type: 'string' }) newUnitPriceAmount!: string
  @ApiProperty({ type: 'string' }) oldLineTotalAmount!: string
  @ApiProperty({ type: 'string' }) newLineTotalAmount!: string
}

/** 修正销售金额的结果：三个分量与行级快照一并返回，供页面刷新与提示。 */
export class SlhReconciliationSalesAmountResultDto {
  @ApiProperty({ format: 'uuid' }) salesOrderId!: string
  @ApiProperty({ type: 'string' }) orderNo!: string
  @ApiProperty({ type: 'string' }) agreedTotalAmount!: string
  @ApiProperty({ type: 'string' }) depositDueAmount!: string
  @ApiProperty({ type: 'string' }) balanceDueAmount!: string
  @ApiProperty({ type: 'string' }) receivedAmount!: string
  @ApiProperty({ type: 'string' }) inFlightReceiptAmount!: string
  @ApiProperty({ type: 'string' }) billCodAmountTwd!: string
  @ApiProperty({ type: [SlhReconciliationSalesLineChangeDto] }) lineChanges!: SlhReconciliationSalesLineChangeDto[]
}

/** 挂起问题单：description 说明差异与后续处理方向。 */
export class SlhReconciliationIssueCreateDto {
  @ApiProperty({ enum: ISSUE_HELD_KIND_VALUES }) @IsIn(ISSUE_HELD_KIND_VALUES) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ type: 'string', maxLength: 1000 }) @IsString() @IsUnicodeCodePointLength(1, 1000) description!: string
}

/** 取消问题单：误报或已线下处理时使用，原因可选。 */
export class SlhReconciliationIssueCancelDto {
  @ApiPropertyOptional({ type: 'string', nullable: true, maxLength: 500 })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 500) reason?: string | null
}

/** 问题单列表筛选：状态与归因都可空，分页与批次列表一致。 */
export class SlhReconciliationIssueListQueryDto {
  @ApiPropertyOptional({ default: 1 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) page?: number
  @ApiPropertyOptional({ default: 20, maximum: 100 }) @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) pageSize?: number
  @ApiPropertyOptional({ enum: SlhReconciliationIssueStatusDto }) @IsOptional() @IsIn([SlhReconciliationIssueStatusDto.OPEN, SlhReconciliationIssueStatusDto.RESOLVED, SlhReconciliationIssueStatusDto.CANCELLED]) status?: SlhReconciliationIssueStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationIssueKindDto }) @IsOptional() @IsIn([SlhReconciliationIssueKindDto.LOADING_ITEM, SlhReconciliationIssueKindDto.SALES_AMOUNT, SlhReconciliationIssueKindDto.MATCHING, SlhReconciliationIssueKindDto.EXPLAINED, SlhReconciliationIssueKindDto.OTHER]) kind?: SlhReconciliationIssueKindDto
  @ApiPropertyOptional({ maxLength: 128, description: 'Matches issue description, batch number, bill number or sales order number.' })
  @IsOptional() @IsString() @IsUnicodeCodePointLength(1, 128) keyword?: string
}

/** 问题单列表行：带批次、账单、行号与订单号，便于跨批次跟踪与通知定位。 */
export class SlhReconciliationIssueListItemDto {
  @ApiProperty({ format: 'uuid' }) id!: string
  @ApiProperty({ enum: SlhReconciliationIssueKindDto }) kind!: SlhReconciliationIssueKindDto
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'string' }) description!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) resolution!: string | null
  @ApiProperty({ type: 'string' }) batchNo!: string
  @ApiProperty({ type: 'string' }) slhBillNo!: string
  @ApiProperty({ type: 'string' }) billName!: string
  @ApiProperty({ type: Number }) lineNumber!: number
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '匹配到的供装柜柜次名称；来源缺失时为 null。' }) containerBatchName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '账单行唛头；缺失时为 null。' }) shippingMarkText!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: 'string' }) createdByDisplayName!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) createdByAvatarUrl!: string | null
  @ApiProperty({ type: 'string' }) createdAt!: string
  @ApiPropertyOptional({ type: 'string', nullable: true }) resolvedByDisplayName!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) resolvedByAvatarUrl!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) resolvedAt!: string | null
}

/** 问题单状态计数：与当前关键词、归因筛选同口径，供状态切换器展示。 */
export class SlhReconciliationIssueStatusCountDto {
  @ApiProperty({ enum: SlhReconciliationIssueStatusDto }) status!: SlhReconciliationIssueStatusDto
  @ApiProperty({ type: 'integer', minimum: 0 }) count!: number
}

export class SlhReconciliationIssuePageDto {
  @ApiProperty({ type: [SlhReconciliationIssueListItemDto] }) items!: SlhReconciliationIssueListItemDto[]
  @ApiProperty() total!: number
  @ApiProperty() page!: number
  @ApiProperty() pageSize!: number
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
  @ApiPropertyOptional({ default: true, description: 'true 时只返回预检结果，不写资金/收款；省略时按 true 处理。' })
  @IsOptional() @IsBoolean() dryRun?: boolean
  @ApiPropertyOptional({ default: false, description: '确认作废已入账原行的代收回填收款（红字冲正）；批次含此类冲正时必填。' })
  @IsOptional() @IsBoolean() acknowledgePostedCodReversal?: boolean
}

/** 完成批次请求：含已入账代收冲正时必须显式确认。 */
export class SlhReconciliationBatchCompleteDto {
  @ApiPropertyOptional({ default: false, description: '确认作废已入账原行的代收回填收款（红字冲正）；批次含此类冲正时必填。' })
  @IsOptional() @IsBoolean() acknowledgePostedCodReversal?: boolean
}

/** 一个当前销售归属订单的部分入账结果。 */
export class SlhReconciliationPostGroupDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: [String] }) memberIds!: string[]
  @ApiProperty({ type: 'integer', minimum: 0 }) memberCount!: number
  @ApiProperty({ type: [String], description: '组内成员的装柜唛头，按账单行顺序去重；缺失时不出现。' }) shippingMarkTexts!: string[]
  @ApiProperty({ type: 'string', description: '组内有效结算金额合计（CNY，两位小数）。' }) settlementAmountCny!: string
  @ApiProperty({ enum: SlhReconciliationPostGroupStatusDto }) status!: SlhReconciliationPostGroupStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationPostSkipReasonDto, nullable: true }) reason!: SlhReconciliationPostSkipReasonDto | null
}

/** 部分入账结果：执行时若所有成员都已入账，autoCompleted 为 true 并同步完成批次。 */
export class SlhReconciliationPostReconciledResultDto {
  @ApiProperty({ format: 'uuid' }) batchId!: string
  @ApiProperty() dryRun!: boolean
  @ApiProperty({ type: [SlhReconciliationPostGroupDto] }) groups!: SlhReconciliationPostGroupDto[]
  @ApiProperty({ type: 'integer', minimum: 0 }) readyGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readyMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) postedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) postedMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) skippedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) skippedMemberCount!: number
  @ApiProperty({ description: '本次执行后所有成员均已入账，并已自动完成批次。' }) autoCompleted!: boolean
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
  @ApiPropertyOptional({ default: true, description: 'true 时只返回预检结果，不写结算记录；省略时按 true 处理。' })
  @IsOptional() @IsBoolean() dryRun?: boolean

  @ApiPropertyOptional({ type: 'string', nullable: true, pattern: SETTLEMENT_RATE_PATTERN.source, description: '系统汇率与账单内置汇率都缺失时的手动汇率，最多四位小数。' })
  @IsOptional() @IsString() @Matches(SETTLEMENT_RATE_PATTERN) manualRate?: string | null
}

/** 一个当前销售归属订单的自动核对结果。 */
export class SlhReconciliationAutoGroupDto {
  @ApiPropertyOptional({ type: 'string', format: 'uuid', nullable: true, description: '当前销售归属订单；来源缺失时为 null。' }) salesOrderId!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true }) salesOrderNo!: string | null
  @ApiProperty({ type: [String], description: '组内批次成员行 id，按批次行号顺序。' }) memberIds!: string[]
  @ApiProperty({ type: 'integer', minimum: 0 }) memberCount!: number
  @ApiProperty({ type: [String], description: '组内成员的装柜唛头，按账单行顺序去重；缺失时不出现。' }) shippingMarkTexts!: string[]
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '组内账单代收合计（TWD，两位小数）；无法计算时为 null。' }) billCodAmountTwd!: string | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '预期待收＝实际待收 − 在途表外收款（TWD，两位小数）；无法计算时为 null。' }) expectedOutstandingAmount!: string | null
  @ApiProperty({ enum: SlhReconciliationAutoGroupStatusDto }) status!: SlhReconciliationAutoGroupStatusDto
  @ApiPropertyOptional({ enum: SlhReconciliationAutoSkipReasonDto, nullable: true }) reason!: SlhReconciliationAutoSkipReasonDto | null
  @ApiProperty({ type: [String], description: '执行时写入的结算记录 id；预检与跳过的组为空数组。' }) settlementIds!: string[]
}

/** 自动对账结果：预检返回 READY/SKIPPED，执行返回 SETTLED/SKIPPED。 */
export class SlhReconciliationAutoReconcileResultDto {
  @ApiProperty({ format: 'uuid' }) batchId!: string
  @ApiProperty({ description: '本次请求是否为预检。' }) dryRun!: boolean
  @ApiPropertyOptional({ enum: SlhReconciliationSettlementRateSourceDto, nullable: true, description: '本批次采用的汇率来源；需要手动汇率且未提供时为 null。' })
  rateSource!: SlhReconciliationSettlementRateSourceDto | null
  @ApiPropertyOptional({ type: 'string', nullable: true, description: '本批次采用的汇率（四位小数）；未确定时为 null。' }) rate!: string | null
  @ApiProperty({ description: '系统汇率与账单内置汇率都缺失；需要前端收集 manualRate 后才能执行。' }) rateRequired!: boolean
  @ApiProperty({ type: [SlhReconciliationAutoGroupDto] }) groups!: SlhReconciliationAutoGroupDto[]
  @ApiProperty({ type: 'integer', minimum: 0 }) settledGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) settledMemberCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) skippedGroupCount!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) skippedMemberCount!: number
}
