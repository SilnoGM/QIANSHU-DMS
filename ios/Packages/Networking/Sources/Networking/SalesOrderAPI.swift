import Foundation
import OpenAPIRuntime

/// 销售订单只读接口协议（Phase 1 查询闭环）。
///
/// 所有方法要求传入当前移动端 Bearer token；网络层不保存会话，也不记录令牌。
/// 契约白名单按 operationId 精确引入，避免带入销售订单写入/审批接口。
public protocol SalesOrdersAPI: Sendable {
    /// 分页查询销售订单列表（`sales_orders_list`）；`view` 与 `statusSelection` 必须成对传入。
    func listSalesOrders(
        token: String,
        view: SalesOrderListViewValue,
        statusSelection: SalesOrderStatusSelectionValue,
        keyword: String?,
        currency: SalesOrderCurrencyValue?,
        issuerUserID: String?,
        paymentStatus: SalesOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?,
        page: Int,
        pageSize: Int
    ) async throws -> SalesOrderPageResponse

    /// 查询销售订单状态计数（`sales_orders_status_counts`）；不包含状态选择条件。
    func salesOrderStatusCounts(
        token: String,
        view: SalesOrderListViewValue,
        keyword: String?,
        currency: SalesOrderCurrencyValue?,
        issuerUserID: String?,
        paymentStatus: SalesOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> SalesOrderStatusCountsResponse

    /// 查询销售订单出单人筛选项（`sales_orders_issuer_options`）。
    func salesOrderIssuerOptions(token: String) async throws -> SalesOrderIssuerOptionsResponse

    /// 读取销售订单详情（`sales_orders_get_by_id`）。
    func getSalesOrder(token: String, id: String) async throws -> SalesOrderDetailResponse

    /// 查询订单侧收款申请列表（`sales_orders_list_receipt_requests`）。
    func listSalesOrderReceiptRequests(
        token: String,
        salesOrderID: String,
        page: Int,
        pageSize: Int
    ) async throws -> SalesReceiptRequestPageResponse

    /// 读取订单列表产品主图缩略图（`sales_orders_get_product_preview_main_image`）。
    func salesOrderLinePreviewImageData(
        token: String,
        salesOrderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data

    /// 读取销售单单据内容（`sales_orders_get_document_content`）。
    func salesOrderDocumentData(
        token: String,
        salesOrderID: String,
        documentID: String
    ) async throws -> Data

    /// 读取收款申请凭证内容（`sales_orders_get_receipt_voucher`）。
    func salesOrderReceiptVoucherData(
        token: String,
        salesOrderID: String,
        requestID: String
    ) async throws -> Data
}

extension MobileAuthAPIClient: SalesOrdersAPI {
    public func listSalesOrders(
        token: String,
        view: SalesOrderListViewValue,
        statusSelection: SalesOrderStatusSelectionValue,
        keyword: String?,
        currency: SalesOrderCurrencyValue?,
        issuerUserID: String?,
        paymentStatus: SalesOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?,
        page: Int,
        pageSize: Int
    ) async throws -> SalesOrderPageResponse {
        let viewPayload = Self.viewPayload(view)
        let statusPayload = Self.statusSelectionPayload(statusSelection)
        let currencyPayload = currency.map(Self.currencyPayload)
        let paymentPayload = paymentStatus.map(Self.paymentStatusPayload)
        let output = try await send(token: token) { client in
            try await client.salesOrdersList(.init(query: .init(
                page: page,
                pageSize: pageSize,
                view: viewPayload,
                statusSelection: statusPayload,
                keyword: keyword,
                currencyCode: currencyPayload,
                issuerUserId: issuerUserID,
                paymentStatus: paymentPayload,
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

    public func salesOrderStatusCounts(
        token: String,
        view: SalesOrderListViewValue,
        keyword: String?,
        currency: SalesOrderCurrencyValue?,
        issuerUserID: String?,
        paymentStatus: SalesOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> SalesOrderStatusCountsResponse {
        let viewPayload: Operations.SalesOrdersStatusCounts.Input.Query.ViewPayload = switch view {
        case .all: .all
        case .pending: .pending
        }
        let currencyPayload: Operations.SalesOrdersStatusCounts.Input.Query.CurrencyCodePayload? = currency.map { value in
            switch value {
            case .twd: .twd
            case .myr: .myr
            }
        }
        let paymentPayload: Operations.SalesOrdersStatusCounts.Input.Query.PaymentStatusPayload? = paymentStatus.map { value in
            switch value {
            case .unpaid: .unpaid
            case .partiallyPaid: .partiallyPaid
            case .paid: .paid
            }
        }
        let output = try await send(token: token) { client in
            try await client.salesOrdersStatusCounts(.init(query: .init(
                keyword: keyword,
                currencyCode: currencyPayload,
                issuerUserId: issuerUserID,
                paymentStatus: paymentPayload,
                orderDateFrom: orderDateFrom,
                orderDateTo: orderDateTo,
                view: viewPayload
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

    public func salesOrderIssuerOptions(token: String) async throws -> SalesOrderIssuerOptionsResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersIssuerOptions(.init())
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

    public func getSalesOrder(token: String, id: String) async throws -> SalesOrderDetailResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetById(.init(path: .init(salesOrderId: id)))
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

    public func listSalesOrderReceiptRequests(
        token: String,
        salesOrderID: String,
        page: Int,
        pageSize: Int
    ) async throws -> SalesReceiptRequestPageResponse {
        let output = try await send(token: token) { client in
            try await client.salesOrdersListReceiptRequests(.init(
                path: .init(salesOrderId: salesOrderID),
                query: .init(page: Double(page), pageSize: Double(pageSize))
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
        case .serviceUnavailable(let response):
            throw apiError(statusCode: 503, payload: try? response.body.json, requestId: response.headers.xRequestId)
        case .undocumented(let statusCode, _):
            throw NetworkError.invalidResponse(statusCode: statusCode)
        }
    }

    public func salesOrderLinePreviewImageData(
        token: String,
        salesOrderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetProductPreviewMainImage(.init(
                path: .init(
                    salesOrderId: salesOrderID,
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

    public func salesOrderDocumentData(
        token: String,
        salesOrderID: String,
        documentID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetDocumentContent(.init(
                path: .init(salesOrderId: salesOrderID, documentId: documentID)
            ))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload), .pdf(let payload),
                 .applicationVnd_openxmlformatsOfficedocument_wordprocessingml_document(let payload),
                 .applicationVnd_openxmlformatsOfficedocument_spreadsheetml_sheet(let payload):
                body = payload
            }
            return try await Self.collect(body, upTo: 64 * 1024 * 1024)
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

    public func salesOrderReceiptVoucherData(
        token: String,
        salesOrderID: String,
        requestID: String
    ) async throws -> Data {
        let output = try await send(token: token) { client in
            try await client.salesOrdersGetReceiptVoucher(.init(
                path: .init(salesOrderId: salesOrderID, requestId: requestID)
            ))
        }
        switch output {
        case .ok(let response):
            let body: HTTPBody
            switch response.body {
            case .jpeg(let payload), .png(let payload), .imageWebp(let payload), .pdf(let payload):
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
        case .conflict(let response):
            throw apiError(statusCode: 409, payload: try? response.body.json, requestId: response.headers.xRequestId)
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

    // MARK: - 契约值映射

    private static func viewPayload(
        _ view: SalesOrderListViewValue
    ) -> Operations.SalesOrdersList.Input.Query.ViewPayload {
        switch view {
        case .all: .all
        case .pending: .pending
        }
    }

    private static func statusSelectionPayload(
        _ selection: SalesOrderStatusSelectionValue
    ) -> Operations.SalesOrdersList.Input.Query.StatusSelectionPayload {
        switch selection {
        case .all: .all
        case .pending: .pending
        case .awaitingPurchaseReview: .awaitingPurchaseReview
        case .preparing: .preparing
        case .landTransit: .landTransit
        case .warehouseArrived: .warehouseArrived
        case .seaTransit: .seaTransit
        case .waitingPayment: .waitingPayment
        case .confirmed: .confirmed
        case .pendingReconciliation: .pendingReconciliation
        case .cancelled: .cancelled
        case .completed: .completed
        case .terminated: .terminated
        }
    }

    private static func currencyPayload(
        _ currency: SalesOrderCurrencyValue
    ) -> Operations.SalesOrdersList.Input.Query.CurrencyCodePayload {
        switch currency {
        case .twd: .twd
        case .myr: .myr
        }
    }

    private static func paymentStatusPayload(
        _ status: SalesOrderPaymentStatusValue
    ) -> Operations.SalesOrdersList.Input.Query.PaymentStatusPayload {
        switch status {
        case .unpaid: .unpaid
        case .partiallyPaid: .partiallyPaid
        case .paid: .paid
        }
    }

    private static func collect(_ body: HTTPBody, upTo maxBytes: Int) async throws -> Data {
        do {
            return try await Data(collecting: body, upTo: maxBytes)
        }
        catch {
            throw NetworkError.decoding
        }
    }
}
