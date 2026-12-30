import Foundation
import InvoiceRequests
import Networking
import Testing
import UIKit
@testable import QianshuDMS

@Suite("InvoiceRequestListModel")
@MainActor
struct InvoiceRequestListModelTests {
    @Test
    func initialLoadUsesAllTabAndLoadsCounts() async {
        let service = FakeInvoiceRequestsServing()
        let record = invoiceTestRecord(id: "ir-1")
        service.listHandler = { _ in
            InvoiceRequestPage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        service.statusCountsHandler = { _ in
            InvoiceRequestStatusCounts(counts: [.all: 10, .pendingReview: 2, .returned: 1])
        }
        let model = InvoiceRequestListModel(service: service, permissions: ["invoice-requests:read"], onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(service.listQueries.count == 1)
        #expect(service.listQueries[0] == InvoiceRequestQuery(page: 1, pageSize: 20, keyword: nil, status: nil))
        #expect(service.statusCountsQueries == [InvoiceRequestStatusQuery(keyword: nil)])
        #expect(model.items.map(\.id) == ["ir-1"])
        #expect(model.total == 1)
        #expect(!model.hasMore)
        #expect(model.tabTitle(for: .all) == "全部 10")
        #expect(model.tabTitle(for: .pendingReview) == "开票审核中 2")
        #expect(model.tabTitle(for: .cancelled) == "已取消 0")
        #expect(!model.canCreate)
        #expect(model.errorMessage == nil)
        #expect(model.countsErrorMessage == nil)
    }

    @Test
    func statusSelectionSearchDebounceClearAndRefresh() async {
        let service = FakeInvoiceRequestsServing()
        let record = invoiceTestRecord(id: "ir-1")
        service.listHandler = { _ in
            InvoiceRequestPage(items: [record], page: 1, pageSize: 20, total: 1)
        }
        service.statusCountsHandler = { _ in InvoiceRequestStatusCounts(counts: [.all: 1]) }
        let model = InvoiceRequestListModel(service: service, permissions: ["invoice-requests:create"], onUnauthorized: {})
        #expect(model.canCreate)
        await model.loadInitialIfNeeded()
        await model.selectTab(.returned)
        #expect(service.listQueries.last?.status == .returned)
        #expect(service.listQueries.last?.page == 1)
        #expect(model.selectedTab == .returned)
        let countsAfterTab = service.statusCountsQueries.count
        #expect(countsAfterTab == 2)
        await model.selectTab(.returned)
        #expect(service.listQueries.count == 2)

        model.updateKeyword("   ")
        model.updateKeyword(" INV ")
        try? await Task.sleep(for: .milliseconds(360))
        #expect(model.keyword == "INV")
        #expect(service.listQueries.last?.keyword == "INV")
        #expect(service.listQueries.last?.status == .returned)
        #expect(service.statusCountsQueries.last?.keyword == "INV")

        model.updateKeyword("")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.listQueries.last?.keyword == nil)

        model.updateKeyword("INV/1")
        await model.submitKeyword()
        let countBeforeRefresh = service.listQueries.count
        await model.refresh()
        #expect(service.listQueries.count == countBeforeRefresh + 1)
        #expect(service.listQueries.last?.keyword == "INV/1")
        #expect(service.listQueries.last?.page == 1)
    }

    @Test
    func paginationAppendsAndKeepsExistingItemsOnLoadMoreFailure() async {
        let service = FakeInvoiceRequestsServing()
        let first = invoiceTestRecord(id: "ir-1")
        let second = invoiceTestRecord(id: "ir-2")
        let third = invoiceTestRecord(id: "ir-3")
        var page2Calls = 0
        service.listHandler = { query in
            if query.page == 1 {
                return InvoiceRequestPage(items: [first, second], page: 1, pageSize: 20, total: 25)
            }
            page2Calls += 1
            if page2Calls == 1 {
                throw InvoiceRequestError.network(.api(APIErrorResponse(
                    statusCode: 500,
                    code: "INTERNAL_ERROR",
                    message: "服务暂时不可用",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return InvoiceRequestPage(items: [third], page: 2, pageSize: 20, total: 25)
        }
        service.statusCountsHandler = { _ in InvoiceRequestStatusCounts(counts: [.all: 25]) }
        let model = InvoiceRequestListModel(service: service, permissions: [], onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: first)
        #expect(service.listQueries.count == 1)
        await model.loadMoreIfNeeded(currentItem: second)
        #expect(service.listQueries.last?.page == 2)
        #expect(model.items.map(\.id) == ["ir-1", "ir-2"])
        #expect(model.loadMoreErrorMessage == "服务暂时不可用")
        #expect(model.isLoadingMore == false)
        await model.loadMoreIfNeeded(currentItem: second)
        #expect(page2Calls == 1)
        await model.retryLoadMore()
        #expect(page2Calls == 2)
        #expect(model.items.map(\.id) == ["ir-1", "ir-2", "ir-3"])
        #expect(model.loadMoreErrorMessage == nil)
        #expect(!model.hasMore)
    }

    @Test
    func listAndCountsFailuresAreIndependentAndUnauthorizedNotifies() async {
        let service = FakeInvoiceRequestsServing()
        service.listHandler = { _ in
            InvoiceRequestPage(items: [invoiceTestRecord(id: "ir-1")], page: 1, pageSize: 20, total: 1)
        }
        service.statusCountsHandler = { _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 403,
                code: "FORBIDDEN",
                message: "没有权限",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = InvoiceRequestListModel(service: service, permissions: [], onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.items.count == 1)
        #expect(model.countsErrorMessage == "没有权限")
        #expect(model.errorMessage == nil)
        service.listHandler = { _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var unauthorizedCount = 0
        let unauthorizedModel = InvoiceRequestListModel(
            service: service,
            permissions: [],
            onUnauthorized: { unauthorizedCount += 1 }
        )
        await unauthorizedModel.loadInitialIfNeeded()
        #expect(unauthorizedCount >= 1)
        #expect(unauthorizedModel.items.isEmpty)

        let failingList = FakeInvoiceRequestsServing()
        failingList.listHandler = { _ in
            throw InvoiceRequestError.network(.transport)
        }
        failingList.statusCountsHandler = { _ in InvoiceRequestStatusCounts(counts: [.all: 3]) }
        let failedModel = InvoiceRequestListModel(service: failingList, permissions: [], onUnauthorized: {})
        await failedModel.loadInitialIfNeeded()
        #expect(failedModel.items.isEmpty)
        #expect(failedModel.errorMessage == "网络异常，请检查后重试")
        #expect(failedModel.statusCounts?.count(for: .all) == 3)
    }

    @Test
    func noticeAutoDismisses() async {
        let model = InvoiceRequestListModel(service: FakeInvoiceRequestsServing(), permissions: [], onUnauthorized: {})
        model.showNotice("开票申请已提交")
        #expect(model.noticeMessage == "开票申请已提交")
    }
}

@Suite("InvoiceRequestDetailModel")
@MainActor
struct InvoiceRequestDetailModelTests {
    @Test
    func loadMapsDetailAndHandlesErrorsAndUnauthorized() async {
        let service = FakeInvoiceRequestsServing()
        let detail = invoiceTestDetail(
            record: invoiceTestRecord(id: "ir-1", version: 2, salesOrderID: nil),
            duplicateSuspected: true
        )
        service.detailHandler = { _ in detail }
        let model = InvoiceRequestDetailModel(
            record: invoiceTestRecord(id: "ir-1", version: 1, salesOrderID: nil),
            service: service,
            permissions: ["invoice-requests:create", "sales-orders:read"],
            onUnauthorized: {},
            onUpdated: {}
        )
        await model.load()
        #expect(service.detailIDs == ["ir-1"])
        #expect(model.detail?.record.version == 2)
        #expect(model.currentVersion == 2)
        #expect(model.errorMessage == nil)
        #expect(model.canLinkSalesOrder)
        #expect(!model.canClearSalesOrder)

        let cancelled = InvoiceRequestDetailModel(
            record: invoiceTestRecord(id: "ir-2", status: .cancelled, salesOrderID: "so-1"),
            service: service,
            permissions: ["invoice-requests:create", "sales-orders:read"],
            onUnauthorized: {},
            onUpdated: {}
        )
        #expect(!cancelled.canLinkSalesOrder)
        #expect(!cancelled.canClearSalesOrder)

        let noPermission = InvoiceRequestDetailModel(
            record: invoiceTestRecord(),
            service: service,
            permissions: ["invoice-requests:read"],
            onUnauthorized: {},
            onUpdated: {}
        )
        #expect(!noPermission.canLinkSalesOrder)

        service.detailHandler = { _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 404,
                code: "INVOICE_REQUEST_NOT_FOUND",
                message: "开票申请不存在",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let failed = InvoiceRequestDetailModel(
            record: invoiceTestRecord(),
            service: service,
            permissions: [],
            onUnauthorized: {},
            onUpdated: {}
        )
        await failed.load()
        #expect(failed.detail == nil)
        #expect(failed.errorMessage == "开票申请不存在")

        service.detailHandler = { _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var unauthorized = 0
        let expired = InvoiceRequestDetailModel(
            record: invoiceTestRecord(),
            service: service,
            permissions: [],
            onUnauthorized: { unauthorized += 1 },
            onUpdated: {}
        )
        await expired.load()
        #expect(unauthorized == 1)
    }

    @Test
    func linkAndClearSalesOrderUpdateDetailAndRefreshList() async {
        let service = FakeInvoiceRequestsServing()
        let initial = invoiceTestDetail(record: invoiceTestRecord(id: "ir-1", version: 2, salesOrderID: nil, salesOrderNo: nil))
        let linked = invoiceTestDetail(record: invoiceTestRecord(id: "ir-1", version: 3, salesOrderID: "so-9", salesOrderNo: "SO/9"))
        let cleared = invoiceTestDetail(record: invoiceTestRecord(id: "ir-1", version: 4, salesOrderID: nil, salesOrderNo: nil))
        var detailCalls = 0
        service.detailHandler = { _ in
            detailCalls += 1
            switch detailCalls {
            case 1: return initial
            case 2: return linked
            default: return cleared
            }
        }
        var updatedCount = 0
        let model = InvoiceRequestDetailModel(
            record: invoiceTestRecord(id: "ir-1", version: 1, salesOrderID: nil, salesOrderNo: nil),
            service: service,
            permissions: ["invoice-requests:create", "sales-orders:read"],
            onUnauthorized: {},
            onUpdated: { updatedCount += 1 }
        )
        await model.load()
        #expect(model.currentVersion == 2)
        #expect(model.canLinkSalesOrder)
        #expect(!model.canClearSalesOrder)

        let linkedSuccess = await model.updateSalesOrder("so-9")
        #expect(linkedSuccess)
        #expect(service.linkCalls.count == 1)
        #expect(service.linkCalls[0].id == "ir-1")
        #expect(service.linkCalls[0].salesOrderID == "so-9")
        #expect(service.linkCalls[0].expectedVersion == 2)
        #expect(updatedCount == 1)
        #expect(model.detail?.record.salesOrderID == "so-9")
        #expect(model.currentVersion == 3)
        #expect(model.actionNotice == "关联销售单已更新")
        #expect(model.canClearSalesOrder)

        let clearedSuccess = await model.updateSalesOrder(nil)
        #expect(clearedSuccess)
        #expect(service.linkCalls[1].salesOrderID == nil)
        #expect(service.linkCalls[1].expectedVersion == 3)
        #expect(model.detail?.record.salesOrderID == nil)
        #expect(model.actionNotice == "已清空关联销售单")
        #expect(updatedCount == 2)
    }

    @Test
    func linkFailureShowsServerMessageAndKeepsDetail() async {
        let service = FakeInvoiceRequestsServing()
        service.detailHandler = { _ in
            invoiceTestDetail(record: invoiceTestRecord(id: "ir-1", version: 2, salesOrderID: nil, salesOrderNo: nil))
        }
        service.linkHandler = { _, _, _ in
            throw InvoiceRequestError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "INVOICE_REQUEST_STATE_CHANGED",
                message: "申请单已被其他人处理，请刷新后重试",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var updatedCount = 0
        let model = InvoiceRequestDetailModel(
            record: invoiceTestRecord(id: "ir-1", salesOrderID: nil, salesOrderNo: nil),
            service: service,
            permissions: ["invoice-requests:create", "sales-orders:read"],
            onUnauthorized: {},
            onUpdated: { updatedCount += 1 }
        )
        await model.load()
        let success = await model.updateSalesOrder("so-9")
        #expect(!success)
        #expect(model.linkErrorMessage == "申请单已被其他人处理，请刷新后重试")
        #expect(model.isLinking == false)
        #expect(updatedCount == 0)
        #expect(model.detail?.record.salesOrderID == nil)
    }
}

@Suite("InvoiceDocumentImageStore")
@MainActor
struct InvoiceDocumentImageStoreTests {
    private func pngData() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        return renderer.pngData { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }

    @Test
    func cachesImagesKeepsFailuresUntilRetryAndClears() async {
        let store = InvoiceDocumentImageStore()
        let data = pngData()
        let recorder = InvoiceImageLoaderRecorder()
        store.configure { requestID, variant in
            if recorder.record(requestID: requestID, variant: variant) {
                throw InvoiceRequestError.network(.transport)
            }
            return data
        }
        let thumb = await store.loadImage(requestID: "ir-1", variant: .thumb)
        #expect(thumb != nil)
        #expect(store.image(requestID: "ir-1", variant: .thumb) != nil)
        #expect(recorder.calls.count == 1)
        #expect(recorder.calls[0].0 == "ir-1")
        #expect(recorder.calls[0].1 == .thumb)
        _ = await store.loadImage(requestID: "ir-1", variant: .thumb)
        #expect(recorder.calls.count == 1)

        recorder.setShouldFail(true)
        let failed = await store.loadImage(requestID: "ir-2", variant: .original)
        #expect(failed == nil)
        #expect(store.didFail(requestID: "ir-2", variant: .original))
        _ = await store.loadImage(requestID: "ir-2", variant: .original)
        #expect(recorder.calls.count == 2)

        recorder.setShouldFail(false)
        let retried = await store.retryLoadImage(requestID: "ir-2", variant: .original)
        #expect(retried != nil)
        #expect(!store.didFail(requestID: "ir-2", variant: .original))
        #expect(recorder.calls.count == 3)

        store.clear()
        #expect(store.image(requestID: "ir-1", variant: .thumb) == nil)
        #expect(store.image(requestID: "ir-2", variant: .original) == nil)
    }
}

private final class InvoiceImageLoaderRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedCalls: [(String, InvoiceRequestDocumentVariant)] = []
    private var shouldFail = false

    var calls: [(String, InvoiceRequestDocumentVariant)] {
        lock.lock()
        defer { lock.unlock() }
        return recordedCalls
    }

    func setShouldFail(_ value: Bool) {
        lock.lock()
        shouldFail = value
        lock.unlock()
    }

    func record(requestID: String, variant: InvoiceRequestDocumentVariant) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        recordedCalls.append((requestID, variant))
        return shouldFail
    }
}
