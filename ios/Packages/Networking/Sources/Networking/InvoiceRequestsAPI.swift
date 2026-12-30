import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 开票申请网络协议：列表、状态计数、详情、发票照片读取、创建/重新提交/关联销售单与汇率读取。
///
/// 读接口全部走生成客户端；写接口手工构造严格 JSON 并统一携带 Bearer、CSRF 与契约头。
public protocol InvoiceRequestsAPI: Sendable {
    /// 分页查询开票申请列表（`invoice_requests_list`）。
    func listInvoiceRequests(
        token: String,
        status: InvoiceRequestStatusValue?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> InvoiceRequestPageResponse

    /// 查询开票申请状态统计（`invoice_requests_status_counts`，仅关键词生效）。
    func invoiceRequestStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> InvoiceRequestStatusCountsResponse

    /// 读取开票申请详情（`invoice_requests_get`）。
    func invoiceRequestDetail(
        token: String,
        id: String
    ) async throws -> InvoiceRequestDetailResponse

    /// 读取发票照片字节（`invoice_requests_get_document`）；variant 为 nil 时读取原件。
    func invoiceRequestDocumentData(
        token: String,
        id: String,
        variant: InvoiceRequestDocumentVariantValue?
    ) async throws -> Data

    /// 创建开票申请（`invoice_requests_create`，带幂等键）。
    func createInvoiceRequest(
        token: String,
        input: InvoiceRequestFormInput,
        requestKey: String
    ) async throws -> InvoiceRequestMutationAck

    /// 重新提交已退回的开票申请（`invoice_requests_resubmit`）。
    func resubmitInvoiceRequest(
        token: String,
        id: String,
        input: InvoiceRequestFormInput,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck

    /// 关联/清空开票申请销售单（`invoice_requests_link_sales_order`）。
    func linkInvoiceRequestSalesOrder(
        token: String,
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck

    /// 读取汇率列表（`exchange_rates_list`），申请页取台币当前汇率用于预估成本。
    func listExchangeRates(
        token: String,
        page: Int,
        pageSize: Int
    ) async throws -> ExchangeRatePageResponse
}

extension MobileAuthAPIClient: InvoiceRequestsAPI {
    /// 分页查询开票申请列表。
    public func listInvoiceRequests(
        token: String,
        status: InvoiceRequestStatusValue?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> InvoiceRequestPageResponse {
        let output = try await send(token: token) { client in
            try await client.invoiceRequestsList(.init(query: .init(
                page: Double(page),
                pageSize: Double(pageSize),
                status: status.map(Self.invoiceRequestListStatusPayload),
                keyword: keyword,
                issuedView: nil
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

    /// 查询开票申请状态统计。
    public func invoiceRequestStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> InvoiceRequestStatusCountsResponse {
        let output = try await send(token: token) { client in
            try await client.invoiceRequestsStatusCounts(.init(query: .init(
                status: nil,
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

    /// 读取开票申请详情。
    public func invoiceRequestDetail(
        token: String,
        id: String
    ) async throws -> InvoiceRequestDetailResponse {
        let output = try await send(token: token) { client in
            try await client.invoiceRequestsGet(.init(path: .init(id: id)))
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

    /// 读取发票照片字节。
    public func invoiceRequestDocumentData(
        token: String,
        id: String,
        variant: InvoiceRequestDocumentVariantValue?
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.invoiceRequestsGetDocument(.init(
                path: .init(id: id),
                query: .init(variant: variant.map(Self.invoiceRequestDocumentVariantPayload))
            ))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
                body = payload
            }
            return try await Self.collect(body, upTo: 16 * 1024 * 1024)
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

    /// 创建开票申请。
    public func createInvoiceRequest(
        token: String,
        input: InvoiceRequestFormInput,
        requestKey: String
    ) async throws -> InvoiceRequestMutationAck {
        let request = try InvoiceRequestWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            input: input,
            requestKey: requestKey
        )
        return try await sendSalesOrderWrite(request, as: InvoiceRequestMutationAck.self)
    }

    /// 重新提交已退回的开票申请。
    public func resubmitInvoiceRequest(
        token: String,
        id: String,
        input: InvoiceRequestFormInput,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck {
        let request = try InvoiceRequestWriteRequest.makeResubmit(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            id: id,
            input: input,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: InvoiceRequestMutationAck.self)
    }

    /// 关联/清空开票申请销售单。
    public func linkInvoiceRequestSalesOrder(
        token: String,
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck {
        let request = try InvoiceRequestWriteRequest.makeLinkSalesOrder(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            id: id,
            salesOrderID: salesOrderID,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: InvoiceRequestMutationAck.self)
    }

    /// 读取汇率列表。
    public func listExchangeRates(
        token: String,
        page: Int,
        pageSize: Int
    ) async throws -> ExchangeRatePageResponse {
        let output = try await send(token: token) { client in
            try await client.exchangeRatesList(.init(query: .init(
                query: nil,
                status: nil,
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

    private static func invoiceRequestListStatusPayload(
        _ value: InvoiceRequestStatusValue
    ) -> Operations.InvoiceRequestsList.Input.Query.StatusPayload {
        switch value {
        case .pendingReview: .pendingReview
        case .returned: .returned
        case .notified: .notified
        case .issued: .issued
        case .settled: .settled
        case .cancelled: .cancelled
        }
    }

    private static func invoiceRequestDocumentVariantPayload(
        _ value: InvoiceRequestDocumentVariantValue
    ) -> Operations.InvoiceRequestsGetDocument.Input.Query.VariantPayload {
        switch value {
        case .thumb: .thumb
        }
    }
}
