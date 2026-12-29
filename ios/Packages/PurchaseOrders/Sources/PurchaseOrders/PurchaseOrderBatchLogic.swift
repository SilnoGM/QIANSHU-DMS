import Foundation

/// 批量审核单条状态（对齐 Web `PurchaseBatchItemStatus`）。
public enum PurchaseOrderBatchStatus: String, Sendable, Equatable, CaseIterable {
    case idle
    case generating
    case ready
    case generateFailed = "generate-failed"
    case reviewing
    case approved
    case reviewFailed = "review-failed"
    case blocked

    /// 状态展示文案。
    public var title: String {
        switch self {
        case .idle: "待生成"
        case .generating: "生成中"
        case .ready: "已生成"
        case .generateFailed: "生成失败"
        case .reviewing: "审核中"
        case .approved: "已审核"
        case .reviewFailed: "审核失败"
        case .blocked: "已失效"
        }
    }
}

/// 批量审核单条错误载荷。
public struct PurchaseOrderBatchItemError: Equatable, Sendable {
    public let code: String?
    public let message: String
    public let retryable: Bool

    public init(code: String?, message: String, retryable: Bool) {
        self.code = code
        self.message = message
        self.retryable = retryable
    }
}

/// 汇总输入的轻量快照，供纯逻辑推导按钮与确认门禁。
public struct PurchaseOrderBatchItemSnapshot: Equatable, Sendable {
    public let status: PurchaseOrderBatchStatus
    public let previewLoaded: Bool

    public init(status: PurchaseOrderBatchStatus, previewLoaded: Bool) {
        self.status = status
        self.previewLoaded = previewLoaded
    }
}

/// 批量审核汇总统计。
public struct PurchaseOrderBatchSummary: Equatable, Sendable {
    public let total: Int
    public let active: Int
    public let idle: Int
    public let generating: Int
    public let ready: Int
    public let generateFailed: Int
    public let reviewing: Int
    public let approved: Int
    public let reviewFailed: Int
    public let blocked: Int
    public let generated: Int
    public let failed: Int
    public let loaded: Int
    public let reviewable: Int
    public let remainingPreview: Int
    public let processed: Int
    public let allGenerated: Bool
    public let canGenerate: Bool
    public let canRetry: Bool
    public let canRegenerate: Bool
    public let canConfirm: Bool
}

/// 批量审核主操作类型。
public enum PurchaseOrderBatchPrimaryAction: String, Sendable, Equatable {
    case generate
    case retry
    case regenerate
}

/// 批量审核确认按钮文案语义。
public enum PurchaseOrderBatchConfirmLabel: String, Sendable, Equatable {
    case all
    case remaining
}

/// 批量审核底部动作状态。
public struct PurchaseOrderBatchActions: Equatable, Sendable {
    public let primary: PurchaseOrderBatchPrimaryAction?
    public let primaryCompleted: Int
    public let primaryFailed: Int
    public let total: Int
    public let confirmCount: Int
    public let confirmLabel: PurchaseOrderBatchConfirmLabel
    public let confirmEnabled: Bool
    public let remainingPreview: Int
}

/// 批量审核纯逻辑：选择上限、汇总、主操作与确认门禁、服务端错误码分类（与 Web 对齐）。
public enum PurchaseOrderBatchLogic {
    /// 单次批量审核上限（选择、弹窗初始化与提交循环都以此为硬边界）。
    public static let limit = 20
    /// 批量审核默认说明文案。
    public static let defaultReason = "批量审核：采购订单审核通过，进入备货"

    // MARK: - 选择规则

    /// 非待审核行不可选；达到上限后仅允许取消已选行。
    public static func isSelectionDisabled(
        selectedIDs: Set<String>,
        orderID: String,
        orderStatus: PurchaseOrderOrderStatus,
        limit: Int = limit
    ) -> Bool {
        if selectedIDs.contains(orderID) { return false }
        return orderStatus != .pendingReview || selectedIDs.count >= limit
    }

    /// 本页可勾选 ID（跳过已选与非待审核行，只补足到全局上限）。
    public static func pageSelectableIDs(
        orders: [PurchaseOrderListItem],
        selectedIDs: Set<String>,
        limit: Int = limit
    ) -> [String] {
        let remaining = max(0, limit - selectedIDs.count)
        guard remaining > 0 else { return [] }
        var ids: [String] = []
        for order in orders {
            if ids.count >= remaining { break }
            if order.orderStatus != .pendingReview || selectedIDs.contains(order.id) { continue }
            ids.append(order.id)
        }
        return ids
    }

    // MARK: - 汇总与动作

    /// 根据条目快照推导汇总。
    public static func summarize(items: [PurchaseOrderBatchItemSnapshot]) -> PurchaseOrderBatchSummary {
        let count: (PurchaseOrderBatchStatus) -> Int = { status in
            items.filter { $0.status == status }.count
        }
        let idle = count(.idle)
        let generating = count(.generating)
        let ready = count(.ready)
        let generateFailed = count(.generateFailed)
        let reviewing = count(.reviewing)
        let approved = count(.approved)
        let reviewFailed = count(.reviewFailed)
        let blocked = count(.blocked)
        let total = items.count
        let active = total - blocked
        let generated = ready + reviewing + approved + reviewFailed
        let failed = generateFailed + reviewFailed
        let loaded = items.filter(\.previewLoaded).count
        let reviewable = ready + reviewFailed
        let remainingPreview = items.filter {
            ($0.status == .ready || $0.status == .reviewFailed) && !$0.previewLoaded
        }.count
        let processed = max(0, active - idle - generating)
        let allGenerated = active > 0
            && idle == 0
            && generating == 0
            && generateFailed == 0
        let canGenerate = idle + generateFailed > 0
        let canRetry = generateFailed > 0
        let canRegenerate = allGenerated && reviewable > 0
        let canConfirm = active > 0
            && idle == 0
            && generating == 0
            && generateFailed == 0
            && reviewing == 0
            && reviewable > 0
            && remainingPreview == 0
        return PurchaseOrderBatchSummary(
            total: total,
            active: active,
            idle: idle,
            generating: generating,
            ready: ready,
            generateFailed: generateFailed,
            reviewing: reviewing,
            approved: approved,
            reviewFailed: reviewFailed,
            blocked: blocked,
            generated: generated,
            failed: failed,
            loaded: loaded,
            reviewable: reviewable,
            remainingPreview: remainingPreview,
            processed: processed,
            allGenerated: allGenerated,
            canGenerate: canGenerate,
            canRetry: canRetry,
            canRegenerate: canRegenerate,
            canConfirm: canConfirm
        )
    }

    /// 根据汇总推导主操作与确认按钮状态。
    public static func resolveActions(
        summary: PurchaseOrderBatchSummary,
        busy: Bool
    ) -> PurchaseOrderBatchActions {
        var primary: PurchaseOrderBatchPrimaryAction?
        if summary.canRetry {
            primary = .retry
        }
        else if summary.canGenerate || summary.generating > 0 {
            primary = .generate
        }
        else if summary.canRegenerate {
            primary = .regenerate
        }
        let isRegenerate = primary == .regenerate
        return PurchaseOrderBatchActions(
            primary: primary,
            primaryCompleted: isRegenerate ? summary.reviewable : summary.generated,
            primaryFailed: summary.generateFailed,
            total: isRegenerate ? summary.reviewable : summary.active,
            confirmCount: summary.reviewable,
            confirmLabel: summary.approved > 0 ? .remaining : .all,
            confirmEnabled: !busy && summary.canConfirm,
            remainingPreview: summary.remainingPreview
        )
    }

    // MARK: - 错误码分类

    /// 是否属于会导致整批中止的鉴权/权限错误。
    public static func isAuthError(_ code: String?) -> Bool {
        guard let code else { return false }
        return [
            "FORBIDDEN",
            "UNAUTHORIZED",
            "CSRF_REJECTED",
            "PASSWORD_CHANGE_REQUIRED",
        ].contains(code)
    }

    /// 是否为可重试的生成错误码。
    public static func isRetryableError(_ code: String?) -> Bool {
        guard let code else { return true }
        return [
            "MEDIA_STORAGE_UNAVAILABLE",
            "PURCHASE_ORDER_IMAGE_GENERATION_UNAVAILABLE",
            "PURCHASE_ORDER_STATE_CHANGED",
            "PURCHASE_ORDER_IMAGE_STALE",
            "PURCHASE_ORDER_IMAGE_MARKS_REQUIRED",
            "PURCHASE_ORDER_IMAGE_UNAVAILABLE",
            "PURCHASE_ORDER_IMAGE_REQUIRED",
            "INTERNAL_ERROR",
        ].contains(code)
    }

    /// 审核提交时图片已失效类错误：应回到待生成并提示重新生成图片。
    public static func isImageStaleError(_ code: String?) -> Bool {
        guard let code else { return false }
        return [
            "PURCHASE_ORDER_IMAGE_STALE",
            "PURCHASE_ORDER_IMAGE_UNAVAILABLE",
            "PURCHASE_ORDER_IMAGE_REQUIRED",
            "PURCHASE_ORDER_IMAGE_MARKS_REQUIRED",
        ].contains(code)
    }
}
