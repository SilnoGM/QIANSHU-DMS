import Foundation
import OpenAPIRuntime

/// 采购应付订单详情响应类型别名（按采购订单读取定金/尾款应付明细）。
public typealias PurchaseOrderPayableOrderResponse = Components.Schemas.PurchasePayableOrderDto

/// 采购付款只读网络协议：仅读取按采购订单维度的应付明细，供「付款」复制文案使用。
///
/// 支付/凭证上传/财务工作台能力不在移动端实现；401/403/404/422 统一映射为 `NetworkError.api`。
public protocol PurchaseOrderPayablesAPI: Sendable {
    /// 读取采购订单的应付明细（`purchase_payables_order_detail`）。
    func purchaseOrderPayablesOrder(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderPayableOrderResponse
}

extension MobileAuthAPIClient: PurchaseOrderPayablesAPI {
    public func purchaseOrderPayablesOrder(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderPayableOrderResponse {
        let output = try await send(token: token) { client in
            try await client.purchasePayablesOrderDetail(.init(path: .init(id: orderID)))
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }
}
