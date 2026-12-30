import Foundation
import OpenAPIRuntime

/// 木架付款只读网络协议：分页列表（含状态计数）与凭证图片内容。
///
/// 列表与图片读取均走生成客户端；数据范围由服务端按会话判定，客户端不传范围参数。
public protocol PackagingPaymentsAPI: Sendable {
    /// 分页查询包装费用列表（`packaging_costs_list`）。
    func listPackagingCosts(
        token: String,
        page: Int,
        pageSize: Int,
        status: PackagingPaymentStatusValue?,
        keyword: String?
    ) async throws -> PackagingCostListResponse

    /// 读取包装费用凭证图片（`packaging_costs_get_image`）。
    func packagingCostImageData(
        token: String,
        requestID: String,
        kind: PackagingPaymentImageKindValue
    ) async throws -> Data
}

extension MobileAuthAPIClient: PackagingPaymentsAPI {
    public func listPackagingCosts(
        token: String,
        page: Int,
        pageSize: Int,
        status: PackagingPaymentStatusValue?,
        keyword: String?
    ) async throws -> PackagingCostListResponse {
        let output = try await send(token: token) { client in
            try await client.packagingCostsList(.init(query: .init(
                page: Double(page),
                pageSize: Double(pageSize),
                status: status.map(Self.packagingPaymentStatusPayload),
                keyword: keyword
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

    public func packagingCostImageData(
        token: String,
        requestID: String,
        kind: PackagingPaymentImageKindValue
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.packagingCostsGetImage(.init(path: .init(
                id: requestID,
                kind: Self.packagingPaymentImageKindPayload(kind)
            )))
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
                    upTo: SalesOrderDocumentUploadRequest.maxUploadBytes + 1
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

    private static func packagingPaymentStatusPayload(
        _ value: PackagingPaymentStatusValue
    ) -> Operations.PackagingCostsList.Input.Query.StatusPayload {
        switch value {
        case .pendingPayment: .pendingPayment
        case .paid: .paid
        case .cancelled: .cancelled
        }
    }

    private static func packagingPaymentImageKindPayload(
        _ value: PackagingPaymentImageKindValue
    ) -> Operations.PackagingCostsGetImage.Input.Path.KindPayload {
        switch value {
        case .packaging: .packaging
        case .quotation: .quotation
        case .payment: .payment
        }
    }
}
