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
  @ApiPropertyOptional({ default: 1, minimum: 1 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number

  @ApiPropertyOptional({ default: 20, minimum: 1, maximum: 100 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  pageSize?: number

  @ApiPropertyOptional({ enum: SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS, default: 'ALL' })
  @IsOptional()
  @IsIn(SALES_ORDER_FUND_CHANGE_CATEGORY_FILTERS)
  category?: SalesOrderFundChangeCategoryFilter

  @ApiPropertyOptional({ enum: SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS, default: 'ALL' })
  @IsOptional()
  @IsIn(SALES_ORDER_FUND_CHANGE_DIRECTION_FILTERS)
  direction?: SalesOrderFundChangeDirectionFilter
}

export class SalesOrderFundChangeSourceLinkDto {
  @ApiProperty({ type: 'string' }) readonly kind!: string
  @ApiProperty({ type: 'string' }) readonly id!: string
}

export class SalesOrderFundChangeSourceDetailDto {
  @ApiProperty({ type: 'string' }) readonly label!: string
  @ApiProperty({ type: 'string' }) readonly value!: string
}

export class SalesOrderFundChangeSourceDto {
  @ApiProperty({ type: 'string' }) readonly headline!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly subjectName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly actionLabel!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly documentNo!: string | null
  @ApiProperty({ type: () => SalesOrderFundChangeSourceLinkDto, nullable: true })
  readonly link!: SalesOrderFundChangeSourceLinkDto | null
  @ApiProperty({ type: () => [SalesOrderFundChangeSourceDetailDto] })
  readonly details!: readonly SalesOrderFundChangeSourceDetailDto[]
}

export class SalesOrderFundChangeEntryDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly entryId!: string
  @ApiProperty({ type: 'integer' }) readonly lineNo!: number
  @ApiProperty({ enum: ['USER', 'COMPANY'] }) readonly accountTarget!: 'USER' | 'COMPANY'
  @ApiProperty({ type: 'string', nullable: true }) readonly accountDisplayName!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly accountAvatarUrl!: string | null
  @ApiProperty({ enum: ['CREDIT', 'DEBIT'] }) readonly direction!: 'CREDIT' | 'DEBIT'
  @ApiProperty({ type: 'string' }) readonly amount!: string
}

export class SalesOrderFundChangeItemDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly batchId!: string
  @ApiProperty({ type: 'string' }) readonly batchNo!: string
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_CATEGORIES })
  readonly category!: SalesOrderFundChangeCategory
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_SOURCE_ROLES })
  readonly sourceRole!: SalesOrderFundChangeSourceRole
  @ApiProperty({ type: 'string' }) readonly summary!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly businessNo!: string | null
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly postedAt!: string
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly businessOccurredAt!: string
  @ApiProperty({ type: 'string', description: '有符号 CNY 金额，正数入账、负数出账。' })
  readonly signedAmountCny!: string
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_DIRECTIONS })
  readonly direction!: SalesOrderFundChangeDirection
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_ACCOUNT_SUMMARIES })
  readonly accountSummary!: SalesOrderFundChangeAccountSummary
  @ApiProperty({ enum: ['NONE', 'REVERSED', 'REVERSAL'] })
  readonly reversalStatus!: 'NONE' | 'REVERSED' | 'REVERSAL'
  @ApiProperty({ type: 'string', nullable: true }) readonly reversalReason!: string | null
  @ApiProperty({ type: () => SalesOrderFundChangeSourceDto, nullable: true })
  readonly source!: SalesOrderFundChangeSourceDto | null
  @ApiProperty({ type: () => [SalesOrderFundChangeEntryDto] })
  readonly entries!: readonly SalesOrderFundChangeEntryDto[]
  @ApiProperty({ type: 'string', nullable: true }) readonly note!: string | null
}

export class SalesOrderFundChangeSideTotalsDto {
  @ApiProperty({ type: 'string' }) readonly inflowCny!: string
  @ApiProperty({ type: 'string' }) readonly outflowCny!: string
  @ApiProperty({ type: 'string' }) readonly netCny!: string
}

export class SalesOrderFundChangePersonalTotalsDto extends SalesOrderFundChangeSideTotalsDto {
  @ApiProperty({ description: '是否存在本单出单人 USER 分录。' })
  readonly hasEntries!: boolean
}

export class SalesOrderFundChangeTotalsDto {
  @ApiProperty({ type: () => SalesOrderFundChangeSideTotalsDto, description: '全部批次分录合计，含公司及其他账户。' })
  readonly business!: SalesOrderFundChangeSideTotalsDto
  @ApiProperty({ type: () => SalesOrderFundChangePersonalTotalsDto, description: '仅本单出单人 USER 分录。' })
  readonly personal!: SalesOrderFundChangePersonalTotalsDto
}

export class SalesOrderFundChangeSharedPurchaseReferenceDto {
  @ApiProperty({ type: 'string' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string' }) readonly paidAmountCny!: string
  @ApiProperty({ type: 'integer', minimum: 1 }) readonly paymentCount!: number
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly latestPaidAt!: string
}

export class SalesOrderFundChangeOriginTransferReferenceDto {
  @ApiProperty({ type: 'string' }) readonly issuerDisplayName!: string
  @ApiProperty({ type: 'string' }) readonly amountCny!: string
  @ApiProperty({ type: 'integer', minimum: 1 }) readonly count!: number
}

export class SalesOrderFundChangeReferencesDto {
  @ApiProperty({ type: () => [SalesOrderFundChangeSharedPurchaseReferenceDto] })
  readonly sharedPurchases!: readonly SalesOrderFundChangeSharedPurchaseReferenceDto[]
  @ApiProperty({ type: () => [SalesOrderFundChangeOriginTransferReferenceDto] })
  readonly originTransfers!: readonly SalesOrderFundChangeOriginTransferReferenceDto[]
}

export class SalesOrderFundChangeCategoryCountsDto {
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly RECEIPT!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly PURCHASE!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly PACKAGING!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly STORAGE!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly SLH_SETTLEMENT!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly SEA_EXPRESS!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly OTHER!: number
}

export class SalesOrderFundChangePageDto {
  @ApiProperty({ type: () => [SalesOrderFundChangeItemDto] })
  readonly items!: readonly SalesOrderFundChangeItemDto[]
  @ApiProperty({ type: 'integer', minimum: 1 }) readonly page!: number
  @ApiProperty({ type: 'integer', minimum: 1 }) readonly pageSize!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '当前筛选下的批次数。' })
  readonly total!: number
  @ApiProperty({ type: () => SalesOrderFundChangeTotalsDto })
  readonly totals!: SalesOrderFundChangeTotalsDto
  @ApiProperty({ type: () => SalesOrderFundChangeCategoryCountsDto, description: '全量批次按类别计数，不受当前筛选影响。' })
  readonly categoryCounts!: SalesOrderFundChangeCategoryCountsDto
  @ApiProperty({ enum: SALES_ORDER_FUND_CHANGE_CATEGORIES, isArray: true, description: '因缺少源域权限而未展示的类别。' })
  readonly hiddenCategories!: readonly SalesOrderFundChangeCategory[]
  @ApiProperty({ type: () => SalesOrderFundChangeReferencesDto })
  readonly references!: SalesOrderFundChangeReferencesDto
}
