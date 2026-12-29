import Foundation
import Networking

/// 采购审核工作台页签：对齐 Web 四个视图及服务端 `reviewView`。
public enum PurchaseOrderReviewTab: String, Sendable, Equatable, CaseIterable, Identifiable {
    case pendingReview = "PENDING_REVIEW"
    case approved = "APPROVED"
    case rejected = "REJECTED"
    case cancelled = "CANCELLED"

    public var id: String { rawValue }

    /// 对应契约 `reviewView` 枚举值。
    public var networkValue: PurchaseOrderReviewViewValue {
        switch self {
        case .pendingReview: .pendingReview
        case .approved: .approved
        case .rejected: .rejected
        case .cancelled: .cancelled
        }
    }

    /// 页签文案。
    public var title: String {
        switch self {
        case .pendingReview: "待审核"
        case .approved: "已通过"
        case .rejected: "已驳回"
        case .cancelled: "已取消"
        }
    }

    /// 空态说明。
    public var emptyDescription: String {
        switch self {
        case .pendingReview: "当前没有待审核的采购单"
        case .approved: "当前没有已通过的采购单"
        case .rejected: "当前没有已驳回的采购单"
        case .cancelled: "当前没有已取消的采购单"
        }
    }
}

/// 采购审核工作台列表查询：仅支持审核视图、关键字与分页（与 Web 查询参数一致）。
public struct PurchaseOrderReviewListQuery: Equatable, Sendable {
    public let view: PurchaseOrderReviewTab
    public let keyword: String?
    public let page: Int
    public let pageSize: Int

    public init(
        view: PurchaseOrderReviewTab,
        keyword: String?,
        page: Int,
        pageSize: Int = PurchaseOrderLimits.defaultPageSize
    ) {
        let normalized = keyword.map(PurchaseOrdersLogic.normalizedKeyword) ?? ""
        self.view = view
        self.keyword = normalized.isEmpty ? nil : normalized
        self.page = max(page, 1)
        self.pageSize = min(max(pageSize, 1), PurchaseOrderLimits.maxPageSize)
    }
}

/// 采购审核四个页签的派生计数。
///
/// 已通过 = `CONFIRMED + COMPLETED`；已取消 = `max(0, CANCELLED - REJECTED)`，
/// 因为服务端将驳回单持久化为 CANCELLED 并另附驳回记录，列表页签需要剥离。
public struct PurchaseOrderReviewCounts: Equatable, Sendable {
    public let counts: [PurchaseOrderReviewTab: Int]

    public init(counts: [PurchaseOrderReviewTab: Int] = [:]) {
        self.counts = counts
    }

    /// 取某页签计数，缺省为 0。
    public func count(for view: PurchaseOrderReviewTab) -> Int {
        counts[view] ?? 0
    }
}

/// 采购审核上下文可用性：不可用时给出服务端阻塞原因，禁止生成图片与审核通过。
public struct PurchaseOrderReviewContext: Equatable, Sendable {
    public let available: Bool
    public let message: String

    public init(available: Bool, message: String?) {
        self.available = available
        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.message = trimmed
    }

    /// 阻塞提示文案（服务端未返回 message 时兜底）。
    public var blockedMessage: String {
        message.isEmpty ? "当前采购单不满足审核条件，请刷新后确认订单状态" : message
    }
}

/// 采购审核图片草稿元数据；PNG 内容需携带 Bearer 另行下载。
public struct PurchaseOrderImageDraft: Equatable, Sendable, Identifiable {
    public let id: String
    public let purchaseOrderID: String
    public let orderVersion: Int
    public let templateVersion: String
    public let generatedAt: Date
    public let generatedBy: PurchaseOrderActor
    public let contentURL: String
    public let isCurrent: Bool

    public init(
        id: String,
        purchaseOrderID: String,
        orderVersion: Int,
        templateVersion: String,
        generatedAt: Date,
        generatedBy: PurchaseOrderActor,
        contentURL: String,
        isCurrent: Bool
    ) {
        self.id = id
        self.purchaseOrderID = purchaseOrderID
        self.orderVersion = orderVersion
        self.templateVersion = templateVersion
        self.generatedAt = generatedAt
        self.generatedBy = generatedBy
        self.contentURL = contentURL
        self.isCurrent = isCurrent
    }
}
