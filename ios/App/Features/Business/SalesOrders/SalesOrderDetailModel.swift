import Foundation
import Observation
import SalesOrders

/// 销售订单详情页模型：主详情与收款申请独立加载、独立失败，互不阻塞。
///
/// 主详情失败为整页错误态（支持重试）；收款申请失败只在对应卡片内展示重试；
/// 401 统一交给会话失效处理。首期只读，无写操作后的状态刷新需求。
@MainActor
@Observable
final class SalesOrderDetailModel {
    let orderID: String
    let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: SalesOrderDetail?
    private(set) var receiptPage: SalesReceiptRequestPage?
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var isNotFound = false
    private(set) var receiptErrorMessage: String?
    private(set) var isReceiptLoading = false

    private var detailGeneration = 0
    private var receiptGeneration = 0
    private let receiptPageSize = 20

    init(
        orderID: String,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.orderID = orderID
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 首屏加载：详情成功后再加载收款申请；详情不存在时不请求收款申请。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        await loadDetail(initial: true)
        if detail != nil {
            await loadReceiptRequests()
        }
    }

    /// 下拉刷新：重拉详情与收款申请。
    func refresh() async {
        await loadDetail(initial: detail == nil)
        if detail != nil {
            await loadReceiptRequests()
        }
    }

    /// 重试整页详情。
    func retryInitial() async {
        await loadDetail(initial: detail == nil)
        if detail != nil {
            await loadReceiptRequests()
        }
    }

    /// 重试收款申请区块。
    func retryReceiptRequests() async {
        await loadReceiptRequests()
    }

    /// 写操作返回完整订单详情后直接替换当前快照，避免额外闪烁。
    func applyUpdatedDetail(_ updated: SalesOrderDetail) {
        detail = updated
    }

    /// 写操作成功或结果未知后刷新详情与收款申请（以服务端最新状态为准）。
    func reloadForAction() async {
        await loadDetail(initial: false)
        if detail != nil {
            await loadReceiptRequests()
        }
    }

    private func loadDetail(initial: Bool) async {
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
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
            guard generation == detailGeneration else {
                return
            }
            detail = response
            isInitialLoading = false
            isRefreshing = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == detailGeneration else {
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                isNotFound = salesOrderError.isNotFound
                errorMessage = salesOrderError.isNotFound
                    ? "订单不存在或已不可见"
                    : salesOrderError.userMessage
            }
            else {
                errorMessage = "订单详情加载失败，请稍后重试"
            }
        }
    }

    private func loadReceiptRequests() async {
        guard let service else {
            receiptErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        receiptGeneration += 1
        let generation = receiptGeneration
        isReceiptLoading = true
        receiptErrorMessage = nil
        do {
            let response = try await service.receiptRequests(
                orderID: orderID,
                page: 1,
                pageSize: receiptPageSize
            )
            guard generation == receiptGeneration else {
                return
            }
            receiptPage = response
            isReceiptLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == receiptGeneration else {
                return
            }
            isReceiptLoading = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                receiptErrorMessage = salesOrderError.userMessage
            }
            else {
                receiptErrorMessage = "收款申请加载失败，请稍后重试"
            }
        }
    }
}
