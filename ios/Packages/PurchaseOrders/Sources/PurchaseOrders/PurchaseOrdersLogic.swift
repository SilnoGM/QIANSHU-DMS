import Foundation

/// 采购订单纯逻辑：筛选草稿收敛、关键字规范化与历史状态文案。
///
/// 不发起网络请求、不依赖 SwiftUI，便于对筛选与展示规则做单测。
public enum PurchaseOrdersLogic {
    /// 按视图模式收敛筛选：非法状态回退当前视图默认状态，非法日期范围清空。
    public static func normalizedFilter(
        _ filter: PurchaseOrderFilter,
        for viewMode: PurchaseOrderViewMode
    ) -> PurchaseOrderFilter {
        var next = filter
        if !next.statusSelection.isValid(for: viewMode) {
            next.statusSelection = .defaultSelection(for: viewMode)
        }
        if !next.isDateRangeValid {
            next.orderDateFrom = nil
            next.orderDateTo = nil
        }
        return next
    }

    /// 关键字收敛：去除首尾空白并按服务端 128 上限截断。
    public static func normalizedKeyword(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(PurchaseOrderLimits.maxKeywordLength))
    }

    /// 筛选抽屉初始草稿：非法日期不进入草稿。
    public static func filterDraft(from filter: PurchaseOrderFilter) -> PurchaseOrderFilter {
        var draft = filter
        if !draft.isDateRangeValid {
            draft.orderDateFrom = nil
            draft.orderDateTo = nil
        }
        return draft
    }

    /// 状态历史展示文案；未知原始值回退原文。
    public static func historyStatusText(_ raw: String, dimension: PurchaseOrderStatusDimension) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        switch dimension {
        case .order:
            if let status = PurchaseOrderOrderStatus(rawValue: trimmed) {
                return status.title
            }
        case .fulfillment:
            if let status = PurchaseOrderFulfillmentStatus(rawValue: trimmed) {
                return status.title
            }
        case .payment:
            if let status = PurchaseOrderPaymentStatus(rawValue: trimmed) {
                return status.title
            }
        }
        return trimmed
    }

    /// 状态变更前后展示：空值/相同值简化。
    public static func historyTransition(
        from rawFrom: String,
        to rawTo: String,
        dimension: PurchaseOrderStatusDimension
    ) -> String {
        let trimmedFrom = rawFrom.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTo = rawTo.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = historyStatusText(rawFrom, dimension: dimension)
        let to = historyStatusText(rawTo, dimension: dimension)
        if trimmedFrom.isEmpty {
            return to
        }
        if trimmedTo.isEmpty {
            return from
        }
        if from == to {
            return from
        }
        return "\(from) → \(to)"
    }

    /// 列表状态选项标题：有计数时附「标题 数量」。
    public static func statusOptionTitle(
        _ selection: PurchaseOrderStatusSelection,
        viewMode: PurchaseOrderViewMode,
        counts: PurchaseOrderStatusCounts?
    ) -> String {
        let title = selection.title(in: viewMode)
        guard let counts else {
            return title
        }
        return "\(title) \(counts.count(for: selection))"
    }
}
