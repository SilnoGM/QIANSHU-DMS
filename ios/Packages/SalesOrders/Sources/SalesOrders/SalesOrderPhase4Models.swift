import Foundation

// MARK: - 公共枚举

/// 终止订单时已装柜同票合并组货件的处理方式。
public enum SalesOrderLoadGroupHandling: String, Sendable, Equatable, CaseIterable, Identifiable {
    case revoke = "REVOKE"
    case keep = "KEEP"

    public var id: String { rawValue }

    /// 选项文案。
    public var title: String {
        switch self {
        case .revoke: "撤销装柜释放"
        case .keep: "保留装柜"
        }
    }

    /// 选项说明。
    public var detail: String {
        switch self {
        case .revoke: "从同票合并装柜中撤销货件，释放合并组"
        case .keep: "保留货件在装柜与寄仓位置，仅终止销售订单"
        }
    }
}

/// 新增采购的产品模式。
public enum SalesOrderPurchaseProductMode: String, Sendable, Equatable, CaseIterable, Identifiable {
    case catalog = "CATALOG"
    case custom = "CUSTOM"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .catalog: "产品库产品"
        case .custom: "自定义产品"
        }
    }
}

/// 采购收款人账户付款方式。
public enum SalesOrderPaymentRecipientMethod: String, Sendable, Equatable, CaseIterable, Identifiable {
    case alipay = "ALIPAY"
    case wechat = "WECHAT"
    case bankTransfer = "BANK_TRANSFER"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .alipay: "支付宝"
        case .wechat: "微信"
        case .bankTransfer: "银行转账"
        }
    }

    /// 是否需要上传收款码图片。
    public var requiresQRCode: Bool {
        self != .bankTransfer
    }
}

/// 资金变更类别（查询与展示共用）。
public enum SalesOrderFundChangeCategory: String, Sendable, Equatable, CaseIterable, Identifiable {
    case receipt = "RECEIPT"
    case purchase = "PURCHASE"
    case packaging = "PACKAGING"
    case storage = "STORAGE"
    case slhSettlement = "SLH_SETTLEMENT"
    case seaExpress = "SEA_EXPRESS"
    case invoiceCost = "INVOICE_COST"
    case other = "OTHER"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .receipt: "收款"
        case .purchase: "采购"
        case .packaging: "包装"
        case .storage: "仓储"
        case .slhSettlement: "顺联航结算"
        case .seaExpress: "海快"
        case .invoiceCost: "开发票成本"
        case .other: "其他"
        }
    }
}

/// 资金变更类别筛选（含全部）。
public enum SalesOrderFundChangeCategoryFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case receipt = "RECEIPT"
    case purchase = "PURCHASE"
    case packaging = "PACKAGING"
    case storage = "STORAGE"
    case slhSettlement = "SLH_SETTLEMENT"
    case seaExpress = "SEA_EXPRESS"
    case invoiceCost = "INVOICE_COST"
    case other = "OTHER"

    public var id: String { rawValue }

    /// 对应的具体类别；`ALL` 返回 nil。
    public var category: SalesOrderFundChangeCategory? {
        SalesOrderFundChangeCategory(rawValue: rawValue)
    }

    /// 筛选文案。
    public var title: String {
        category?.title ?? "全部类别"
    }
}

/// 资金变更方向筛选。
public enum SalesOrderFundChangeDirectionFilter: String, Sendable, Equatable, CaseIterable, Identifiable {
    case all = "ALL"
    case inbound = "IN"
    case outbound = "OUT"

    public var id: String { rawValue }

    /// 展示文案。
    public var title: String {
        switch self {
        case .all: "全部方向"
        case .inbound: "流入"
        case .outbound: "流出"
        }
    }
}

/// 资金变更条目方向。
public enum SalesOrderFundChangeDirection: String, Sendable, Equatable {
    case inbound = "IN"
    case outbound = "OUT"
    case none = "NONE"

    /// 展示文案。
    public var title: String {
        switch self {
        case .inbound: "流入"
        case .outbound: "流出"
        case .none: "不计方向"
        }
    }
}

/// 资金变更账号归属摘要。
public enum SalesOrderFundChangeAccountSummary: String, Sendable, Equatable {
    case currentIssuer = "CURRENT_ISSUER"
    case companyOnly = "COMPANY_ONLY"
    case currentAndCompany = "CURRENT_AND_COMPANY"
    case otherAccount = "OTHER_ACCOUNT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .currentIssuer: "本单出单人"
        case .companyOnly: "公司账户"
        case .currentAndCompany: "出单人与公司"
        case .otherAccount: "其他账户"
        }
    }
}

/// 资金变更冲正状态。
public enum SalesOrderFundChangeReversalStatus: String, Sendable, Equatable {
    case none = "NONE"
    case reversed = "REVERSED"
    case reversal = "REVERSAL"

    /// 展示文案。
    public var title: String {
        switch self {
        case .none: ""
        case .reversed: "已冲正"
        case .reversal: "冲正分录"
        }
    }
}

/// 资金分录借贷方向。
public enum SalesOrderFundChangeEntryDirection: String, Sendable, Equatable {
    case credit = "CREDIT"
    case debit = "DEBIT"

    /// 展示文案。
    public var title: String {
        switch self {
        case .credit: "贷方"
        case .debit: "借方"
        }
    }
}

/// 资金分录账号对象。
public enum SalesOrderFundChangeAccountTarget: String, Sendable, Equatable {
    case user = "USER"
    case company = "COMPANY"

    /// 展示文案。
    public var title: String {
        switch self {
        case .user: "个人"
        case .company: "公司"
        }
    }
}

/// 履约流程通用阻塞项（终止冲正/误建采购纠正共用）。
public struct SalesOrderPhase4Blocker: Equatable, Sendable, Identifiable {
    public let code: String
    public let message: String
    public let targetType: String?
    public let targetID: String?

    /// 稳定列表标识。
    public var id: String { [code, targetType ?? "", targetID ?? "", message].joined(separator: "|") }
}

// MARK: - 终止订单与撤销终止

/// 终止订单上下文中的待处理货件。
public struct SalesOrderTerminationShipment: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let partNumber: Int
    public let shippingMarkText: String?
    public let status: String
    public let viewStatus: String
    public let loaded: Bool
    public let pending: Bool
    public let releasable: Bool
    public let blockedReason: String?
    public let storageStatus: String?
    public let ownerType: String?
    public let deliveredAt: Date?

    /// 列表显示名称。
    public var displayNo: String {
        let value = shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? "货件 #\(partNumber)" : value
    }

    /// 是否允许选择（只有待处理且可释放或待处理未受阻的货件才能随终止处理）。
    public var isSelectablePending: Bool { pending }
}

/// 终止订单上下文。
public struct SalesOrderTerminationContext: Equatable, Sendable {
    public let orderID: String
    public let orderStatus: String
    public let fulfillmentStatus: String
    public let pendingReceiptCount: Int
    public let pendingShipmentCount: Int
    public let processedShipmentCount: Int
    public let allShipmentsProcessed: Bool
    public let canTerminate: Bool
    public let blockedReason: String?
    public let shipments: [SalesOrderTerminationShipment]

    /// 当前需要随终止请求提交的待处理货件（服务端要求全部提交）。
    public var pendingShipments: [SalesOrderTerminationShipment] {
        shipments.filter(\.pending)
    }

    /// 是否存在已装柜待处理货件（决定是否需要海外仓与合并组处理方式）。
    public var hasLoadedPendingShipment: Bool {
        pendingShipments.contains(where: \.loaded)
    }
}

/// 撤销终止上下文中的寄仓占用记录。
public struct SalesOrderTerminationReversalStorageRecord: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentID: String
    public let shipmentNo: String?
    public let shippingMarkText: String?
    public let locationScope: String
    public let warehouseValue: String
    public let warehouseLabel: String?
    public let status: String
    public let costCNY: String

    /// 展示仓库名称。
    public var warehouseDisplayName: String {
        let label = warehouseLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return label.isEmpty ? warehouseValue : label
    }
}

/// 撤销终止上下文。
public struct SalesOrderTerminationReversalContext: Equatable, Sendable {
    public let orderID: String
    public let orderNo: String
    public let orderStatus: String
    public let fulfillmentStatus: String
    public let version: Int
    public let canApply: Bool
    public let blockers: [SalesOrderPhase4Blocker]
    public let storageRecords: [SalesOrderTerminationReversalStorageRecord]
    public let totalCostCNY: String

    /// 需要随撤销请求提交的全部寄仓记录 ID。
    public var storageRecordIDs: [String] {
        storageRecords.map(\.id)
    }
}

/// 撤销终止结果摘要。
public struct SalesOrderTerminationReversalResult: Equatable, Sendable {
    public let reversalID: String
    public let salesOrderID: String
    public let salesOrderNo: String
    public let orderStatus: SalesOrderStatus
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let storageRecordIDs: [String]
    public let reversalFundBatchIDs: [String]
    public let totalCostCNY: String
    public let appliedAt: Date
}

// MARK: - 结单核算

/// 结单核算订单概要。
public struct SalesOrderCloseoutOrder: Equatable, Sendable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let currency: SalesOrderCurrency
    public let customerName: String
    public let issuer: SalesOrderPerson
    public let orderStatus: SalesOrderStatus
    public let completedAt: Date?
}

/// 结单核算销售情况。
public struct SalesOrderCloseoutSales: Equatable, Sendable {
    public let standardSubtotalAmount: String
    public let lineSubtotalAmount: String
    public let agreedTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let receivedAmount: String
    public let outstandingAmount: String
}

/// 结单核算采购订单概要。
public struct SalesOrderCloseoutPurchaseOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let purchaseType: String
    public let orderStatus: String
    public let paymentStatus: String
    public let purchaseTotalAmount: String
    public let paidAmount: String
    public let outstandingAmount: String
    public let ownedShipmentCount: Int
    public let ownedCostAmount: String
}

/// 结单核算货件采购成本。
public struct SalesOrderCloseoutShipment: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let purchaseOrderID: String
    public let purchaseOrderNo: String
    public let costAmount: String?
}

/// 结单核算采购汇总。
public struct SalesOrderCloseoutPurchaseTotals: Equatable, Sendable {
    public let ownedCostAmount: String
    public let purchaseTotalAmount: String
    public let paidAmount: String
    public let outstandingAmount: String
}

/// 结单核算包装费。
public struct SalesOrderCloseoutPackagingCost: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let packagingTypeName: String
    public let amount: String
    public let status: String

    /// 包装费状态文案。
    public var statusTitle: String {
        switch status {
        case "PENDING_PAYMENT": "待付款"
        case "PAID": "已付款"
        case "CANCELLED": "已取消"
        default: status
        }
    }
}

/// 结单核算包装费汇总。
public struct SalesOrderCloseoutPackagingTotals: Equatable, Sendable {
    public let amount: String
    public let pendingAmount: String
}

/// 结单核算采购情况。
public struct SalesOrderCloseoutPurchases: Equatable, Sendable {
    public let orders: [SalesOrderCloseoutPurchaseOrder]
    public let shipments: [SalesOrderCloseoutShipment]
    public let totals: SalesOrderCloseoutPurchaseTotals
    public let costIncompleteShipmentCount: Int
    public let packagingCosts: [SalesOrderCloseoutPackagingCost]
    public let packagingTotals: SalesOrderCloseoutPackagingTotals
}

/// 结单核算收款记录。
public struct SalesOrderCloseoutPayment: Equatable, Sendable, Identifiable {
    public let id: String
    public let paymentType: SalesOrderPaymentType
    public let origin: String
    public let amount: String
    public let receivedAt: Date
    public let paymentMethod: String?
    public let remark: String?
    public let voidedAt: Date?
    public let voidReason: String?

    /// 是否已作废。
    public var isVoided: Bool { voidedAt != nil }

    /// 收款来源文案。
    public var originTitle: String {
        switch origin {
        case "LEGACY": "历史收款"
        case "REVIEWED": "审核收款"
        case "COD_SETTLEMENT": "代收货款结算"
        case "SEA_EXPRESS_COD_SETTLEMENT": "海快代收货款结算"
        default: origin
        }
    }
}

/// 结单核算收款在途状态计数。
public struct SalesOrderCloseoutReceiptStatusCounts: Equatable, Sendable {
    public let pendingReview: Int
    public let pendingConfirm: Int
    public let pendingPosting: Int
}

/// 结单核算收款情况。
public struct SalesOrderCloseoutReceipts: Equatable, Sendable {
    public let payments: [SalesOrderCloseoutPayment]
    public let receivedAmount: String
    public let outstandingAmount: String
    public let inFlightCount: Int
    public let inFlightAmount: String
    public let inFlightStatusCounts: SalesOrderCloseoutReceiptStatusCounts
}

/// 结单核算顺联航结算明细（销售金额本身不可跨行求和，仅作展示）。
public struct SalesOrderCloseoutSettlementItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let status: String
    public let slhBillNo: String
    public let containerBatchNo: String
    public let shipmentNo: String?
    public let purchaseOrderNo: String
    public let codAmountTWD: String?
    public let ntdSurchargeAmountTWD: String?
    public let payableAmountCNY: String?
    public let settlementAmountCNY: String?
    public let salesAmount: String?
    public let salesCurrency: String
    public let paymentFeeAmountCNY: String?
    public let foreignUnitsPerCNY: String
    public let rateSource: String
    public let createdAt: Date

    /// 结算状态文案。
    public var statusTitle: String {
        switch status {
        case "ACTIVE": "生效"
        case "SUPERSEDED": "已替换"
        default: status
        }
    }
}

/// 结单核算结算金额汇总。
public struct SalesOrderCloseoutSettlementTotals: Equatable, Sendable {
    public let codAmountTWD: String
    public let ntdSurchargeAmountTWD: String
    public let payableAmountCNY: String
    public let settlementAmountCNY: String
}

/// 结单核算 NTD 归属。
public struct SalesOrderCloseoutNTDAttribution: Equatable, Sendable {
    public let totalTWD: String
    public let currentTWD: String
    public let originTWD: String
    public let companyTWD: String
    public let legacyTWD: String
    public let legacyCount: Int
    public let originIssuerNames: [String]
}

/// 结单核算结算金额归属。
public struct SalesOrderCloseoutSettlementAmountAttribution: Equatable, Sendable {
    public let totalCNY: String
    public let currentCNY: String
    public let originCNY: String
    public let companyCNY: String
    public let legacyCNY: String
    public let legacyCount: Int
}

/// 结单核算结算归因。
public struct SalesOrderCloseoutAttribution: Equatable, Sendable {
    public let ntd: SalesOrderCloseoutNTDAttribution
    public let settlementAmount: SalesOrderCloseoutSettlementAmountAttribution
}

/// 结单核算结算情况。
public struct SalesOrderCloseoutSettlements: Equatable, Sendable {
    public let items: [SalesOrderCloseoutSettlementItem]
    public let totals: SalesOrderCloseoutSettlementTotals
    public let attribution: SalesOrderCloseoutAttribution
    public let supersededCount: Int
    public let paymentFeeOnceCNY: String
}

/// 结单核算利润。
public struct SalesOrderCloseoutProfit: Equatable, Sendable {
    public let convertible: Bool
    public let rateNote: String?
    public let rate: String?
    public let rateSource: String?
    public let revenueCNY: String
    public let purchaseCostCNY: String
    public let packagingCostCNY: String
    public let freightPayableCNY: String
    public let ntdSurchargeCNY: String
    public let paymentFeeCNY: String
    public let invoiceCostCNY: String?
    public let grossProfitCNY: String
    public let grossMarginPercent: String?
    public let purchaseCostIncomplete: Bool

    /// 开发票成本（旧服务端缺省按 0.00）。
    public var effectiveInvoiceCostCNY: String { invoiceCostCNY ?? "0.00" }

    /// 汇率说明文案。
    public var rateNoteTitle: String? {
        switch rateNote {
        case "COD_WEIGHTED": "按代收加权汇率"
        case "LATEST_SETTLEMENT": "按最近结算汇率"
        case "MIXED_RATE_SOURCE": "混合汇率来源"
        case "NO_SETTLEMENT_RATE": "无结算汇率"
        case "NON_TWD_ORDER": "非 TWD 订单不折算"
        default: nil
        }
    }
}

/// 结单核算关联发票。
public struct SalesOrderCloseoutInvoice: Equatable, Sendable, Identifiable {
    public let id: String
    public let invoiceNo: String
    public let status: String
    public let totalAmount: String
    public let settleAmountCNY: String?
    public let settledAt: Date?
    public let submittedAt: Date
    public let creatorName: String

    /// 发票状态文案。
    public var statusTitle: String {
        switch status {
        case "PENDING_REVIEW": "待审核"
        case "RETURNED": "已退回"
        case "NOTIFIED": "已通知"
        case "ISSUED": "已开票"
        case "SETTLED": "已结算"
        case "CANCELLED": "已取消"
        default: status
        }
    }
}

/// 结单核算发票汇总。
public struct SalesOrderCloseoutInvoiceTotals: Equatable, Sendable {
    public let invoiceCostCNY: String
    public let linkedCount: Int
    public let settledCount: Int
    public let unsettledCount: Int
    public let cancelledCount: Int
}

/// 结单核算开票情况。
public struct SalesOrderCloseoutInvoices: Equatable, Sendable {
    public let items: [SalesOrderCloseoutInvoice]
    public let totals: SalesOrderCloseoutInvoiceTotals
}

/// 结单核算完整响应。
public struct SalesOrderCloseout: Equatable, Sendable {
    public let order: SalesOrderCloseoutOrder
    public let sales: SalesOrderCloseoutSales
    public let purchases: SalesOrderCloseoutPurchases?
    public let receipts: SalesOrderCloseoutReceipts
    public let settlements: SalesOrderCloseoutSettlements
    public let profit: SalesOrderCloseoutProfit?
    public let invoices: SalesOrderCloseoutInvoices?
}

// MARK: - 资金账户变更

/// 资金来源详情键值。
public struct SalesOrderFundChangeSourceDetail: Equatable, Sendable, Identifiable {
    public let label: String
    public let value: String

    public var id: String { "\(label)|\(value)" }
}

/// 资金变更来源摘要。
public struct SalesOrderFundChangeSource: Equatable, Sendable {
    public let headline: String
    public let subjectName: String?
    public let actionLabel: String?
    public let documentNo: String?
    public let linkKind: String?
    public let linkID: String?
    public let details: [SalesOrderFundChangeSourceDetail]
}

/// 资金账户分录。
public struct SalesOrderFundChangeEntry: Equatable, Sendable, Identifiable {
    public let entryID: String
    public let lineNo: Int
    public let accountTarget: SalesOrderFundChangeAccountTarget
    public let accountDisplayName: String?
    public let accountAvatarURL: String?
    public let direction: SalesOrderFundChangeEntryDirection
    public let amount: String

    public var id: String { entryID }
}

/// 资金账户变更条目。
public struct SalesOrderFundChangeItem: Equatable, Sendable, Identifiable {
    public let batchID: String
    public let batchNo: String
    public let category: SalesOrderFundChangeCategory
    public let sourceRole: String
    public let summary: String
    public let businessNo: String?
    public let postedAt: Date
    public let businessOccurredAt: Date
    public let signedAmountCNY: String
    public let direction: SalesOrderFundChangeDirection
    public let accountSummary: SalesOrderFundChangeAccountSummary
    public let reversalStatus: SalesOrderFundChangeReversalStatus
    public let reversalReason: String?
    public let source: SalesOrderFundChangeSource?
    public let entries: [SalesOrderFundChangeEntry]
    public let note: String?

    public var id: String { batchID }

    /// 来源角色文案。
    public var sourceRoleTitle: String {
        switch sourceRole {
        case "CURRENT_ORDER": "本单"
        case "ORIGIN_ORDER": "原单"
        case "COMPANY": "公司"
        case "GENERAL": "通用"
        default: sourceRole
        }
    }
}

/// 资金变更汇总（业务口径与个人口径）。
public struct SalesOrderFundChangeTotals: Equatable, Sendable {
    public let businessInflowCNY: String
    public let businessOutflowCNY: String
    public let businessNetCNY: String
    public let personalInflowCNY: String
    public let personalOutflowCNY: String
    public let personalNetCNY: String
    public let personalHasEntries: Bool
}

/// 共享采购引用。
public struct SalesOrderFundChangeSharedPurchaseReference: Equatable, Sendable, Identifiable {
    public let purchaseOrderNo: String
    public let paidAmountCNY: String
    public let paymentCount: Int
    public let latestPaidAt: Date

    public var id: String { purchaseOrderNo }
}

/// 原单转账引用。
public struct SalesOrderFundChangeOriginTransferReference: Equatable, Sendable, Identifiable {
    public let issuerDisplayName: String
    public let amountCNY: String
    public let count: Int

    public var id: String { "\(issuerDisplayName)|\(amountCNY)|\(count)" }
}

/// 资金变更关联引用。
public struct SalesOrderFundChangeReferences: Equatable, Sendable {
    public let sharedPurchases: [SalesOrderFundChangeSharedPurchaseReference]
    public let originTransfers: [SalesOrderFundChangeOriginTransferReference]
}

/// 资金账户变更分页响应。
public struct SalesOrderFundChangePage: Equatable, Sendable {
    public let items: [SalesOrderFundChangeItem]
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let totals: SalesOrderFundChangeTotals
    public let categoryCounts: [SalesOrderFundChangeCategory: Int]
    public let hiddenCategories: [SalesOrderFundChangeCategory]
    public let references: SalesOrderFundChangeReferences

    /// 是否还有下一页。
    public var hasMore: Bool { page * pageSize < total }
}

// MARK: - 采购货件公共结构

/// 货件分配到的采购行数量。
public struct SalesOrderPurchasePartItem: Equatable, Sendable, Identifiable {
    public let purchaseOrderLineID: String
    public let lineNumber: Int
    public let quantity: Int

    public var id: String { purchaseOrderLineID }
}

/// 采购货件。
public struct SalesOrderPurchasePart: Equatable, Sendable, Identifiable {
    public let id: String
    public let status: String
    public let shipmentNo: String?
    public let partNumber: Int
    public let shippingMarkText: String?
    public let shippingMarkSuffix: String?
    public let shippedAt: Date?
    public let shippedByName: String?
    public let shipmentRecordedAt: Date?
    public let shipmentRemark: String?
    public let trackingNo: String?
    public let destinationWarehouseValue: String?
    public let warehouseReceivedAt: Date?
    public let warehouseReceivedByName: String?
    public let warehouseRecordedAt: Date?
    public let warehouseRemark: String?
    public let items: [SalesOrderPurchasePartItem]

    /// 展示名称。
    public var displayNo: String {
        let number = shipmentNo?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return number.isEmpty ? "货件 #\(partNumber)" : number
    }

    /// 货件主键（作为列表标识）。
    public var shipmentID: String { id }

    /// 是否可发起工厂发货（活动中且未记录发货）。
    public var isEligibleForFactoryShipment: Bool {
        status == "ACTIVE" && shippedAt == nil
    }

    /// 是否可仓库收货（活动中、已发货且尚未入仓）。
    public var isEligibleForWarehouseReceipt: Bool {
        status == "ACTIVE" && shippedAt != nil && warehouseReceivedAt == nil
    }

    /// 货件分配数量文案。
    public var itemsSummary: String {
        items
            .sorted { $0.lineNumber < $1.lineNumber }
            .map { "第\($0.lineNumber)行 × \($0.quantity)" }
            .joined(separator: " · ")
    }
}

/// 采购单产品预览。
public struct SalesOrderPurchaseProductPreview: Equatable, Sendable, Identifiable {
    public let lineID: String
    public let productName: String
    public let quantity: Int

    public var id: String { lineID }
}

/// 采购单货源摘要。
public struct SalesOrderPurchaseLineSummary: Equatable, Sendable {
    public let lineCount: Int
    public let totalQuantity: Int
    public let previews: [SalesOrderPurchaseProductPreview]
}

/// 工厂发货上下文采购单。
public struct SalesOrderFactoryShipmentContextPurchaseOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let productMode: String
    public let supplierLabel: String
    public let supplierValue: String?
    public let fulfillmentStatus: String
    public let version: Int
    public let lineSummary: SalesOrderPurchaseLineSummary
    public let shippingMarkText: String?
    public let parts: [SalesOrderPurchasePart]

    /// 产品模式文案。
    public var productModeTitle: String {
        switch productMode {
        case "CATALOG": "产品库"
        case "CUSTOM": "自定义"
        case "MIXED": "混合"
        default: productMode
        }
    }

    /// 可发货货件。
    public var eligibleParts: [SalesOrderPurchasePart] {
        parts.filter(\.isEligibleForFactoryShipment)
    }
}

/// 工厂发货上下文。
public struct SalesOrderFactoryShipmentContext: Equatable, Sendable {
    public let salesOrderID: String
    public let orderNo: String
    public let customerName: String
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let version: Int
    public let purchaseOrders: [SalesOrderFactoryShipmentContextPurchaseOrder]
    public let pendingShipmentCount: Int
    public let shipmentSatisfiedCount: Int

    /// 全部可发货货件。
    public var eligibleParts: [SalesOrderPurchasePart] {
        purchaseOrders.flatMap(\.eligibleParts)
    }
}

/// 工厂发货结果中的采购单摘要。
public struct SalesOrderFactoryShipmentPurchaseOrderResult: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let fulfillmentStatus: String
    public let changed: Bool
}

/// 工厂发货结果。
public struct SalesOrderFactoryShipmentResult: Equatable, Sendable {
    public let changedPurchaseOrderCount: Int
    public let alreadySatisfiedCount: Int
    public let remainingPendingShipmentCount: Int
    public let advancedToLandTransit: Bool
    public let salesOrderFulfillmentStatus: SalesOrderFulfillmentStatus?
    public let purchaseOrders: [SalesOrderFactoryShipmentPurchaseOrderResult]

    /// 成功提示文案（覆盖本次变更、幂等回放和仍有剩余待发货三种情况）。
    public var successMessage: String {
        if changedPurchaseOrderCount == 0 {
            if alreadySatisfiedCount > 0 {
                return "所选货件已发货，无需重复提交"
            }
            return "工厂发货状态已是最新"
        }
        if remainingPendingShipmentCount == 0 {
            return "工厂发货已提交，订单已进入待入仓"
        }
        return "工厂发货已提交，仍有 \(remainingPendingShipmentCount) 个货件待发货"
    }
}

/// 货物入仓上下文采购单。
public struct SalesOrderWarehouseReceiptContextPurchaseOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderDate: String
    public let supplierLabel: String
    public let fulfillmentStatus: String
    public let version: Int
    public let shippingMarkText: String?
    public let lineSummary: SalesOrderPurchaseLineSummary
    public let receivedPartCount: Int
    public let parts: [SalesOrderPurchasePart]

    /// 可入仓货件。
    public var eligibleParts: [SalesOrderPurchasePart] {
        parts.filter(\.isEligibleForWarehouseReceipt)
    }
}

/// 货物入仓上下文。
public struct SalesOrderWarehouseReceiptContext: Equatable, Sendable {
    public let salesOrderID: String
    public let orderNo: String
    public let customerName: String
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let version: Int
    public let purchaseOrders: [SalesOrderWarehouseReceiptContextPurchaseOrder]
    public let pendingReceiptPartCount: Int

    /// 全部可入仓货件。
    public var eligibleParts: [SalesOrderPurchasePart] {
        purchaseOrders.flatMap(\.eligibleParts)
    }
}

/// 货物入仓结果。
public struct SalesOrderWarehouseReceiptResult: Equatable, Sendable {
    public let receivedPartCount: Int
    public let changedPurchaseOrderCount: Int
    public let remainingPendingReceiptCount: Int
    public let advancedToWarehouseArrived: Bool
    public let salesOrderFulfillmentStatus: SalesOrderFulfillmentStatus?

    /// 成功提示文案。
    public var successMessage: String {
        if changedPurchaseOrderCount == 0 {
            return "所选货件已入仓，无需重复提交"
        }
        if remainingPendingReceiptCount == 0 {
            return "货物入仓已提交，订单已进入待装柜"
        }
        return "货物入仓已提交，仍有 \(remainingPendingReceiptCount) 个货件待入仓"
    }
}

// MARK: - 新增采购

/// 待采购产品行预览。
public struct SalesOrderPendingPurchaseProduct: Equatable, Sendable, Identifiable {
    public let id: String
    public let productName: String
    public let lineType: SalesOrderLineType
    public let remainingQuantity: Int
}

/// 新增采购来源销售订单行。
public struct SalesOrderPurchaseSourceLine: Equatable, Sendable, Identifiable {
    public let id: String
    public let lineNumber: Int
    public let lineType: SalesOrderLineType
    public let productID: String?
    public let productNo: String?
    public let productName: String
    public let description: String?
    public let quantity: Int
    public let purchasedQuantity: Int
    public let claimedQuantity: Int
    public let remainingQuantity: Int
}

/// 新增采购产品库可选项（用于参考采购价）。
public struct SalesOrderPurchaseProductOption: Equatable, Sendable, Identifiable {
    public let id: String
    public let productNo: String
    public let name: String
    public let supplierValue: String
    public let referencePurchaseUnitPriceAmount: String
}

/// 新增采购唛头规则预检结果。
public struct SalesOrderShippingMarkResolution: Equatable, Sendable {
    public let isAvailable: Bool
    public let message: String
    public let resolutionToken: String?
}

/// 收款人收款码上传结果。
public struct SalesOrderPaymentRecipientImage: Equatable, Sendable {
    public let mediaAssetID: String
    public let mimeType: String
    public let sizeBytes: String
    public let originalFilename: String
}

/// 新增采购收款账户提交载荷。
public struct SalesOrderPaymentRecipientAccountSubmission: Equatable, Sendable {
    public let paymentMethod: SalesOrderPaymentRecipientMethod
    public let recipientName: String
    public let qrMediaAssetID: String?
    public let bankName: String?
    public let bankAccount: String?
    public let bankBranch: String?

    public init(
        paymentMethod: SalesOrderPaymentRecipientMethod,
        recipientName: String,
        qrMediaAssetID: String? = nil,
        bankName: String? = nil,
        bankAccount: String? = nil,
        bankBranch: String? = nil
    ) {
        self.paymentMethod = paymentMethod
        self.recipientName = recipientName
        self.qrMediaAssetID = qrMediaAssetID
        self.bankName = bankName
        self.bankAccount = bankAccount
        self.bankBranch = bankBranch
    }
}

/// 新增采购明细行提交载荷。
public struct SalesOrderNewPurchaseLineSubmission: Equatable, Sendable {
    public let lineType: SalesOrderLineType
    public let productID: String?
    public let sourceSalesOrderLineID: String
    public let name: String?
    public let description: String?
    public let referencePurchaseUnitPriceAmount: String?
    public let actualPurchaseUnitPriceAmount: String
    public let quantity: Int

    public init(
        lineType: SalesOrderLineType,
        productID: String? = nil,
        sourceSalesOrderLineID: String,
        name: String? = nil,
        description: String? = nil,
        referencePurchaseUnitPriceAmount: String? = nil,
        actualPurchaseUnitPriceAmount: String,
        quantity: Int
    ) {
        self.lineType = lineType
        self.productID = productID
        self.sourceSalesOrderLineID = sourceSalesOrderLineID
        self.name = name
        self.description = description
        self.referencePurchaseUnitPriceAmount = referencePurchaseUnitPriceAmount
        self.actualPurchaseUnitPriceAmount = actualPurchaseUnitPriceAmount
        self.quantity = quantity
    }
}

/// 新增采购货件分配提交载荷（移动端默认合并为单个货件）。
public struct SalesOrderNewPurchasePartSubmission: Equatable, Sendable {
    public let key: String
    public let items: [SalesOrderPurchasePartItem]

    public init(key: String, items: [SalesOrderPurchasePartItem]) {
        self.key = key
        self.items = items
    }
}

/// 新增采购订单提交载荷。
public struct SalesOrderNewPurchaseSubmission: Equatable, Sendable {
    public let productMode: SalesOrderPurchaseProductMode
    public let salesOrderID: String
    public let supplierValue: String?
    public let customSupplierName: String?
    public let paymentAccounts: [SalesOrderPaymentRecipientAccountSubmission]
    public let orderDate: String
    public let expectedShippingMarkResolution: String
    public let lines: [SalesOrderNewPurchaseLineSubmission]
    public let parts: [SalesOrderNewPurchasePartSubmission]
    public let purchaseTotalAmount: String
    public let depositDueAmount: String
    public let balanceDueAmount: String
    public let remark: String?

    public init(
        productMode: SalesOrderPurchaseProductMode,
        salesOrderID: String,
        supplierValue: String? = nil,
        customSupplierName: String? = nil,
        paymentAccounts: [SalesOrderPaymentRecipientAccountSubmission] = [],
        orderDate: String,
        expectedShippingMarkResolution: String,
        lines: [SalesOrderNewPurchaseLineSubmission],
        parts: [SalesOrderNewPurchasePartSubmission],
        purchaseTotalAmount: String,
        depositDueAmount: String,
        balanceDueAmount: String,
        remark: String? = nil
    ) {
        self.productMode = productMode
        self.salesOrderID = salesOrderID
        self.supplierValue = supplierValue
        self.customSupplierName = customSupplierName
        self.paymentAccounts = paymentAccounts
        self.orderDate = orderDate
        self.expectedShippingMarkResolution = expectedShippingMarkResolution
        self.lines = lines
        self.parts = parts
        self.purchaseTotalAmount = purchaseTotalAmount
        self.depositDueAmount = depositDueAmount
        self.balanceDueAmount = balanceDueAmount
        self.remark = remark
    }
}

/// 新增采购创建结果（采购单摘要）。
public struct SalesOrderCreatedPurchaseOrder: Equatable, Sendable {
    public let id: String
    public let orderNo: String
    public let orderStatus: String
    public let fulfillmentStatus: String
    public let purchaseTotalAmount: String
}

// MARK: - 误建采购纠正

/// 纠正上下文中的采购单版本。
public struct SalesOrderCorrectionPurchaseOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let orderStatus: String
    public let fulfillmentStatus: String
    public let paymentStatus: String
    public let version: Int
}

/// 纠正上下文中的签收单。
public struct SalesOrderCorrectionDeliveryReceipt: Equatable, Sendable, Identifiable {
    public let id: String
    public let createdAt: Date
}

/// 纠正上下文中的采购付款。
public struct SalesOrderCorrectionPayment: Equatable, Sendable, Identifiable {
    public let id: String
    public let purchaseOrderID: String
    public let purchaseOrderNo: String
    public let paymentType: String
    public let amount: String
    public let paidAt: Date
    public let paymentMethod: String?
}

/// 纠正上下文中的包装费。
public struct SalesOrderCorrectionPackagingCost: Equatable, Sendable, Identifiable {
    public let id: String
    public let purchaseOrderID: String
    public let shipmentID: String
    public let shipmentNo: String
    public let amount: String
    public let status: String
}

/// 纠正上下文中的装柜明细。
public struct SalesOrderCorrectionContainerItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let shipmentNo: String?
    public let containerBatchNo: String
    public let hasChanges: Bool
    public let action: String
}

/// 纠正上下文中的对账批次。
public struct SalesOrderCorrectionReconciliation: Equatable, Sendable, Identifiable {
    public let id: String
    public let batchNo: String
    public let completedAt: Date?
}

/// 误建采购纠正上下文。
public struct SalesOrderCorrectionContext: Equatable, Sendable {
    public let salesOrderID: String
    public let salesOrderNo: String
    public let orderStatus: String
    public let fulfillmentStatus: String
    public let version: Int
    public let signed: Bool
    public let deliveryReceipts: [SalesOrderCorrectionDeliveryReceipt]
    public let salesPaymentCount: Int
    public let salesPaidAmount: String
    public let settlementCount: Int
    public let purchaseOrders: [SalesOrderCorrectionPurchaseOrder]
    public let payments: [SalesOrderCorrectionPayment]
    public let totalPaymentAmount: String
    public let packagingCosts: [SalesOrderCorrectionPackagingCost]
    public let containerItems: [SalesOrderCorrectionContainerItem]
    public let preservedReconciliations: [SalesOrderCorrectionReconciliation]
    public let blockers: [SalesOrderPhase4Blocker]
    public let canApply: Bool
}

/// 误建采购纠正结果摘要。
public struct SalesOrderCorrectionResult: Equatable, Sendable {
    public let correctionID: String
    public let salesOrderID: String
    public let salesOrderNo: String
    public let fulfillmentStatus: SalesOrderFulfillmentStatus
    public let signed: Bool
    public let detachedDeliveryReceiptCount: Int
    public let cancelledPurchaseOrders: [SalesOrderCorrectionCancelledOrder]
    public let reversedPayments: [SalesOrderCorrectionPayment]
    public let totalReversedAmount: String
    public let cancelledPackagingCosts: [SalesOrderCorrectionPackagingCost]
    public let deletedContainerItemCount: Int
    public let detachedContainerItemCount: Int
    public let preservedReconciliations: [SalesOrderCorrectionReconciliation]

    /// 成功提示文案。
    public var successMessage: String {
        "已退回待采购，撤销 \(cancelledPurchaseOrders.count) 张采购单、冲回付款 \(SalesOrdersFormatting.formatAmount(totalReversedAmount))"
    }
}

/// 被取消的采购单摘要。
public struct SalesOrderCorrectionCancelledOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
}

// MARK: - 字典选项

/// 仓库字典选项（`overseas.warehouse` / `mainland.warehouse`）。
public struct SalesOrderWarehouseOption: Equatable, Sendable, Identifiable, Hashable {
    public let value: String
    public let label: String
    public let isEnabled: Bool

    public var id: String { value }
}

/// Phase 4 提交载荷（领域层，App 模型只构造这些类型）。
public struct SalesOrderTerminationSubmission: Equatable, Sendable {
    public let reason: String
    public let shipmentIDs: [String]
    public let overseasWarehouseValue: String?
    public let loadGroupHandling: SalesOrderLoadGroupHandling?

    public init(
        reason: String,
        shipmentIDs: [String],
        overseasWarehouseValue: String? = nil,
        loadGroupHandling: SalesOrderLoadGroupHandling? = nil
    ) {
        self.reason = reason
        self.shipmentIDs = shipmentIDs
        self.overseasWarehouseValue = overseasWarehouseValue
        self.loadGroupHandling = loadGroupHandling
    }
}

/// 撤销终止提交载荷。
public struct SalesOrderTerminationReversalSubmission: Equatable, Sendable {
    public let expectedVersion: Int
    public let confirmOrderNo: String
    public let reason: String
    public let storageRecordIDs: [String]

    public init(
        expectedVersion: Int,
        confirmOrderNo: String,
        reason: String,
        storageRecordIDs: [String]
    ) {
        self.expectedVersion = expectedVersion
        self.confirmOrderNo = confirmOrderNo
        self.reason = reason
        self.storageRecordIDs = storageRecordIDs
    }
}

/// 工厂发货提交载荷。
public struct SalesOrderFactoryShipmentSubmission: Equatable, Sendable {
    public let mode: SalesOrderFactoryShipmentMode
    public let targets: [SalesOrderFactoryShipmentTargetSubmission]
    public let reason: String?

    public init(
        mode: SalesOrderFactoryShipmentMode,
        targets: [SalesOrderFactoryShipmentTargetSubmission],
        reason: String? = nil
    ) {
        self.mode = mode
        self.targets = targets
        self.reason = reason
    }
}

/// 工厂发货模式。
public enum SalesOrderFactoryShipmentMode: String, Equatable, Sendable {
    case selected = "SELECTED"
    case allPending = "ALL_PENDING"
}

/// 工厂发货目标。
public struct SalesOrderFactoryShipmentTargetSubmission: Equatable, Sendable {
    public let purchaseOrderID: String
    public let expectedVersion: Int
    public let selectedParts: [SalesOrderFactoryShipmentPartSubmission]

    public init(
        purchaseOrderID: String,
        expectedVersion: Int,
        selectedParts: [SalesOrderFactoryShipmentPartSubmission]
    ) {
        self.purchaseOrderID = purchaseOrderID
        self.expectedVersion = expectedVersion
        self.selectedParts = selectedParts
    }
}

/// 单个工厂发货货件配置。
public struct SalesOrderFactoryShipmentPartSubmission: Equatable, Sendable {
    public let partID: String
    public let destinationWarehouseValue: String
    public let trackingNo: String?

    public init(
        partID: String,
        destinationWarehouseValue: String,
        trackingNo: String? = nil
    ) {
        self.partID = partID
        self.destinationWarehouseValue = destinationWarehouseValue
        self.trackingNo = trackingNo
    }
}

/// 货物入仓提交载荷。
public struct SalesOrderWarehouseReceiptSubmission: Equatable, Sendable {
    public let targets: [SalesOrderWarehouseReceiptTargetSubmission]
    public let receivedAt: Date?
    public let remark: String?

    public init(
        targets: [SalesOrderWarehouseReceiptTargetSubmission],
        receivedAt: Date? = nil,
        remark: String? = nil
    ) {
        self.targets = targets
        self.receivedAt = receivedAt
        self.remark = remark
    }
}

/// 货物入仓目标。
public struct SalesOrderWarehouseReceiptTargetSubmission: Equatable, Sendable {
    public let purchaseOrderID: String
    public let expectedVersion: Int
    public let partIDs: [String]

    public init(purchaseOrderID: String, expectedVersion: Int, partIDs: [String]) {
        self.purchaseOrderID = purchaseOrderID
        self.expectedVersion = expectedVersion
        self.partIDs = partIDs
    }
}
