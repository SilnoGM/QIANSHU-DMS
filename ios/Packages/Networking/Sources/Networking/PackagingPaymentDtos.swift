import Foundation

/// 木架付款分页列表响应（含列表、分页与三状态计数）。
public typealias PackagingCostListResponse = Components.Schemas.PackagingCostRequestPageDto

/// 木架付款状态筛选值（与契约 `status` 对齐）。
public enum PackagingPaymentStatusValue: String, Sendable, Equatable, CaseIterable {
    /// 待付款。
    case pendingPayment = "PENDING_PAYMENT"
    /// 已付款。
    case paid = "PAID"
    /// 已取消。
    case cancelled = "CANCELLED"
}

/// 木架提报/付款凭证图片类别（与契约 `kind` 对齐）。
public enum PackagingPaymentImageKindValue: String, Sendable, Equatable, CaseIterable {
    /// 包装完成截图。
    case packaging = "PACKAGING"
    /// 报价截图。
    case quotation = "QUOTATION"
    /// 付款截图。
    case payment = "PAYMENT"
}
