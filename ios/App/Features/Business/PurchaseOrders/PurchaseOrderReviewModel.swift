import Foundation
import Observation
import PurchaseOrders
import UIKit

/// 驳回提交结果：成功（页面自动返回）、表单校验失败（留在驳回弹窗）或请求失败（弹窗关闭，页面展示错误）。
enum PurchaseOrderRejectResult: Equatable {
    case completed
    case validation(String)
    case failed
}

/// 采购审核流程页模型：重读详情、加载审核上下文与图片草稿、生成图片、审核通过/驳回。
///
/// 所有写操作以最新 `detail.version` 为乐观锁；图片草稿必须同时满足 `isCurrent`、
/// 订单 ID 与版本号匹配且 PNG 预览已加载，才允许审核通过。任何审核/生成失败都会
/// 重新加载详情、上下文与草稿（结果未知时提示用户确认最新状态，不自动重试）。
@MainActor
@Observable
final class PurchaseOrderReviewModel {
    let orderID: String
    let service: (any PurchaseOrdersReviewServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: PurchaseOrderDetail?
    private(set) var reviewContext: PurchaseOrderReviewContext?
    private(set) var imageDraft: PurchaseOrderImageDraft?
    private(set) var previewImage: UIImage?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    /// 详情首次加载失败（页面主体无数据时展示）。
    private(set) var loadErrorMessage: String?
    /// 页面顶部错误：详情/上下文/草稿加载失败或写操作失败。
    private(set) var errorMessage: String?
    /// 图片草稿内容下载/解码失败，展示在审核图片区。
    private(set) var imageErrorMessage: String?
    private(set) var isGeneratingImage = false
    private(set) var isSubmitting = false
    /// 审核通过/驳回成功后的返回提示；视图监听后回调列表并返回。
    private(set) var completionMessage: String?

    init(
        orderID: String,
        service: (any PurchaseOrdersReviewServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orderID = orderID
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    // MARK: - 派生状态

    /// 首次详情加载中（用于页面主体加载态）。
    var isInitialLoading: Bool {
        isLoading
    }

    /// 是否存在进行中的生成或提交操作。
    var isBusy: Bool {
        isGeneratingImage || isSubmitting
    }

    /// 当前订单是否仍处于待审核。
    var isPendingReview: Bool {
        detail?.orderStatus == .pendingReview
    }

    /// 非待审核状态的提示文案；仍待审核时为 nil。
    var terminalNotice: String? {
        detail.flatMap(PurchaseOrderReviewLogic.terminalNotice)
    }

    /// 是否允许生成/重新生成审核图片。
    var canGenerateImage: Bool {
        !isBusy && PurchaseOrderReviewLogic.canGenerateImage(
            detail: detail,
            context: reviewContext,
            permissions: permissions
        )
    }

    /// 是否允许提交审核通过。
    var canApprove: Bool {
        !isBusy && PurchaseOrderReviewLogic.canApprove(
            detail: detail,
            context: reviewContext,
            draft: imageDraft,
            hasPreviewImage: previewImage != nil,
            permissions: permissions
        )
    }

    /// 是否允许提交驳回。
    var canReject: Bool {
        !isBusy && PurchaseOrderReviewLogic.canReject(
            detail: detail,
            permissions: permissions
        )
    }

    /// 当前草稿是否可用于当前订单版本。
    var isImageDraftUsable: Bool {
        PurchaseOrderReviewLogic.isImageDraftUsable(imageDraft, for: detail)
    }

    /// 是否存在已过期或与订单版本不匹配的图片草稿。
    var hasStaleImageDraft: Bool {
        imageDraft != nil && !isImageDraftUsable
    }

    // MARK: - 加载

    /// 首次进入加载详情、审核上下文与已有图片草稿。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reload(clearError: true, showLoader: true)
    }

    /// 下拉刷新或错误重试：清空旧错误并重新加载最新状态。
    func refresh() async {
        await reload(clearError: true, showLoader: detail == nil)
    }

    private func reload(clearError: Bool, showLoader: Bool) async {
        guard let service else {
            loadErrorMessage = PurchaseOrderError.notConfigured.userMessage
            isLoading = false
            return
        }
        if showLoader {
            isLoading = true
        }
        if clearError {
            errorMessage = nil
        }
        loadErrorMessage = nil
        do {
            let loaded = try await service.detail(orderID: orderID)
            detail = loaded
            isLoading = false
            guard loaded.orderStatus == .pendingReview else {
                // 非待审核订单不再加载审核上下文与图片，页面展示终态说明与只读信息。
                reviewContext = nil
                imageDraft = nil
                previewImage = nil
                imageErrorMessage = nil
                return
            }
            await loadSupport(for: loaded, clearError: clearError, service: service)
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if handleUnauthorized(error) { return }
            let message = Self.message(error, fallback: "采购单详情加载失败，请重试")
            if detail == nil {
                loadErrorMessage = message
            }
            else if clearError || errorMessage == nil {
                errorMessage = message
            }
        }
    }

    /// 加载审核上下文与最近图片草稿；失败时保留详情并记录错误，审核状态保持禁用。
    private func loadSupport(
        for loaded: PurchaseOrderDetail,
        clearError: Bool,
        service: any PurchaseOrdersReviewServing
    ) async {
        do {
            reviewContext = try await service.context(orderID: orderID)
        }
        catch is CancellationError {
            return
        }
        catch {
            if handleUnauthorized(error) { return }
            reviewContext = nil
            if clearError || errorMessage == nil {
                errorMessage = "审核上下文加载失败：\(Self.message(error, fallback: "请稍后重试"))"
            }
        }

        do {
            let existing = try await service.imageDraft(orderID: orderID)
            imageDraft = existing
            previewImage = nil
            imageErrorMessage = nil
            if let existing, PurchaseOrderReviewLogic.isImageDraftUsable(existing, for: loaded) {
                await fetchPreview(for: existing, service: service)
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            if handleUnauthorized(error) { return }
            imageDraft = nil
            previewImage = nil
            if clearError || errorMessage == nil {
                errorMessage = "审核图片草稿加载失败：\(Self.message(error, fallback: "请稍后重试"))"
            }
        }
    }

    /// 下载并解码指定草稿 PNG；仅当草稿仍为当前草稿时应用结果。
    private func fetchPreview(
        for draft: PurchaseOrderImageDraft,
        service: any PurchaseOrdersReviewServing
    ) async {
        do {
            let data = try await service.imageDraftData(orderID: orderID, draftID: draft.id)
            guard imageDraft?.id == draft.id else { return }
            guard let image = UIImage(data: data) else {
                previewImage = nil
                imageErrorMessage = "审核图片草稿解析失败，请重新生成"
                return
            }
            previewImage = image
            imageErrorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            if handleUnauthorized(error) { return }
            guard imageDraft?.id == draft.id else { return }
            previewImage = nil
            imageErrorMessage = "审核图片草稿加载失败，请重新生成或稍后重试"
        }
    }

    /// 写操作失败后保留错误提示并重新加载最新详情、上下文与草稿。
    private func reloadAfterFailure(message: String) async {
        errorMessage = message
        await reload(clearError: false, showLoader: false)
    }

    // MARK: - 图片草稿生成

    /// 生成或重新生成审核图片：先准备发运唛头（可能推进版本），再按新版本生成草稿并下载预览。
    func generateImage() async {
        guard !isBusy, let service, let current = detail else { return }
        guard PurchaseOrderReviewLogic.canGenerateImage(
            detail: current,
            context: reviewContext,
            permissions: permissions
        ) else {
            if let reviewContext, !reviewContext.available {
                errorMessage = reviewContext.blockedMessage
            }
            return
        }
        errorMessage = nil
        imageErrorMessage = nil
        isGeneratingImage = true
        defer { isGeneratingImage = false }
        let regenerate = imageDraft != nil
        do {
            let updated = try await service.prepareShippingMarks(
                orderID: orderID,
                expectedVersion: current.version
            )
            detail = updated
            guard updated.orderStatus == .pendingReview else {
                reviewContext = nil
                imageDraft = nil
                previewImage = nil
                return
            }
            let generated = try await service.generateImageDraft(
                orderID: orderID,
                expectedVersion: updated.version,
                regenerate: regenerate
            )
            imageDraft = generated
            previewImage = nil
            if PurchaseOrderReviewLogic.isImageDraftUsable(generated, for: updated) {
                await fetchPreview(for: generated, service: service)
            }
            else {
                errorMessage = "图片草稿与当前采购单版本不一致，请重新生成"
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            if handleUnauthorized(error) { return }
            await reloadAfterFailure(
                message: Self.actionFailureMessage(error, fallback: "审核图片生成失败，请重试")
            )
        }
    }

    // MARK: - 审核通过 / 驳回

    /// 提交审核通过；原因选填，最长 500 字。
    func approve(reason raw: String) async {
        guard !isBusy, let service, let current = detail else { return }
        if let validation = PurchaseOrderReviewLogic.validateReviewReason(raw) {
            errorMessage = validation
            return
        }
        guard let draft = imageDraft,
              PurchaseOrderReviewLogic.canApprove(
                detail: current,
                context: reviewContext,
                draft: draft,
                hasPreviewImage: previewImage != nil,
                permissions: permissions
              )
        else {
            if let reviewContext, !reviewContext.available {
                errorMessage = reviewContext.blockedMessage
            }
            else if previewImage == nil {
                errorMessage = imageErrorMessage ?? "审核图片尚未就绪，请先生成并确认审核图片"
            }
            else {
                errorMessage = "当前采购单不满足审核通过条件，请刷新后重试"
            }
            return
        }
        let normalizedReason = PurchaseOrderReviewLogic.normalizedReason(raw)
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let result = try await service.reviewOrder(
                orderID: orderID,
                expectedVersion: current.version,
                imageDraftID: draft.id,
                reason: normalizedReason.isEmpty ? nil : normalizedReason
            )
            detail = result
            completionMessage = "采购单审核通过"
        }
        catch is CancellationError {
            return
        }
        catch {
            if handleUnauthorized(error) { return }
            await reloadAfterFailure(
                message: Self.actionFailureMessage(error, fallback: "采购单审核失败，请重试")
            )
        }
    }

    /// 提交驳回；原因为必填，最长 500 字。
    ///
    /// 返回 `.validation` 时留在弹窗展示校验错误；返回 `.failed` 时弹窗关闭，
    /// 页面顶部展示重新加载后的错误提示；成功时设置 `completionMessage` 触发返回。
    func reject(reason raw: String) async -> PurchaseOrderRejectResult {
        guard !isBusy else { return .validation("当前正在处理，请稍候") }
        guard let service, let current = detail else {
            return .validation("采购单信息尚未加载完成，请稍后重试")
        }
        if let validation = PurchaseOrderReviewLogic.validateRejectReason(raw) {
            return .validation(validation)
        }
        guard PurchaseOrderReviewLogic.canReject(detail: current, permissions: permissions) else {
            errorMessage = "当前采购单不可驳回，请刷新后确认订单状态"
            await reload(clearError: false, showLoader: false)
            return .failed
        }
        let normalizedReason = PurchaseOrderReviewLogic.normalizedReason(raw)
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let result = try await service.rejectOrder(
                orderID: orderID,
                expectedVersion: current.version,
                reason: normalizedReason
            )
            detail = result
            completionMessage = "采购单已驳回"
            return .completed
        }
        catch is CancellationError {
            return .failed
        }
        catch {
            if handleUnauthorized(error) { return .failed }
            await reloadAfterFailure(
                message: Self.actionFailureMessage(error, fallback: "驳回采购单失败，请重试")
            )
            return .failed
        }
    }

    // MARK: - 错误处理

    private func handleUnauthorized(_ error: Error) -> Bool {
        guard let purchaseError = error as? PurchaseOrderError, purchaseError.isUnauthorized else {
            return false
        }
        onUnauthorized()
        return true
    }

    private static func message(_ error: Error, fallback: String) -> String {
        if let purchaseError = error as? PurchaseOrderError {
            return purchaseError.userMessage
        }
        return fallback
    }

    /// 写操作失败后的统一提示：结果未知/版本冲突时强调已刷新，要求用户确认而非盲目重试。
    private static func actionFailureMessage(_ error: Error, fallback: String) -> String {
        if let purchaseError = error as? PurchaseOrderError {
            if purchaseError.isConflict {
                return "采购单状态或版本已变化，已重新加载最新状态，请确认后再操作"
            }
            if purchaseError.isOutcomeUnknown {
                return "操作结果未知，已重新加载最新采购单状态，请确认结果后再操作，不要重复提交"
            }
            return "\(purchaseError.userMessage)（已重新加载最新采购单状态）"
        }
        return "\(fallback)（已重新加载最新采购单状态）"
    }
}
