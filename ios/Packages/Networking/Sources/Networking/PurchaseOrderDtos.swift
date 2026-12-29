import Foundation

/// 采购订单只读接口响应类型别名（列表、状态计数与详情）。
public typealias PurchaseOrderPageResponse = Components.Schemas.PurchaseOrderPageDto
public typealias PurchaseOrderStatusCountsResponse = Components.Schemas.PurchaseOrderStatusCountsDto

/// 采购审核上下文、图片草稿、自动审核设置及其外层响应类型别名。
public typealias PurchaseOrderReviewContextResponse = Components.Schemas.PurchaseOrderReviewContextDto
public typealias PurchaseOrderImageDraftResponse = Components.Schemas.PurchaseOrderImageDraftDto
public typealias PurchaseOrderImageDraftEnvelopeResponse = Components.Schemas.PurchaseOrderImageDraftResponseDto
public typealias PurchaseAutoReviewSettingResponse = Components.Schemas.PurchaseAutoReviewSettingDto

/// 采购审核工作台页签（与契约 `reviewView` 对齐）。
public enum PurchaseOrderReviewViewValue: String, Sendable, Equatable, CaseIterable {
    case pendingReview = "PENDING_REVIEW"
    case approved = "APPROVED"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"
}

/// 采购订单列表视图模式（与契约 `view` 对齐）。
public enum PurchaseOrderListViewValue: String, Sendable, Equatable, CaseIterable {
    case all
    case pending
}

/// 采购订单待办任务（与契约 `pendingTask` 对齐）。
public enum PurchaseOrderPendingTaskValue: String, Sendable, Equatable, CaseIterable {
    case awaitingReview = "AWAITING_REVIEW"
    case awaitingShipment = "AWAITING_SHIPMENT"
    case awaitingWarehouse = "AWAITING_WAREHOUSE"
    case awaitingPayment = "AWAITING_PAYMENT"
}

/// 采购订单订单状态（与契约 `orderStatus` 对齐）。
public enum PurchaseOrderOrderStatusValue: String, Sendable, Equatable, CaseIterable {
    case pendingReview = "PENDING_REVIEW"
    case confirmed = "CONFIRMED"
    case completed = "COMPLETED"
    case cancelled = "CANCELLED"
}

/// 采购类型（与契约 `purchaseType` 对齐）。
public enum PurchaseOrderPurchaseTypeValue: String, Sendable, Equatable, CaseIterable {
    case salesLinked = "SALES_LINKED"
    case stock = "STOCK"
}

/// 采购履约状态（与契约 `fulfillmentStatus` 对齐）。
public enum PurchaseOrderFulfillmentStatusValue: String, Sendable, Equatable, CaseIterable {
    case ordered = "ORDERED"
    case preparing = "PREPARING"
    case partiallyShipped = "PARTIALLY_SHIPPED"
    case shipped = "SHIPPED"
    case signed = "SIGNED"
}

/// 采购付款状态（与契约 `paymentStatus` 对齐）。
public enum PurchaseOrderPaymentStatusValue: String, Sendable, Equatable, CaseIterable {
    case unpaid = "UNPAID"
    case partiallyPaid = "PARTIALLY_PAID"
    case paid = "PAID"
}
