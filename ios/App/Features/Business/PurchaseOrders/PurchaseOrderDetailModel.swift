import Foundation
import Observation
import PurchaseOrders

/// 采购订单详情页模型：首期只读，负责详情加载、刷新、404 与登录失效处理。
@MainActor
@Observable
final class PurchaseOrderDetailModel {
    let orderID: String
    let service: (any PurchaseOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: PurchaseOrderDetail?
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var isNotFound = false
    private(set) var paymentMethodLabels: [String: String] = [:]

    private var detailGeneration = 0

    init(
        orderID: String,
        service: (any PurchaseOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orderID = orderID
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 首次进入加载详情。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await loadDetail(initial: true)
    }

    /// 下拉刷新：重新读取详情。
    func refresh() async {
        await loadDetail(initial: detail == nil)
    }

    /// 重试首屏加载。
    func retryInitial() async {
        await loadDetail(initial: detail == nil)
    }

    private func loadDetail(initial: Bool) async {
        guard let service else {
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            isInitialLoading = false
            isRefreshing = false
            return
        }
        detailGeneration += 1
        let generation = detailGeneration
        if initial || detail == nil {
            isInitialLoading = true
            isRefreshing = false
        }
        else {
            isRefreshing = true
        }
        errorMessage = nil
        isNotFound = false
        do {
            let response = try await service.detail(id: orderID)
            guard generation == detailGeneration else { return }
            detail = response
            isInitialLoading = false
            isRefreshing = false
            await loadPaymentMethodOptionsIfNeeded()
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == detailGeneration else { return }
            isInitialLoading = false
            isRefreshing = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                isNotFound = purchaseError.isNotFound
                errorMessage = purchaseError.isNotFound
                    ? "采购订单不存在或已不可见"
                    : purchaseError.userMessage
            }
            else {
                errorMessage = "采购订单详情加载失败，请稍后重试"
            }
        }
    }

    /// 付款方式字典失败不阻塞详情展示；未命中或失败时回退原始值。
    private func loadPaymentMethodOptionsIfNeeded() async {
        guard let service, paymentMethodLabels.isEmpty else { return }
        do {
            let options = try await service.paymentMethodOptions()
            paymentMethodLabels = Dictionary(
                uniqueKeysWithValues: options.map { ($0.value, $0.label) }
            )
        }
        catch is CancellationError {
            return
        }
        catch let error as PurchaseOrderError where error.isUnauthorized {
            onUnauthorized()
        }
        catch {
            // 字典失败仅影响展示中文名；保留原始 paymentMethod 文本。
        }
    }

    /// 付款方式展示文案：优先字典标签，否则原始值。
    func paymentMethodLabel(for raw: String) -> String {
        paymentMethodLabels[raw] ?? raw
    }
}
