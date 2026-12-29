import Foundation
import OpenAPIRuntime

/// 到仓货件只读网络协议：货件列表、状态计数（含逐仓库计数）、详情与目的地仓库字典。
///
/// 仅覆盖到仓货件页面的只读接口；列表与计数固定携带 `excludeStoragePool=true`
/// 以排除已释放进寄仓池的货件。全部读操作走生成客户端。
public protocol PurchaseShipmentsAPI: Sendable {
    /// 分页查询采购货件列表（`purchase_shipments_list`）。
    func listPurchaseShipments(
        token: String,
        view: PurchaseShipmentViewValue,
        sort: PurchaseShipmentSortValue,
        keyword: String?,
        destinationWarehouseValue: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseShipmentPageResponse

    /// 查询货件状态计数与逐仓库计数（`purchase_shipments_status_counts`）。
    func purchaseShipmentStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseShipmentStatusCountsResponse

    /// 读取货件详情（`purchase_shipments_detail`）。
    func purchaseShipmentDetail(
        token: String,
        partID: String
    ) async throws -> PurchaseShipmentDetailResponse

    /// 读取动态字典目录（复用 `dictionary_catalog_get_by_code`，用于 `mainland.warehouse`）。
    func shipmentDictionaryCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse
}

extension MobileAuthAPIClient: PurchaseShipmentsAPI {
    public func listPurchaseShipments(
        token: String,
        view: PurchaseShipmentViewValue,
        sort: PurchaseShipmentSortValue,
        keyword: String?,
        destinationWarehouseValue: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseShipmentPageResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseShipmentsList(.init(query: .init(
                keyword: keyword,
                destinationWarehouseValue: destinationWarehouseValue,
                excludeStoragePool: true,
                view: Self.shipmentViewPayload(view),
                sort: Self.shipmentSortPayload(sort),
                page: page,
                pageSize: pageSize
            )))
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
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func purchaseShipmentStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseShipmentStatusCountsResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseShipmentsStatusCounts(.init(query: .init(
                keyword: keyword,
                excludeStoragePool: true
            )))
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
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func purchaseShipmentDetail(
        token: String,
        partID: String
    ) async throws -> PurchaseShipmentDetailResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseShipmentsDetail(.init(path: .init(partId: partID)))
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

    public func shipmentDictionaryCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse {
        let output = try await send(token: token) { client in
            try await client.dictionaryCatalogGetByCode(.init(path: .init(code: code)))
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

    private static func shipmentViewPayload(
        _ value: PurchaseShipmentViewValue
    ) -> Operations.PurchaseShipmentsList.Input.Query.ViewPayload {
        switch value {
        case .shipped: .shipped
        case .warehouseReceived: .warehouseReceived
        }
    }

    private static func shipmentSortPayload(
        _ value: PurchaseShipmentSortValue
    ) -> Operations.PurchaseShipmentsList.Input.Query.SortPayload {
        switch value {
        case .shippedDesc: .shippedDesc
        case .warehouseReceivedDesc: .warehouseReceivedDesc
        }
    }
}
