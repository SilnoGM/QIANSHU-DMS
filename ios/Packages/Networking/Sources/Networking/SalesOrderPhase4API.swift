import Foundation
import OpenAPIRuntime

/// 销售订单 Phase 4 网络协议：终止/冲正/结单/资金变更/工厂发货/入仓/采购创建与纠正。
///
/// 读接口使用生成客户端；写接口与上传使用显式 JSON / multipart 请求，
/// 以精确控制严格字段白名单、显式 null、缺失的 `Idempotency-Key` 头以及工厂发货的 201 响应。
public protocol SalesOrdersPhase4API: Sendable {
    /// 读取动态字典目录（复用销售订单已声明的 `dictionary_catalog_get_by_code`）。
    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse
    func salesOrderTerminationContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderTerminationContextResponse
    func salesOrderTerminationReversalContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderTerminationReversalContextResponse
    func salesOrderCloseout(
        token: String,
        orderID: String
    ) async throws -> SalesOrderCloseoutResponse
    func salesOrderFundChanges(
        token: String,
        orderID: String,
        page: Int,
        pageSize: Int,
        category: SalesOrderFundChangeCategoryValue,
        direction: SalesOrderFundChangeDirectionFilterValue
    ) async throws -> SalesOrderFundChangePageResponse
    func salesOrderFactoryShipmentContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderFactoryShipmentContextResponse
    func salesOrderWarehouseReceiptContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderWarehouseReceiptContextResponse
    func salesOrderPendingPurchaseProducts(
        token: String,
        orderID: String
    ) async throws -> SalesOrderPendingPurchaseProductsResponse
    func purchaseOrderCorrectionContext(
        token: String,
        orderID: String
    ) async throws -> PurchaseCorrectionContextResponse
    func purchaseOrderShippingMarkResolution(
        token: String,
        productMode: PurchaseOrderProductModeValue,
        supplierValue: String?
    ) async throws -> PurchaseOrderShippingMarkResolutionResponse
    func purchaseOrderProductOptions(
        token: String,
        supplierValue: String,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderProductOptionsResponse
    func purchaseOrderSourceSalesOrderLines(
        token: String,
        orderID: String,
        productMode: PurchaseOrderProductModeValue,
        supplierValue: String?
    ) async throws -> PurchaseOrderSourceSalesOrderLinesResponse

    /// 终止订单（POST termination）。
    func terminateSalesOrder(
        token: String,
        orderID: String,
        input: SalesOrderTerminationRequestInput
    ) async throws -> SalesOrderDetailResponse
    /// 无待处理货件时通过状态更新接口将订单置为 TERMINATED。
    func terminateSalesOrderWithoutPendingShipments(
        token: String,
        orderID: String,
        reason: String
    ) async throws -> SalesOrderDetailResponse
    /// 撤销终止（POST termination-reversals；手工补 `Idempotency-Key`）。
    func reverseSalesOrderTermination(
        token: String,
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderTerminationReversalRequestInput
    ) async throws -> SalesOrderTerminationReversalResultResponse
    /// 作废收款（POST payments/:paymentId/void）。
    func voidSalesOrderPayment(
        token: String,
        orderID: String,
        paymentID: String,
        input: SalesOrderPaymentVoidRequestInput
    ) async throws -> SalesOrderDetailResponse
    /// 发起销售订单工厂货件（运行时返回 201；显式请求兼容全部 2xx）。
    func submitSalesOrderFactoryShipment(
        token: String,
        orderID: String,
        input: SalesOrderFactoryShipmentRequestInput
    ) async throws -> FactoryShipmentResultResponse
    /// 销售订单仓库收货。
    func submitSalesOrderWarehouseReceipt(
        token: String,
        orderID: String,
        input: SalesOrderWarehouseReceiptRequestInput
    ) async throws -> SalesOrderWarehouseReceiptResultResponse
    /// 误建采购纠正（POST purchase-order-corrections，携带幂等键）。
    func applyPurchaseCorrection(
        token: String,
        idempotencyKey: String,
        input: PurchaseCorrectionRequestInput
    ) async throws -> PurchaseCorrectionResultResponse
    /// 新增采购订单（POST purchase-orders，携带幂等键）。
    func createPurchaseOrder(
        token: String,
        idempotencyKey: String,
        input: PurchaseOrderCreateRequestInput
    ) async throws -> PurchaseOrderDetailResponse
    /// 上传付款收款人收款码图片（multipart）。
    func uploadPaymentRecipientImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PaymentRecipientImageUploadResponse
}

extension MobileAuthAPIClient: SalesOrdersPhase4API {
    public func salesOrderTerminationContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderTerminationContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrderTerminationContext(.init(path: .init(salesOrderId: orderID)))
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

    public func salesOrderTerminationReversalContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderTerminationReversalContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrderTerminationReversalContext(.init(
                path: .init(salesOrderId: orderID)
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
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func salesOrderCloseout(
        token: String,
        orderID: String
    ) async throws -> SalesOrderCloseoutResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetCloseout(.init(path: .init(salesOrderId: orderID)))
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

    public func salesOrderFundChanges(
        token: String,
        orderID: String,
        page: Int,
        pageSize: Int,
        category: SalesOrderFundChangeCategoryValue,
        direction: SalesOrderFundChangeDirectionFilterValue
    ) async throws -> SalesOrderFundChangePageResponse {
        let categoryPayload = Operations.SalesOrdersGetFundChanges.Input.Query.CategoryPayload(
            rawValue: category.rawValue
        ) ?? .all
        let directionPayload = Operations.SalesOrdersGetFundChanges.Input.Query.DirectionPayload(
            rawValue: direction.rawValue
        ) ?? .all
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetFundChanges(.init(
                path: .init(salesOrderId: orderID),
                query: .init(
                    page: Double(page),
                    pageSize: Double(pageSize),
                    category: categoryPayload,
                    direction: directionPayload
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
        case .unprocessableContent(let response):
            throw apiError(statusCode: 422, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func salesOrderFactoryShipmentContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderFactoryShipmentContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersFactoryShipmentContext(.init(
                path: .init(salesOrderId: orderID)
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

    public func salesOrderWarehouseReceiptContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderWarehouseReceiptContextResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersWarehouseReceiptContext(.init(
                path: .init(salesOrderId: orderID)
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

    public func salesOrderPendingPurchaseProducts(
        token: String,
        orderID: String
    ) async throws -> SalesOrderPendingPurchaseProductsResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersPendingPurchaseProducts(.init(
                path: .init(salesOrderId: orderID)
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

    public func purchaseOrderCorrectionContext(
        token: String,
        orderID: String
    ) async throws -> PurchaseCorrectionContextResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrderCorrectionContext(.init(
                path: .init(salesOrderId: orderID)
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
        case .internalServerError(let response):
            throw apiError(statusCode: 500, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func purchaseOrderShippingMarkResolution(
        token: String,
        productMode: PurchaseOrderProductModeValue,
        supplierValue: String?
    ) async throws -> PurchaseOrderShippingMarkResolutionResponse {
        let modePayload = Operations.PurchaseOrdersShippingMarkResolution.Input.Query.ProductModePayload(
            rawValue: productMode.rawValue
        ) ?? .catalog
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersShippingMarkResolution(.init(query: .init(
                productMode: modePayload,
                supplierValue: supplierValue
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

    public func purchaseOrderProductOptions(
        token: String,
        supplierValue: String,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderProductOptionsResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersProductOptions(.init(query: .init(
                page: page,
                pageSize: pageSize,
                supplierValue: supplierValue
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

    public func purchaseOrderSourceSalesOrderLines(
        token: String,
        orderID: String,
        productMode: PurchaseOrderProductModeValue,
        supplierValue: String?
    ) async throws -> PurchaseOrderSourceSalesOrderLinesResponse {
        let modePayload = Operations.PurchaseOrdersSourceSalesOrderLines.Input.Query.ProductModePayload(
            rawValue: productMode.rawValue
        ) ?? .catalog
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersSourceSalesOrderLines(.init(
                path: .init(salesOrderId: orderID),
                query: .init(productMode: modePayload, supplierValue: supplierValue)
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

    // MARK: - 显式 JSON / multipart 写请求

    public func terminateSalesOrder(
        token: String,
        orderID: String,
        input: SalesOrderTerminationRequestInput
    ) async throws -> SalesOrderDetailResponse {
        let request = try SalesOrderPhase4WriteRequest.makeTermination(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SalesOrderDetailResponse.self)
    }

    public func terminateSalesOrderWithoutPendingShipments(
        token: String,
        orderID: String,
        reason: String
    ) async throws -> SalesOrderDetailResponse {
        try await updateSalesOrderStatus(
            token: token,
            salesOrderID: orderID,
            toStatus: .terminated,
            reason: reason
        )
    }

    public func reverseSalesOrderTermination(
        token: String,
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderTerminationReversalRequestInput
    ) async throws -> SalesOrderTerminationReversalResultResponse {
        let request = try SalesOrderPhase4WriteRequest.makeTerminationReversal(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            idempotencyKey: idempotencyKey,
            input: input
        )
        return try await sendSalesOrderWrite(
            request,
            as: SalesOrderTerminationReversalResultResponse.self
        )
    }

    public func voidSalesOrderPayment(
        token: String,
        orderID: String,
        paymentID: String,
        input: SalesOrderPaymentVoidRequestInput
    ) async throws -> SalesOrderDetailResponse {
        let request = try SalesOrderPhase4WriteRequest.makePaymentVoid(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            paymentID: paymentID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: SalesOrderDetailResponse.self)
    }

    public func submitSalesOrderFactoryShipment(
        token: String,
        orderID: String,
        input: SalesOrderFactoryShipmentRequestInput
    ) async throws -> FactoryShipmentResultResponse {
        let request = try SalesOrderPhase4WriteRequest.makeFactoryShipment(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: FactoryShipmentResultResponse.self)
    }

    public func submitSalesOrderWarehouseReceipt(
        token: String,
        orderID: String,
        input: SalesOrderWarehouseReceiptRequestInput
    ) async throws -> SalesOrderWarehouseReceiptResultResponse {
        let request = try SalesOrderPhase4WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            input: input
        )
        return try await sendSalesOrderWrite(
            request,
            as: SalesOrderWarehouseReceiptResultResponse.self
        )
    }

    public func applyPurchaseCorrection(
        token: String,
        idempotencyKey: String,
        input: PurchaseCorrectionRequestInput
    ) async throws -> PurchaseCorrectionResultResponse {
        let request = try SalesOrderPhase4WriteRequest.makePurchaseCorrection(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: PurchaseCorrectionResultResponse.self)
    }

    public func createPurchaseOrder(
        token: String,
        idempotencyKey: String,
        input: PurchaseOrderCreateRequestInput
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try SalesOrderPhase4WriteRequest.makePurchaseOrderCreate(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            idempotencyKey: idempotencyKey,
            input: input
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    public func uploadPaymentRecipientImage(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> PaymentRecipientImageUploadResponse {
        let request = try PaymentRecipientImageUploadRequest.make(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            data: data,
            fileName: fileName,
            mimeType: mimeType
        )
        return try await sendSalesOrderWrite(
            request,
            as: PaymentRecipientImageUploadResponse.self
        )
    }
}
