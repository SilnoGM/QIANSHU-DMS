import Foundation
import OpenAPIRuntime

/// 销售订单 Phase 3（开单/改单）网络能力：生成客户端读取 + 显式 JSON 写请求。
///
/// 写入接口没有在生成客户端里直接调用，是因为服务端要求 `remark`/`description`
/// 等可空键显式出现为 `null` 并严格拒绝未知键；显式 JSON 构造能精确控制键集合。
extension MobileAuthAPIClient {
    public func currencyCatalog(token: String) async throws -> [SalesOrderCurrencyCatalogResponse] {
        let output = try await send(token: token) { client in
            try await client.currencyCatalogList(.init())
        }
        switch output {
        case .ok(let response):
            return try response.body.json
        case .unauthorized(let response):
            throw apiError(statusCode: 401, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .forbidden(let response):
            throw apiError(statusCode: 403, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func regionSelectionOptions(
        token: String,
        parentID: String?
    ) async throws -> [SalesOrderRegionOptionResponse] {
        let output = try await send(token: token) { client in
            try await client.regionSelectionOptionsList(.init(query: .init(parentId: parentID)))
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

    public func regionSelectionSearch(
        token: String,
        query: String,
        limit: Int
    ) async throws -> SalesOrderRegionSearchResponse {
        let output = try await send(token: token) { client in
            try await client.regionSelectionSearch(.init(query: .init(query: query, limit: limit)))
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

    public func salesOrderProductOptions(
        token: String,
        currency: SalesOrderCurrencyValue,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionsResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersProductOptions(.init(query: .init(
                currencyCode: Self.currencyPayload(currency),
                keyword: query.keyword,
                supplierValue: query.supplierValue,
                categoryName: query.categoryName,
                productHeadName: query.productHeadName,
                unclassified: query.unclassified,
                page: query.page,
                pageSize: query.pageSize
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
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func salesOrderProductOptionImageData(
        token: String,
        productID: String,
        mediaID: String,
        currency: SalesOrderCurrencyValue
    ) async throws -> Data {
        let currencyPayload: Operations.SalesOrdersGetProductOptionMainImage.Input.Query.CurrencyCodePayload = switch currency {
        case .twd: .twd
        case .myr: .myr
        }
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetProductOptionMainImage(.init(
                path: .init(productId: productID, productMediaId: mediaID),
                query: .init(currencyCode: currencyPayload, variant: .thumb)
            ))
        }
        switch output {
        case .ok(let response):
            return try await Self.collectProductOptionImageBody(response.body)
        case .notModified:
            throw NetworkError.invalidResponse(statusCode: 304)
        case .partialContent:
            throw NetworkError.invalidResponse(statusCode: 206)
        case .rangeNotSatisfiable:
            throw NetworkError.invalidResponse(statusCode: 416)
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

    public func salesOrderEditContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderEditContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetEditContext(.init(path: .init(salesOrderId: orderID)))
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

    public func salesOrderProductEditContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderProductEditContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetProductEditContext(.init(path: .init(salesOrderId: orderID)))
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

    public func salesOrderProductEditOptions(
        token: String,
        orderID: String,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionsResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetProductEditOptions(.init(
                path: .init(salesOrderId: orderID),
                query: .init(
                    keyword: query.keyword,
                    supplierValue: query.supplierValue,
                    categoryName: query.categoryName,
                    productHeadName: query.productHeadName,
                    unclassified: query.unclassified,
                    page: query.page,
                    pageSize: query.pageSize
                )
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
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func salesOrderProductEditOptionImageData(
        token: String,
        orderID: String,
        productID: String,
        mediaID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetProductEditOptionMainImage(.init(
                path: .init(
                    salesOrderId: orderID,
                    productId: productID,
                    productMediaId: mediaID
                ),
                query: .init(variant: .thumb)
            ))
        }
        switch output {
        case .ok(let response):
            return try await Self.collectProductEditOptionImageBody(response.body)
        case .notModified:
            throw NetworkError.invalidResponse(statusCode: 304)
        case .partialContent:
            throw NetworkError.invalidResponse(statusCode: 206)
        case .rangeNotSatisfiable:
            throw NetworkError.invalidResponse(statusCode: 416)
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

    public func createSalesOrder(
        token: String,
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) async throws -> SalesOrderDetailResponse {
        let request = try SalesOrderWriteRequest.makeCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SalesOrderDetailResponse.self)
    }

    public func updateSalesOrderInfo(
        token: String,
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) async throws -> SalesOrderEditContextResponse {
        let request = try SalesOrderWriteRequest.makeInfoUpdate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SalesOrderEditContextResponse.self)
    }

    public func updateSalesOrderProducts(
        token: String,
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) async throws -> SalesOrderProductsUpdateResponse {
        let request = try SalesOrderWriteRequest.makeProductsUpdate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SalesOrderProductsUpdateResponse.self)
    }

    /// 发送显式 JSON 写请求并解码响应；服务端 JSON 错误统一映射为 `NetworkError.api`。
    private func sendSalesOrderWrite<T: Decodable>(
        _ request: URLRequest,
        as type: T.Type
    ) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await uploadSession.data(for: request)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        }
        catch {
            throw NetworkError.transport
        }
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.transport
        }
        if (200..<300).contains(http.statusCode) {
            do {
                return try Self.salesOrderWriteDecoder.decode(type, from: data)
            }
            catch {
                throw NetworkError.decoding
            }
        }
        let payload = try? Self.salesOrderWriteErrorDecoder.decode(
            Components.Schemas.ApiError.self,
            from: data
        )
        throw apiError(
            statusCode: http.statusCode,
            payload: payload,
            requestId: http.value(forHTTPHeaderField: "X-Request-Id")
        )
    }

    private static func collectProductOptionImageBody(
        _ body: Operations.SalesOrdersGetProductOptionMainImage.Output.Ok.Body
    ) async throws -> Data {
        switch body {
        case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
            return try await collect(payload, upTo: 16 * 1024 * 1024)
        default:
            throw NetworkError.decoding
        }
    }

    private static func collectProductEditOptionImageBody(
        _ body: Operations.SalesOrdersGetProductEditOptionMainImage.Output.Ok.Body
    ) async throws -> Data {
        switch body {
        case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
            return try await collect(payload, upTo: 16 * 1024 * 1024)
        default:
            throw NetworkError.decoding
        }
    }

    private static func currencyPayload(
        _ currency: SalesOrderCurrencyValue
    ) -> Operations.SalesOrdersProductOptions.Input.Query.CurrencyCodePayload {
        switch currency {
        case .twd: .twd
        case .myr: .myr
        }
    }

    /// 写响应日期可能带毫秒；同时兼容不带小数秒的 ISO 8601 字符串。
    private static let salesOrderWriteDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) {
                return date
            }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: value) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Invalid ISO 8601 date"
            )
        }
        return decoder
    }()

    private static let salesOrderWriteErrorDecoder = JSONDecoder()
}
