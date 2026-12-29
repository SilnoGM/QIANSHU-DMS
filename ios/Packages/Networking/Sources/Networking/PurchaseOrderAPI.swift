import Foundation
import OpenAPIRuntime

/// 采购订单只读网络协议：列表、状态计数、详情、产品预览图与单据内容。
///
/// 与 Phase 4 的采购写能力分离，供采购订单领域服务注入；读操作全部走生成客户端，
/// `dictionaryCatalog` 复用既有字典接口（供应商选项）。
public protocol PurchaseOrdersAPI: Sendable {
    /// 分页查询采购订单列表（`purchase_orders_list`）。
    func listPurchaseOrders(
        token: String,
        view: PurchaseOrderListViewValue,
        pendingTask: PurchaseOrderPendingTaskValue?,
        orderStatus: PurchaseOrderOrderStatusValue?,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse

    /// 查询采购订单状态计数（`purchase_orders_status_counts`）；不包含状态选择。
    func purchaseOrderStatusCounts(
        token: String,
        view: PurchaseOrderListViewValue,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> PurchaseOrderStatusCountsResponse

    /// 读取采购订单完整详情（`purchase_orders_get_by_id`）。
    func getPurchaseOrder(token: String, id: String) async throws -> PurchaseOrderDetailResponse

    /// 读取采购订单列表/详情产品预览主图（`purchase_orders_get_product_preview_main_image`）。
    func purchaseOrderProductPreviewImageData(
        token: String,
        orderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data

    /// 读取采购单单据内容（`purchase_orders_get_document_content`）。
    func purchaseOrderDocumentData(
        token: String,
        orderID: String,
        documentID: String
    ) async throws -> Data

    /// 读取动态字典目录（复用既有 `dictionary_catalog_get_by_code`）。
    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse

    // MARK: - Phase 2 写操作

    /// 提交采购单工厂发货（POST `purchase-orders/:id/factory-shipments`）。
    func submitPurchaseOrderFactoryShipment(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [PurchaseOrderFactoryShipmentDestinationInput],
        trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput],
        reason: String?
    ) async throws -> FactoryShipmentResultResponse

    /// 提交采购单仓库收货（POST `purchase-orders/:id/warehouse-receipts`）。
    func submitPurchaseOrderWarehouseReceipt(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date?,
        remark: String?
    ) async throws -> PurchaseOrderDetailResponse

    /// 取消采购单（PATCH `purchase-orders/:id/order-status`）。
    func cancelPurchaseOrder(
        token: String,
        orderID: String,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse
}

extension MobileAuthAPIClient: PurchaseOrdersAPI {
    public func listPurchaseOrders(
        token: String,
        view: PurchaseOrderListViewValue,
        pendingTask: PurchaseOrderPendingTaskValue?,
        orderStatus: PurchaseOrderOrderStatusValue?,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersList(.init(query: .init(
                page: page,
                pageSize: pageSize,
                view: view == .pending ? .pending : .all,
                keyword: keyword,
                supplierValue: supplierValue,
                purchaseType: purchaseType.map(Self.purchaseTypePayload),
                orderStatus: orderStatus.map(Self.orderStatusPayload),
                fulfillmentStatus: fulfillmentStatus.map(Self.fulfillmentStatusPayload),
                paymentStatus: paymentStatus.map(Self.paymentStatusPayload),
                pendingTask: pendingTask.map(Self.pendingTaskPayload),
                orderDateFrom: orderDateFrom,
                orderDateTo: orderDateTo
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

    public func purchaseOrderStatusCounts(
        token: String,
        view: PurchaseOrderListViewValue,
        keyword: String?,
        supplierValue: String?,
        purchaseType: PurchaseOrderPurchaseTypeValue?,
        fulfillmentStatus: PurchaseOrderFulfillmentStatusValue?,
        paymentStatus: PurchaseOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> PurchaseOrderStatusCountsResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersStatusCounts(.init(query: .init(
                view: view == .pending ? .pending : .all,
                keyword: keyword,
                supplierValue: supplierValue,
                purchaseType: purchaseType.map { value in
                    switch value {
                    case .salesLinked: .salesLinked
                    case .stock: .stock
                    }
                },
                fulfillmentStatus: fulfillmentStatus.map { value in
                    switch value {
                    case .ordered: .ordered
                    case .preparing: .preparing
                    case .partiallyShipped: .partiallyShipped
                    case .shipped: .shipped
                    case .signed: .signed
                    }
                },
                paymentStatus: paymentStatus.map { value in
                    switch value {
                    case .unpaid: .unpaid
                    case .partiallyPaid: .partiallyPaid
                    case .paid: .paid
                    }
                },
                orderDateFrom: orderDateFrom,
                orderDateTo: orderDateTo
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

    public func getPurchaseOrder(token: String, id: String) async throws -> PurchaseOrderDetailResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetById(.init(path: .init(purchaseOrderId: id)))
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

    public func purchaseOrderProductPreviewImageData(
        token: String,
        orderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetProductPreviewMainImage(.init(
                path: .init(
                    purchaseOrderId: orderID,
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

    public func purchaseOrderDocumentData(
        token: String,
        orderID: String,
        documentID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetDocumentContent(.init(path: .init(
                purchaseOrderId: orderID,
                documentId: documentID
            )))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload),
                 .png(let payload),
                 .imageWebp(let payload),
                 .pdf(let payload),
                 .applicationVnd_openxmlformatsOfficedocument_wordprocessingml_document(let payload),
                 .applicationVnd_openxmlformatsOfficedocument_spreadsheetml_sheet(let payload):
                body = payload
            }
            return try await Self.collect(body, upTo: 32 * 1024 * 1024)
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

    // MARK: - Phase 2 写操作

    public func submitPurchaseOrderFactoryShipment(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        destinationWarehouses: [PurchaseOrderFactoryShipmentDestinationInput],
        trackingNumbers: [PurchaseOrderFactoryShipmentTrackingInput],
        reason: String?
    ) async throws -> FactoryShipmentResultResponse {
        let request = try PurchaseOrderPhase2WriteRequest.makeFactoryShipment(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            partIDs: partIDs,
            destinationWarehouses: destinationWarehouses,
            trackingNumbers: trackingNumbers,
            reason: reason
        )
        return try await sendSalesOrderWrite(request, as: FactoryShipmentResultResponse.self)
    }

    public func submitPurchaseOrderWarehouseReceipt(
        token: String,
        orderID: String,
        expectedVersion: Int,
        partIDs: [String],
        receivedAt: Date?,
        remark: String?
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderPhase2WriteRequest.makeWarehouseReceipt(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            partIDs: partIDs,
            receivedAt: receivedAt,
            remark: remark
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    public func cancelPurchaseOrder(
        token: String,
        orderID: String,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderPhase2WriteRequest.makeCancel(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            reason: reason
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    // MARK: - 枚举载荷映射

    private static func pendingTaskPayload(
        _ value: PurchaseOrderPendingTaskValue
    ) -> Operations.PurchaseOrdersList.Input.Query.PendingTaskPayload {
        switch value {
        case .awaitingReview: .awaitingReview
        case .awaitingShipment: .awaitingShipment
        case .awaitingWarehouse: .awaitingWarehouse
        case .awaitingPayment: .awaitingPayment
        }
    }

    private static func orderStatusPayload(
        _ value: PurchaseOrderOrderStatusValue
    ) -> Operations.PurchaseOrdersList.Input.Query.OrderStatusPayload {
        switch value {
        case .pendingReview: .pendingReview
        case .confirmed: .confirmed
        case .completed: .completed
        case .cancelled: .cancelled
        }
    }

    private static func purchaseTypePayload(
        _ value: PurchaseOrderPurchaseTypeValue
    ) -> Operations.PurchaseOrdersList.Input.Query.PurchaseTypePayload {
        switch value {
        case .salesLinked: .salesLinked
        case .stock: .stock
        }
    }

    private static func fulfillmentStatusPayload(
        _ value: PurchaseOrderFulfillmentStatusValue
    ) -> Operations.PurchaseOrdersList.Input.Query.FulfillmentStatusPayload {
        switch value {
        case .ordered: .ordered
        case .preparing: .preparing
        case .partiallyShipped: .partiallyShipped
        case .shipped: .shipped
        case .signed: .signed
        }
    }

    private static func paymentStatusPayload(
        _ value: PurchaseOrderPaymentStatusValue
    ) -> Operations.PurchaseOrdersList.Input.Query.PaymentStatusPayload {
        switch value {
        case .unpaid: .unpaid
        case .partiallyPaid: .partiallyPaid
        case .paid: .paid
        }
    }
}
