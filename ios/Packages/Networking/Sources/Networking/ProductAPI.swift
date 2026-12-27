import Foundation
import OpenAPIRuntime

extension MobileAuthAPIClient: ProductCatalogAPI {
    public func listProducts(
        token: String,
        keyword: String?,
        supplierValue: String?,
        categoryID: String?,
        productHeadID: String?,
        status: ProductStatusValue?,
        page: Int,
        pageSize: Int
    ) async throws -> ProductPageResponse {
        let statusPayload: Operations.ProductsList.Input.Query.StatusPayload? = status.map { value in
            switch value {
            case .active: .active
            case .inactive: .inactive
            }
        }
        let output = try await send(token: token) { client in
            try await client.productsList(.init(query: .init(
                keyword: keyword,
                supplierValue: supplierValue,
                categoryId: categoryID,
                productHeadId: productHeadID,
                status: statusPayload,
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

    public func getProduct(token: String, id: String) async throws -> ProductListItemResponse {
        let output = try await send(token: token) { client in
            try await client.productsGetById(.init(path: .init(productId: id)))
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

    public func productTaxonomyTree(token: String) async throws -> ProductTaxonomyTreeResponse {
        let output = try await send(token: token) { client in
            try await client.productsTaxonomyTree(.init())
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
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func productMediaData(
        token: String,
        productID: String,
        mediaID: String,
        variant: ProductImageVariant?
    ) async throws -> Data {
        let variantPayload: Operations.ProductsGetMediaContent.Input.Query.VariantPayload? = variant.map { value in
            switch value {
            case .thumb: .thumb
            }
        }
        let output = try await send(token: token) { client in
            try await client.productsGetMediaContent(.init(
                path: .init(productId: productID, productMediaId: mediaID),
                query: .init(variant: variantPayload)
            ))
        }
        switch output {
        case .ok(let response):
            return try await Self.productImageData(from: response.body)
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
        case .notModified:
            throw NetworkError.invalidResponse(statusCode: 304)
        case .rangeNotSatisfiable:
            throw NetworkError.invalidResponse(statusCode: 416)
        case .partialContent:
            throw NetworkError.invalidResponse(statusCode: 206)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func listMyProductAliases(
        token: String,
        productIDs: [String]?
    ) async throws -> ProductAliasListResponse {
        let joined: String?
        if let productIDs, !productIDs.isEmpty {
            joined = productIDs.joined(separator: ",")
        }
        else {
            joined = nil
        }
        let output = try await send(token: token) { client in
            try await client.productAliasesListMine(.init(query: .init(productIds: joined)))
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

    public func upsertMyProductAlias(
        token: String,
        productID: String,
        alias: String
    ) async throws -> ProductAliasResponse {
        let output = try await send(token: token) { client in
            try await client.productAliasesUpsertMine(.init(
                path: .init(productId: productID),
                headers: .init(xQianshuCSRF: ._1),
                body: .json(.init(alias: alias))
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

    public func clearMyProductAlias(token: String, productID: String) async throws {
        let output = try await send(token: token) { client in
            try await client.productAliasesClearMine(.init(
                path: .init(productId: productID),
                headers: .init(xQianshuCSRF: ._1)
            ))
        }
        switch output {
        case .noContent:
            return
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

    public func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse {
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

    /// 产品媒体接口只读取图片内容；视频内容不通过该辅助方法加载。
    /// 读取产品媒体字节：图片上限 32MB，视频上限 64MB（超限按解码失败处理）。
    private static func productImageData(
        from body: Operations.ProductsGetMediaContent.Output.Ok.Body
    ) async throws -> Data {
        let httpBody: HTTPBody
        let maxBytes: Int
        switch body {
        case .jpeg(let payload), .png(let payload), .imageWebp(let payload):
            httpBody = payload
            maxBytes = 32 * 1024 * 1024
        case .videoMp4(let payload), .videoQuicktime(let payload), .videoWebm(let payload), .videoXM4v(let payload):
            httpBody = payload
            maxBytes = 64 * 1024 * 1024
        }
        do {
            return try await Data(collecting: httpBody, upTo: maxBytes)
        }
        catch {
            throw NetworkError.decoding
        }
    }
}
