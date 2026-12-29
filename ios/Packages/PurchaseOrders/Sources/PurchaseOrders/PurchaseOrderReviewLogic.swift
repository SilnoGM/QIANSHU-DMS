import Foundation

/// 采购审核纯逻辑：权限、订单状态、审核上下文与图片草稿版本的准入校验，以及原因校验。
///
/// 与 Web 审核弹窗口径保持一致：不仅校验 `PENDING_REVIEW`，还要求图片草稿
/// `isCurrent`、订单 ID 与版本号完全匹配且图片预览已加载，审核通过才可提交。
public enum PurchaseOrderReviewLogic {
    /// 审核/驳回原因最大长度（与契约一致）。
    public static let maxReasonLength = 500

    /// 原因规范化：NFKC 归一化后去除首尾空白，保留内部换行。
    public static func normalizedReason(_ raw: String) -> String {
        raw.precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 校验审核通过可选原因；超长返回可直接展示的错误文案。
    public static func validateReviewReason(_ raw: String) -> String? {
        let normalized = normalizedReason(raw)
        if normalized.count > maxReasonLength {
            return "审核意见不能超过 \(maxReasonLength) 个字符"
        }
        return nil
    }

    /// 校验驳回必填原因。
    public static func validateRejectReason(_ raw: String) -> String? {
        let normalized = normalizedReason(raw)
        if normalized.isEmpty {
            return "请填写驳回原因"
        }
        if normalized.count > maxReasonLength {
            return "驳回原因不能超过 \(maxReasonLength) 个字符"
        }
        return nil
    }

    /// 当前账号是否具备采购审核权限。
    public static func canReview(permissions: [String]) -> Bool {
        permissions.contains(PurchaseOrdersLogic.reviewPermission)
    }

    /// 是否允许生成/重新生成审核图片草稿。
    public static func canGenerateImage(
        detail: PurchaseOrderDetail?,
        context: PurchaseOrderReviewContext?,
        permissions: [String]
    ) -> Bool {
        guard canReview(permissions: permissions),
              let detail,
              detail.orderStatus == .pendingReview,
              let context,
              context.available
        else {
            return false
        }
        return true
    }

    /// 图片草稿是否可用于当前订单版本的审核。
    public static func isImageDraftUsable(
        _ draft: PurchaseOrderImageDraft?,
        for detail: PurchaseOrderDetail?
    ) -> Bool {
        guard let draft, let detail else { return false }
        return draft.isCurrent
            && draft.purchaseOrderID == detail.id
            && draft.orderVersion == detail.version
    }

    /// 是否允许审核通过：需满足生成资格、草稿可用且预览图片已加载。
    public static func canApprove(
        detail: PurchaseOrderDetail?,
        context: PurchaseOrderReviewContext?,
        draft: PurchaseOrderImageDraft?,
        hasPreviewImage: Bool,
        permissions: [String]
    ) -> Bool {
        guard hasPreviewImage,
              isImageDraftUsable(draft, for: detail)
        else {
            return false
        }
        return canGenerateImage(detail: detail, context: context, permissions: permissions)
    }

    /// 是否允许驳回：不依赖审核上下文与图片草稿，但必须处于待审核状态且有审核权限。
    public static func canReject(
        detail: PurchaseOrderDetail?,
        permissions: [String]
    ) -> Bool {
        canReview(permissions: permissions) && detail?.orderStatus == .pendingReview
    }

    /// 非待审核状态提示；待审核返回 nil。
    public static func terminalNotice(for detail: PurchaseOrderDetail) -> String? {
        if detail.isRejected {
            return "该采购单已被驳回，不能再次审核"
        }
        switch detail.orderStatus {
        case .pendingReview:
            return nil
        case .confirmed, .completed:
            return "该采购单已审核通过，无需重复审核"
        case .cancelled:
            return "该采购单已取消，不能审核"
        }
    }
}
