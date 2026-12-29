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

/// 采购审核网络协议（Phase 3A）：审核工作台列表/计数、审核上下文、图片草稿与审核/驳回。
///
/// 单独拆分以保持 Phase 1/2 的 `PurchaseOrdersAPI` 与既有测试替身稳定；
/// 读操作走生成客户端，写操作统一由显式 JSON 构造器发出并接受全部 2xx。
public protocol PurchaseOrdersReviewAPI: Sendable {
    /// 审核工作台分页查询（`view=all` + `reviewView`，仅支持关键字）。
    func listPurchaseOrdersForReview(
        token: String,
        reviewView: PurchaseOrderReviewViewValue,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse

    /// 读取采购审核最新详情（复用 `purchase_orders_get_by_id`）。
    func purchaseOrderReviewDetail(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderDetailResponse

    /// 审核工作台状态计数（`view=all` + 关键字，用于派生四个审核页签计数）。
    func reviewStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseOrderStatusCountsResponse

    /// 查询审核上下文可用性（`purchase_orders_review_context`）。
    func purchaseOrderReviewContext(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderReviewContextResponse

    /// 准备审核发运唛头（`purchase_orders_prepare_review_shipping_marks`），返回更新后的详情。
    func preparePurchaseOrderReviewShippingMarks(
        token: String,
        orderID: String,
        expectedVersion: Int
    ) async throws -> PurchaseOrderDetailResponse

    /// 生成或重新生成审核图片草稿（`purchase_orders_generate_image_draft`）。
    func generatePurchaseOrderImageDraft(
        token: String,
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraftResponse

    /// 读取当前审核图片草稿元数据（`purchase_orders_get_image_draft`）。
    func purchaseOrderImageDraft(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderImageDraftEnvelopeResponse

    /// 读取审核图片草稿 PNG 内容（`purchase_orders_get_image_draft_content`）。
    func purchaseOrderImageDraftContent(
        token: String,
        orderID: String,
        draftID: String
    ) async throws -> Data

    /// 审核通过采购单（`purchase_orders_review`），返回更新后的详情。
    func reviewPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetailResponse

    /// 驳回采购单（`purchase_orders_reject`），返回更新后的详情。
    func rejectPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse
}

extension MobileAuthAPIClient: PurchaseOrdersReviewAPI {
    public func listPurchaseOrdersForReview(
        token: String,
        reviewView: PurchaseOrderReviewViewValue,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersList(.init(query: .init(
                page: page,
                pageSize: pageSize,
                view: .all,
                keyword: keyword,
                reviewView: Self.reviewViewPayload(reviewView)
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

    public func purchaseOrderReviewDetail(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderDetailResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetById(.init(path: .init(purchaseOrderId: orderID)))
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

    public func reviewStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseOrderStatusCountsResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersStatusCounts(.init(query: .init(
                view: .all,
                keyword: keyword,
                supplierValue: nil,
                purchaseType: nil,
                fulfillmentStatus: nil,
                paymentStatus: nil,
                orderDateFrom: nil,
                orderDateTo: nil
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

    public func purchaseOrderReviewContext(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderReviewContextResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersReviewContext(.init(path: .init(purchaseOrderId: orderID)))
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

    public func preparePurchaseOrderReviewShippingMarks(
        token: String,
        orderID: String,
        expectedVersion: Int
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderReviewWriteRequest.makePrepareShippingMarks(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    public func generatePurchaseOrderImageDraft(
        token: String,
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraftResponse {
        let request = try PurchaseOrderReviewWriteRequest.makeGenerateImageDraft(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            regenerate: regenerate
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderImageDraftResponse.self)
    }

    public func purchaseOrderImageDraft(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderImageDraftEnvelopeResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetImageDraft(.init(path: .init(purchaseOrderId: orderID)))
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

    public func purchaseOrderImageDraftContent(
        token: String,
        orderID: String,
        draftID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersGetImageDraftContent(.init(path: .init(
                purchaseOrderId: orderID,
                draftId: draftID
            )))
        }
        switch output {
        case .ok(let response):
            guard case .png(let body) = response.body else {
                throw NetworkError.decoding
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

    public func reviewPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderReviewWriteRequest.makeReview(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            imageDraftID: imageDraftID,
            reason: reason
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    public func rejectPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderReviewWriteRequest.makeReject(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            reason: reason
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }

    private static func reviewViewPayload(
        _ value: PurchaseOrderReviewViewValue
    ) -> Operations.PurchaseOrdersList.Input.Query.ReviewViewPayload {
        switch value {
        case .pendingReview: .pendingReview
        case .approved: .approved
        case .rejected: .rejected
        case .cancelled: .cancelled
        }
    }
}

/// 采购审核 Phase 3B 网络协议：自动审核设置读取/更新与采购金额修订。
///
/// 与 Phase 3A 审核协议分离以保持既有测试替身稳定；读走生成客户端，写由显式 JSON
/// 构造器发出，接口无幂等键，依赖 `expectedVersion` 处理并发冲突。
public protocol PurchaseOrdersReviewExtrasAPI: Sendable {
    /// 读取采购审核自动托管设置（`purchase_orders_auto_review_setting_read`）。
    func purchaseOrderAutoReviewSetting(token: String) async throws -> PurchaseAutoReviewSettingResponse

    /// 更新采购审核自动托管设置（`purchase_orders_auto_review_setting_update`）。
    func updatePurchaseOrderAutoReviewSetting(
        token: String,
        enabled: Bool,
        expectedVersion: Int
    ) async throws -> PurchaseAutoReviewSettingResponse

    /// 修订采购订单金额（`purchase_orders_revise_amount`），返回更新后的完整详情。
    func revisePurchaseOrderAmount(
        token: String,
        orderID: String,
        expectedVersion: Int,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineRequest],
        reason: String
    ) async throws -> PurchaseOrderDetailResponse
}

extension MobileAuthAPIClient: PurchaseOrdersReviewExtrasAPI {
    public func purchaseOrderAutoReviewSetting(
        token: String
    ) async throws -> PurchaseAutoReviewSettingResponse {
        let output = try await send(token: token) { client in
            try await client.purchaseOrdersAutoReviewSettingRead(.init())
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

    public func updatePurchaseOrderAutoReviewSetting(
        token: String,
        enabled: Bool,
        expectedVersion: Int
    ) async throws -> PurchaseAutoReviewSettingResponse {
        let request = try PurchaseOrderPhase3BWriteRequest.makeUpdateAutoReviewSetting(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            enabled: enabled,
            expectedVersion: expectedVersion
        )
        return try await sendSalesOrderWrite(request, as: PurchaseAutoReviewSettingResponse.self)
    }

    public func revisePurchaseOrderAmount(
        token: String,
        orderID: String,
        expectedVersion: Int,
        depositDueAmount: String,
        lines: [PurchaseOrderAmountRevisionLineRequest],
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        let request = try PurchaseOrderPhase3BWriteRequest.makeReviseAmount(
            baseURL: baseURL,
            metadata: metadata,
            token: token,
            orderID: orderID,
            expectedVersion: expectedVersion,
            depositDueAmount: depositDueAmount,
            lines: lines,
            reason: reason
        )
        return try await sendSalesOrderWrite(request, as: PurchaseOrderDetailResponse.self)
    }
}
