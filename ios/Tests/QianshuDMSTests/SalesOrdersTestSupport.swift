import Auth
import Foundation
import Networking
@testable import SalesOrders

/// 构造销售订单列表项的统一测试夹具。
func salesOrderTestItem(
    id: String = "order-1",
    orderNo: String = "SO/20261227-0001",
    orderStatus: SalesOrderStatus = .confirmed,
    fulfillmentStatus: SalesOrderFulfillmentStatus = .pending,
    paymentStatus: SalesOrderPaymentStatus = .partiallyPaid,
    pendingReceiptRequestCount: Int = 0,
    lineSummary: SalesOrderLineSummary = SalesOrderLineSummary(
        lineCount: 1,
        totalQuantity: 1,
        catalogCount: 1,
        customCount: 0,
        previews: []
    )
) -> SalesOrderListItem {
    SalesOrderListItem(
        id: id,
        orderNo: orderNo,
        orderDate: "2026-12-27",
        issuer: SalesOrderPerson(id: "u-1", name: "张三", avatarURL: ""),
        currency: .twd,
        customerName: "陈先生",
        customerPhone: "0912345678",
        customerProvinceStateName: "广东省",
        customerCityName: "深圳市",
        customerFullAddress: "南山区测试路 1 号",
        standardSubtotalAmount: "2000.00",
        lineSubtotalAmount: "1900.00",
        agreedTotalAmount: "2000.00",
        depositDueAmount: "500.00",
        balanceDueAmount: "1500.00",
        receivedAmount: "500.00",
        outstandingAmount: "1500.00",
        remark: "尽快发货",
        isReplacementParts: false,
        orderStatus: orderStatus,
        fulfillmentStatus: fulfillmentStatus,
        paymentStatus: paymentStatus,
        completionHold: nil,
        purchaseHold: nil,
        activePurchaseOrderCount: 1,
        paymentRecordCount: 1,
        validPaymentRecordCount: 1,
        pendingReceiptRequestCount: pendingReceiptRequestCount,
        statusChangeRecordCount: 2,
        amountChangeRecordCount: 0,
        version: 3,
        lineSummary: lineSummary,
        documentSummary: SalesOrderDocumentSummary(count: 1, imageCount: 1, previews: []),
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_600)
    )
}

/// 构造最小销售订单详情测试夹具。
func salesOrderTestDetail(
    id: String = "order-1",
    orderStatus: SalesOrderStatus = .confirmed,
    fulfillmentStatus: SalesOrderFulfillmentStatus = .preparing,
    paymentStatus: SalesOrderPaymentStatus = .partiallyPaid
) -> SalesOrderDetail {
    SalesOrderDetail(
        id: id,
        orderNo: "SO/20261227-0001",
        orderDate: "2026-12-27",
        issuer: SalesOrderPerson(id: "u-1", name: "张三", avatarURL: ""),
        currency: .twd,
        customer: SalesOrderCustomer(
            name: "陈先生",
            phone: "0912345678",
            fbName: "Chen",
            lineName: "",
            countryRegionName: "中国",
            provinceStateName: "广东省",
            cityName: "深圳市",
            addressDetail: "测试路 1 号",
            fullAddress: "广东省深圳市南山区测试路 1 号"
        ),
        amounts: SalesOrderAmounts(
            lineSubtotalAmount: "1900.00",
            agreedTotalAmount: "2000.00",
            depositDueAmount: "500.00",
            balanceDueAmount: "1500.00",
            receivedAmount: "500.00",
            outstandingAmount: "1500.00"
        ),
        orderStatus: orderStatus,
        fulfillmentStatus: fulfillmentStatus,
        paymentStatus: paymentStatus,
        completionHold: nil,
        remark: "尽快发货",
        isReplacementParts: false,
        version: 4,
        lines: [],
        payments: [],
        documents: [],
        statusHistory: [],
        amountRevisions: [],
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_600)
    )
}

/// 构造收款申请测试夹具（用于写操作响应与取消资格测试）。
func salesOrderTestReceiptRequest(
    id: String = "request-1",
    status: SalesReceiptRequestStatus = .pendingConfirm,
    version: Int = 1,
    voucherSendSkipped: Bool = false
) -> SalesReceiptRequest {
    SalesReceiptRequest(
        id: id,
        collectionNo: "SCO/20261228-0001",
        paymentType: .balance,
        amount: "3400.00",
        currency: .twd,
        receivedAt: Date(timeIntervalSince1970: 1_800_000_000),
        paymentMethodName: "银行转账",
        remark: "尾款",
        status: status,
        submittedAt: Date(timeIntervalSince1970: 1_800_000_060),
        submittedBy: SalesOrderPerson(id: "u-2", name: "李四", avatarURL: ""),
        reviewedAt: nil,
        reviewRemark: "",
        cancelledAt: nil,
        cancelReason: "",
        voucher: SalesReceiptVoucher(
            mediaAssetID: "media-1",
            title: "收款凭证",
            mimeType: "image/jpeg",
            mediaType: .image
        ),
        version: version,
        voucherSendSkipped: voucherSendSkipped
    )
}

/// 构造订单信息编辑上下文测试夹具。
func salesOrderTestEditContext(
    id: String = "order-1",
    version: Int = 4,
    orderStatus: SalesOrderStatus = .confirmed,
    fulfillmentStatus: SalesOrderFulfillmentStatus = .preparing,
    paymentStatus: SalesOrderPaymentStatus = .partiallyPaid,
    remark: String = "尽快发货"
) -> SalesOrderEditContext {
    SalesOrderEditContext(
        salesOrderID: id,
        orderNo: "SO/20261227-0001",
        version: version,
        orderStatus: orderStatus,
        fulfillmentStatus: fulfillmentStatus,
        paymentStatus: paymentStatus,
        customer: SalesOrderEditCustomer(
            name: "陈先生",
            phone: "0912345678",
            fbName: "Chen",
            lineName: "",
            countryRegion: SalesOrderEditRegionSnapshot(id: "region-country", code: "TW", name: "中国台湾"),
            provinceState: SalesOrderEditRegionSnapshot(id: "region-province", code: "TW-TW", name: "台湾"),
            city: SalesOrderEditRegionSnapshot(id: "region-city", code: "TW-TPE", name: "臺北市"),
            addressDetail: "信义路一段1号",
            fullAddress: "中国台湾台湾臺北市信义路一段1号"
        ),
        orderDate: "2026-12-27",
        remark: remark
    )
}

/// 构造产品改单上下文测试夹具。
func salesOrderTestProductEditContext(
    orderID: String = "order-1",
    version: Int = 4,
    orderStatus: SalesOrderStatus = .confirmed,
    fulfillmentStatus: SalesOrderFulfillmentStatus = .preparing
) -> SalesOrderProductEditContext {
    SalesOrderProductEditContext(
        order: SalesOrderProductEditOrder(
            id: orderID,
            orderNo: "SO/20261227-0001",
            customerName: "陈先生",
            currency: .twd,
            orderStatus: orderStatus,
            fulfillmentStatus: fulfillmentStatus,
            paymentStatus: .partiallyPaid,
            version: version
        ),
        amounts: SalesOrderProductEditAmounts(
            lineSubtotalAmount: "1900.00",
            agreedTotalAmount: "2000.00",
            depositDueAmount: "500.00",
            balanceDueAmount: "1500.00",
            paidAmount: "500.00",
            outstandingAmount: "1500.00"
        ),
        existingLines: [
            SalesOrderProductEditLine(
                id: "line-1",
                lineNumber: 1,
                lineType: .catalog,
                productID: "product-1",
                productNo: "P0001",
                productName: "破碎机",
                supplierValue: "供应商A",
                description: "旧备注",
                standardUnitPriceAmount: "2000.00",
                actualUnitPriceAmount: "1900.00",
                quantity: 1,
                lineTotalAmount: "1900.00",
                activePurchasedQuantity: 0,
                canDecrease: true,
                mainImage: nil
            ),
        ],
        availableLineCapacity: 99
    )
}

/// 列表/详情/媒体服务测试替身：按闭包返回响应或抛错，并记录最近请求参数。
final class FakeSalesOrdersServing: SalesOrdersServing, @unchecked Sendable {
    var listHandler: (SalesOrderListQuery) async throws -> SalesOrderPage = { query in
        SalesOrderPage(
            items: [],
            page: query.page,
            pageSize: query.pageSize,
            total: 0
        )
    }
    var countsHandler: (SalesOrderCountsQuery) async throws -> SalesOrderStatusCounts = { query in
        SalesOrderStatusCounts(viewMode: query.viewMode, counts: [:])
    }
    var issuerOptionsHandler: () async throws -> [SalesOrderIssuerOption] = { [] }
    var detailHandler: (String) async throws -> SalesOrderDetail = { id in
        salesOrderTestDetail(id: id)
    }
    var receiptRequestsHandler: (String, Int, Int) async throws -> SalesReceiptRequestPage = { _, _, _ in
        SalesReceiptRequestPage(items: [], pendingAmount: nil, total: 0, page: 1, pageSize: 20)
    }
    var lineImageHandler: (String, String, String) async throws -> Data = { _, _, _ in Data() }
    var documentHandler: (String, String) async throws -> Data = { _, _ in Data() }
    var voucherHandler: (String, String) async throws -> Data = { _, _ in Data() }
    var paymentMethodOptionsHandler: () async throws -> [SalesOrderPaymentMethodOption] = { [] }
    var uploadTemporaryDocumentHandler: (SalesOrderUploadPurpose, Data, String, String) async throws
        -> SalesOrderTemporaryDocument = { purpose, _, _, mimeType in
            SalesOrderTemporaryDocument(
                mediaAssetID: "00000000-0000-4000-8000-000000000099",
                mimeType: mimeType,
                sizeBytes: "1024",
                originalFilename: purpose == .deliveryReceipt ? "receipt.jpg" : "voucher.jpg"
            )
        }
    var submitDeliveryReceiptHandler: (String, SalesOrderDeliveryReceiptSubmission) async throws
        -> SalesOrderDetail = { id, _ in salesOrderTestDetail(id: id) }
    var submitReceiptRequestHandler: (String, String, SalesOrderReceiptRequestSubmission) async throws
        -> SalesReceiptRequest = { _, _, _ in salesOrderTestReceiptRequest() }
    var cancelReceiptRequestHandler: (String, String, Int, String) async throws
        -> SalesReceiptRequest = { _, requestID, _, _ in
            salesOrderTestReceiptRequest(id: requestID, status: .cancelled, version: 2)
        }
    var cancelOrderHandler: (String, String) async throws -> SalesOrderDetail = { id, _ in
        salesOrderTestDetail(id: id, orderStatus: .cancelled)
    }
    var currencyCatalogHandler: () async throws -> [SalesOrderCurrencyCatalogItem] = { [] }
    var regionOptionsHandler: (String?) async throws -> [SalesOrderRegionOption] = { _ in [] }
    var regionSearchHandler: (String, Int) async throws -> SalesOrderRegionSearchPage = { _, limit in
        SalesOrderRegionSearchPage(items: [], limit: limit, hasMore: false)
    }
    var supplierOptionsHandler: () async throws -> [SalesOrderSupplierOption] = { [] }
    var productOptionsHandler: (SalesOrderProductOptionsQuery) async throws
        -> SalesOrderProductOptionPage = { query in
            SalesOrderProductOptionPage(
                items: [],
                categories: [],
                unclassifiedCount: 0,
                page: query.page,
                pageSize: query.pageSize,
                total: 0
            )
        }
    var productOptionImageHandler: (String, String, SalesOrderCurrency) async throws -> Data = { _, _, _ in Data() }
    var createOrderHandler: (String, SalesOrderCreateInput) async throws -> SalesOrderDetail = { _, _ in
        salesOrderTestDetail()
    }
    var editContextHandler: (String) async throws -> SalesOrderEditContext = { id in
        salesOrderTestEditContext(id: id)
    }
    var updateInfoHandler: (String, SalesOrderInfoUpdateInput) async throws -> SalesOrderEditContext = { id, input in
        salesOrderTestEditContext(id: id, version: input.expectedVersion + 1)
    }
    var productEditContextHandler: (String) async throws -> SalesOrderProductEditContext = { id in
        salesOrderTestProductEditContext(orderID: id)
    }
    var productEditOptionsHandler: (String, SalesOrderProductOptionsQuery) async throws
        -> SalesOrderProductOptionPage = { _, query in
            SalesOrderProductOptionPage(
                items: [],
                categories: [],
                unclassifiedCount: 0,
                page: query.page,
                pageSize: query.pageSize,
                total: 0
            )
        }
    var productEditOptionImageHandler: (String, String, String) async throws -> Data = { _, _, _ in Data() }
    var updateProductsHandler: (String, SalesOrderProductsUpdateInput) async throws
        -> SalesOrderProductsUpdateResult = { orderID, input in
            SalesOrderProductsUpdateResult(
                salesOrderID: orderID,
                previousVersion: input.expectedVersion,
                version: input.expectedVersion + 1,
                addedLineIDs: [],
                updatedLineIDs: [],
                removedLineIDs: [],
                amountDelta: "0.00",
                fulfillmentStatus: .pending,
                paymentStatus: .unpaid,
                depositReduced: false,
                amounts: SalesOrderProductEditAmounts(
                    lineSubtotalAmount: "1900.00",
                    agreedTotalAmount: "2000.00",
                    depositDueAmount: "500.00",
                    balanceDueAmount: "1500.00",
                    paidAmount: "0.00",
                    outstandingAmount: "2000.00"
                )
            )
        }

    private(set) var listQueries: [SalesOrderListQuery] = []
    private(set) var countsQueries: [SalesOrderCountsQuery] = []
    private(set) var issuerOptionsCallCount = 0
    private(set) var detailIDs: [String] = []
    private(set) var receiptRequestsCalls: [(String, Int, Int)] = []
    private(set) var mediaRequests: [String] = []
    private(set) var paymentMethodOptionsCallCount = 0
    private(set) var uploadCalls: [(SalesOrderUploadPurpose, Int, String, String)] = []
    private(set) var deliveryReceiptSubmissions: [(String, SalesOrderDeliveryReceiptSubmission)] = []
    private(set) var receiptRequestSubmissions: [(String, String, SalesOrderReceiptRequestSubmission)] = []
    private(set) var receiptCancelCalls: [(String, String, Int, String)] = []
    private(set) var orderCancelCalls: [(String, String)] = []
    private(set) var createOrderCalls: [(String, SalesOrderCreateInput)] = []
    private(set) var infoUpdateCalls: [(String, SalesOrderInfoUpdateInput)] = []
    private(set) var productsUpdateCalls: [(String, SalesOrderProductsUpdateInput)] = []
    private(set) var productOptionsQueries: [SalesOrderProductOptionsQuery] = []
    private(set) var editContextOrders: [String] = []

    func list(query: SalesOrderListQuery) async throws -> SalesOrderPage {
        listQueries.append(query)
        return try await listHandler(query)
    }

    func statusCounts(query: SalesOrderCountsQuery) async throws -> SalesOrderStatusCounts {
        countsQueries.append(query)
        return try await countsHandler(query)
    }

    func issuerOptions() async throws -> [SalesOrderIssuerOption] {
        issuerOptionsCallCount += 1
        return try await issuerOptionsHandler()
    }

    func detail(id: String) async throws -> SalesOrderDetail {
        detailIDs.append(id)
        return try await detailHandler(id)
    }

    func receiptRequests(
        orderID: String,
        page: Int,
        pageSize: Int
    ) async throws -> SalesReceiptRequestPage {
        receiptRequestsCalls.append((orderID, page, pageSize))
        return try await receiptRequestsHandler(orderID, page, pageSize)
    }

    func linePreviewImageData(
        orderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        mediaRequests.append("line:\(orderID):\(lineID):\(productMediaID)")
        return try await lineImageHandler(orderID, lineID, productMediaID)
    }

    func documentData(orderID: String, documentID: String) async throws -> Data {
        mediaRequests.append("doc:\(orderID):\(documentID)")
        return try await documentHandler(orderID, documentID)
    }

    func receiptVoucherData(orderID: String, requestID: String) async throws -> Data {
        mediaRequests.append("voucher:\(orderID):\(requestID)")
        return try await voucherHandler(orderID, requestID)
    }

    func paymentMethodOptions() async throws -> [SalesOrderPaymentMethodOption] {
        paymentMethodOptionsCallCount += 1
        return try await paymentMethodOptionsHandler()
    }

    func uploadTemporaryDocument(
        purpose: SalesOrderUploadPurpose,
        data: Data,
        fileName: String,
        mimeType: String
    ) async throws -> SalesOrderTemporaryDocument {
        uploadCalls.append((purpose, data.count, fileName, mimeType))
        return try await uploadTemporaryDocumentHandler(purpose, data, fileName, mimeType)
    }

    func submitDeliveryReceipt(
        orderID: String,
        input: SalesOrderDeliveryReceiptSubmission
    ) async throws -> SalesOrderDetail {
        deliveryReceiptSubmissions.append((orderID, input))
        return try await submitDeliveryReceiptHandler(orderID, input)
    }

    func submitReceiptRequest(
        orderID: String,
        idempotencyKey: String,
        input: SalesOrderReceiptRequestSubmission
    ) async throws -> SalesReceiptRequest {
        receiptRequestSubmissions.append((orderID, idempotencyKey, input))
        return try await submitReceiptRequestHandler(orderID, idempotencyKey, input)
    }

    func cancelReceiptRequest(
        orderID: String,
        requestID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> SalesReceiptRequest {
        receiptCancelCalls.append((orderID, requestID, expectedVersion, reason))
        return try await cancelReceiptRequestHandler(orderID, requestID, expectedVersion, reason)
    }

    func cancelOrder(orderID: String, reason: String) async throws -> SalesOrderDetail {
        orderCancelCalls.append((orderID, reason))
        return try await cancelOrderHandler(orderID, reason)
    }

    func currencyCatalog() async throws -> [SalesOrderCurrencyCatalogItem] {
        try await currencyCatalogHandler()
    }

    func regionOptions(parentID: String?) async throws -> [SalesOrderRegionOption] {
        try await regionOptionsHandler(parentID)
    }

    func regionSearch(query: String, limit: Int) async throws -> SalesOrderRegionSearchPage {
        try await regionSearchHandler(query, limit)
    }

    func supplierOptions() async throws -> [SalesOrderSupplierOption] {
        try await supplierOptionsHandler()
    }

    func productOptions(
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage {
        productOptionsQueries.append(query)
        return try await productOptionsHandler(query)
    }

    func productOptionImageData(
        productID: String,
        mediaID: String,
        currency: SalesOrderCurrency
    ) async throws -> Data {
        try await productOptionImageHandler(productID, mediaID, currency)
    }

    func createOrder(
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) async throws -> SalesOrderDetail {
        createOrderCalls.append((idempotencyKey, input))
        return try await createOrderHandler(idempotencyKey, input)
    }

    func editContext(orderID: String) async throws -> SalesOrderEditContext {
        editContextOrders.append(orderID)
        return try await editContextHandler(orderID)
    }

    func updateInfo(
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) async throws -> SalesOrderEditContext {
        infoUpdateCalls.append((orderID, input))
        return try await updateInfoHandler(orderID, input)
    }

    func productEditContext(orderID: String) async throws -> SalesOrderProductEditContext {
        try await productEditContextHandler(orderID)
    }

    func productEditOptions(
        orderID: String,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionPage {
        productOptionsQueries.append(query)
        return try await productEditOptionsHandler(orderID, query)
    }

    func productEditOptionImageData(
        orderID: String,
        productID: String,
        mediaID: String
    ) async throws -> Data {
        try await productEditOptionImageHandler(orderID, productID, mediaID)
    }

    func updateProducts(
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) async throws -> SalesOrderProductsUpdateResult {
        productsUpdateCalls.append((orderID, input))
        return try await updateProductsHandler(orderID, input)
    }
}

/// 服务层 TokenStoring 测试替身。
final class SalesOrderTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}
