import Foundation
import Networking
import SalesOrders
import Testing
@testable import PurchaseShipments
@testable import QianshuDMS

@Suite("到仓货件列表与详情模型")
@MainActor
struct WarehouseArrivalsModelTests {
    // MARK: - 列表模型

    @Test
    func listModelLoadsDefaultsFiltersAndCounts() async {
        let service = FakePurchaseShipmentsServing()
        service.listHandler = { query in
            ShipmentPage(
                items: [makeShipmentListItem(id: "part-1", viewStatus: query.view.viewStatus)],
                page: query.page,
                pageSize: query.pageSize,
                total: 1
            )
        }
        service.countsHandler = { _ in
            ShipmentStatusCounts(
                counts: [.shipped: 3, .warehouseReceived: 5],
                warehouseCounts: [
                    "WH-1": [.shipped: 2, .warehouseReceived: 4],
                    "WH-2": [.shipped: 0],
                ]
            )
        }
        service.dictionaryHandler = {
            [
                ShipmentWarehouseDictionaryItem(value: "WH-1", label: "顺联航 B5", isEnabled: true),
                ShipmentWarehouseDictionaryItem(value: "WH-2", label: "旧仓", isEnabled: false),
            ]
        }
        let model = WarehouseArrivalsListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.selectedView == .warehouseReceived)
        #expect(model.hasLoaded)
        #expect(model.items.count == 1)
        #expect(model.total == 1)
        #expect(service.listQueries.first?.view == .warehouseReceived)
        #expect(service.listQueries.first?.keyword == nil)
        #expect(service.listQueries.first?.destinationWarehouseValue == nil)
        #expect(service.listQueries.first?.page == 1)
        #expect(service.listQueries.first?.pageSize == 20)
        #expect(service.countsKeywords == [nil])
        #expect(service.dictionaryCallCount == 1)
        #expect(model.tabTitle(for: .shipped) == "待到仓 3")
        #expect(model.tabTitle(for: .warehouseReceived) == "已到仓 5")
        #expect(model.warehouseOptions.map(\.title) == ["全部仓库", "顺联航 B5", "旧仓（已停用）"])
        let allOption = try! #require(model.warehouseOptions.first)
        let wh1 = try! #require(model.warehouseOptions.first { $0.value == "WH-1" })
        let wh2 = try! #require(model.warehouseOptions.first { $0.value == "WH-2" })
        #expect(model.warehouseTabTitle(for: allOption) == "全部仓库 5")
        #expect(model.warehouseTabTitle(for: wh1) == "顺联航 B5 4")
        #expect(model.warehouseTabTitle(for: wh2) == "旧仓（已停用） 0")

        await model.selectWarehouse("WH-1")
        #expect(model.selectedWarehouseValue == "WH-1")
        #expect(model.selectedWarehouseTitle == "顺联航 B5")
        #expect(service.listQueries.last?.destinationWarehouseValue == "WH-1")
        #expect(service.listQueries.last?.page == 1)
        #expect(service.countsKeywords.count == 1)

        await model.selectView(.shipped)
        #expect(model.selectedView == .shipped)
        #expect(service.listQueries.last?.view == .shipped)
        #expect(service.listQueries.last?.destinationWarehouseValue == "WH-1")
        #expect(service.countsKeywords.count == 1)

        model.updateKeyword("  MK  ")
        await model.submitKeyword()
        #expect(model.keyword == "MK")
        #expect(service.listQueries.last?.keyword == "MK")
        #expect(service.listQueries.last?.view == .shipped)
        #expect(service.countsKeywords.last! == "MK")

        await model.clearFilters()
        #expect(model.draftKeyword == "")
        #expect(model.keyword == "")
        #expect(model.selectedWarehouseValue == nil)
        #expect(model.selectedWarehouseTitle == "全部仓库")
        #expect(service.listQueries.last?.keyword == nil)
        #expect(service.listQueries.last?.destinationWarehouseValue == nil)
        #expect(service.countsKeywords.last! == nil)
    }

    @Test
    func listModelHandlesCountsDictionaryErrorsAndUnauthorized() async {
        let service = FakePurchaseShipmentsServing()
        service.countsError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "失败",
            fieldErrors: [:],
            requestId: nil
        )))
        service.dictionaryHandler = { [] }
        let model = WarehouseArrivalsListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.countsErrorMessage == "视图数量加载失败")
        #expect(model.counts == nil)
        #expect(model.tabTitle(for: .warehouseReceived) == "已到仓")
        #expect(model.isWarehouseDictionaryMissing)
        #expect(model.warehouseDictionaryErrorMessage == nil)

        service.countsError = nil
        service.countsHandler = { _ in ShipmentStatusCounts(counts: [.warehouseReceived: 2], warehouseCounts: [:]) }
        await model.retryCounts()
        #expect(model.countsErrorMessage == nil)
        #expect(model.tabTitle(for: .warehouseReceived) == "已到仓 2")

        service.dictionaryError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "失败",
            fieldErrors: [:],
            requestId: nil
        )))
        await model.retryWarehouseDictionary()
        #expect(model.warehouseDictionaryErrorMessage == "仓库筛选加载失败")
        #expect(!model.isWarehouseDictionaryMissing)
        #expect(model.warehouseOptions.map(\.title) == ["全部仓库"])

        var expired = false
        service.dictionaryError = ShipmentError.missingToken
        let expiring = WarehouseArrivalsListModel(
            service: service,
            onUnauthorized: { expired = true }
        )
        await expiring.retryWarehouseDictionary()
        #expect(expired)
    }

    @Test
    func listModelClampsInvalidPageBackToLastValidPage() async {
        let service = FakePurchaseShipmentsServing()
        var page2Calls = 0
        service.listHandler = { query in
            switch query.page {
            case 1:
                return ShipmentPage(
                    items: (1...20).map { makeShipmentListItem(id: "p1-\($0)") },
                    page: 1,
                    pageSize: 20,
                    total: 60
                )
            case 2:
                page2Calls += 1
                if page2Calls == 1 {
                    return ShipmentPage(
                        items: (21...40).map { makeShipmentListItem(id: "p2-\($0)") },
                        page: 2,
                        pageSize: 20,
                        total: 60
                    )
                }
                return ShipmentPage(
                    items: (21...25).map { makeShipmentListItem(id: "p2-\($0)") },
                    page: 2,
                    pageSize: 20,
                    total: 30
                )
            default:
                return ShipmentPage(items: [], page: 3, pageSize: 20, total: 30)
            }
        }
        service.countsHandler = { _ in ShipmentStatusCounts(counts: [:], warehouseCounts: [:]) }
        let model = WarehouseArrivalsListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        await model.loadMoreIfNeeded(currentItem: try! #require(model.items.last))
        #expect(model.items.count == 40)
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: try! #require(model.items.last))
        #expect(service.listQueries.map(\.page) == [1, 2, 3, 2])
        #expect(model.page == 2)
        #expect(model.total == 30)
        #expect(model.items.count == 5)
        #expect(!model.hasMore)
    }

    // MARK: - 详情模型

    @Test
    func detailModelLoadsRefreshAndMapsNotFoundAndUnauthorized() async {
        let service = FakePurchaseShipmentsServing()
        service.detailHandler = { id in makeShipmentDetail(id: id) }
        let model = WarehouseArrivalDetailModel(
            shipmentID: "part-1",
            service: service,
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.detail?.id == "part-1")
        #expect(model.errorMessage == nil)
        #expect(!model.isNotFound)

        service.detailError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "PURCHASE_ORDER_PART_NOT_FOUND",
            message: "采购货件不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        let missingModel = WarehouseArrivalDetailModel(
            shipmentID: "part-missing",
            service: service,
            onUnauthorized: {}
        )
        await missingModel.loadInitialIfNeeded()
        #expect(missingModel.isNotFound)
        #expect(missingModel.errorMessage == "采购货件不存在")

        var expired = false
        service.detailError = ShipmentError.missingToken
        let expiringModel = WarehouseArrivalDetailModel(
            shipmentID: "part-1",
            service: service,
            onUnauthorized: { expired = true }
        )
        await expiringModel.loadInitialIfNeeded()
        #expect(expired)
    }

    // MARK: - 出货信息模型

    @Test
    func shippingInfoModelLoadsSalesDetailWhenSourceExists() async {
        let shipment = makeShipmentListItem(viewStatus: .warehouseReceived, shippingMarkText: "MK-1")
        let loader = FakeShipmentSalesOrderLoader()
        loader.detailResult = salesOrderTestDetail()
        let model = ShipmentShippingInfoModel(
            shipment: shipment,
            salesOrderService: loader,
            onUnauthorized: {}
        )
        await model.load()
        #expect(loader.detailIDs == ["so-1"])
        #expect(model.errorMessage == nil)
        #expect(!model.missingSalesSource)
        #expect(model.canCopy)
        let info = try! #require(model.info)
        #expect(info.shippingMark == "MK-1")
        #expect(info.productNames == "破碎机+配件")
        #expect(info.customerName == "陈先生")
        #expect(info.customerPhone == "0912345678")
        #expect(info.customerAddress == "广东省深圳市南山区测试路 1 号")
        #expect(info.balanceText == "1500.00 TWD")
        #expect(info.freightBearer == "我方承担")
        #expect(model.fields.count == 8)
        #expect(model.copyText.contains("【出货信息】"))
        #expect(model.copyText.contains("收货地址：广东省深圳市南山区测试路 1 号"))
    }

    @Test
    func shippingInfoModelSkipsSalesRequestWithoutSourceAndMapsErrors() async {
        let noSource = makeShipmentListItem(viewStatus: .warehouseReceived, salesSource: nil)
        let loader = FakeShipmentSalesOrderLoader()
        let model = ShipmentShippingInfoModel(
            shipment: noSource,
            salesOrderService: loader,
            onUnauthorized: {}
        )
        await model.load()
        #expect(loader.detailIDs.isEmpty)
        #expect(model.missingSalesSource)
        #expect(model.canCopy)
        let info = try! #require(model.info)
        #expect(info.customerName == nil)
        #expect(info.customerPhone == nil)
        #expect(info.customerAddress == nil)
        #expect(info.balanceText == nil)
        #expect(info.productNames == "破碎机+配件")
        #expect(model.copyText.contains("客户姓名：\n客户电话："))

        let shipment = makeShipmentListItem(viewStatus: .warehouseReceived)
        let failingLoader = FakeShipmentSalesOrderLoader()
        failingLoader.error = SalesOrderError.network(.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        )))
        let failingModel = ShipmentShippingInfoModel(
            shipment: shipment,
            salesOrderService: failingLoader,
            onUnauthorized: {}
        )
        await failingModel.load()
        #expect(failingModel.errorMessage == "当前账号没有访问销售订单的权限")
        #expect(!failingModel.canCopy)

        var expired = false
        failingLoader.error = SalesOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        let expiredModel = ShipmentShippingInfoModel(
            shipment: shipment,
            salesOrderService: failingLoader,
            onUnauthorized: { expired = true }
        )
        await expiredModel.load()
        #expect(expired)

        let missingServiceModel = ShipmentShippingInfoModel(
            shipment: shipment,
            salesOrderService: nil,
            onUnauthorized: {}
        )
        await missingServiceModel.load()
        #expect(missingServiceModel.errorMessage == "销售订单服务暂不可用，请稍后重试")
        #expect(!missingServiceModel.canCopy)
    }
}

// MARK: - 测试替身

private final class FakePurchaseShipmentsServing: PurchaseShipmentsServing, @unchecked Sendable {
    var listHandler: (ShipmentListQuery) async throws -> ShipmentPage = { query in
        ShipmentPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }
    var countsHandler: (String?) async throws -> ShipmentStatusCounts = { _ in
        ShipmentStatusCounts(counts: [:], warehouseCounts: [:])
    }
    var detailHandler: (String) async throws -> ShipmentDetail = { id in
        makeShipmentDetail(id: id)
    }
    var dictionaryHandler: () async throws -> [ShipmentWarehouseDictionaryItem] = { [] }
    var countsError: Error?
    var detailError: Error?
    var dictionaryError: Error?

    private(set) var listQueries: [ShipmentListQuery] = []
    private(set) var countsKeywords: [String?] = []
    private(set) var dictionaryCallCount = 0

    func list(query: ShipmentListQuery) async throws -> ShipmentPage {
        listQueries.append(query)
        return try await listHandler(query)
    }

    func statusCounts(keyword: String?) async throws -> ShipmentStatusCounts {
        countsKeywords.append(keyword)
        if let countsError { throw countsError }
        return try await countsHandler(keyword)
    }

    func detail(id: String) async throws -> ShipmentDetail {
        if let detailError { throw detailError }
        return try await detailHandler(id)
    }

    func warehouseDictionary() async throws -> [ShipmentWarehouseDictionaryItem] {
        dictionaryCallCount += 1
        if let dictionaryError { throw dictionaryError }
        return try await dictionaryHandler()
    }
}

private final class FakeShipmentSalesOrderLoader: ShipmentSalesOrderDetailLoading, @unchecked Sendable {
    var detailResult: SalesOrderDetail = salesOrderTestDetail()
    var error: Error?
    private(set) var detailIDs: [String] = []

    func detail(id: String) async throws -> SalesOrderDetail {
        detailIDs.append(id)
        if let error { throw error }
        return detailResult
    }
}

// MARK: - 领域夹具

private func makeShipmentListItem(
    id: String = "part-1",
    viewStatus: ShipmentViewStatus = .warehouseReceived,
    shippingMarkText: String? = "MK-1",
    salesSource: ShipmentSalesSource? = ShipmentSalesSource(
        id: "so-1",
        orderNo: "SO/1",
        customerName: "陈先生",
        issuerPrefix: "谢"
    )
) -> ShipmentListItem {
    let actor = ShipmentPerson(id: "u1", name: "张三", avatarURL: "")
    return ShipmentListItem(
        id: id,
        shipmentNo: "SH/20261229-0001",
        partNumber: 1,
        viewStatus: viewStatus,
        shippingMarkText: shippingMarkText,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        shippedAt: Date(timeIntervalSince1970: 1_800_000_100),
        shippedBy: actor,
        shipmentRecordedAt: Date(timeIntervalSince1970: 1_800_000_120),
        shipmentRemark: nil,
        trackingNo: "SF123",
        destinationWarehouseValue: "WH-1",
        destinationWarehouse: ShipmentDestinationWarehouse(value: "WH-1", label: "顺联航 B5", known: true, effectiveEnabled: true),
        warehouseReceivedAt: Date(timeIntervalSince1970: 1_800_000_200),
        warehouseRecordedAt: Date(timeIntervalSince1970: 1_800_000_220),
        warehouseRemark: nil,
        warehouseReceivedBy: actor,
        purchaseOrder: ShipmentPurchaseOrder(
            id: "po-1",
            orderNo: "PO/1",
            orderDate: "2026-12-29",
            purchaseType: .salesLinked,
            productMode: .catalog,
            shippingMarkText: "BASE-MK",
            createdBy: actor
        ),
        supplier: ShipmentSupplier(label: "供应商A"),
        salesSource: salesSource,
        lineSummary: ShipmentLineSummary(
            lineCount: 2,
            totalQuantity: 3,
            previews: [
                ShipmentLinePreview(lineID: "l1", lineNumber: 1, productNo: "P1", productName: "破碎机", quantity: 1, mainImage: nil),
                ShipmentLinePreview(lineID: "l2", lineNumber: 2, productNo: "P2", productName: "配件", quantity: 2, mainImage: nil),
            ]
        )
    )
}

private func makeShipmentDetail(id: String) -> ShipmentDetail {
    let item = makeShipmentListItem(id: id)
    return ShipmentDetail(
        id: item.id,
        shipmentNo: item.shipmentNo,
        partNumber: item.partNumber,
        viewStatus: item.viewStatus,
        shippingMarkText: item.shippingMarkText,
        createdAt: item.createdAt,
        shippedAt: item.shippedAt,
        shippedBy: item.shippedBy,
        shipmentRecordedAt: item.shipmentRecordedAt,
        shipmentRemark: item.shipmentRemark,
        trackingNo: item.trackingNo,
        destinationWarehouseValue: item.destinationWarehouseValue,
        destinationWarehouse: item.destinationWarehouse,
        warehouseReceivedAt: item.warehouseReceivedAt,
        warehouseRecordedAt: item.warehouseRecordedAt,
        warehouseRemark: item.warehouseRemark,
        warehouseReceivedBy: item.warehouseReceivedBy,
        loadedAt: nil,
        loadedBy: nil,
        loadedRecordedAt: nil,
        deliveredAt: nil,
        deliveredBy: nil,
        deliveredRecordedAt: nil,
        deliveryRemark: nil,
        purchaseOrder: item.purchaseOrder,
        supplier: item.supplier,
        salesSource: item.salesSource,
        lineSummary: item.lineSummary,
        items: [],
        warehouseMoves: [],
        hasActivePackagingCost: false
    )
}
