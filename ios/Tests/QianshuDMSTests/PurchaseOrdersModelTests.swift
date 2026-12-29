import Foundation
import Networking
import Testing
@testable import PurchaseOrders
@testable import QianshuDMS

@Suite("采购订单列表与详情模型")
@MainActor
struct PurchaseOrdersModelTests {
    @Test
    func pendingListModelUsesTaskDefaultsAndRefreshesCounts() async {
        let service = FakePurchaseOrdersServing()
        service.pageHandler = { query in
            PurchaseOrderPage(
                items: [purchaseOrderTestItem(id: "po-1", orderNo: "PO/1")],
                page: query.page,
                pageSize: query.pageSize,
                total: 1
            )
        }
        service.countsHandler = { query in
            PurchaseOrderStatusCounts(
                viewMode: query.viewMode,
                counts: [.awaitingShipment: 1, .awaitingPayment: 2]
            )
        }
        service.supplierOptionsHandler = {
            [PurchaseOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true)]
        }
        var unauthorizedCount = 0
        let model = PurchaseOrderListModel(
            viewMode: .pending,
            service: service,
            onUnauthorized: { unauthorizedCount += 1 }
        )
        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(model.filters.statusSelection == .awaitingShipment)
        #expect(model.items.count == 1)
        #expect(model.total == 1)
        #expect(model.statusCounts?.count(for: .awaitingPayment) == 2)
        #expect(service.listQueries.first?.viewMode == .pending)
        #expect(service.listQueries.first?.statusSelection == .awaitingShipment)
        #expect(service.listQueries.first?.page == 1)
        #expect(service.listQueries.first?.pageSize == 20)
        #expect(service.countsQueries.first?.viewMode == .pending)
        #expect(service.countsQueries.first?.keyword == nil)

        await model.loadSupplierOptionsIfNeeded()
        #expect(model.supplierOptions.map(\.value) == ["supplier-a"])
        #expect(service.supplierOptionsCallCount == 1)
        await model.loadSupplierOptionsIfNeeded()
        #expect(service.supplierOptionsCallCount == 1)

        let next = PurchaseOrderFilter(
            viewMode: .pending,
            keyword: " PO ",
            statusSelection: .awaitingPayment,
            supplier: PurchaseOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true),
            purchaseType: .salesLinked,
            fulfillmentStatus: .ordered,
            paymentStatus: .unpaid,
            orderDateFrom: "2026-12-01",
            orderDateTo: "2026-12-31"
        )
        await model.applyFilters(next)
        #expect(model.filters.statusSelection == .awaitingPayment)
        #expect(model.draftKeyword == " PO ")
        let applied = service.listQueries.last
        #expect(applied?.statusSelection == .awaitingPayment)
        #expect(applied?.keyword == "PO")
        #expect(applied?.supplierValue == "supplier-a")
        #expect(applied?.purchaseType == .salesLinked)
        #expect(applied?.fulfillmentStatus == .ordered)
        #expect(applied?.paymentStatus == .unpaid)
        #expect(applied?.orderDateFrom == "2026-12-01")
        #expect(applied?.orderDateTo == "2026-12-31")
        #expect(applied?.page == 1)
        #expect(service.countsQueries.last?.keyword == "PO")
        #expect(unauthorizedCount == 0)

        await model.removeSupplierFilter()
        #expect(model.filters.supplier == nil)
        #expect(service.listQueries.last?.supplierValue == nil)
        await model.resetAllFilters()
        #expect(model.filters == .defaults(for: .pending))
        #expect(model.draftKeyword == "")
    }

    @Test
    func allListUsesAllStatusAndLoadsMoreAndHandlesErrors() async {
        let service = FakePurchaseOrdersServing()
        service.pageHandler = { query in
            if query.page == 1 {
                return PurchaseOrderPage(
                    items: [
                        purchaseOrderTestItem(id: "po-1", orderNo: "PO/1"),
                        purchaseOrderTestItem(id: "po-2", orderNo: "PO/2"),
                    ],
                    page: 1,
                    pageSize: 20,
                    total: 3
                )
            }
            return PurchaseOrderPage(
                items: [purchaseOrderTestItem(id: "po-3", orderNo: "PO/3")],
                page: 2,
                pageSize: 20,
                total: 3
            )
        }
        service.countsHandler = { query in
            PurchaseOrderStatusCounts(viewMode: query.viewMode, counts: [.all: 3, .confirmed: 2, .completed: 1])
        }
        let model = PurchaseOrderListModel(viewMode: .all, service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.filters.statusSelection == .all)
        #expect(service.listQueries.first?.statusSelection == .all)
        #expect(model.hasMore)

        let firstItem = try! #require(model.items.first)
        await model.loadMoreIfNeeded(currentItem: firstItem)
        // 非最后一条不应触发分页。
        #expect(service.listQueries.count == 1)
        let lastItem = try! #require(model.items.last)
        await model.loadMoreIfNeeded(currentItem: lastItem)
        #expect(service.listQueries.count == 2)
        #expect(model.items.map(\.id) == ["po-1", "po-2", "po-3"])
        #expect(!model.hasMore)
        #expect(model.total == 3)

        service.listError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        var expired = false
        let expiringModel = PurchaseOrderListModel(
            viewMode: .all,
            service: service,
            onUnauthorized: { expired = true }
        )
        await expiringModel.retryInitial()
        #expect(expired)
    }

    @Test
    func detailModelLoadsRefreshAndMapsNotFoundAndUnauthorized() async {
        let service = FakePurchaseOrdersServing()
        service.detailHandler = { id in purchaseOrderTestDetail(id: id) }
        service.paymentMethodsHandler = {
            [PurchaseOrderPaymentMethodOption(value: "ALIPAY", label: "支付宝", isEnabled: true)]
        }
        let model = PurchaseOrderDetailModel(
            orderID: "po-1",
            service: service,
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.detail?.id == "po-1")
        #expect(model.detail?.orderNo == "PO/20261228-0001")
        #expect(model.errorMessage == nil)
        #expect(!model.isNotFound)
        #expect(model.paymentMethodLabel(for: "ALIPAY") == "支付宝")
        #expect(model.paymentMethodLabel(for: "CASH") == "CASH")

        service.detailError = PurchaseOrderError.notConfigured
        await model.refresh()
        #expect(model.detail != nil)
        #expect(model.errorMessage == PurchaseOrderError.notConfigured.userMessage)

        service.detailError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "PURCHASE_ORDER_NOT_FOUND",
            message: "采购单不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        let missingModel = PurchaseOrderDetailModel(orderID: "po-404", service: service, onUnauthorized: {})
        await missingModel.loadInitialIfNeeded()
        #expect(missingModel.isNotFound)
        #expect(missingModel.errorMessage == "采购订单不存在或已不可见")

        var expired = false
        service.detailError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        let expiredModel = PurchaseOrderDetailModel(
            orderID: "po-1",
            service: service,
            onUnauthorized: { expired = true }
        )
        await expiredModel.loadInitialIfNeeded()
        #expect(expired)
    }
}

@Suite("采购付款模型")
@MainActor
struct PurchaseOrderPaymentModelTests {
    @Test
    func paymentModelLoadsPayablesRequiresSelectionAndBuildsCopyText() async throws {
        let detailService = FakePurchaseOrdersServing()
        let paymentService = FakePurchaseOrderPaymentsServing()
        let deposit = PayableFixture.deposit(amount: "80.50")
        let balance = PayableFixture.make(
            id: "payable-balance",
            type: .balance,
            amount: "200.00"
        )
        paymentService.order = PurchaseOrderPayableOrder(
            id: "po-1",
            orderNo: "PO/20261228-0001",
            items: [balance, deposit]
        )
        var refreshCount = 0
        let model = PurchaseOrderPaymentModel(
            orderID: "po-1",
            detailService: detailService,
            paymentService: paymentService,
            webBaseURL: URL(string: "https://dms-test.qianshu.ltd"),
            onUnauthorized: {},
            onRefreshRequested: { refreshCount += 1 }
        )
        #expect(!model.canCopy)
        await model.load()
        #expect(model.detail != nil)
        #expect(model.payableOrder != nil)
        #expect(!model.isLoading)
        #expect(model.errorMessage == nil)
        #expect(model.orderedItems.map(\.id) == ["payable-deposit", "payable-balance"])
        #expect(!model.canCopy)
        #expect(model.selectionHint.contains("选择定金或尾款"))
        #expect(paymentService.orderIDs == ["po-1"])
        #expect(refreshCount == 0)

        model.select(balance)
        #expect(model.canCopy)
        let balanceText = try model.makeCopyText()
        #expect(balanceText.contains("本次申请支付 [尾款]：200.00 元。"))
        #expect(balanceText.contains("https://dms-test.qianshu.ltd/#/qs-finance/realtime-payments/purchase-payments/payable-balance"))

        model.select(PayableFixture.make(status: .paid, amount: "50.00"))
        #expect(model.selectedPayableID == "payable-balance")
    }

    @Test
    func paymentModelRefreshesWhenNoSelectablePayableAndHandlesErrors() async {
        let detailService = FakePurchaseOrdersServing()
        let paymentService = FakePurchaseOrderPaymentsServing()
        paymentService.order = PurchaseOrderPayableOrder(
            id: "po-1",
            orderNo: "PO/20261228-0001",
            items: [
                PayableFixture.make(id: "p1", status: .paid, amount: "30.00"),
            ]
        )
        var refreshCount = 0
        let model = PurchaseOrderPaymentModel(
            orderID: "po-1",
            detailService: detailService,
            paymentService: paymentService,
            webBaseURL: URL(string: "https://dms-test.qianshu.ltd"),
            onUnauthorized: {},
            onRefreshRequested: { refreshCount += 1 }
        )
        await model.load()
        #expect(model.errorMessage == nil)
        #expect(!model.hasSelectablePayable)
        #expect(!model.canCopy)
        #expect(model.selectionHint.contains("采购订单已付清或状态已变化"))
        #expect(refreshCount == 1)

        let failingService = FakePurchaseOrderPaymentsServing()
        failingService.error = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        )))
        let failingModel = PurchaseOrderPaymentModel(
            orderID: "po-1",
            detailService: detailService,
            paymentService: failingService,
            webBaseURL: URL(string: "https://dms-test.qianshu.ltd"),
            onUnauthorized: {},
            onRefreshRequested: {}
        )
        await failingModel.load()
        #expect(failingModel.detail == nil)
        #expect(failingModel.errorMessage == "当前账号没有访问采购订单的权限")
        #expect(!failingModel.canCopy)

        detailService.detailError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        var expired = false
        let expiredModel = PurchaseOrderPaymentModel(
            orderID: "po-1",
            detailService: detailService,
            paymentService: FakePurchaseOrderPaymentsServing(),
            webBaseURL: URL(string: "https://dms-test.qianshu.ltd"),
            onUnauthorized: { expired = true },
            onRefreshRequested: {}
        )
        await expiredModel.load()
        #expect(expired)
    }

    @Test
    func paymentModelDisablesCopyWhenWebBaseMissing() async {
        let detailService = FakePurchaseOrdersServing()
        let paymentService = FakePurchaseOrderPaymentsServing()
        paymentService.order = PurchaseOrderPayableOrder(
            id: "po-1",
            orderNo: "PO/20261228-0001",
            items: [PayableFixture.deposit(amount: "80.50")]
        )
        let model = PurchaseOrderPaymentModel(
            orderID: "po-1",
            detailService: detailService,
            paymentService: paymentService,
            webBaseURL: nil,
            onUnauthorized: {},
            onRefreshRequested: {}
        )
        await model.load()
        model.select(PayableFixture.deposit(amount: "80.50"))
        #expect(!model.isWebBaseURLValid)
        #expect(!model.canCopy)
        #expect(throws: PurchaseOrderValidationError.self) {
            try model.makeCopyText()
        }
    }
}

private final class FakePurchaseOrderPaymentsServing: PurchaseOrderPaymentsServing, @unchecked Sendable {
    var order = PurchaseOrderPayableOrder(id: "po-1", orderNo: "PO/1", items: [])
    var error: Error?
    private(set) var orderIDs: [String] = []

    func payables(orderID: String) async throws -> PurchaseOrderPayableOrder {
        orderIDs.append(orderID)
        if let error { throw error }
        return order
    }
}

private final class FakePurchaseOrdersServing: PurchaseOrdersServing, @unchecked Sendable {
    var pageHandler: (PurchaseOrderListQuery) async throws -> PurchaseOrderPage = { query in
        PurchaseOrderPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }
    var countsHandler: (PurchaseOrderCountsQuery) async throws -> PurchaseOrderStatusCounts = { query in
        PurchaseOrderStatusCounts(viewMode: query.viewMode, counts: [:])
    }
    var detailHandler: (String) async throws -> PurchaseOrderDetail = { id in
        purchaseOrderTestDetail(id: id)
    }
    var detailError: Error?
    var listError: Error?
    var supplierOptionsHandler: () async throws -> [PurchaseOrderSupplierOption] = { [] }
    var paymentMethodsHandler: () async throws -> [PurchaseOrderPaymentMethodOption] = { [] }
    private(set) var listQueries: [PurchaseOrderListQuery] = []
    private(set) var countsQueries: [PurchaseOrderCountsQuery] = []
    private(set) var supplierOptionsCallCount = 0

    func list(query: PurchaseOrderListQuery) async throws -> PurchaseOrderPage {
        listQueries.append(query)
        if let listError { throw listError }
        return try await pageHandler(query)
    }

    func statusCounts(query: PurchaseOrderCountsQuery) async throws -> PurchaseOrderStatusCounts {
        countsQueries.append(query)
        return try await countsHandler(query)
    }

    func detail(id: String) async throws -> PurchaseOrderDetail {
        if let detailError { throw detailError }
        return try await detailHandler(id)
    }

    func linePreviewImageData(orderID: String, lineID: String, mediaID: String) async throws -> Data {
        Data()
    }

    func documentData(orderID: String, documentID: String) async throws -> Data {
        Data()
    }

    func supplierOptions() async throws -> [PurchaseOrderSupplierOption] {
        supplierOptionsCallCount += 1
        return try await supplierOptionsHandler()
    }

    func paymentMethodOptions() async throws -> [PurchaseOrderPaymentMethodOption] {
        try await paymentMethodsHandler()
    }

    func warehouseOptions(code: String) async throws -> [PurchaseOrderWarehouseOption] {
        []
    }

    func submitFactoryShipment(
        orderID: String,
        submission: PurchaseOrderFactoryShipmentSubmission
    ) async throws -> PurchaseOrderFactoryShipmentResult {
        PurchaseOrderFactoryShipmentResult(
            changedPurchaseOrderCount: 0,
            alreadySatisfiedCount: 0,
            remainingPendingShipmentCount: 0,
            salesOrderAdvanced: nil
        )
    }

    func submitWarehouseReceipt(
        orderID: String,
        submission: PurchaseOrderWarehouseReceiptSubmission
    ) async throws -> PurchaseOrderDetail {
        purchaseOrderTestDetail(id: orderID)
    }

    func cancelOrder(orderID: String, reason: String) async throws -> PurchaseOrderDetail {
        purchaseOrderTestDetail(id: orderID)
    }
}

private func purchaseOrderTestDetail(id: String) -> PurchaseOrderDetail {
    PurchaseOrderDetail(
        id: id,
        orderNo: "PO/20261228-0001",
        purchaseType: .salesLinked,
        productMode: .catalog,
        salesOrderNo: "SO/1",
        customerName: "陈先生",
        supplier: PurchaseOrderSupplier(
            source: .dictionary,
            value: "supplier-a",
            label: "供应商A",
            effectiveEnabled: true
        ),
        createdBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
        lineSummary: PurchaseOrderLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
        orderDate: "2026-12-27",
        currencyCode: "CNY",
        orderStatus: .confirmed,
        fulfillmentStatus: .ordered,
        paymentStatus: .unpaid,
        shippingMarkText: nil,
        shippingMarks: [],
        partCount: 0,
        shippedPartCount: 0,
        pendingPartCount: 0,
        warehouseReceivedPartCount: 0,
        pendingWarehousePartCount: 0,
        remark: nil,
        version: 1,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_600),
        paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
        documentSummary: PurchaseOrderDocumentSummary(count: 0),
        changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
        reviewSummary: nil,
        rejection: nil,
        paymentRecipientProfile: nil,
        parts: [],
        sourceSalesOrder: nil,
        amounts: PurchaseOrderAmounts(
            lineSubtotalAmount: "0.00",
            purchaseTotalAmount: "0.00",
            depositDueAmount: "0.00",
            balanceDueAmount: "0.00",
            paidAmount: "0.00",
            outstandingAmount: "0.00"
        ),
        lines: [],
        payments: [],
        documents: [],
        statusHistory: [],
        amountRevisions: []
    )
}
