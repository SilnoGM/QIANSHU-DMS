import Foundation
import Networking
import ShipmentStorage
import Testing
import UIKit
@testable import QianshuDMS

@Suite("GoodsStorageListModel")
@MainActor
struct GoodsStorageListModelTests {
    @Test
    func initialLoadUsesDefaultInStorageAndLoadsCounts() async {
        let service = FakeGoodsStorageService()
        let record = makeRecord(id: "rec-1")
        service.listHandler = { _ in
            ShipmentStoragePage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        service.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 5, inStorage: 2, claimed: 2, voided: 1)
        }
        let model = GoodsStorageListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(service.listQueries.count == 1)
        #expect(service.listQueries[0] == ShipmentStorageQuery(
            page: 1,
            pageSize: 20,
            keyword: nil,
            status: .inStorage,
            locationScope: nil,
            warehouseValue: nil
        ))
        #expect(service.statusQueries.count == 1)
        #expect(service.statusQueries[0] == ShipmentStorageStatusQuery(
            keyword: nil,
            locationScope: nil,
            warehouseValue: nil
        ))
        #expect(model.items.map(\.id) == ["rec-1"])
        #expect(model.total == 1)
        #expect(!model.hasMore)
        #expect(model.statusCounts == ShipmentStorageStatusCounts(all: 5, inStorage: 2, claimed: 2, voided: 1))
        #expect(model.tabTitle(for: .inStorage) == "寄仓中 2")
        #expect(model.tabTitle(for: .claimed) == "已调货 2")
        #expect(model.tabTitle(for: .voided) == "已作废 1")
        #expect(model.tabTitle(for: .all) == "全部 5")
        #expect(!model.isInitialLoading)
        #expect(model.errorMessage == nil)
        #expect(model.countsErrorMessage == nil)
        #expect(model.activeFilterCount == 0)
    }

    @Test
    func statusSearchDebounceAndRefreshKeepFilters() async {
        let service = FakeGoodsStorageService()
        let record = makeRecord(id: "rec-1")
        service.listHandler = { _ in
            ShipmentStoragePage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        service.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 1, inStorage: 1, claimed: 0, voided: 0)
        }
        let model = GoodsStorageListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        await model.selectStatus(.all)
        #expect(service.listQueries.count == 2)
        #expect(service.listQueries.last?.status == nil)
        #expect(service.listQueries.last?.page == 1)
        await model.selectStatus(.all)
        #expect(service.listQueries.count == 2)

        model.updateKeyword("  PKG ")
        model.updateKeyword("  PKG 2 ")
        try? await Task.sleep(for: .milliseconds(360))
        #expect(model.keyword == "PKG 2")
        #expect(service.listQueries.count == 3)
        #expect(service.listQueries.last?.keyword == "PKG 2")
        #expect(service.listQueries.last?.status == nil)
        #expect(service.statusQueries.last?.keyword == "PKG 2")
        #expect(model.items.map(\.id) == ["rec-1"])

        model.updateKeyword("   ")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.listQueries.last?.keyword == nil)

        model.updateKeyword("SO/1")
        await model.submitKeyword()
        let beforeRefresh = service.listQueries.count
        #expect(service.listQueries.last?.keyword == "SO/1")
        await model.refresh()
        #expect(service.listQueries.count == beforeRefresh + 1)
        #expect(service.listQueries.last?.page == 1)
        #expect(service.listQueries.last?.keyword == "SO/1")
        #expect(service.listQueries.last?.status == nil)
        #expect(service.statusQueries.last?.keyword == "SO/1")
    }

    @Test
    func scopeWarehouseFiltersAndDictionaries() async {
        let service = FakeGoodsStorageService()
        let record = makeRecord(id: "rec-1")
        service.listHandler = { _ in
            ShipmentStoragePage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        service.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 1, inStorage: 1, claimed: 0, voided: 0)
        }
        service.dictionariesHandler = {
            ShipmentStorageWarehouseDictionaries(
                mainland: [ShipmentStorageWarehouseOption(value: "WH-1", label: "顺联航 B5")],
                overseas: [ShipmentStorageWarehouseOption(value: "RF_LK", label: "瑞锋-林口仓")]
            )
        }
        let model = GoodsStorageListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        await model.loadDictionariesIfNeeded()
        #expect(service.dictionaryCallCount == 1)
        #expect(model.warehouseDictionaries != nil)
        await model.loadDictionariesIfNeeded()
        #expect(service.dictionaryCallCount == 1)
        #expect(model.warehouseOptions(for: .all).map(\.value) == ["WH-1", "RF_LK"])
        #expect(model.warehouseOptions(for: .mainland).map(\.value) == ["WH-1"])

        await model.applyFilters(scopeFilter: .mainland, warehouseValue: "WH-1")
        #expect(service.listQueries.last?.locationScope == .mainland)
        #expect(service.listQueries.last?.warehouseValue == "WH-1")
        #expect(service.listQueries.last?.page == 1)
        #expect(model.activeFilterCount == 2)
        #expect(model.selectedScopeTitle == "内地仓")
        #expect(model.selectedWarehouseTitle == "顺联航 B5")
        #expect(service.statusQueries.last?.locationScope == .mainland)
        #expect(service.statusQueries.last?.warehouseValue == "WH-1")

        await model.clearScopeFilter()
        #expect(model.selectedScope == .all)
        #expect(model.selectedWarehouseValue == "WH-1")
        #expect(service.listQueries.last?.locationScope == nil)
        #expect(service.listQueries.last?.warehouseValue == "WH-1")
        #expect(model.activeFilterCount == 1)

        await model.clearWarehouseFilter()
        #expect(model.selectedWarehouseValue == nil)
        #expect(service.listQueries.last?.warehouseValue == nil)
        #expect(model.activeFilterCount == 0)

        // 仓库值不属于所选位置范围时会被收敛为全部仓库。
        await model.applyFilters(scopeFilter: .mainland, warehouseValue: "RF_LK")
        #expect(service.listQueries.last?.locationScope == .mainland)
        #expect(service.listQueries.last?.warehouseValue == nil)
        #expect(model.selectedWarehouseValue == nil)

        await model.applyFilters(scopeFilter: .all, warehouseValue: "ALL")
        #expect(service.listQueries.last?.locationScope == nil)
        #expect(service.listQueries.last?.warehouseValue == nil)

        // 词典失败不阻塞列表，可重试恢复。
        let failingService = FakeGoodsStorageService()
        failingService.listHandler = { _ in
            ShipmentStoragePage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        failingService.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 1, inStorage: 1, claimed: 0, voided: 0)
        }
        failingService.dictionariesError = ShipmentStorageError.network(.transport)
        let failingModel = GoodsStorageListModel(service: failingService, onUnauthorized: {})
        await failingModel.loadInitialIfNeeded()
        await failingModel.loadDictionariesIfNeeded()
        #expect(failingModel.dictionaryErrorMessage == "仓库筛选加载失败，请重试。")
        #expect(failingModel.items.count == 1)
        failingService.dictionariesError = nil
        failingService.dictionariesHandler = {
            ShipmentStorageWarehouseDictionaries(
                mainland: [ShipmentStorageWarehouseOption(value: "WH-1", label: "顺联联 B5")],
                overseas: []
            )
        }
        await failingModel.retryDictionaries()
        #expect(failingModel.dictionaryErrorMessage == nil)
        #expect(failingModel.warehouseDictionaries?.mainland.count == 1)
    }

    @Test
    func paginationErrorsCountsFailureAndClamp() async {
        let service = FakeGoodsStorageService()
        let c1 = makeRecord(id: "c1")
        let c2 = makeRecord(id: "c2")
        let c3 = makeRecord(id: "c3")
        service.listHandler = { query in
            if query.page == 1 {
                return ShipmentStoragePage(items: [c1, c2], page: 1, pageSize: 20, total: 45)
            }
            return ShipmentStoragePage(items: [c3], page: 2, pageSize: 20, total: 45)
        }
        service.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 45, inStorage: 45, claimed: 0, voided: 0)
        }
        let model = GoodsStorageListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: c1)
        #expect(service.listQueries.count == 1)
        await model.loadMoreIfNeeded(currentItem: c2)
        #expect(service.listQueries.count == 2)
        #expect(service.listQueries.last?.page == 2)
        #expect(model.items.map(\.id) == ["c1", "c2", "c3"])
        #expect(model.page == 2)

        service.listError = ShipmentStorageError.network(.transport)
        await model.loadMoreIfNeeded(currentItem: c3)
        #expect(model.loadMoreErrorMessage == "寄仓记录加载失败")
        #expect(model.items.count == 3)
        service.listError = nil
        service.listHandler = { query in
            if query.page == 3 {
                return ShipmentStoragePage(items: [makeRecord(id: "c4")], page: 3, pageSize: 20, total: 45)
            }
            return ShipmentStoragePage(items: [c3], page: query.page, pageSize: 20, total: 45)
        }
        await model.retryLoadMore()
        #expect(service.listQueries.last?.page == 3)
        #expect(model.items.count == 4)

        // 非末项不触发加载。
        let before = service.listQueries.count
        await model.loadMoreIfNeeded(currentItem: model.items[0])
        #expect(service.listQueries.count == before)

        // 末页越界回退有效末页并重载。
        let clampService = FakeGoodsStorageService()
        clampService.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 15, inStorage: 15, claimed: 0, voided: 0)
        }
        var pageOneCalls = 0
        clampService.listHandler = { query in
            if query.page == 1 {
                pageOneCalls += 1
                return pageOneCalls == 1
                    ? ShipmentStoragePage(items: [c1, c2], page: 1, pageSize: 20, total: 45)
                    : ShipmentStoragePage(items: [c1], page: 1, pageSize: 20, total: 15)
            }
            return ShipmentStoragePage(items: [], page: query.page, pageSize: 20, total: 15)
        }
        let clampModel = GoodsStorageListModel(service: clampService, onUnauthorized: {})
        await clampModel.loadInitialIfNeeded()
        await clampModel.loadMoreIfNeeded(currentItem: c2)
        #expect(clampService.listQueries.map(\.page) == [1, 2, 1])
        #expect(clampModel.page == 1)
        #expect(clampModel.total == 15)
        #expect(!clampModel.hasMore)
        #expect(clampModel.items.count == 1)

        // 计数失败不阻塞列表；重试可恢复。
        let countsService = FakeGoodsStorageService()
        countsService.listHandler = { _ in
            ShipmentStoragePage(items: [c1], page: 1, pageSize: 20, total: 1)
        }
        countsService.countsError = ShipmentStorageError.network(.transport)
        let countsModel = GoodsStorageListModel(service: countsService, onUnauthorized: {})
        await countsModel.loadInitialIfNeeded()
        #expect(countsModel.items.count == 1)
        #expect(countsModel.countsErrorMessage != nil)
        #expect(countsModel.tabTitle(for: .all) == "全部")
        countsService.countsError = nil
        countsService.countsHandler = { _ in
            ShipmentStorageStatusCounts(all: 1, inStorage: 1, claimed: 0, voided: 0)
        }
        await countsModel.retryCounts()
        #expect(countsModel.countsErrorMessage == nil)
        #expect(countsModel.tabTitle(for: .all) == "全部 1")

        // 首屏失败展示服务端文案；401 交会话失效；未配置服务展示配置提示。
        let errorService = FakeGoodsStorageService()
        errorService.listError = ShipmentStorageError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "筛选条件不合法",
            fieldErrors: [:],
            requestId: nil
        )))
        let errorModel = GoodsStorageListModel(service: errorService, onUnauthorized: {})
        await errorModel.loadInitialIfNeeded()
        #expect(errorModel.errorMessage == "筛选条件不合法")
        #expect(errorModel.items.isEmpty)

        var expired = false
        let unauthorizedService = FakeGoodsStorageService()
        unauthorizedService.listError = ShipmentStorageError.missingToken
        let unauthorizedModel = GoodsStorageListModel(
            service: unauthorizedService,
            onUnauthorized: { expired = true }
        )
        await unauthorizedModel.loadInitialIfNeeded()
        #expect(expired)

        let notConfigured = GoodsStorageListModel(service: nil, onUnauthorized: {})
        await notConfigured.loadInitialIfNeeded()
        #expect(notConfigured.errorMessage == "货物寄仓服务暂不可用，请稍后重试")
    }

    @Test
    func detailModelReloadsEachTimeAndHandlesErrors() async {
        let service = FakeGoodsStorageService()
        let record = makeRecord(id: "rec-1")
        let items = [
            makeContainerItem(id: "ci-1", mark: "J-1"),
            makeContainerItem(id: "ci-2", mark: nil),
            makeContainerItem(id: "ci-3", mark: "J-1"),
        ]
        let detail = makeDetail(record: record, items: items)
        service.detailHandler = { _ in detail }
        var expired = false
        let model = GoodsStorageDetailModel(
            record: record,
            service: service,
            onUnauthorized: { expired = true }
        )
        await model.load()
        #expect(service.detailIDs == ["rec-1"])
        #expect(model.detail == detail)
        #expect(!model.isLoading)
        #expect(model.errorMessage == nil)
        #expect(model.containerGroups.map(\.mark) == ["J-1", "未记录装柜唛头"])
        #expect(model.containerTabTitle == "装柜信息 2")
        #expect(model.displayRecord.id == "rec-1")
        model.selectTab(.container)
        #expect(model.selectedTab == .container)
        await model.load()
        #expect(service.detailIDs.count == 2)

        service.detailError = ShipmentStorageError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "SHIPMENT_STORAGE_NOT_FOUND",
            message: "寄仓记录不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        await model.load()
        #expect(model.detail == nil)
        #expect(model.errorMessage == "寄仓记录不存在")
        #expect(!model.isLoading)

        service.detailError = ShipmentStorageError.missingToken
        await model.load()
        #expect(expired)

        let missingService = GoodsStorageDetailModel(
            record: record,
            service: nil,
            onUnauthorized: {}
        )
        await missingService.load()
        #expect(missingService.errorMessage == "货物寄仓服务暂不可用，请稍后重试")
    }

    @Test
    func imageStoreCachesMergesConcurrentLoadsFailureAndClear() async {
        let store = ShipmentStorageImageStore()
        let counter = ImageLoaderCounter()
        let png = makeOnePixelPNG()
        store.configure { _, _, _ in
            counter.increment()
            try? await Task.sleep(for: .milliseconds(30))
            return png
        }
        let first = Task {
            await store.loadImage(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1")
        }
        let second = Task {
            await store.loadImage(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1")
        }
        let firstImage = await first.value
        let secondImage = await second.value
        #expect(firstImage != nil)
        #expect(secondImage != nil)
        #expect(counter.value == 1)
        #expect(store.image(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1") != nil)
        #expect(!store.didFail(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1"))
        _ = await store.loadImage(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1")
        #expect(counter.value == 1)

        let failingStore = ShipmentStorageImageStore()
        let failingCounter = ImageLoaderCounter()
        failingStore.configure { _, _, _ in
            failingCounter.increment()
            throw ShipmentStorageError.network(.transport)
        }
        let failed = await failingStore.loadImage(
            storageRecordID: "rec-1",
            lineID: "line-1",
            mediaID: "media-2"
        )
        #expect(failed == nil)
        #expect(failingStore.didFail(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-2"))
        _ = await failingStore.loadImage(
            storageRecordID: "rec-1",
            lineID: "line-1",
            mediaID: "media-2"
        )
        #expect(failingCounter.value == 1)
        failingStore.clear()
        #expect(!failingStore.didFail(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-2"))
        store.clear()
        #expect(store.image(storageRecordID: "rec-1", lineID: "line-1", mediaID: "media-1") == nil)
    }

    // MARK: - 夹具

    private func makeRecord(
        id: String,
        status: ShipmentStorageStatus = .inStorage,
        scope: ShipmentStorageLocationScope = .mainland,
        warehouseValue: String = "WH-1",
        warehouseLabel: String? = "顺联航 B5"
    ) -> ShipmentStorageRecord {
        ShipmentStorageRecord(
            id: id,
            shipmentID: "ship-\(id)",
            status: status,
            locationScope: scope,
            warehouseValue: warehouseValue,
            warehouseLabel: warehouseLabel,
            shipmentNo: "PKG/\(id)",
            shippingMarkText: "MARK-\(id)",
            containerMarks: ["J-1"],
            lineSummary: ShipmentStorageLineSummary(lineCount: 1, totalQuantity: 1, previews: []),
            originPurchaseOrderNo: "PO/1",
            originPurchaseCreator: ShipmentStoragePerson(id: "u1", displayName: "采购员", avatarURL: nil),
            originSalesOrderNo: "SO/1",
            originIssuer: ShipmentStoragePerson(id: "u2", displayName: "出单人", avatarURL: nil),
            originCustomerName: "客户甲",
            originSalesOrderID: "so-1",
            originIssuerUserID: "u2",
            cost: ShipmentStorageCost(
                purchaseCostCny: "1600.00",
                packagingCostCny: "30.00",
                totalCostCny: "1630.00"
            ),
            claimRequest: nil,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func makeContainerItem(id: String, mark: String?) -> ShipmentStorageContainerItem {
        ShipmentStorageContainerItem(
            id: id,
            version: 1,
            lineNumber: 1,
            oceanShippingMarkText: mark,
            goodsName: "货品",
            packageCount: 1,
            packageUnit: "箱",
            grossWeightKg: "10.00",
            lengthCm: "10",
            widthCm: "20",
            heightCm: "30",
            volumeCai: "1.00",
            chargeableVolumeCai: 1,
            reportedVolumeCai: nil,
            recipientName: "收件人",
            recipientPhone: "0900",
            recipientAddress: "地址",
            codAmountTwd: "100.00",
            warehouseReceiptReference: "W1",
            remark: nil,
            containerBatch: ShipmentStorageContainerBatch(
                id: "batch-1",
                containerBatchNo: "CTN/1",
                containerBatchName: "0305柜",
                loadingDate: "2026-03-05"
            )
        )
    }

    private func makeDetail(
        record: ShipmentStorageRecord,
        items: [ShipmentStorageContainerItem]
    ) -> ShipmentStorageDetail {
        ShipmentStorageDetail(
            record: record,
            containerLoadingItems: items,
            locationEvents: [],
            costTransfers: []
        )
    }

    private func makeOnePixelPNG() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        return renderer.pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }
}

private final class ImageLoaderCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }
}

private final class FakeGoodsStorageService: ShipmentStorageServing, @unchecked Sendable {
    var listHandler: (ShipmentStorageQuery) async throws -> ShipmentStoragePage = { _ in
        fatalError("listHandler not configured")
    }
    var countsHandler: (ShipmentStorageStatusQuery) async throws -> ShipmentStorageStatusCounts = { _ in
        fatalError("countsHandler not configured")
    }
    var detailHandler: (String) async throws -> ShipmentStorageDetail = { _ in
        fatalError("detailHandler not configured")
    }
    var dictionariesHandler: () async throws -> ShipmentStorageWarehouseDictionaries = {
        ShipmentStorageWarehouseDictionaries(mainland: [], overseas: [])
    }
    var imageHandler: (String, String, String) async throws -> Data = { _, _, _ in Data() }

    var listError: Error?
    var countsError: Error?
    var detailError: Error?
    var dictionariesError: Error?

    private(set) var listQueries: [ShipmentStorageQuery] = []
    private(set) var statusQueries: [ShipmentStorageStatusQuery] = []
    private(set) var detailIDs: [String] = []
    private(set) var dictionaryCallCount = 0

    func list(query: ShipmentStorageQuery) async throws -> ShipmentStoragePage {
        listQueries.append(query)
        if let listError { throw listError }
        return try await listHandler(query)
    }

    func statusCounts(query: ShipmentStorageStatusQuery) async throws -> ShipmentStorageStatusCounts {
        statusQueries.append(query)
        if let countsError { throw countsError }
        return try await countsHandler(query)
    }

    func detail(id: String) async throws -> ShipmentStorageDetail {
        detailIDs.append(id)
        if let detailError { throw detailError }
        return try await detailHandler(id)
    }

    func warehouseDictionaries() async throws -> ShipmentStorageWarehouseDictionaries {
        dictionaryCallCount += 1
        if let dictionariesError { throw dictionariesError }
        return try await dictionariesHandler()
    }

    func productImageData(
        storageRecordID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        try await imageHandler(storageRecordID, lineID, productMediaID)
    }
}
