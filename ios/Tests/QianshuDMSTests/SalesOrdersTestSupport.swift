import Auth
import Foundation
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
    orderStatus: SalesOrderStatus = .confirmed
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
        fulfillmentStatus: .preparing,
        paymentStatus: .partiallyPaid,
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

/// 列表/详情/媒体服务测试替身：按闭包返回响应或抛错，并记录最近请求参数。
final class FakeSalesOrdersServing: SalesOrdersServing, @unchecked Sendable {
    var listHandler: (SalesOrderListQuery) async throws -> SalesOrderPage = { query in
        SalesOrderPage(
            items: [],
            summariesByCurrency: [],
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

    private(set) var listQueries: [SalesOrderListQuery] = []
    private(set) var countsQueries: [SalesOrderCountsQuery] = []
    private(set) var issuerOptionsCallCount = 0
    private(set) var detailIDs: [String] = []
    private(set) var receiptRequestsCalls: [(String, Int, Int)] = []
    private(set) var mediaRequests: [String] = []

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
