import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'
import { Type } from 'class-transformer'
import { IsIn, IsInt, IsOptional, Max, Min } from 'class-validator'

import {
  SALES_ORDER_FUND_CHANGE_ACCOUNT_SUMMARIES,
  SALES_ORDER_FUND_CHANGE_CATEGORIES,
  SALES_ORDER_FUND_CHANGE_DIRECTIONS,
  SALES_ORDER_FUND_CHANGE_SOURCE_ROLES,
  type SalesOrderFundChangeAccountSummary,
  type SalesOrderFundChangeCategory,
  type SalesOrderFundChangeDirection,
  type SalesOrderFundChangeSourceRole,
} from '../sales-order-fund-change.logic'

export const SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS = [
  'ALL',
  ...SALES_ORDER_FUND_CHANGE_CATEGORIES,
] as const
export type SalesOrderFundChangeCategoryFilter = typeof SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS[number]

export const SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS = ['ALL', 'IN', 'OUT'] as const
export type SalesOrderFundChangeDirectionFilter = typeof SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS[number]

export class SalesOrderFundChangeListQueryDto {
  @ApiPropertyOptional({ default: 1, minimum: 1, description: '页码，从 1 开始。', example: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number

  @ApiPropertyOptional({ default: 20, minimum: 1, maximum: 100, description: '每页返回条数。', example: 20 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number

  @ApiPropertyOptional({ enum: SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS, default: 'ALL', description: '分类。可选值：ALL=全部；RECEIPT=收款；PURCHASE=采购；PACKAGING=包装；STORAGE=寄仓；SLH_SETTLEMENT=顺联航结算；SEA_EXPRESS=海运快运；INVOICE_COST=开发票成本；OTHER=其他。', example: 'ALL' })
  @IsOptional()
  @IsIn(SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS)
  category?: SalesOrderFundChangeCategoryFilter

  @ApiPropertyOptional({ enum: SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS, default: 'ALL', description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' })
  @IsOptional()
  @IsIn(SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS)
  direction?: SalesOrderFundChangeDirectionFilter
}

export class SalesOrderFundChangeSourceLinkDto {
  @ApiProperty({ type: 'string', description: '业务类别。', example: '示例文本' }) readonly kind!: string
  @ApiProperty({ type: 'string', description: '记录唯一标识（UUID）。', example: '示例文本' }) readonly id!: string
}

export class SalesOrderFundChangeSourceDetailDto {
  @ApiProperty({ type: 'string', description: '展示名称或标签。', example: '示例文本' }) readonly label!: string
  @ApiProperty({ type: 'string', description: '字段值。', example: '示例文本' }) readonly value!: string
}

export class SalesOrderFundChangeSourceDto {
  @ApiProperty({ type: 'string', description: '标题。', example: '示例文本' }) readonly headline!: string
  @ApiProperty({ type: 'string', nullable: true, description: '主题名称。', example: '示例名称' }) readonly subjectName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '操作标签。', example: '示例文本' }) readonly actionLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '单据编号。', example: 'EXAMPLE-001' }) readonly documentNo!: string | null
  @ApiProperty({ type: () => SalesOrderFundChangeSourceLinkDto, nullable: true, description: '关联。' })
  readonly link!: SalesOrderFundChangeSourceLinkDto | null
  @ApiProperty({ type: () => [SalesOrderFundChangeSourceDetailDto], description: '详情。' })
  readonly details!: readonly SalesOrderFundChangeSourceDetailDto[]
}

export class SalesOrderFundChangeEntryDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '条目标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly entryId!: string
  @ApiProperty({ type: 'integer', description: '行编号。', example: 1 }) readonly lineNo!: number
  @ApiProperty({ enum: ['USER', 'COMPANY'], description: '账户目标。可选值：USER=用户；COMPANY=公司。', example: 'USER' }) readonly accountTarget!: 'USER' | 'COMPANY'
  @ApiProperty({ type: 'string', nullable: true, description: '账户显示名称。', example: '示例名称' }) readonly accountDisplayName!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '账户头像地址。', example: '/api/example/content' }) readonly accountAvatarUrl!: string | null
  @ApiProperty({ enum: ['CREDIT', 'DEBIT'], description: '方向。可选值：CREDIT=CREDIT；DEBIT=DEBIT。', example: 'CREDIT' }) readonly direction!: 'CREDIT' | 'DEBIT'
  @ApiProperty({ type: 'string', description: '金额。', example: '3680.00' }) readonly amount!: string
}

export class SalesOrderFundChangeItemDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '批次标识。', example: '00000000-0000-4000-8000-000000000001' }) readonly batchId!: string
  @ApiProperty({ type: 'string', description: '批次编号。', example: 'BATCH/20261201-01' }) readonly batchNo!: string
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_CATEGORIES, description: '分类。可选值：RECEIPT=收款；PURCHASE=采购；PACKAGING=包装；STORAGE=寄仓；SLH_SETTLEMENT=顺联航结算；SEA_EXPRESS=海运快运；INVOICE_COST=开发票成本；OTHER=其他。', example: 'RECEIPT' })
  readonly category!: SalesOrderFundChangeCategory
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_SOURCE_ROLES, description: '来源角色。可选值：CURRENT_ORDER=当前订单；ORIGIN_ORDER=来源订单；COMPANY=公司；GENERAL=GENERAL。', example: 'CURRENT_ORDER' })
  readonly sourceRole!: SalesOrderFundChangeSourceRole
  @ApiProperty({ type: 'string', description: '汇总。', example: '示例文本' }) readonly summary!: string
  @ApiProperty({ type: 'string', nullable: true, description: '业务编号。', example: 'EXAMPLE-001' }) readonly businessNo!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '已入账时间。', example: '2026-12-01T08:00:00.000Z' }) readonly postedAt!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '业务发生时间。', example: '2026-12-01T08:00:00.000Z' }) readonly businessOccurredAt!: string
  @ApiProperty({ type: 'string', description: '有符号 CNY 金额，正数入账、负数出账。', example: '3680.00' })
  readonly signedAmountCny!: string
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_DIRECTIONS, description: '方向。可选值：IN=入；OUT=OUT；NONE=NONE。', example: 'IN' })
  readonly direction!: SalesOrderFundChangeDirection
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_ACCOUNT_SUMMARIES, description: '账户汇总。可选值：CURRENT_ISSUER=当前出单人；COMPANY_ONLY=公司仅；CURRENT_AND_COMPANY=当前公司；OTHER_ACCOUNT=其他账户。', example: 'CURRENT_ISSUER' })
  readonly accountSummary!: SalesOrderFundChangeAccountSummary
  @ApiProperty({ enum: ['NONE', 'REVERSED', 'REVERSAL'], description: '冲正状态。可选值：NONE=NONE；REVERSED=已冲正；REVERSAL=冲正。', example: 'NONE' })
  readonly reversalStatus!: 'NONE' | 'REVERSED' | 'REVERSAL'
  @ApiProperty({ type: 'string', nullable: true, description: '冲正原因。', example: '示例原因' }) readonly reversalReason!: string | null
  @ApiProperty({ type: () => SalesOrderFundChangeSourceDto, nullable: true, description: '数据来源。' })
  readonly source!: SalesOrderFundChangeSourceDto | null
  @ApiProperty({ type: () => [SalesOrderFundChangeEntryDto], description: '条目。' })
  readonly entries!: readonly SalesOrderFundChangeEntryDto[]
  @ApiProperty({ type: 'string', nullable: true, description: '说明。', example: '示例文本' }) readonly note!: string | null
}

export class SalesOrderFundChangeSideTotalsDto {
  @ApiProperty({ type: 'string', description: '流入人民币。', example: '示例文本' }) readonly inflowCny!: string
  @ApiProperty({ type: 'string', description: '流出人民币。', example: '示例文本' }) readonly outflowCny!: string
  @ApiProperty({ type: 'string', description: '净额人民币。', example: '示例文本' }) readonly netCny!: string
}

export class SalesOrderFundChangePersonalTotalsDto extends SalesOrderFundChangeSideTotalsDto {
  @ApiProperty({ description: '是否存在本单出单人 USER 分录。', example: true })
  readonly hasEntries!: boolean
}

export class SalesOrderFundChangeTotalsDto {
  @ApiProperty({ type: () => SalesOrderFundChangeSideTotalsDto, description: '全部批次分录合计，含公司及其他账户。' })
  readonly business!: SalesOrderFundChangeSideTotalsDto
  @ApiProperty({ type: () => SalesOrderFundChangePersonalTotalsDto, description: '仅本单出单人 USER 分录。' })
  readonly personal!: SalesOrderFundChangePersonalTotalsDto
}

export class SalesOrderFundChangeSharedPurchaseReferenceDto {
  @ApiProperty({ type: 'string', description: '采购单号。', example: 'PO/20261201-0001' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string', description: '已付金额人民币。', example: '3680.00' }) readonly paidAmountCny!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '付款数量。', example: 1 }) readonly paymentCount!: number
  @ApiProperty({ type: 'string', format: 'date-time', description: '最新已付时间。', example: '2026-12-01T08:00:00.000Z' }) readonly latestPaidAt!: string
}

export class SalesOrderFundChangeOriginTransferReferenceDto {
  @ApiProperty({ type: 'string', description: '出单人显示名称。', example: '示例名称' }) readonly issuerDisplayName!: string
  @ApiProperty({ type: 'string', description: '金额人民币。', example: '3680.00' }) readonly amountCny!: string
  @ApiProperty({ type: 'integer', minimum: 1, description: '数量。', example: 1 }) readonly count!: number
}

export class SalesOrderFundChangeReferencesDto {
  @ApiProperty({ type: () => [SalesOrderFundChangeSharedPurchaseReferenceDto], description: '共享采购。' })
  readonly sharedPurchases!: readonly SalesOrderFundChangeSharedPurchaseReferenceDto[]
  @ApiProperty({ type: () => [SalesOrderFundChangeOriginTransferReferenceDto], description: '来源调拨。' })
  readonly originTransfers!: readonly SalesOrderFundChangeOriginTransferReferenceDto[]
}

export class SalesOrderFundChangeCategoryCountsDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '收款。', example: 1 }) readonly RECEIPT!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '采购。', example: 1 }) readonly PURCHASE!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '包装。', example: 1 }) readonly PACKAGING!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '寄仓。', example: 1 }) readonly STORAGE!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '顺联航结算。', example: 1 }) readonly SLH_SETTLEMENT!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '海运快运。', example: 1 }) readonly SEA_EXPRESS!: number
  @ApiPropertyOptional({ type: 'integer', minimum: 0, description: '开发票成本。', example: 1 }) readonly INVOICE_COST?: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '其他。', example: 1 }) readonly OTHER!: number
}

export class SalesOrderFundChangePageDto {
  @ApiProperty({ type: () => [SalesOrderFundChangeItemDto], description: '当前页数据列表。' })
  readonly items!: readonly SalesOrderFundChangeItemDto[]
  @ApiProperty({ type: 'integer', minimum: 1 , description: '页码，从 1 开始。', example: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', minimum: 1 , description: '每页返回条数。', example: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '当前筛选下的批次数。', example: 1 })
  readonly total!: number
  @ApiProperty({ type: () => SalesOrderFundChangeTotalsDto })
  readonly totals!: SalesOrderFundChangeTotalsDto
  @ApiProperty({ type: () => SalesOrderFundChangeCategoryCountsDto, description: '全量批次按类别计数，不受当前筛选影响。' })
  readonly categoryCounts!: SalesOrderFundChangeCategoryCountsDto
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_CATEGORIES, isArray: true, description: '因缺少源域权限而未展示的类别。', example: ["RECEIPT"] })
  readonly hiddenCategories!: readonly SalesOrderFundChangeCategory[]
  @ApiProperty({ type: () => SalesOrderFundChangeReferencesDto })
  readonly references!: SalesOrderFundChangeReferencesDto
}
