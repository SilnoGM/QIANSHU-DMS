import Foundation
import OpenAPIRuntime

/// 到仓货件写操作网络协议：木架提报、金额修改、收款码/截图上传与发海快。
///
/// 读接口（货件上下文、包装厂商收款资料、包装类型字典、收款码内容）走生成客户端；
/// 写接口使用显式 JSON / multipart 请求，以精确控制严格字段白名单、幂等键与 CSRF 头。
public protocol PurchaseShipmentActionsAPI: Sendable {
    /// 查询货件木架提报上下文（`packaging_costs_shipment_context`）。
    func packagingCostShipmentContext(
        token: String,
        shipmentID: String
    ) async throws -> PackagingCostShipmentContextResponse

    /// 读取动态字典目录（复用 `dictionary_catalog_get_by_code`，用于 `warehouse.packaging_type`）。
    func packagingTypeCatalog(
        token: String,
        code: String
    ) async throws -> DictionaryCatalogResponse

    /// 读取诚信木箱固定收款资料（`packaging_payment_profiles_get`）。
    func packagingPaymentProfile(
        token: String
    ) async throws -> PackagingPaymentProfileResponse

    /// 创建木架提报（POST `packaging-cost-requests`，携带幂等键）。
    func createPackagingCostRequest(
        token: String,
        idempotencyKey: String,
        input: PackagingCostCreateRequestInput
    ) async throws -> PackagingCostCreateResponse

    /// 上传木架提报截图（multipart `packaging-cost-requests/images`）。
    func uploadPackagingCostImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingCostUploadImageResponse

    /// 修改待付款木架提报金额（PATCH `packaging-cost-requests/{id}/amount`）。
    func updatePackagingCostAmount(
        token: String,
        requestID: String,
        input: PackagingCostUpdateAmountInput
    ) async throws -> PackagingCostUpdateAmountResponse

    /// 读取付款收款码图片内容（`payment_recipient_images_get_content`）。
    func paymentRecipientImageData(
        token: String,
        mediaAssetID: String
    ) async throws -> Data

    /// 上传收款码图片（multipart `payment-recipient-images`）。
    func uploadPaymentRecipientImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PaymentRecipientImageUploadResponse

    /// 发海快（POST `sea-express/dispatch`）。
    func dispatchSeaExpress(
        token: String,
        input: SeaExpressDispatchRequestInput
    ) async throws -> SeaExpressDispatchResponse
}

extension MobileAuthAPIClient: PurchaseShipmentActionsAPI {
    public func packagingCostShipmentContext(
        token: String,
        shipmentID: String
    ) async throws -> PackagingCostShipmentContextResponse {
        let output = try await send(token: token) { client in
            try await client.packagingCostsShipmentContext(.init(
                path: .init(shipmentId: shipmentID)
            ))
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

    public func packagingTypeCatalog(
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

    public func packagingPaymentProfile(
        token: String
    ) async throws -> PackagingPaymentProfileResponse {
        let output = try await send(token: token) { client in
            try await client.packagingPaymentProfilesGet(.init())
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

    public func createPackagingCostRequest(
        token: String,
        idempotencyKey: String,
        input: PackagingCostCreateRequestInput
    ) async throws -> PackagingCostCreateResponse {
        let request = try PurchaseShipmentActionWriteRequest.makePackagingCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: PackagingCostCreateResponse.self)
    }

    public func uploadPackagingCostImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PackagingCostUploadImageResponse {
        let request = try PackagingCostImageUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            data: data,
            fileName: fileName,
            mimeType: mimeType
        )
        return try await sendSalesOrderWrite(request, as: PackagingCostUploadImageResponse.self)
    }

    public func updatePackagingCostAmount(
        token: String,
        requestID: String,
        input: PackagingCostUpdateAmountInput
    ) async throws -> PackagingCostUpdateAmountResponse {
        let request = try PurchaseShipmentActionWriteRequest.makePackagingUpdateAmount(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            requestID: requestID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: PackagingCostUpdateAmountResponse.self)
    }

    public func paymentRecipientImageData(
        token: String,
        mediaAssetID: String
    ) async throws -> Data {
        guard UUID(uuidString: mediaAssetID) != nil else {
            throw NetworkError.invalidResponse(statusCode: 404)
        }
        let output = try await send(token: token) { client in
            try await client.paymentRecipientImagesGetContent(.init(
                path: .init(id: mediaAssetID)
            ))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload),
                 .png(let payload),
                 .imageWebp(let payload):
                body = payload
            }
            do {
                return try await Data(
                    collecting: body,
                    upTo: PaymentRecipientImageUploadRequest.maxUploadBytes + 1
                )
            }
            catch {
                throw NetworkError.decoding
            }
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

    public func dispatchSeaExpress(
        token: String,
        input: SeaExpressDispatchRequestInput
    ) async throws -> SeaExpressDispatchResponse {
        let request = try PurchaseShipmentActionWriteRequest.makeSeaExpressDispatch(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SeaExpressDispatchResponse.self)
    }
}
