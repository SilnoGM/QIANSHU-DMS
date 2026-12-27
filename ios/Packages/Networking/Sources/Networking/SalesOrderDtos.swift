import Foundation

/// 销售订单接口响应类型别名（首期仅查询闭环所需的只读响应）。
public typealias SalesOrderPageResponse = Components.Schemas.SalesOrderPageDto
public typealias SalesOrderListItemResponse = Components.Schemas.SalesOrderListItemDto
public typealias SalesOrderDetailResponse = Components.Schemas.SalesOrderDetailDto
public typealias SalesOrderStatusCountsResponse = Components.Schemas.SalesOrderStatusCountsDto
public typealias SalesOrderIssuerOptionsResponse = Components.Schemas.SalesOrderIssuerOptionsDto
public typealias SalesReceiptRequestPageResponse = Components.Schemas.SalesReceiptRequestPageDto

/// 列表视图值（与契约 `view` 对齐）。
public enum SalesOrderListViewValue: String, Sendable, Equatable, CaseIterable {
    case all
    case pending
}

/// 列表状态分桶值（与契约 `statusSelection` 对齐）。
public enum SalesOrderStatusSelectionValue: String, Sendable, Equatable, CaseIterable {
    case all = "ALL"
    case pending = "PENDING"
    case awaitingPurchaseReview = "AWAITING_PURCHASE_REVIEW"
    case preparing = "PREPARING"
    case landTransit = "LAND_TRANSIT"
    case warehouseArrived = "WAREHOUSE_ARRIVED"
    case seaTransit = "SEA_TRANSIT"
    case waitingPayment = "WAITING_PAYMENT"
    case confirmed = "CONFIRMED"
    case pendingReconciliation = "PENDING_RECONCILIATION"
    case cancelled = "CANCELLED"
    case completed = "COMPLETED"
    case terminated = "TERMINATED"
}

/// 订单币种值（与契约 `currencyCode` 对齐）。
public enum SalesOrderCurrencyValue: String, Sendable, Equatable, CaseIterable {
    case twd = "TWD"
    case myr = "MYR"
}

/// 付款状态值（与契约 `paymentStatus` 对齐）。
public enum SalesOrderPaymentStatusValue: String, Sendable, Equatable, CaseIterable {
    case unpaid = "UNPAID"
    case partiallyPaid = "PARTIALLY_PAID"
    case paid = "PAID"
}
