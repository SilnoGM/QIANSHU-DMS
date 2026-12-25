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

export const SALES_ORDER_CLOSEOUT_INVOICE_STATUSES = [
  'PENDING_REVIEW',
  'RETURNED',
  'NOTIFIED',
  'ISSUED',
  'SETTLED',
  'CANCELLED',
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
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', nullable: true, description: '头像访问地址。', example: '/api/example/avatar' }) readonly avatarUrl!: string | null
}

export class SalesOrderCloseoutOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ type: 'string', format: 'date', description: '下单日期，YYYY-MM-DD。', example: '2026-12-01' }) readonly orderDate!: string
  @ApiProperty({ enum: ['TWD', 'MYR'], description: '币种编码。可选值：TWD=新台币；MYR=马来西亚林吉特。', example: 'TWD' }) readonly currencyCode!: string
  @ApiProperty({ type: 'string', description: '客户名称。', example: '示例客户' }) readonly customerName!: string
  @ApiProperty({ type: () => SalesOrderCloseoutActorDto }) readonly issuer!: SalesOrderCloseoutActorDto
  @ApiProperty({ enum: ['DRAFT', 'CONFIRMED', 'PENDING_RECONCILIATION', 'COMPLETED', 'CANCELLED', 'TERMINATED'], description: '订单状态。可选值：DRAFT=草稿；CONFIRMED=已确认；PENDING_RECONCILIATION=待处理对账；COMPLETED=已完成；CANCELLED=已取消；TERMINATED=TERMINATED。', example: 'DRAFT' })
  readonly orderStatus!: string
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '已完成时间。', example: '2026-12-01T08:00:00.000Z' })
  readonly completedAt!: string | null
}

export class SalesOrderCloseoutSalesDto {
  @ApiProperty({ type: 'string', description: '标准小计金额。', example: '3680.00' }) readonly standardSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '行小计金额。', example: '3680.00' }) readonly lineSubtotalAmount!: string
  @ApiProperty({ type: 'string', description: '约定合计金额。', example: '3680.00' }) readonly agreedTotalAmount!: string
  @ApiProperty({ type: 'string', description: '定金应付金额。', example: '3680.00' }) readonly depositDueAmount!: string
  @ApiProperty({ type: 'string', description: '余额应付金额。', example: '3680.00' }) readonly balanceDueAmount!: string
  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' }) readonly outstandingAmount!: string
}

export class SalesOrderCloseoutPurchaseOrderDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '订单编号。', example: 'SO/20261201-0001' }) readonly orderNo!: string
  @ApiProperty({ enum: ['SALES_LINKED', 'STOCK'], description: '采购类型。可选值：SALES_LINKED=销售；STOCK=现货。', example: 'SALES_LINKED' }) readonly purchaseType!: string
  @ApiProperty({ enum: ['PENDING_REVIEW', 'CONFIRMED', 'COMPLETED', 'CANCELLED'], description: '订单状态。可选值：PENDING_REVIEW=待处理审核；CONFIRMED=已确认；COMPLETED=已完成；CANCELLED=已取消。', example: 'PENDING_REVIEW' }) readonly orderStatus!: string
  @ApiProperty({ enum: ['UNPAID', 'PARTIALLY_PAID', 'PAID'], description: '付款状态。可选值：UNPAID=UNPAID；PARTIALLY_PAID=已付；PAID=已付。', example: 'UNPAID' }) readonly paymentStatus!: string
  @ApiProperty({ type: 'string', description: '整单采购总额（CNY），不是本单分摊额。', example: '3680.00' })
  readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '整单有效采购付款合计（CNY），不是本单分摊额。', example: '3680.00' })
  readonly paidAmount!: string
  @ApiProperty({ type: 'string', description: '整单未付（CNY），不是本单分摊额。', example: '3680.00' })
  readonly outstandingAmount!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '当前归属本单的有效货件数。', example: 1 })
  readonly ownedShipmentCount!: number
  @ApiProperty({ type: 'string', description: '当前归属本单的货件采购成本合计（CNY）。', example: '3680.00' })
  readonly ownedCostAmount!: string
}

export class SalesOrderCloseoutShipmentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', format: 'uuid', description: '采购订单唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly purchaseOrderId!: string
  @ApiProperty({ type: 'string', description: '采购单号。', example: 'PO/20261201-0001' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string', nullable: true, description: '缺少采购行分配时为 null，不按 0 计。', example: '3680.00' })
  readonly costAmount!: string | null
}

export class SalesOrderCloseoutPurchaseTotalsDto {
  @ApiProperty({ type: 'string', description: '本单货件采购成本合计（CNY）。', example: '3680.00' })
  readonly ownedCostAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单总额合计（CNY），仅供付款跟进。', example: '3680.00' })
  readonly purchaseTotalAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单已付合计（CNY），仅供付款跟进。', example: '3680.00' })
  readonly paidAmount!: string
  @ApiProperty({ type: 'string', description: '所属采购单整单未付合计（CNY），仅供付款跟进。', example: '3680.00' })
  readonly outstandingAmount!: string
}

export class SalesOrderCloseoutPackagingCostDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', description: '包装类型名称。', example: '示例名称' }) readonly packagingTypeName!: string
  @ApiProperty({ type: 'string', description: 'CNY 金额。', example: '3680.00' }) readonly amount!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_PACKAGING_STATUSES, description: '当前状态。可选值：PENDING_PAYMENT=待处理付款；PAID=已付；CANCELLED=已取消。', example: 'PENDING_PAYMENT' }) readonly status!: string
}

export class SalesOrderCloseoutPackagingTotalsDto {
  @ApiProperty({ type: 'string', description: '金额。', example: '3680.00' }) readonly amount!: string
  @ApiProperty({ type: 'string', description: '待付款金额（PENDING_PAYMENT）。', example: '3680.00' })
  readonly pendingAmount!: string
}

export class SalesOrderCloseoutPurchasesDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutPurchaseOrderDto], description: '订单。' })
  readonly orders!: readonly SalesOrderCloseoutPurchaseOrderDto[]
  @ApiProperty({ type: () => [SalesOrderCloseoutShipmentDto], description: '货件。' })
  readonly shipments!: readonly SalesOrderCloseoutShipmentDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutPurchaseTotalsDto })
  readonly totals!: SalesOrderCloseoutPurchaseTotalsDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '缺少采购行分配、成本不可用的货件数。', example: 1 })
  readonly costIncompleteShipmentCount!: number
  @ApiProperty({ type: () => [SalesOrderCloseoutPackagingCostDto], description: '包装费用。' })
  readonly packagingCosts!: readonly SalesOrderCloseoutPackagingCostDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutPackagingTotalsDto })
  readonly packagingTotals!: SalesOrderCloseoutPackagingTotalsDto
}

export class SalesOrderCloseoutPaymentDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: ['DEPOSIT', 'PROGRESS', 'INVOICE_TAX', 'BALANCE', 'OTHER', 'COD_BALANCE'], description: '付款类型。可选值：DEPOSIT=定金；PROGRESS=进度；INVOICE_TAX=开票税；BALANCE=余额；OTHER=其他；COD_BALANCE=代收货款余额。', example: 'DEPOSIT' })
  readonly paymentType!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_PAYMENT_ORIGINS, description: '来源。可选值：LEGACY=历史；REVIEWED=已审核；COD_SETTLEMENT=代收货款结算；SEA_EXPRESS_COD_SETTLEMENT=海运快运代收货款结算。', example: 'LEGACY' }) readonly origin!: string
  @ApiProperty({ type: 'string', description: '订单币种金额。', example: '3680.00' }) readonly amount!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '已收时间。', example: '2026-12-01T08:00:00.000Z' }) readonly receivedAt!: string
  @ApiProperty({ type: 'string', nullable: true, description: '付款方式。', example: '示例文本' }) readonly paymentMethod!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '业务备注。', example: '示例备注' }) readonly remark!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '作废时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly voidedAt!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '作废原因。', example: '示例原因' }) readonly voidReason!: string | null
}

export class SalesOrderCloseoutReceiptStatusCountsDto {
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理审核。', example: 1 }) readonly PENDING_REVIEW!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理确认。', example: 1 }) readonly PENDING_CONFIRM!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '待处理入账。', example: 1 }) readonly PENDING_POSTING!: number
}

export class SalesOrderCloseoutReceiptsDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutPaymentDto], description: '付款。' })
  readonly payments!: readonly SalesOrderCloseoutPaymentDto[]
  @ApiProperty({ type: 'string', description: '已收金额。', example: '3680.00' }) readonly receivedAmount!: string
  @ApiProperty({ type: 'string', description: '未结金额。', example: '3680.00' }) readonly outstandingAmount!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '入航班数量。', example: 1 }) readonly inFlightCount!: number
  @ApiProperty({ type: 'string', description: '三态在途收款申请金额合计（订单币种）。', example: '3680.00' })
  readonly inFlightAmount!: string
  @ApiProperty({ type: () => SalesOrderCloseoutReceiptStatusCountsDto })
  readonly inFlightStatusCounts!: SalesOrderCloseoutReceiptStatusCountsDto
}

export class SalesOrderCloseoutSettlementDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '记录唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_SETTLEMENT_STATUSES, description: '当前状态。可选值：ACTIVE=生效；SUPERSEDED=已被取代。', example: 'ACTIVE' }) readonly status!: string
  @ApiProperty({ type: 'string', description: '顺联航账单编号。', example: 'CBILL/202612-01' }) readonly slhBillNo!: string
  @ApiProperty({ type: 'string', description: '柜次批次编号。', example: 'EXAMPLE-001' }) readonly containerBatchNo!: string
  @ApiProperty({ type: 'string', nullable: true, description: '货件编号。', example: 'SH/20261201-0001' }) readonly shipmentNo!: string | null
  @ApiProperty({ type: 'string', description: '采购单号。', example: 'PO/20261201-0001' }) readonly purchaseOrderNo!: string
  @ApiProperty({ type: 'string', nullable: true, description: '代收货款金额新台币。', example: '3680.00' }) readonly codAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '台币附加费金额新台币。', example: '3680.00' }) readonly ntdSurchargeAmountTwd!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '应付金额人民币。', example: '3680.00' }) readonly payableAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '结算金额人民币。', example: '3680.00' }) readonly settlementAmountCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '整单销售总额快照；展示用，不可横向求和。', example: '3680.00' })
  readonly salesAmount!: string | null
  @ApiProperty({ type: 'string', description: '销售币种。', example: '示例文本' }) readonly salesCurrency!: string
  @ApiProperty({ type: 'string', nullable: true, description: '付款费用金额人民币。', example: '3680.00' }) readonly paymentFeeAmountCny!: string | null
  @ApiProperty({ type: 'string', description: '外币单位数每人民币。', example: '示例文本' }) readonly foreignUnitsPerCny!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_SOURCES, description: '比例来源。可选值：SYSTEM=系统；EMBEDDED=内嵌；MANUAL=手动。', example: 'SYSTEM' }) readonly rateSource!: string
  @ApiProperty({ type: 'string', format: 'date-time', description: '创建时间，ISO 8601 格式。', example: '2026-12-01T08:00:00.000Z' }) readonly createdAt!: string
}

export class SalesOrderCloseoutSettlementTotalsDto {
  @ApiProperty({ type: 'string', description: '代收货款金额新台币。', example: '3680.00' }) readonly codAmountTwd!: string
  @ApiProperty({ type: 'string', description: '台币附加费金额新台币。', example: '3680.00' }) readonly ntdSurchargeAmountTwd!: string
  @ApiProperty({ type: 'string', description: '应付金额人民币。', example: '3680.00' }) readonly payableAmountCny!: string
  @ApiProperty({ type: 'string', description: '结算金额人民币。', example: '3680.00' }) readonly settlementAmountCny!: string
}

export class SalesOrderCloseoutNtdAttributionIssuerDto {
  @ApiProperty({ type: 'string', description: '展示名称。', example: '示例名称' }) readonly displayName!: string
  @ApiProperty({ type: 'string', description: '金额新台币。', example: '3680.00' }) readonly amountTwd!: string
}

export class SalesOrderCloseoutNtdAttributionDto {
  @ApiProperty({ type: 'string', description: '整行 NTD 杂费合计（TWD），等于父级合计。', example: '3680.00' })
  readonly totalTwd!: string
  @ApiProperty({ type: 'string', description: '本单承担（TWD）。', example: '示例文本' })
  readonly currentTwd!: string
  @ApiProperty({ type: 'string', description: '原单承担（TWD），对当前单是应转出。', example: '示例文本' })
  readonly originTwd!: string
  @ApiProperty({ type: 'string', description: '公司承担（TWD）。', example: '示例文本' })
  readonly companyTwd!: string
  @ApiProperty({ type: 'string', description: '无分摊快照或快照残差的未分摊金额（TWD）。', example: '示例文本' })
  readonly legacyTwd!: string
  @ApiProperty({ type: 'string', nullable: true, description: '整行 NTD 按结算汇率折算的 CNY；不可折算时为 null。', example: '3680.00' })
  readonly totalCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '当前人民币。', example: '示例文本' }) readonly currentCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '来源人民币。', example: '示例文本' }) readonly originCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '公司人民币。', example: '示例文本' }) readonly companyCny!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '历史人民币。', example: '示例文本' }) readonly legacyCny!: string | null
  @ApiProperty({ type: () => [SalesOrderCloseoutNtdAttributionIssuerDto], description: '原单出单人维度的 NTD 合计。' })
  readonly originIssuers!: readonly SalesOrderCloseoutNtdAttributionIssuerDto[]
  @ApiProperty({ type: 'integer', minimum: 0, description: '无快照或存在归属残差的有效结算行数。', example: 1 })
  readonly legacyCount!: number
}

export class SalesOrderCloseoutSettlementAmountAttributionDto {
  @ApiProperty({ type: 'string', description: '整行结算金额（CNY），等于父级合计。', example: '3680.00' })
  readonly totalCny!: string
  @ApiProperty({ type: 'string', description: '本单应入账（CNY）。', example: '示例文本' })
  readonly currentCny!: string
  @ApiProperty({ type: 'string', description: '原单应转出（CNY），负数表示从本单转出。', example: '示例文本' })
  readonly originCny!: string
  @ApiProperty({ type: 'string', description: '公司承担（CNY）。', example: '示例文本' })
  readonly companyCny!: string
  @ApiProperty({ type: 'string', description: '未分摊旧记录金额（CNY）。', example: '示例文本' })
  readonly legacyCny!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '历史数量。', example: 1 }) readonly legacyCount!: number
}

export class SalesOrderCloseoutSettlementsAttributionDto {
  @ApiProperty({ type: () => SalesOrderCloseoutNtdAttributionDto })
  readonly ntd!: SalesOrderCloseoutNtdAttributionDto
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementAmountAttributionDto })
  readonly settlementAmount!: SalesOrderCloseoutSettlementAmountAttributionDto
}

export class SalesOrderCloseoutSettlementsDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutSettlementDto], description: '当前页数据列表。' })
  readonly items!: readonly SalesOrderCloseoutSettlementDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementTotalsDto, description: '仅累计 ACTIVE 行，保持整行/父级口径。' })
  readonly totals!: SalesOrderCloseoutSettlementTotalsDto
  @ApiProperty({ type: () => SalesOrderCloseoutSettlementsAttributionDto, description: '按入账分摊快照给出的归属提示；不参与毛利计算。' })
  readonly attribution!: SalesOrderCloseoutSettlementsAttributionDto
  @ApiProperty({ type: 'integer', minimum: 0, description: '已被取代数量。', example: 1 }) readonly supersededCount!: number
  @ApiProperty({ type: 'string', description: '整单只计提一次的金流费（CNY）；不可与逐行费用相加。', example: '3680.00' })
  readonly paymentFeeOnceCny!: string
}

export class SalesOrderCloseoutInvoiceDto {
  @ApiProperty({ type: 'string', format: 'uuid', description: '开票申请唯一标识（UUID）。', example: '00000000-0000-4000-8000-000000000001' }) readonly id!: string
  @ApiProperty({ type: 'string', description: '开票申请单号。', example: 'INV/20261201-0001' }) readonly invoiceNo!: string
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_INVOICE_STATUSES, description: '开票申请状态。', example: 'SETTLED' }) readonly status!: string
  @ApiProperty({ type: 'string', description: '票面含税总计（整数台币）。', example: '283500' }) readonly totalAmount!: string
  @ApiProperty({ type: 'string', nullable: true, description: '入账成本（人民币，两位小数）；未结算为 null。', example: '3302.00' }) readonly settleAmountCny!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', nullable: true, description: '结算入账时间；未结算为 null。', example: '2026-12-01T08:00:00.000Z' }) readonly settledAt!: string | null
  @ApiProperty({ type: 'string', format: 'date-time', description: '提交时间，ISO 8601。', example: '2026-12-01T08:00:00.000Z' }) readonly submittedAt!: string
  @ApiProperty({ type: 'string', description: '提交人名称。', example: '示例名称' }) readonly creatorName!: string
}

export class SalesOrderCloseoutInvoiceTotalsDto {
  @ApiProperty({ type: 'string', description: '关联且已结算发票的入账成本合计（人民币）。', example: '3302.00' }) readonly invoiceCostCny!: string
  @ApiProperty({ type: 'integer', minimum: 0, description: '关联发票总数。', example: 1 }) readonly linkedCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已结算入账数量。', example: 1 }) readonly settledCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '未结算数量（审核中、已退回、已通知、已开出）。', example: 0 }) readonly unsettledCount!: number
  @ApiProperty({ type: 'integer', minimum: 0, description: '已取消数量。', example: 0 }) readonly cancelledCount!: number
}

export class SalesOrderCloseoutInvoicesDto {
  @ApiProperty({ type: () => [SalesOrderCloseoutInvoiceDto], description: '关联开票申请列表。' })
  readonly items!: readonly SalesOrderCloseoutInvoiceDto[]
  @ApiProperty({ type: () => SalesOrderCloseoutInvoiceTotalsDto })
  readonly totals!: SalesOrderCloseoutInvoiceTotalsDto
}

export class SalesOrderCloseoutProfitDto {
  @ApiProperty({ type: 'boolean', description: '是否具备折算与核算条件（台币单且有有效结算汇率）。', example: true })
  readonly convertible!: boolean
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_NOTES, nullable: true, description: '比例说明。可选值：COD_WEIGHTED=代收货款；LATEST_SETTLEMENT=最新结算；MIXED_RATE_SOURCE=比例来源；NO_SETTLEMENT_RATE=编号结算比例；NON_TWD_ORDER=非新台币订单。', example: 'COD_WEIGHTED' })
  readonly rateNote!: string | null
  @ApiProperty({ type: 'string', nullable: true, description: '比例。', example: '3680.00' }) readonly rate!: string | null
  @ApiProperty({ enum: SALES_ORDER_CLOSEOUT_RATE_SOURCES, nullable: true, description: '比例来源。可选值：SYSTEM=系统；EMBEDDED=内嵌；MANUAL=手动。', example: 'SYSTEM' })
  readonly rateSource!: string | null
  @ApiProperty({ type: 'string', description: '收入人民币。', example: '示例文本' }) readonly revenueCny!: string
  @ApiProperty({ type: 'string', description: '采购费用人民币。', example: '3680.00' }) readonly purchaseCostCny!: string
  @ApiProperty({ type: 'string', description: '包装费用人民币。', example: '3680.00' }) readonly packagingCostCny!: string
  @ApiProperty({ type: 'string', description: '运费应付人民币。', example: '示例文本' }) readonly freightPayableCny!: string
  @ApiProperty({ type: 'string', description: '台币附加费人民币。', example: '示例文本' }) readonly ntdSurchargeCny!: string
  @ApiProperty({ type: 'string', description: '整单只计提一次的金流费（CNY）。', example: '3680.00' })
  readonly paymentFeeCny!: string
  @ApiPropertyOptional({ type: 'string', description: '开发票成本（CNY）＝关联且已结算发票的入账成本合计。', example: '0.00' })
  readonly invoiceCostCny?: string
  @ApiProperty({ type: 'string', description: '毛毛利人民币。', example: '示例文本' }) readonly grossProfitCny!: string
  @ApiProperty({
    example: '示例文本',
    type: 'string',
    nullable: true,
    description: '毛利率＝毛利 ÷ 收入，百分数两位小数；收入折算后为 0.00 时不提供。',
  })
  readonly grossMarginPercent!: string | null
  @ApiProperty({ type: 'boolean', description: '存在缺少采购行分配的货件，采购成本可能低估。', example: true })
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
  @ApiPropertyOptional({ type: () => SalesOrderCloseoutInvoicesDto, description: '调用者缺少开票申请读取权限时不返回。' })
  readonly invoices?: SalesOrderCloseoutInvoicesDto
}
