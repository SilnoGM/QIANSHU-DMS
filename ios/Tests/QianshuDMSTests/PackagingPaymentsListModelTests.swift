import Foundation
import Networking
import PurchaseShipments
import Testing
import UIKit
@testable import QianshuDMS

@Suite("PackagingPaymentsListModel")
@MainActor
struct PackagingPaymentsListModelTests {
    @Test
    func initialLoadDefaultsRefreshAndStatusSearchResetPage() async {
        let service = FakePackagingPaymentsServing()
        let pending = makePackagingPaymentRecord(id: "req-1")
        let paid = makePackagingPaymentRecord(id: "req-2", status: .paid)
        service.listHandler = { query in
            PackagingPaymentPage(
                items: query.status == .pendingPayment ? [pending] : [pending, paid],
                page: query.page,
                pageSize: query.pageSize,
                total: query.status == .pendingPayment ? 1 : 2,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 1, cancelled: 0)
            )
        }
        let model = makeModel(service: service, permissions: ["packaging-costs:read", "packaging-costs:create"])
        await model.loadInitialIfNeeded()
        #expect(service.listQueries.count == 1)
        let firstQuery = service.listQueries[0]
        #expect(firstQuery.page == 1)
        #expect(firstQuery.pageSize == 20)
        #expect(firstQuery.status == .all)
        #expect(firstQuery.keyword == nil)
        #expect(model.items.count == 2)
        #expect(model.total == 2)
        #expect(model.hasLoaded)
        #expect(model.errorMessage == nil)
        #expect(model.tabTitle(for: .all) == "全部 2")
        #expect(model.tabTitle(for: .pendingPayment) == "待付款 1")
        #expect(model.tabTitle(for: .paid) == "已付款 1")
        #expect(model.tabTitle(for: .cancelled) == "已取消 0")
        #expect(!model.hasAnyFilter)

        await model.refresh()
        #expect(service.listQueries.last?.page == 1)
        #expect(service.listQueries.last?.status == .all)

        model.updateKeyword("  SH/1  ")
        await model.submitKeyword()
        #expect(model.keyword == "SH/1")
        #expect(service.listQueries.last?.keyword == "SH/1")
        #expect(service.listQueries.last?.page == 1)
        #expect(model.hasAnyFilter)

        await model.selectStatus(.pendingPayment)
        #expect(model.selectedStatus == .pendingPayment)
        #expect(model.items.count == 1)
        #expect(service.listQueries.last?.status == .pendingPayment)
        #expect(service.listQueries.last?.page == 1)
        #expect(service.listQueries.last?.keyword == "SH/1")

        model.updateKeyword("")
        await model.submitKeyword()
        #expect(model.keyword == "")
        #expect(service.listQueries.last?.keyword == nil)
        #expect(service.listQueries.last?.status == .pendingPayment)
    }

    @Test
    func searchDebounceAndClear() async {
        let service = FakePackagingPaymentsServing()
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [],
                page: query.page,
                pageSize: query.pageSize,
                total: 0,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 0, paid: 0, cancelled: 0)
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(service.listQueries.count == 1)

        model.updateKeyword("  MK  ")
        model.updateKeyword(" MK-1 ")
        try? await Task.sleep(for: .milliseconds(380))
        #expect(model.keyword == "MK-1")
        #expect(service.listQueries.count == 2)
        #expect(service.listQueries.last?.keyword == "MK-1")

        model.updateKeyword("   ")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.listQueries.last?.keyword == nil)
    }

    @Test
    func loadMoreAppendsAndClampsInvalidLastPage() async {
        let service = FakePackagingPaymentsServing()
        let items = (1...20).map { makePackagingPaymentRecord(id: "req-\($0)") }
        service.listHandler = { query in
            PackagingPaymentPage(
                items: query.page == 1 ? items : [makePackagingPaymentRecord(id: "req-21")],
                page: query.page,
                pageSize: query.pageSize,
                total: 45,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 45, paid: 0, cancelled: 0)
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: items[0])
        #expect(service.listQueries.count == 1)
        await model.loadMoreIfNeeded(currentItem: items[19])
        #expect(service.listQueries.count == 2)
        #expect(service.listQueries.last?.page == 2)
        #expect(model.items.count == 21)
        #expect(model.page == 2)
        #expect(model.hasMore)
        #expect(model.isLoadingMore == false)

        // 末页数据被移出时回退到有效末页。
        let clampService = FakePackagingPaymentsServing()
        var pageOneCalls = 0
        let firstPageItems = (1...20).map { makePackagingPaymentRecord(id: "p-\($0)") }
        clampService.listHandler = { query in
            if query.page == 1 {
                pageOneCalls += 1
                return PackagingPaymentPage(
                    items: pageOneCalls == 1 ? firstPageItems : Array(firstPageItems.prefix(2)),
                    page: 1,
                    pageSize: query.pageSize,
                    total: pageOneCalls == 1 ? 45 : 15,
                    statusCounts: PackagingPaymentStatusCounts(pendingPayment: 15, paid: 0, cancelled: 0)
                )
            }
            return PackagingPaymentPage(
                items: [],
                page: query.page,
                pageSize: query.pageSize,
                total: 15,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 15, paid: 0, cancelled: 0)
            )
        }
        let clampModel = makeModel(service: clampService)
        await clampModel.loadInitialIfNeeded()
        await clampModel.loadMoreIfNeeded(currentItem: firstPageItems[19])
        #expect(clampService.listQueries.map(\.page) == [1, 2, 1])
        #expect(clampModel.page == 1)
        #expect(clampModel.items.count == 2)
        #expect(clampModel.total == 15)
        #expect(!clampModel.hasMore)
    }

    @Test
    func loadErrorsRetryAndUnauthorized() async {
        let service = FakePackagingPaymentsServing()
        service.listError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "列表失败",
            fieldErrors: [:],
            requestId: nil
        )))
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.errorMessage == "列表失败")
        #expect(model.items.isEmpty)

        service.listError = nil
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [makePackagingPaymentRecord()],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        await model.retryInitial()
        #expect(model.errorMessage == nil)
        #expect(model.items.count == 1)

        var expired = false
        let expiringService = FakePackagingPaymentsServing()
        expiringService.listError = ShipmentError.missingToken
        let expiring = PackagingPaymentsListModel(
            service: expiringService,
            costsService: nil,
            permissions: ["packaging-costs:read"],
            webBaseURL: nil,
            onUnauthorized: { expired = true }
        )
        await expiring.loadInitialIfNeeded()
        #expect(expired)

        let notConfigured = PackagingPaymentsListModel(
            service: nil,
            costsService: nil,
            permissions: [],
            webBaseURL: nil,
            onUnauthorized: {}
        )
        await notConfigured.loadInitialIfNeeded()
        #expect(notConfigured.errorMessage == "货件服务暂不可用，请稍后重试")
    }

    @Test
    func copyRequestWritesClipboardAndHandlesMissingWebBaseURL() throws {
        let service = FakePackagingPaymentsServing()
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [],
                page: query.page,
                pageSize: query.pageSize,
                total: 0,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 0, paid: 0, cancelled: 0)
            )
        }
        let record = makePackagingPaymentRecord(id: "req-copy", shippingMarkText: "MK-COPY", amount: "45")
        let base = URL(string: "https://test.example")!
        let model = makeModel(service: service, webBaseURL: base)
        #expect(model.copyRequest(record))
        let expected = """
        【打木架/木箱付款申请】
        货件唛头：MK-COPY
        包装厂商：沙井·诚信木箱
        本次申请支付 [打木架]费用：45.00 元。
        付款链接： https://test.example/#/qs-finance/realtime-payments/packaging-payments/req-copy/payment
        """
        #expect(UIPasteboard.general.string == expected)
        #expect(model.actionNotice == "已复制付款申请，可粘贴发送给财务")

        let noWeb = makeModel(service: service, webBaseURL: nil)
        #expect(!noWeb.copyRequest(record))
        #expect(noWeb.actionNotice == "当前环境未配置 Web 地址，无法复制付款申请")
    }

    @Test
    func amountEditSavesReloadsAndValidates() async {
        let service = FakePackagingPaymentsServing()
        let initial = makePackagingPaymentRecord(id: "req-1", amount: "45.00", version: 1)
        let updated = makePackagingPaymentRecord(id: "req-1", amount: "46.00", version: 2)
        var listCalls = 0
        service.listHandler = { query in
            listCalls += 1
            return PackagingPaymentPage(
                items: [listCalls == 1 ? initial : updated],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        let costs = FakePackagingCostsServing()
        costs.updateHandler = { requestID, amount, version in
            #expect(requestID == "req-1")
            #expect(amount == "46.00")
            #expect(version == 1)
            return PackagingRequestSummary(
                id: "req-1",
                version: 2,
                packagingTypeName: "打木架",
                packagingVendor: .chengxin,
                amount: "46.00",
                currencyCode: "CNY",
                status: .pendingPayment,
                submittedBy: PackagingPerson(id: "u2", name: "李四", avatarURL: ""),
                submittedAt: Date(timeIntervalSince1970: 1_800_000_000),
                paidBy: nil,
                paidAt: nil,
                remark: nil
            )
        }
        let model = makeModel(
            service: service,
            costsService: costs,
            permissions: ["packaging-costs:read", "packaging-costs:create"]
        )
        await model.loadInitialIfNeeded()
        #expect(model.canChangeAmount(initial))
        model.openAmountEdit(initial)
        #expect(model.amountEditTarget?.id == "req-1")
        #expect(model.amountInput == "45.00")
        #expect(model.canSaveAmount)

        model.updateAmountInput("0")
        await model.saveAmount()
        #expect(model.amountInputError == "请输入大于 0 且最多两位小数的金额")
        #expect(costs.updateCalls.isEmpty)

        model.updateAmountInput("46")
        #expect(model.amountInputError == nil)
        await model.saveAmount()
        #expect(costs.updateCalls.count == 1)
        #expect(costs.updateCalls.first?.requestID == "req-1")
        #expect(costs.updateCalls.first?.amount == "46.00")
        #expect(costs.updateCalls.first?.expectedVersion == 1)
        #expect(model.amountEditTarget == nil)
        #expect(model.actionNotice == "金额已更新")
        #expect(listCalls == 2)
        #expect(model.items.first?.amount == "46.00")
        #expect(model.items.first?.version == 2)
    }

    @Test
    func amountEditFailureRequiresReloadAndSyncsVersionOrCloses() async {
        let service = FakePackagingPaymentsServing()
        let initial = makePackagingPaymentRecord(id: "req-1", amount: "45.00", version: 1)
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [initial],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        let costs = FakePackagingCostsServing()
        costs.updateHandler = { _, _, _ in
            throw ShipmentError.network(.api(APIErrorResponse(
                statusCode: 409,
                code: "PACKAGING_COST_STATE_CHANGED",
                message: "提报已付款，请刷新",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let model = makeModel(
            service: service,
            costsService: costs,
            permissions: ["packaging-costs:read", "packaging-costs:create"]
        )
        await model.loadInitialIfNeeded()
        model.openAmountEdit(initial)
        model.updateAmountInput("46")
        await model.saveAmount()
        #expect(model.amountEditTarget?.id == "req-1")
        #expect(model.amountSaveError == "提报已付款，请刷新")
        #expect(model.amountNeedsReload)
        #expect(!model.canSaveAmount)
        model.updateAmountInput("47")
        #expect(model.amountInput == "46")

        let refreshed = makePackagingPaymentRecord(id: "req-1", amount: "48.00", version: 2)
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [refreshed],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        await model.reloadAfterAmountFailure()
        #expect(model.amountEditTarget?.version == 2)
        #expect(model.amountInput == "48.00")
        #expect(!model.amountNeedsReload)
        #expect(model.amountSaveError == nil)
        #expect(model.canSaveAmount)

        // 重载后记录已付款则关闭弹窗。
        model.updateAmountInput("49")
        await model.saveAmount()
        #expect(model.amountNeedsReload)
        let paid = makePackagingPaymentRecord(id: "req-1", amount: "49.00", status: .paid, version: 3)
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [paid],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 0, paid: 1, cancelled: 0)
            )
        }
        await model.reloadAfterAmountFailure()
        #expect(model.amountEditTarget == nil)
        #expect(model.amountNeedsReload == false)
        #expect(model.amountInput == "")
    }

    @Test
    func amountEditReloadFailureKeepsTargetAndReportsError() async {
        let service = FakePackagingPaymentsServing()
        let initial = makePackagingPaymentRecord(id: "req-1", version: 1)
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [initial],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        let costs = FakePackagingCostsServing()
        costs.updateHandler = { _, _, _ in throw ShipmentError.network(.transport) }
        let model = makeModel(
            service: service,
            costsService: costs,
            permissions: ["packaging-costs:read", "packaging-costs:create"]
        )
        await model.loadInitialIfNeeded()
        model.openAmountEdit(initial)
        await model.saveAmount()
        #expect(model.amountNeedsReload)
        service.listError = ShipmentError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "重载失败",
            fieldErrors: [:],
            requestId: nil
        )))
        await model.reloadAfterAmountFailure()
        #expect(model.amountEditTarget?.id == "req-1")
        #expect(model.amountNeedsReload)
        #expect(model.amountReloadErrorMessage == "重载失败")
    }

    @Test
    func changeAmountHiddenWithoutCreatePermission() async {
        let service = FakePackagingPaymentsServing()
        let record = makePackagingPaymentRecord(id: "req-1")
        service.listHandler = { query in
            PackagingPaymentPage(
                items: [record],
                page: query.page,
                pageSize: query.pageSize,
                total: 1,
                statusCounts: PackagingPaymentStatusCounts(pendingPayment: 1, paid: 0, cancelled: 0)
            )
        }
        let model = makeModel(service: service, permissions: ["packaging-costs:read"])
        await model.loadInitialIfNeeded()
        #expect(!model.canChangeAmount(record))
        model.openAmountEdit(record)
        #expect(model.amountEditTarget == nil)
        #expect(model.proofKinds(for: record) == [.packaging, .quotation])
        let paid = makePackagingPaymentRecord(
            id: "req-2",
            status: .paid,
            paymentReceipt: PackagingPaymentReceipt(
                voucher: PackagingProofImage(mediaAssetID: "v", mimeType: "image/png", originalFilename: "v.png"),
                remark: nil
            )
        )
        #expect(model.proofKinds(for: paid) == [.packaging, .quotation, .payment])
    }

    private func makeModel(
        service: FakePackagingPaymentsServing,
        costsService: FakePackagingCostsServing = FakePackagingCostsServing(),
        permissions: [String] = ["packaging-costs:read"],
        webBaseURL: URL? = nil
    ) -> PackagingPaymentsListModel {
        PackagingPaymentsListModel(
            service: service,
            costsService: costsService,
            permissions: permissions,
            webBaseURL: webBaseURL,
            onUnauthorized: {}
        )
    }
}

private final class FakePackagingPaymentsServing: PackagingPaymentsServing, @unchecked Sendable {
    var listHandler: (PackagingPaymentQuery) async throws -> PackagingPaymentPage = { _ in
        fatalError("listHandler not configured")
    }
    var imageHandler: (String, PackagingProofKind) async throws -> Data = { _, _ in Data() }
    var listError: Error?
    private(set) var listQueries: [PackagingPaymentQuery] = []
    private(set) var imageCalls: [(String, PackagingProofKind)] = []

    func list(query: PackagingPaymentQuery) async throws -> PackagingPaymentPage {
        listQueries.append(query)
        if let listError { throw listError }
        return try await listHandler(query)
    }

    func requestImageData(requestID: String, kind: PackagingProofKind) async throws -> Data {
        imageCalls.append((requestID, kind))
        return try await imageHandler(requestID, kind)
    }
}

private final class FakePackagingCostsServing: PackagingCostsServing, @unchecked Sendable {
    var updateHandler: (String, String, Int) async throws -> PackagingRequestSummary = { _, _, _ in
        fatalError("updateHandler not configured")
    }
    private(set) var updateCalls: [(requestID: String, amount: String, expectedVersion: Int)] = []

    func shipmentContext(shipmentID: String) async throws -> PackagingCostShipmentContext {
        fatalError("unused")
    }

    func packagingTypeOptions() async throws -> [PackagingTypeOption] {
        fatalError("unused")
    }

    func vendorProfile() async throws -> PackagingPaymentProfile {
        fatalError("unused")
    }

    func uploadPackagingImage(data: Data, fileName: String, mimeType: String) async throws -> PackagingUploadedImage {
        fatalError("unused")
    }

    func uploadRecipientImage(data: Data, fileName: String, mimeType: String) async throws -> PackagingUploadedImage {
        fatalError("unused")
    }

    func createRequest(idempotencyKey: String, submission: PackagingCostSubmission) async throws -> PackagingCreatedRequest {
        fatalError("unused")
    }

    func updateAmount(requestID: String, amount: String, expectedVersion: Int) async throws -> PackagingRequestSummary {
        updateCalls.append((requestID, amount, expectedVersion))
        return try await updateHandler(requestID, amount, expectedVersion)
    }

    func recipientImageData(mediaAssetID: String) async throws -> Data {
        fatalError("unused")
    }
}
