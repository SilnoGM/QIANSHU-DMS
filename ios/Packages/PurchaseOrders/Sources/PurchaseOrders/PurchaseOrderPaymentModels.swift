import Foundation

/// 采购应付款项类型（仅定金/尾款两类）。
public enum PurchaseOrderPayableType: String, Sendable, Equatable, CaseIterable {
    case deposit = "DEPOSIT"
    case balance = "BALANCE"

    /// 展示文案。
    public var title: String {
        switch self {
        case .deposit: "定金"
        case .balance: "尾款"
        }
    }
}

/// 采购应付款项状态。
public enum PurchaseOrderPayableStatus: String, Sendable, Equatable, CaseIterable {
    case pendingPayment = "PENDING_PAYMENT"
    case paid = "PAID"
    case noPayment = "NO_PAYMENT"
    case cancelled = "CANCELLED"

    /// 展示文案。
    public var title: String {
        switch self {
        case .pendingPayment: "待付款"
        case .paid: "已付清"
        case .noPayment: "无需付款"
        case .cancelled: "已取消"
        }
    }
}

/// 采购应付款项（单笔定金或尾款）。
public struct PurchaseOrderPayable: Equatable, Sendable, Identifiable {
    public let id: String
    public let paymentType: PurchaseOrderPayableType
    public let dueAmount: String
    public let remainingAmount: String
    public let status: PurchaseOrderPayableStatus

    public init(
        id: String,
        paymentType: PurchaseOrderPayableType,
        dueAmount: String,
        remainingAmount: String,
        status: PurchaseOrderPayableStatus
    ) {
        self.id = id
        self.paymentType = paymentType
        self.dueAmount = dueAmount
        self.remainingAmount = remainingAmount
        self.status = status
    }
}

/// 按采购订单聚合的应付明细。
public struct PurchaseOrderPayableOrder: Equatable, Sendable, Identifiable {
    public let id: String
    public let orderNo: String
    public let items: [PurchaseOrderPayable]

    public init(id: String, orderNo: String, items: [PurchaseOrderPayable]) {
        self.id = id
        self.orderNo = orderNo
        self.items = items
    }
}
