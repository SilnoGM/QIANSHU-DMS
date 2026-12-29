import Foundation
import Observation
import PurchaseShipments

/// 货件详情模型：读取 `purchase_shipments_detail`，支持下拉刷新、404 与 401 区分。
@MainActor
@Observable
final class WarehouseArrivalDetailModel {
    let shipmentID: String
    let service: (any PurchaseShipmentsServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: ShipmentDetail?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var isNotFound = false

    init(
        shipmentID: String,
        service: (any PurchaseShipmentsServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.shipmentID = shipmentID
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 首次进入加载货件详情。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reload(showLoader: true, clearError: true)
    }

    /// 下拉刷新或错误重试。
    func refresh() async {
        await reload(showLoader: detail == nil, clearError: true)
    }

    /// 重试首屏或刷新失败。
    func retryInitial() async {
        await reload(showLoader: detail == nil, clearError: true)
    }

    private func reload(showLoader: Bool, clearError: Bool) async {
        guard let service else {
            errorMessage = ShipmentError.notConfigured.userMessage
            isLoading = false
            return
        }
        if showLoader { isLoading = true }
        if clearError {
            errorMessage = nil
            isNotFound = false
        }
        do {
            let loaded = try await service.detail(id: shipmentID)
            detail = loaded
            errorMessage = nil
            isNotFound = false
            isLoading = false
        }
        catch is CancellationError {
            isLoading = false
        }
        catch {
            isLoading = false
            if let shipmentError = error as? ShipmentError {
                if shipmentError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                isNotFound = shipmentError.isNotFound
                errorMessage = shipmentError.userMessage
            }
            else {
                errorMessage = "货件详情加载失败，请稍后重试"
            }
        }
    }
}
