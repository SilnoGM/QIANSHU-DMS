import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger'

export const SALES_ORDER_CLOSEOUT_PAYMENT_ORIGINS = [
  'LEGACY',
  'REVIEWED',
  'COD_SETTLEMENT',
  'SEA_EXPRESS_COD_SETTLEMENT',
] as const

export const SALES_ORDER_CLOSEOUT_PACKAGING_STATUSES = [
  'PENDING_PAYMENT',
  'PAID',
  'CANCELLED',
] as const

export const SALES_ORDER_CLOSEOUT_SETTLEMENT_STATUSES = [
  'ACTIVE',
  'SUPERSEDED',
] as const

export const SALES_ORDER_CLOSEOUT_RATE_SOURCES = [
  'SYSTEM',
  'EMBEDDED',
  'MANUAL',
] as const

/** 折算不可用或采用特殊取值时的原因码；前端按码展示文案。 */
export const SALES_ORDER_CLOSEOUT_RATE_NOTES = [
  'COD_WEIGHTED',
  'LATEST_SETTLEMENT',
  'MIXED_RATE_SOURCE',
  'NO_SETTLEMENT_RATE',
  'NON_TWD_ORDER',
] as const

export class SalesOrderCloseoutActorDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly avatarUrl!: string | null
}

export class SalesOrderCloseoutOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date' }) readonly orderDate!: string
  @ApiProperty({ enum: ['TWD', 'MYR'] }) readonly currencyCode!: string
  @ApiProperty({ type: 'string' }) readonly customerName!: string
  @ApiProperty({ type: () => SalesOrderCloseoutActorDto }) readonly issuer!: SalesOrderCloseoutActorDto
  @ApiProperty({ enum: ['DRAFT', 'CONFIRMED', 'PENDING_RECONCILIATION', 'COMPLETED', 'CANCELLED', 'TERMINATED'] })
  readonly orderStatus!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true })
  readonly completedAt!: string | null
}

export class SalesOrderCloseoutSalesDto {
  @ApiProperty({ type: 'string' }) readonly standardSubtotalAmount!: string
  @ApiProperty({ type: 'string' }) readonly lineSubtotalAmount!: string
  @ApiProperty({ type: 'string' }) readonly agreedTotalAmount!: string
  @ApiProperty({ type: 'string' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string' }) readonly outstandingAmount!: string
}

export class SalesOrderCloseoutPurchaseOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string' }) readonly orderNo!: string
  @ApiProperty({ enum: ['SALES_LINKED', 'STOCK'] }) readonly purchaseType!: string
  @ApiProperty({ enum: ['PENDING_REVIEW', 'CONFIRMED', 'COMPLETED', 'CANCELLED'] }) readonly orderStatus!: string
  @ApiProperty({ enum: ['UNPAID', 'PARTIALLY_PAID', 'PAID'] }) readonly paymentStatus!: string
  @ApiProperty({ type: 'string', description: '整单采购总额（CNY），不是本单分摊额。' })
  readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '整单有效采购付款合计（CNY），不是本单分摊额。' })
  readonly paidAmount!: string
  @ApiProperty({ type: 'string', description: '整单未付（CNY），不是本单分摊额。' })
  readonly outstandingAmount!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '当前归属本单的有效货件数。' })
  readonly ownedShipmentCount!: number
  @ApiProperty({ type: 'string', description: '当前归属本单的货件采购成本合计（CNY）。' })
  readonly ownedCostAmount!: string
}

export class SalesOrderCloseoutShipmentDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly purchaseOrderId!: string
  @ApiProperty({ type: 'string' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string', nullable: true, description: '缺少采购行分配时为 null，不按 0 计。' })
  readonly costAmount!: string | null
}

export class SalesOrderCloseoutPurchaseTotalsDto {
  @ApiProperty({ type: 'string', description: '本单货件采购成本合计（CNY）。' })
  readonly ownedCostAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单总额合计（CNY），仅供付款跟进。' })
  readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单已付合计（CNY），仅供付款跟进。' })
  readonly paidAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单未付合计（CNY），仅供付款跟进。' })
  readonly outstandingAmount!: string
}

export class SalesOrderCloseoutPackagingCostDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string' }) readonly packagingTypeName!: string
  @ApiProperty({ type: 'string', description: 'CNY 金额。' }) readonly amount!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_PACKAGING_STATUSES }) readonly status!: string
}

export class SalesOrderCloseoutPackagingTotalsDto {
  @ApiProperty({ type: 'string' }) readonly amount!: string
  @ApiProperty({ type: 'string', description: '待付款金额（PENDING_PAYMENT）。' })
  readonly pendingAmount!: string
}

export class SalesOrderCloseoutPurchasesDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutPurchaseOrderDto] })
  readonly orders!: readonly SalesOrderCloseoutPurchaseOrderDto[]
  @ApiProperty({ type: () => [SalesOrderCloseoutShipmentDto] })
  readonly shipments!: readonly SalesOrderCloseoutShipmentDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutPurchaseTotalsDto })
  readonly totals!: SalesOrderCloseoutPurchaseTotalsDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '缺少采购行分配、成本不可用的货件数。' })
  readonly costIncompleteShipmentCount!: number
  @ApiProperty({ type: () => [SalesOrderCloseoutPackagingCostDto] })
  readonly packagingCosts!: readonly SalesOrderCloseoutPackagingCostDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutPackagingTotalsDto })
  readonly packagingTotals!: SalesOrderCloseoutPackagingTotalsDto
}

export class SalesOrderCloseoutPaymentDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ enum: ['DEPOSIT', 'PROGRESS', 'INVOICE_TAX', 'BALANCE', 'OTHER', 'COD_BALANCE'] })
  readonly paymentType!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_PAYMENT_ORIGINS }) readonly origin!: string
  @ApiProperty({ type: 'string', description: '订单币种金额。' }) readonly amount!: string
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly receivedAt!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly paymentMethod!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly remark!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true }) readonly voidedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly voidReason!: string | null
}

export class SalesOrderCloseoutReceiptStatusCountsDto {
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly PENDING_REVIEW!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly PENDING_CONFIRM!: number
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly PENDING_POSTING!: number
}

export class SalesOrderCloseoutReceiptsDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutPaymentDto] })
  readonly payments!: readonly SalesOrderCloseoutPaymentDto[]
  @ApiProperty({ type: 'string' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string' }) readonly outstandingAmount!: string
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly inFlightCount!: number
  @ApiProperty({ type: 'string', description: '三态在途收款申请金额合计（订单币种）。' })
  readonly inFlightAmount!: string
  @ApiProperty({ type: () => SalesOrderCloseoutReceiptStatusCountsDto })
  readonly inFlightStatusCounts!: SalesOrderCloseoutReceiptStatusCountsDto
}

export class SalesOrderCloseoutSettlementDto {
  @ApiProperty({ type: 'string', format: 'uuid' }) readonly id!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_SETTLEMENT_STATUSES }) readonly status!: string
  @ApiProperty({ type: 'string' }) readonly slhBillNo!: string
  @ApiProperty({ type: 'string' }) readonly containerBatchNo!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly ntdSurchargeAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly payableAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly settlementAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '整单销售总额快照；展示用，不可横向求和。' })
  readonly salesAmount!: string | null
  @ApiProperty({ type: 'string' }) readonly salesCurrency!: string
  @ApiProperty({ type: 'string', nullable: true }) readonly paymentFeeAmountCny!: string | null
  @ApiProperty({ type: 'string' }) readonly foreignUnitsPerCny!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_SOURCES }) readonly rateSource!: string
  @ApiProperty({ type: 'string', format: 'date-time' }) readonly createdAt!: string
}

export class SalesOrderCloseoutSettlementTotalsDto {
  @ApiProperty({ type: 'string' }) readonly codAmountTwd!: string
  @ApiProperty({ type: 'string' }) readonly ntdSurchargeAmountTwd!: string
  @ApiProperty({ type: 'string' }) readonly payableAmountCny!: string
  @ApiProperty({ type: 'string' }) readonly settlementAmountCny!: string
}

export class SalesOrderCloseoutNtdAttributionIssuerDto {
  @ApiProperty({ type: 'string' }) readonly displayName!: string
  @ApiProperty({ type: 'string' }) readonly amountTwd!: string
}

export class SalesOrderCloseoutNtdAttributionDto {
  @ApiProperty({ type: 'string', description: '整行 NTD 杂费合计（TWD），等于父级合计。' })
  readonly totalTwd!: string
  @ApiProperty({ type: 'string', description: '本单承担（TWD）。' })
  readonly currentTwd!: string
  @ApiProperty({ type: 'string', description: '原单承担（TWD），对当前单是应转出。' })
  readonly originTwd!: string
  @ApiProperty({ type: 'string', description: '公司承担（TWD）。' })
  readonly companyTwd!: string
  @ApiProperty({ type: 'string', description: '无分摊快照或快照残差的未分摊金额（TWD）。' })
  readonly legacyTwd!: string
  @ApiProperty({ type: 'string', nullable: true, description: '整行 NTD 按结算汇率折算的 CNY；不可折算时为 null。' })
  readonly totalCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly currentCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly originCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly companyCny!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly legacyCny!: string | null
  @ApiProperty({ type: () => [SalesOrderCloseoutNtdAttributionIssuerDto], description: '原单出单人维度的 NTD 合计。' })
  readonly originIssuers!: readonly SalesOrderCloseoutNtdAttributionIssuerDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '无快照或存在归属残差的有效结算行数。' })
  readonly legacyCount!: number
}

export class SalesOrderCloseoutSettlementAmountAttributionDto {
  @ApiProperty({ type: 'string', description: '整行结算金额（CNY），等于父级合计。' })
  readonly totalCny!: string
  @ApiProperty({ type: 'string', description: '本单应入账（CNY）。' })
  readonly currentCny!: string
  @ApiProperty({ type: 'string', description: '原单应转出（CNY），负数表示从本单转出。' })
  readonly originCny!: string
  @ApiProperty({ type: 'string', description: '公司承担（CNY）。' })
  readonly companyCny!: string
  @ApiProperty({ type: 'string', description: '未分摊旧记录金额（CNY）。' })
  readonly legacyCny!: string
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly legacyCount!: number
}

export class SalesOrderCloseoutSettlementsAttributionDto {
  @ApiProperty({ type: () => SalesOrderCloseoutNtdAttributionDto })
  readonly ntd!: SalesOrderCloseoutNtdAttributionDto
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementAmountAttributionDto })
  readonly settlementAmount!: SalesOrderCloseoutSettlementAmountAttributionDto
}

export class SalesOrderCloseoutSettlementsDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutSettlementDto] })
  readonly items!: readonly SalesOrderCloseoutSettlementDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementTotalsDto, description: '仅累计 ACTIVE 行，保持整行/父级口径。' })
  readonly totals!: SalesOrderCloseoutSettlementTotalsDto
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementsAttributionDto, description: '按入账分摊快照给出的归属提示；不参与毛利计算。' })
  readonly attribution!: SalesOrderCloseoutSettlementsAttributionDto
  @ApiProperty({ type: 'integer', minimum: 0 }) readonly supersededCount!: number
  @ApiProperty({ type: 'string', description: '整单只计提一次的金流费（CNY）；不可与逐行费用相加。' })
  readonly paymentFeeOnceCny!: string
}

export class SalesOrderCloseoutProfitDto {
  @ApiProperty({ type: 'boolean', description: '是否具备折算与核算条件（台币单且有有效结算汇率）。' })
  readonly convertible!: boolean
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_NOTES, nullable: true })
  readonly rateNote!: string | null
  @ApiProperty({ type: 'string', nullable: true }) readonly rate!: string | null
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_SOURCES, nullable: true })
  readonly rateSource!: string | null
  @ApiProperty({ type: 'string' }) readonly revenueCny!: string
  @ApiProperty({ type: 'string' }) readonly purchaseCostCny!: string
  @ApiProperty({ type: 'string' }) readonly packagingCostCny!: string
  @ApiProperty({ type: 'string' }) readonly freightPayableCny!: string
  @ApiProperty({ type: 'string' }) readonly ntdSurchargeCny!: string
  @ApiProperty({ type: 'string', description: '整单只计提一次的金流费（CNY）。' })
  readonly paymentFeeCny!: string
  @ApiProperty({ type: 'string' }) readonly grossProfitCny!: string
  @ApiProperty({
    type: 'string',
    nullable: true,
    description: '毛利率＝毛利 ÷ 收入，百分数两位小数；收入折算后为 0.00 时不提供。',
  })
  readonly grossMarginPercent!: string | null
  @ApiProperty({ type: 'boolean', description: '存在缺少采购行分配的货件，采购成本可能低估。' })
  readonly purchaseCostIncomplete!: boolean
}

export class SalesOrderCloseoutDto {
  @ApiProperty({ type: () => SalesOrderCloseoutOrderDto }) readonly order!: SalesOrderCloseoutOrderDto
  @ApiProperty({ type: () => SalesOrderCloseoutSalesDto }) readonly sales!: SalesOrderCloseoutSalesDto
  @ApiPropertyOptional({ type: () => SalesOrderCloseoutPurchasesDto, description: '调用者缺少采购读取权限时不返回。' })
  readonly purchases?: SalesOrderCloseoutPurchasesDto
  @ApiProperty({ type: () => SalesOrderCloseoutReceiptsDto }) readonly receipts!: SalesOrderCloseoutReceiptsDto
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementsDto })
  readonly settlements!: SalesOrderCloseoutSettlementsDto
  @ApiPropertyOptional({ type: () => SalesOrderCloseoutProfitDto, description: '缺少采购权限或不可折算时不返回。' })
  readonly closeout?: SalesOrderCloseoutProfitDto
}
