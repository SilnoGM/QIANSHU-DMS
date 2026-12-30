import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 货件寄仓只读网络协议：列表、状态计数、详情、产品主图与仓库字典目录。
///
/// 寄仓域权限为 `shipment-storage:read`，服务端不做 DataScope 过滤；
/// 产品主图使用寄仓专用读取接口（不能复用采购单图片接口）。
public protocol ShipmentStorageAPI: Sendable {
    /// 分页查询寄仓记录（`shipment_storage_list`）。
    func listShipmentStorage(
        token: String,
        status: ShipmentStorageStatusValue?,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> ShipmentStoragePageResponse

    /// 查询寄仓状态计数（`shipment_storage_status_counts`）。
    func shipmentStorageStatusCounts(
        token: String,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?
    ) async throws -> ShipmentStorageStatusCountsResponse

    /// 读取寄仓详情（`shipment_storage_detail`）。
    func shipmentStorageDetail(
        token: String,
        storageRecordID: String
    ) async throws -> ShipmentStorageDetailResponse

    /// 读取寄仓产品主图字节（`shipment_storage_get_product_main_image`，`variant=thumb`）。
    func shipmentStorageProductMainImageData(
        token: String,
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data

    /// 读取动态字典目录（复用 `dictionary_catalog_get_by_code`，用于仓库筛选）。
    func shipmentStorageDictionaryCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse

    /// 创建货件寄仓调货申请（`shipment_storage_claim_request_create`）。
    func createShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        input: ShipmentStorageClaimRequestInput
    ) async throws -> ShipmentStorageClaimRequestAck

    /// 撤回货件寄仓调货申请（`shipment_storage_claim_request_withdraw`）。
    func withdrawShipmentStorageClaimRequest(
        token: String,
        storageRecordID: String,
        requestID: String
    ) async throws -> ShipmentStorageClaimRequestAck
}

extension MobileAuthAPIClient: ShipmentStorageAPI {
    /// 分页查询寄仓记录（生成客户端请求与错误归一化）。
    public func listShipmentStorage(
        token: String,
        status: ShipmentStorageStatusValue?,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> ShipmentStoragePageResponse {
        let output = try await send(token: token) { client in
            try await client.shipmentStorageList(.init(query: .init(
                storageId: nil,
                status: status.map(Self.shipmentStorageStatusPayload),
                locationScope: locationScope.map(Self.shipmentStorageLocationScopePayload),
                warehouseValue: warehouseValue,
                keyword: keyword,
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

    /// 查询寄仓状态计数（不传状态条件）。
    public func shipmentStorageStatusCounts(
        token: String,
        locationScope: ShipmentStorageLocationScopeValue?,
        warehouseValue: String?,
        keyword: String?
    ) async throws -> ShipmentStorageStatusCountsResponse {
        let output = try await send(token: token) { client in
            try await client.shipmentStorageStatusCounts(.init(query: .init(
                storageId: nil,
                status: nil,
                locationScope: locationScope.map(Self.shipmentStorageStatusCountsLocationPayload),
                warehouseValue: warehouseValue,
                keyword: keyword,
                page: nil,
                pageSize: nil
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

    /// 读取寄仓详情。
    public func shipmentStorageDetail(
        token: String,
        storageRecordID: String
    ) async throws -> ShipmentStorageDetailResponse {
        let output = try await send(token: token) { client in
            try await client.shipmentStorageDetail(.init(path: .init(storageRecordId: storageRecordID)))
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
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取寄仓产品主图缩略图字节（仅接受图片响应）。
    public func shipmentStorageProductMainImageData(
        token: String,
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.shipmentStorageGetProductMainImage(.init(
                path: .init(
                    storageRecordId: storageRecordID,
                    lineId: lineID,
                    productMediaId: productMediaID
                ),
                query: .init(variant: .thumb)
            ))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                body = payload
            case .videoMp4, .videoQuicktime, .videoWebm, .videoXM4v:
                throw NetworkError.decoding
            }
            return try await Self.collect(body, upTo: 16 * 1024 * 1024)
        case .partialContent:
            throw NetworkError.invalidResponse(statusCode: 206)
        case .notModified:
            throw NetworkError.invalidResponse(statusCode: 304)
        case .badRequest(let response):
            throw apiError(statusCode: 400, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .notFound(let response):
            throw apiError(statusCode: 404, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .rangeNotSatisfiable:
            throw NetworkError.invalidResponse(statusCode: 416)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    /// 读取仓库筛选词典（复用业务字典目录接口）。
    public func shipmentStorageDictionaryCatalog(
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

    private static func shipmentStorageStatusPayload(
        _ value: ShipmentStorageStatusValue
    ) -> Operations.ShipmentStorageList.Input.Query.StatusPayload {
        switch value {
        case .inStorage: .inStorage
        case .reserved: .reserved
        case .claimed: .claimed
        case .voided: .voided
        }
    }

    private static func shipmentStorageLocationScopePayload(
        _ value: ShipmentStorageLocationScopeValue
    ) -> Operations.ShipmentStorageList.Input.Query.LocationScopePayload {
        switch value {
        case .mainland: .mainland
        case .overseas: .overseas
        }
    }

    private static func shipmentStorageStatusCountsLocationPayload(
        _ value: ShipmentStorageLocationScopeValue
    ) -> Operations.ShipmentStorageStatusCounts.Input.Query.LocationScopePayload {
        switch value {
        case .mainland: .mainland
        case .overseas: .overseas
        }
    }
}
