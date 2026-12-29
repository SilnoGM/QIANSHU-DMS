import Foundation
import Observation
import PurchaseOrders
import UIKit

/// 批量审核单条状态快照（UI 直接观察）。
struct PurchaseOrderBatchReviewItem: Identifiable {
    let order: PurchaseOrderListItem
    var status: PurchaseOrderBatchStatus = .idle
    var detail: PurchaseOrderDetail?
    var draft: PurchaseOrderImageDraft?
    var previewImage: UIImage?
    var previewError: String?
    var error: PurchaseOrderBatchItemError?
    var note: String?

    var id: String { order.id }
    var previewLoaded: Bool { previewImage != nil }
}

/// 批量审核运行阶段：预加载已有草稿、批量生成图片、批量审核。
enum PurchaseOrderBatchRunning: Equatable {
    case preload
    case generate
    case review
}

/// 批量生成模式：首次生成、失败重试、重新生成（已有图片）。
enum PurchaseOrderBatchGenerationMode {
    case generate
    case retry
    case regenerate
}

/// 批量审核单条被阻塞错误（订单已审核通过/已取消等，不计入失败重试）。
private struct PurchaseOrderBatchBlockedError: Error {
    let message: String
}

/// 批量审核模型：按 Web 状态机顺序执行预加载→生成图片→确认审核，最多 20 单。
///
/// 每条订单独立记录状态与错误；鉴权/权限错误终止整批，订单状态变化标记阻塞，
/// 图片失效回到待生成，409 状态变化会重读详情区分已审核/已取消/仍需重新生成。
@MainActor
@Observable
final class PurchaseOrderBatchReviewModel {
    let service: (any PurchaseOrdersReviewServing)?
    private let onUnauthorized: @MainActor () -> Void

    var reason: String = PurchaseOrderBatchLogic.defaultReason
    private(set) var items: [PurchaseOrderBatchReviewItem] = []
    private(set) var running: PurchaseOrderBatchRunning?
    private(set) var stopRequested = false
    private(set) var actionErrorMessage: String?
    private(set) var hasInitialized = false

    init(
        orders: [PurchaseOrderListItem],
        service: (any PurchaseOrdersReviewServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.items = orders.prefix(PurchaseOrderBatchLogic.limit).map {
            PurchaseOrderBatchReviewItem(order: $0)
        }
    }

    /// 是否正在处理（预加载/生成/审核任一阶段）。
    var isBusy: Bool { running != nil }

    /// 运行生成或审核期间禁止关闭，必须先停止并等待当前订单完成。
    var isCloseDisabled: Bool {
        running == .generate || running == .review
    }

    /// 是否显示停止按钮。
    var canStop: Bool {
        running == .generate || running == .review
    }

    /// 是否可关闭（停止后仍需等待当前请求结束）。
    var canDismiss: Bool {
        !isCloseDisabled && !isBusy
    }

    /// 汇总统计。
    var summary: PurchaseOrderBatchSummary {
        PurchaseOrderBatchLogic.summarize(items: items.map {
            PurchaseOrderBatchItemSnapshot(status: $0.status, previewLoaded: $0.previewLoaded)
        })
    }

    /// 底部主操作与确认按钮状态。
    var actions: PurchaseOrderBatchActions {
        PurchaseOrderBatchLogic.resolveActions(summary: summary, busy: isBusy)
    }

    /// 待审核合计金额（已生成/审核失败的订单）。
    var reviewAmountText: String {
        var total = Decimal.zero
        for item in items where item.status == .ready || item.status == .reviewFailed {
            let raw = item.detail?.amounts.purchaseTotalAmount ?? item.order.purchaseTotalAmount
            if let value = PurchaseOrdersFormatting.parseDecimal(raw) {
                total += value
            }
        }
        return PurchaseOrdersFormatting.formatDecimal(total)
    }

    // MARK: - 初始化（预加载已有草稿）

    /// 打开弹窗后检查已有图片草稿：仅列表快照有唛头且草稿 `isCurrent` 时恢复预览。
    func initializeIfNeeded() async {
        guard !hasInitialized else { return }
        hasInitialized = true
        guard let service else {
            actionErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        guard !items.isEmpty else { return }
        running = .preload
        for index in items.indices {
            if Task.isCancelled { break }
            let order = items[index].order
            if order.orderStatus != .pendingReview {
                items[index].status = .blocked
                items[index].note = "采购订单已不在待审核状态"
                continue
            }
            if order.shippingMarkText == nil {
                continue
            }
            do {
                let draft = try await service.imageDraft(orderID: order.id)
                if Task.isCancelled { break }
                if let draft, draft.isCurrent {
                    items[index].status = .ready
                    items[index].draft = draft
                    await loadPreview(at: index, service: service)
                    if actionErrorMessage != nil { break }
                }
            }
            catch is CancellationError {
                break
            }
            catch {
                if isAuthFailure(error) {
                    handleAuthFailure(error)
                    break
                }
                // 读取已有草稿失败不阻塞重新生成，生成阶段会重新校验。
            }
        }
        if running == .preload {
            running = nil
        }
    }

    // MARK: - 图片生成

    /// 执行主操作：生成待生成、重试失败或重新生成已有图片。
    func runPrimary() async {
        guard let primary = actions.primary, !isBusy else { return }
        switch primary {
        case .generate: await startGeneration(.generate)
        case .retry: await startGeneration(.retry)
        case .regenerate: await startGeneration(.regenerate)
        }
    }

    /// 重试单张预览图片加载。
    func retryPreview(itemID: String) async {
        guard !isBusy, let service, let index = items.firstIndex(where: { $0.id == itemID }) else {
            return
        }
        running = .preload
        await loadPreview(at: index, service: service)
        if running == .preload {
            running = nil
        }
    }

    /// 请求停止批量生成或审核；当前进行中的订单会完成后再停止。
    func stop() {
        guard running == .generate || running == .review else { return }
        stopRequested = true
    }

    private func startGeneration(_ mode: PurchaseOrderBatchGenerationMode) async {
        guard let service, !isBusy else { return }
        let targetIDs: [String] = items.compactMap { item in
            switch mode {
            case .generate:
                return item.status == .idle ? item.id : nil
            case .retry:
                return item.status == .generateFailed ? item.id : nil
            case .regenerate:
                return (item.status == .ready || item.status == .reviewFailed) ? item.id : nil
            }
        }
        guard !targetIDs.isEmpty else { return }
        actionErrorMessage = nil
        stopRequested = false
        running = .generate
        defer {
            running = nil
            stopRequested = false
        }
        for id in targetIDs {
            if stopRequested || Task.isCancelled { break }
            guard let index = items.firstIndex(where: { $0.id == id }) else { continue }
            items[index].status = .generating
            items[index].error = nil
            items[index].note = nil
            if mode == .regenerate {
                items[index].previewImage = nil
                items[index].previewError = nil
            }
            do {
                try await generateItem(
                    at: index,
                    regenerate: mode == .regenerate,
                    service: service
                )
                if Task.isCancelled { break }
                items[index].status = .ready
                items[index].error = nil
                items[index].previewImage = nil
                items[index].previewError = nil
                await loadPreview(at: index, service: service)
                if actionErrorMessage != nil { break }
            }
            catch is CancellationError {
                break
            }
            catch let blocked as PurchaseOrderBatchBlockedError {
                items[index].status = .blocked
                items[index].note = blocked.message
                items[index].error = nil
            }
            catch {
                let mapped = mapError(error)
                items[index].status = .generateFailed
                items[index].error = mapped
                if isAuthFailure(error) {
                    handleAuthFailure(error)
                    break
                }
            }
        }
    }

    private func generateItem(
        at index: Int,
        regenerate: Bool,
        service: any PurchaseOrdersReviewServing
    ) async throws {
        let order = items[index].order
        for attempt in 0..<2 {
            do {
                let loaded = try await service.detail(orderID: order.id)
                guard loaded.orderStatus == .pendingReview else {
                    throw PurchaseOrderBatchBlockedError(
                        message: loaded.orderStatus == .cancelled ? "采购订单已取消" : "采购订单已审核通过"
                    )
                }
                let prepared = try await service.prepareShippingMarks(
                    orderID: order.id,
                    expectedVersion: loaded.version
                )
                guard prepared.orderStatus == .pendingReview else {
                    throw PurchaseOrderBatchBlockedError(message: "采购订单已审核通过")
                }
                let generated = try await service.generateImageDraft(
                    orderID: order.id,
                    expectedVersion: prepared.version,
                    regenerate: regenerate
                )
                items[index].detail = prepared
                items[index].draft = generated
                return
            }
            catch let blocked as PurchaseOrderBatchBlockedError {
                throw blocked
            }
            catch is CancellationError {
                throw CancellationError()
            }
            catch {
                if attempt == 0, errorCode(error) == "PURCHASE_ORDER_STATE_CHANGED" {
                    continue
                }
                throw error
            }
        }
    }

    private func loadPreview(
        at index: Int,
        service: any PurchaseOrdersReviewServing
    ) async {
        guard index < items.count, let draft = items[index].draft else { return }
        let orderID = items[index].order.id
        items[index].previewError = nil
        do {
            let data = try await service.imageDraftData(orderID: orderID, draftID: draft.id)
            guard index < items.count, items[index].draft?.id == draft.id else { return }
            guard let image = UIImage(data: data) else {
                items[index].previewImage = nil
                items[index].previewError = "采购单图片加载失败，请重新加载。"
                return
            }
            items[index].previewImage = image
            items[index].previewError = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            if isAuthFailure(error) {
                handleAuthFailure(error)
                return
            }
            guard index < items.count, items[index].draft?.id == draft.id else { return }
            items[index].previewImage = nil
            items[index].previewError = "采购单图片加载失败，请重新加载。"
        }
    }

    // MARK: - 批量审核确认

    /// 顺序确认审核所有已生成/审核失败的订单；共享同一审核说明。
    func confirmAll() async {
        guard let service, !isBusy, actions.confirmEnabled else { return }
        if let validation = PurchaseOrderReviewLogic.validateReviewReason(reason) {
            actionErrorMessage = validation
            return
        }
        let targetIDs = items.compactMap { item -> String? in
            ((item.status == .ready || item.status == .reviewFailed) && item.draft != nil) ? item.id : nil
        }
        guard !targetIDs.isEmpty else { return }
        let normalizedReason = PurchaseOrderReviewLogic.normalizedReason(reason)
        let reasonText = normalizedReason.isEmpty ? nil : normalizedReason
        actionErrorMessage = nil
        stopRequested = false
        running = .review
        defer {
            running = nil
            stopRequested = false
        }
        for id in targetIDs {
            if stopRequested || Task.isCancelled { break }
            guard let index = items.firstIndex(where: { $0.id == id }) else { continue }
            guard let draft = items[index].draft else {
                items[index].status = .idle
                continue
            }
            let expectedVersion = items[index].detail?.version ?? draft.orderVersion
            items[index].status = .reviewing
            items[index].error = nil
            do {
                let updated = try await service.reviewOrder(
                    orderID: id,
                    expectedVersion: expectedVersion,
                    imageDraftID: draft.id,
                    reason: reasonText
                )
                items[index].status = .approved
                items[index].detail = updated
                items[index].error = nil
                items[index].note = nil
            }
            catch is CancellationError {
                break
            }
            catch {
                let mapped = mapError(error)
                if isAuthFailure(error) {
                    items[index].status = .reviewFailed
                    items[index].error = mapped
                    handleAuthFailure(error)
                    break
                }
                if mapped.code == "PURCHASE_ORDER_STATE_CHANGED" {
                    await resolveReviewConflict(
                        at: index,
                        error: mapped,
                        service: service
                    )
                    continue
                }
                if PurchaseOrderBatchLogic.isImageStaleError(mapped.code) {
                    items[index].status = .idle
                    items[index].draft = nil
                    items[index].previewImage = nil
                    items[index].previewError = nil
                    items[index].error = PurchaseOrderBatchItemError(
                        code: mapped.code,
                        message: "采购订单内容已变化，请重新生成图片",
                        retryable: mapped.retryable
                    )
                    continue
                }
                items[index].status = .reviewFailed
                items[index].error = mapped
            }
        }
    }

    /// 审核遇版本冲突时重读详情：已审核/已取消转入终态，仍待审核则回到待生成。
    private func resolveReviewConflict(
        at index: Int,
        error: PurchaseOrderBatchItemError,
        service: any PurchaseOrdersReviewServing
    ) async {
        let orderID = items[index].order.id
        do {
            let latest = try await service.detail(orderID: orderID)
            if Task.isCancelled { return }
            if latest.orderStatus == .confirmed || latest.orderStatus == .completed {
                items[index].status = .approved
                items[index].detail = latest
                items[index].error = nil
                items[index].note = "该订单已完成审核"
            }
            else if latest.orderStatus == .cancelled {
                items[index].status = .blocked
                items[index].detail = latest
                items[index].error = nil
                items[index].note = "该订单已取消"
                items[index].draft = nil
                items[index].previewImage = nil
                items[index].previewError = nil
            }
            else {
                items[index].status = .idle
                items[index].detail = latest
                items[index].draft = nil
                items[index].previewImage = nil
                items[index].previewError = nil
                items[index].error = PurchaseOrderBatchItemError(
                    code: error.code,
                    message: "采购订单内容已变化，请重新生成图片",
                    retryable: error.retryable
                )
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            if isAuthFailure(error) {
                handleAuthFailure(error)
            }
            let mapped = mapError(error)
            items[index].status = .reviewFailed
            items[index].error = mapped
        }
    }

    // MARK: - 错误映射

    private func errorCode(_ error: Error) -> String? {
        (error as? PurchaseOrderError)?.apiError?.code
    }

    private func isAuthFailure(_ error: Error) -> Bool {
        guard let purchaseError = error as? PurchaseOrderError else { return false }
        return purchaseError.isUnauthorized
            || PurchaseOrderBatchLogic.isAuthError(purchaseError.apiError?.code)
    }

    private func handleAuthFailure(_ error: Error) {
        let mapped = mapError(error)
        actionErrorMessage = mapped.message
        if (error as? PurchaseOrderError)?.isUnauthorized == true {
            onUnauthorized()
        }
    }

    private func mapError(_ error: Error) -> PurchaseOrderBatchItemError {
        if let purchaseError = error as? PurchaseOrderError {
            let code = purchaseError.apiError?.code
            return PurchaseOrderBatchItemError(
                code: code,
                message: purchaseError.userMessage,
                retryable: PurchaseOrderBatchLogic.isRetryableError(code)
            )
        }
        return PurchaseOrderBatchItemError(
            code: nil,
            message: "操作失败，请重试",
            retryable: true
        )
    }
}
