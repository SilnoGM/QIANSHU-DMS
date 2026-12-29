import Foundation
import Observation
import PurchaseShipments
import SalesOrders

/// 出货信息模型读取销售订单详情的最小依赖，便于测试注入与按需读取。
protocol ShipmentSalesOrderDetailLoading: Sendable {
    func detail(id: String) async throws -> SalesOrderDetail
}

/// 将完整 `SalesOrdersServing` 适配为出货信息所需的窄协议。
struct SalesOrderDetailServiceLoader: ShipmentSalesOrderDetailLoading {
    let service: any SalesOrdersServing

    func detail(id: String) async throws -> SalesOrderDetail {
        try await service.detail(id: id)
    }
}

/// 复制出货信息模型：货件行提供唛头/品名，客户电话、地址与约定尾款按需读取关联销售订单详情。
///
/// 无销售来源时不发销售请求且对应字段为空；鉴权失效交会话失效；失败保留货件资料供重试。
@MainActor
@Observable
final class ShipmentShippingInfoModel {
    let shipment: ShipmentListItem
    let salesOrderService: (any ShipmentSalesOrderDetailLoading)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var info: ShipmentShippingInfo?
    private(set) var isLoading = true
    private(set) var errorMessage: String?

    init(
        shipment: ShipmentListItem,
        salesOrderService: (any ShipmentSalesOrderDetailLoading)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.shipment = shipment
        self.salesOrderService = salesOrderService
        self.onUnauthorized = onUnauthorized
    }

    /// 是否无销售来源（展示资料暂缺提示）。
    var missingSalesSource: Bool {
        shipment.salesSource == nil && !isLoading && errorMessage == nil
    }

    /// 是否允许复制：信息已构建且不在加载/错误态。
    var canCopy: Bool {
        ShipmentShippingInfoLogic.canCopy(
            info: info,
            isLoading: isLoading,
            errorMessage: errorMessage
        )
    }

    /// 复制文本（缺值留空）。
    var copyText: String {
        guard let info else { return "" }
        return ShipmentShippingInfoLogic.buildCopyText(info)
    }

    /// 展示字段列表。
    var fields: [ShipmentShippingInfoField] {
        guard let info else { return [] }
        return ShipmentShippingInfoLogic.fields(info)
    }

    /// 加载出货信息：有销售来源时读取销售详情，否则直接使用货件资料。
    func load() async {
        isLoading = true
        errorMessage = nil
        info = nil
        guard let source = shipment.salesSource else {
            info = ShipmentShippingInfoLogic.build(
                shippingMarkText: shipment.shippingMarkText,
                lineSummary: shipment.lineSummary,
                salesOrder: nil
            )
            isLoading = false
            return
        }
        guard let salesOrderService else {
            isLoading = false
            errorMessage = "销售订单服务暂不可用，请稍后重试"
            return
        }
        do {
            let detail = try await salesOrderService.detail(id: source.id)
            let snapshot = ShipmentSalesOrderSnapshot(
                customerName: detail.customer.name,
                customerPhone: detail.customer.phone,
                customerFullAddress: detail.customer.fullAddress,
                balanceDueAmount: detail.amounts.balanceDueAmount,
                currencyCode: detail.currency.rawValue
            )
            info = ShipmentShippingInfoLogic.build(
                shippingMarkText: shipment.shippingMarkText,
                lineSummary: shipment.lineSummary,
                salesOrder: snapshot
            )
            isLoading = false
        }
        catch is CancellationError {
            isLoading = false
        }
        catch let error as SalesOrderError {
            isLoading = false
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
        }
        catch {
            isLoading = false
            errorMessage = "出货信息加载失败，请重试"
        }
    }
}
