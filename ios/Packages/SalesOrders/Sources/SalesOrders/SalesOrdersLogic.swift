import Foundation

/// 销售订单纯逻辑：筛选草稿收敛、收款申请状态语义与列表计数辅助。
///
/// 本文件不发起网络请求，也不依赖 SwiftUI，便于对筛选/展示规则做全量单测。
public enum SalesOrdersLogic {
    /// 将筛选条件按视图模式收敛：非法状态回退默认值，待办视图不保留付款状态筛选。
    public static func normalizedFilter(
        _ filter: SalesOrderFilter,
        for viewMode: SalesOrderViewMode
    ) -> SalesOrderFilter {
        var next = filter
        if !next.statusSelection.isValid(for: viewMode) {
            next.statusSelection = .defaultSelection(for: viewMode)
        }
        if viewMode == .pending {
            next.paymentStatus = nil
        }
        if !next.isDateRangeValid {
            next.dateFrom = nil
            next.dateTo = nil
        }
        return next
    }

    /// 关键字收敛：去除首尾空白并按服务端 maxLength 截断。
    public static func normalizedKeyword(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(SalesOrderLimits.maxKeywordLength))
    }

    /// 筛选抽屉的初始草稿：基于当前已应用条件；非法日期不进入草稿。
    public static func filterDraft(from filter: SalesOrderFilter) -> SalesOrderFilter {
        var draft = filter
        if !draft.isDateRangeValid {
            draft.dateFrom = nil
            draft.dateTo = nil
        }
        return draft
    }

    /// 收款申请状态语义色：在途用信息/琥珀，通过成功，驳回危险，取消中性。
    public static func receiptStatusTone(_ status: SalesReceiptRequestStatus) -> SalesOrderTone {
        switch status {
        case .pendingReview: .warning
        case .pendingConfirm, .pendingPosting: .info
        case .approved: .success
        case .rejected: .danger
        case .cancelled: .neutral
        }
    }

    /// 状态变更维度的展示名；未知原始值回退原文。
    public static func historyStatusText(_ raw: String, dimension: SalesOrderStatusDimension) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        switch dimension {
        case .order:
            if let status = SalesOrderStatus(rawValue: trimmed) {
                return status.title
            }
        case .fulfillment:
            if let status = SalesOrderFulfillmentStatus(rawValue: trimmed) {
                return status.title
            }
        case .payment:
            if let status = SalesOrderPaymentStatus(rawValue: trimmed) {
                return status.title
            }
        case .customer, .salesInfo:
            break
        }
        return trimmed
    }

    /// 状态变更前后展示：空值/相同值按「—」或单值简化。
    public static func historyTransition(
        from rawFrom: String,
        to rawTo: String,
        dimension: SalesOrderStatusDimension
    ) -> String {
        let trimmedFrom = rawFrom.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTo = rawTo.trimmingCharacters(in: .whitespacesAndNewlines)
        // 客户/销售信息编辑历史以 BEFORE/AFTER 占位，真实变更内容在 reason 中，不能展示占位文案。
        if dimension == .customer || dimension == .salesInfo,
           trimmedFrom == "BEFORE", trimmedTo == "AFTER" {
            return ""
        }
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

    /// 列表计数展示：`ALL` 分区必须来自服务端；缺少时返回 nil，避免客户端猜总数。
    public static func allPendingCount(from counts: SalesOrderStatusCounts) -> Int? {
        guard counts.viewMode == .pending else { return nil }
        return counts.counts[.all]
    }

    /// 默认头像/人员名称兜底。
    public static func displayName(_ person: SalesOrderPerson) -> String {
        let trimmed = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未知人员" : trimmed
    }
}
