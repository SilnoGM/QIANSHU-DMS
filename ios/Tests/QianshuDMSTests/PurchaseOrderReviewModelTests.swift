import Foundation
import Networking
import Testing
import UIKit
@testable import PurchaseOrders
@testable import QianshuDMS

@Suite("采购审核列表与审核流程模型")
@MainActor
struct PurchaseOrderReviewModelTests {
    // MARK: - 审核工作台列表模型

    @Test
    func listModelLoadsTabsCountsSearchAndSwitchesView() async {
        let service = FakePurchaseOrdersReviewServing()
        service.listHandler = { query in
            PurchaseOrderPage(
                items: [reviewTestDetailItem(id: "po-1", orderNo: "PO/1", orderStatus: .pendingReview)],
                page: query.page,
                pageSize: query.pageSize,
                total: 1
            )
        }
        service.countsHandler = { keyword in
            PurchaseOrderReviewCounts(counts: [
                .pendingReview: 2,
                .approved: 5,
                .rejected: 1,
                .cancelled: 3,
            ])
        }
        let model = PurchaseOrderReviewListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(model.selectedView == .pendingReview)
        #expect(model.items.count == 1)
        #expect(service.reviewListQueries.first?.view == .pendingReview)
        #expect(service.reviewListQueries.first?.keyword == nil)
        #expect(service.reviewListQueries.first?.page == 1)
        #expect(model.tabTitle(for: .pendingReview) == "待审核 2")
        #expect(model.tabTitle(for: .approved) == "已通过 5")

        await model.selectView(.approved)
        #expect(model.selectedView == .approved)
        #expect(service.reviewListQueries.last?.view == .approved)
        #expect(service.reviewListQueries.last?.page == 1)
        // 页签切换不需要重新拉取计数。
        #expect(service.reviewCountsKeywords.count == 1)

        model.updateKeyword("  PO/2026  ")
        await model.submitKeyword()
        #expect(service.reviewListQueries.last?.keyword == "PO/2026")
        #expect(service.reviewCountsKeywords.last == "PO/2026")
        #expect(model.hasKeyword)

        await model.clearKeyword()
        #expect(model.draftKeyword == "")
        #expect(!model.hasKeyword)
        #expect(service.reviewListQueries.last?.keyword == nil)

        await model.refresh()
        #expect(model.total == 1)
        #expect(service.reviewCountsKeywords.count == 4)
    }

    @Test
    func listModelHandlesPaginationAndUnauthorized() async {
        let service = FakePurchaseOrdersReviewServing()
        service.listHandler = { query in
            if query.page == 1 {
                return PurchaseOrderPage(
                    items: [
                        reviewTestDetailItem(id: "po-1", orderNo: "PO/1", orderStatus: .pendingReview),
                        reviewTestDetailItem(id: "po-2", orderNo: "PO/2", orderStatus: .pendingReview),
                    ],
                    page: 1,
                    pageSize: 20,
                    total: 3
                )
            }
            return PurchaseOrderPage(
                items: [reviewTestDetailItem(id: "po-3", orderNo: "PO/3", orderStatus: .pendingReview)],
                page: 2,
                pageSize: 20,
                total: 3
            )
        }
        service.countsHandler = { _ in PurchaseOrderReviewCounts() }
        let model = PurchaseOrderReviewListModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: try! #require(model.items.first))
        #expect(service.reviewListQueries.count == 1)
        await model.loadMoreIfNeeded(currentItem: try! #require(model.items.last))
        #expect(service.reviewListQueries.count == 2)
        #expect(model.items.map(\.id) == ["po-1", "po-2", "po-3"])
        #expect(!model.hasMore)

        service.listError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        var expired = false
        let expiringModel = PurchaseOrderReviewListModel(
            service: service,
            onUnauthorized: { expired = true }
        )
        await expiringModel.retryInitial()
        #expect(expired)
    }

    // MARK: - 审核流程模型

    @Test
    func reviewModelRestoresCurrentDraftAndApproves() async {
        let service = FakePurchaseOrdersReviewServing()
        let pending = reviewTestDetail(id: "po-1", status: .pendingReview, version: 4)
        service.detailHandler = { _ in pending }
        service.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        service.imageDraftHandler = { _ in
            reviewTestDraft(id: "draft-1", orderID: "po-1", version: 4, isCurrent: true)
        }
        service.imageDraftDataHandler = { _, _ in reviewTestPNGData() }
        service.reviewHandler = { _, _, _, _ in
            reviewTestDetail(id: "po-1", status: .confirmed, version: 5)
        }
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.detail?.version == 4)
        #expect(model.reviewContext?.available == true)
        #expect(model.imageDraft?.id == "draft-1")
        #expect(model.previewImage != nil)
        #expect(model.isImageDraftUsable)
        #expect(model.canGenerateImage)
        #expect(model.canApprove)
        #expect(model.canReject)
        #expect(model.terminalNotice == nil)
        #expect(service.imageDraftContentCalls.first?.draftID == "draft-1")

        await model.approve(reason: "  核对无误  ")
        let call = try! #require(service.reviewCalls.first)
        #expect(call.orderID == "po-1")
        #expect(call.expectedVersion == 4)
        #expect(call.imageDraftID == "draft-1")
        #expect(call.reason == "核对无误")
        #expect(model.completionMessage == "采购单审核通过")
        #expect(model.detail?.orderStatus == .confirmed)
        #expect(model.terminalNotice?.contains("已审核通过") == true)
        #expect(!model.canApprove)
        #expect(!model.canReject)
    }

    @Test
    func reviewModelGeneratesImageAndRegeneratesWithUpdatedVersion() async {
        let service = FakePurchaseOrdersReviewServing()
        let version4 = reviewTestDetail(id: "po-1", status: .pendingReview, version: 4)
        let version5 = reviewTestDetail(id: "po-1", status: .pendingReview, version: 5)
        service.detailHandler = { _ in version4 }
        service.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        service.imageDraftHandler = { _ in nil }
        service.imageDraftDataHandler = { _, _ in reviewTestPNGData() }
        service.prepareHandler = { _, expectedVersion in
            #expect(expectedVersion == 4)
            return version5
        }
        service.generateHandler = { _, expectedVersion, regenerate in
            #expect(expectedVersion == 5)
            return reviewTestDraft(
                id: regenerate ? "draft-2" : "draft-1",
                orderID: "po-1",
                version: 5,
                isCurrent: true
            )
        }
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.imageDraft == nil)
        #expect(model.previewImage == nil)
        #expect(!model.canApprove)
        #expect(model.canGenerateImage)

        await model.generateImage()
        #expect(service.prepareCalls.first?.expectedVersion == 4)
        #expect(service.generateCalls.first?.expectedVersion == 5)
        #expect(service.generateCalls.first?.regenerate == false)
        #expect(model.detail?.version == 5)
        #expect(model.imageDraft?.id == "draft-1")
        #expect(model.previewImage != nil)
        #expect(model.canApprove)

        service.prepareHandler = { _, expectedVersion in
            #expect(expectedVersion == 5)
            return version5
        }
        await model.generateImage()
        #expect(service.generateCalls.last?.regenerate == true)
        #expect(service.generateCalls.last?.expectedVersion == 5)
        #expect(model.imageDraft?.id == "draft-2")
        #expect(model.previewImage != nil)
    }

    @Test
    func reviewModelReloadsAndShowsErrorWhenImageGenerationFails() async {
        let service = FakePurchaseOrdersReviewServing()
        service.detailHandler = { _ in reviewTestDetail(id: "po-1", status: .pendingReview, version: 4) }
        service.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        service.imageDraftHandler = { _ in nil }
        service.prepareHandler = { _, _ in reviewTestDetail(id: "po-1", status: .pendingReview, version: 5) }
        service.generateError = PurchaseOrderError.network(.transport)
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.canGenerateImage)

        await model.generateImage()
        #expect(service.prepareCalls.count == 1)
        #expect(service.generateCalls.count == 1)
        #expect(model.imageDraft == nil)
        #expect(model.previewImage == nil)
        #expect(!model.canApprove)
        #expect(model.errorMessage?.contains("结果未知") == true)
        // 准备唛头已推进版本，失败后重载详情以同步最新状态。
        #expect(model.detail?.version == 4)
        #expect(service.detailCalls.count == 2)
    }

    @Test
    func reviewModelReloadsAfterConflictAndUnknownOutcomeWithoutRetrying() async {
        let service = FakePurchaseOrdersReviewServing()
        let version4 = reviewTestDetail(id: "po-1", status: .pendingReview, version: 4)
        let version5 = reviewTestDetail(id: "po-1", status: .pendingReview, version: 5)
        service.detailHandler = { _ in version4 }
        service.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        service.imageDraftHandler = { _ in
            reviewTestDraft(id: "draft-1", orderID: "po-1", version: 4, isCurrent: true)
        }
        service.imageDraftDataHandler = { _, _ in reviewTestPNGData() }
        service.reviewError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "PURCHASE_ORDER_VERSION_CONFLICT",
            message: "版本冲突",
            fieldErrors: [:],
            requestId: nil
        )))
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        service.detailHandler = { _ in version5 }
        service.imageDraftHandler = { _ in
            reviewTestDraft(id: "draft-2", orderID: "po-1", version: 5, isCurrent: true)
        }

        await model.approve(reason: "")
        #expect(service.reviewCalls.count == 1)
        #expect(model.completionMessage == nil)
        #expect(model.detail?.version == 5)
        #expect(model.imageDraft?.id == "draft-2")
        #expect(model.previewImage != nil)
        #expect(model.canApprove)
        #expect(model.errorMessage?.contains("版本已变化") == true)

        service.reviewError = PurchaseOrderError.network(.transport)
        await model.approve(reason: "")
        #expect(service.reviewCalls.count == 2)
        #expect(model.completionMessage == nil)
        #expect(model.errorMessage?.contains("结果未知") == true)
        #expect(model.detail?.version == 5)
    }

    @Test
    func reviewModelRejectValidatesAndReloadsOnFailure() async {
        let service = FakePurchaseOrdersReviewServing()
        service.detailHandler = { _ in reviewTestDetail(id: "po-1", status: .pendingReview, version: 4) }
        service.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        service.imageDraftHandler = { _ in nil }
        service.rejectHandler = { _, _, _ in
            reviewTestDetail(id: "po-1", status: .cancelled, version: 5, isRejected: true)
        }
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()

        let emptyValidation = await model.reject(reason: "   ")
        #expect(emptyValidation == .validation("请填写驳回原因"))
        #expect(service.rejectCalls.isEmpty)

        let success = await model.reject(reason: " 价格有误 ")
        #expect(success == .completed)
        let call = try! #require(service.rejectCalls.first)
        #expect(call.orderID == "po-1")
        #expect(call.expectedVersion == 4)
        #expect(call.reason == "价格有误")
        #expect(model.completionMessage == "采购单已驳回")
        #expect(model.detail?.isRejected == true)
        #expect(model.terminalNotice?.contains("已被驳回") == true)

        let failureService = FakePurchaseOrdersReviewServing()
        failureService.detailHandler = { _ in reviewTestDetail(id: "po-1", status: .pendingReview, version: 4) }
        failureService.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        failureService.imageDraftHandler = { _ in nil }
        failureService.rejectError = PurchaseOrderError.network(.transport)
        let failingModel = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: failureService,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await failingModel.loadInitialIfNeeded()
        let failed = await failingModel.reject(reason: "价格有误")
        #expect(failed == .failed)
        #expect(failingModel.completionMessage == nil)
        #expect(failingModel.errorMessage?.contains("结果未知") == true)
        #expect(failureService.detailCalls.count == 2)
    }

    @Test
    func reviewModelTerminalAndStaleDraftPreventActions() async {
        let terminalService = FakePurchaseOrdersReviewServing()
        terminalService.detailHandler = { _ in
            reviewTestDetail(id: "po-1", status: .confirmed, version: 5)
        }
        let terminalModel = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: terminalService,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await terminalModel.loadInitialIfNeeded()
        #expect(terminalModel.terminalNotice?.contains("已审核通过") == true)
        #expect(terminalService.contextCalls.isEmpty)
        #expect(terminalService.imageDraftCalls.isEmpty)
        #expect(!terminalModel.canGenerateImage)
        #expect(!terminalModel.canApprove)
        #expect(!terminalModel.canReject)

        let staleService = FakePurchaseOrdersReviewServing()
        staleService.detailHandler = { _ in reviewTestDetail(id: "po-1", status: .pendingReview, version: 4) }
        staleService.contextHandler = { _ in PurchaseOrderReviewContext(available: true, message: nil) }
        staleService.imageDraftHandler = { _ in
            reviewTestDraft(id: "draft-old", orderID: "po-1", version: 3, isCurrent: true)
        }
        let staleModel = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: staleService,
            permissions: ["purchase-orders:review"],
            onUnauthorized: {}
        )
        await staleModel.loadInitialIfNeeded()
        #expect(staleModel.detail?.version == 4)
        #expect(staleModel.imageDraft?.id == "draft-old")
        #expect(staleModel.hasStaleImageDraft)
        #expect(staleModel.previewImage == nil)
        #expect(!staleModel.canApprove)
        #expect(staleService.imageDraftContentCalls.isEmpty)
    }

    @Test
    func reviewModelHandlesUnauthorizedAndLoadFailure() async {
        let service = FakePurchaseOrdersReviewServing()
        service.detailError = PurchaseOrderError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        )))
        var expired = false
        let model = PurchaseOrderReviewModel(
            orderID: "po-1",
            service: service,
            permissions: ["purchase-orders:review"],
            onUnauthorized: { expired = true }
        )
        await model.loadInitialIfNeeded()
        #expect(expired)
        #expect(model.detail == nil)
        // 401 直接触发会话失效，不再展示详情加载错误横幅。
        #expect(model.loadErrorMessage == nil)

        service.detailError = PurchaseOrderError.notConfigured
        expired = false
        await model.refresh()
        #expect(!expired)
        #expect(model.loadErrorMessage == PurchaseOrderError.notConfigured.userMessage)
    }

    // MARK: - 夹具

    private func reviewTestPNGData() -> Data {
        Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
    }

    private func reviewTestDraft(
        id: String,
        orderID: String,
        version: Int,
        isCurrent: Bool
    ) -> PurchaseOrderImageDraft {
        PurchaseOrderImageDraft(
            id: id,
            purchaseOrderID: orderID,
            orderVersion: version,
            templateVersion: "v1",
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            generatedBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
            contentURL: "/api/purchase-orders/\(orderID)/order-image-drafts/\(id)/content",
            isCurrent: isCurrent
        )
    }
}

@Suite("采购审核批量模型")
@MainActor
struct PurchaseOrderBatchReviewModelTests {
    @Test
    func batchModelPreloadsGeneratesAndConfirmsAll() async {
        let service = FakePurchaseOrdersReviewServing()
        let marked = reviewTestDetailItem(
            id: "po-marked",
            orderNo: "PO/1",
            orderStatus: .pendingReview,
            shippingMarkText: "MK"
        )
        let unmarked = reviewTestDetailItem(
            id: "po-idle",
            orderNo: "PO/2",
            orderStatus: .pendingReview
        )
        service.imageDraftHandler = { orderID in
            guard orderID == "po-marked" else { return nil }
            return reviewTestDraftForFake(orderID: orderID, version: 4, id: "draft-marked")
        }
        service.detailHandler = { id in
            reviewTestDetail(id: id, status: .pendingReview, version: 4)
        }
        service.prepareHandler = { id, version in
            #expect(version == 4)
            return reviewTestDetail(id: id, status: .pendingReview, version: 5)
        }
        service.generateHandler = { id, version, regenerate in
            #expect(version == 5)
            #expect(!regenerate)
            return reviewTestDraftForFake(orderID: id, version: 5, id: "draft-\(id)")
        }
        service.imageDraftDataHandler = { _, _ in
            Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        }
        service.reviewHandler = { id, _, _, reason in
            #expect(reason == "批量通过")
            return reviewTestDetail(id: id, status: .confirmed, version: 6)
        }

        let model = PurchaseOrderBatchReviewModel(
            orders: [marked, unmarked],
            service: service,
            onUnauthorized: {}
        )
        await model.initializeIfNeeded()
        #expect(model.items[0].status == .ready)
        #expect(model.items[0].previewLoaded)
        #expect(model.items[1].status == .idle)
        #expect(model.summary.idle == 1)
        #expect(model.actions.primary == .generate)
        #expect(service.imageDraftCalls == ["po-marked"])

        await model.runPrimary()
        #expect(model.items.allSatisfy { $0.status == .ready && $0.previewLoaded })
        #expect(model.actions.confirmEnabled)

        model.reason = "  批量通过  "
        await model.confirmAll()
        #expect(model.items.allSatisfy { $0.status == .approved })
        #expect(service.reviewCalls.count == 2)
        #expect(service.reviewCalls.allSatisfy { $0.reason == "批量通过" })
        #expect(service.reviewCalls.first { $0.orderID == "po-marked" }?.expectedVersion == 4)
        #expect(service.reviewCalls.first { $0.orderID == "po-idle" }?.expectedVersion == 5)
        #expect(model.summary.approved == 2)
    }

    @Test
    func batchModelHandlesBlockedConflictAndStaleImage() async {
        let service = FakePurchaseOrdersReviewServing()
        let counter = ReviewTestCounter()
        let a = reviewTestDetailItem(id: "po-a", orderNo: "PO/A", orderStatus: .pendingReview)
        let b = reviewTestDetailItem(id: "po-b", orderNo: "PO/B", orderStatus: .pendingReview)
        let c = reviewTestDetailItem(id: "po-c", orderNo: "PO/C", orderStatus: .pendingReview)
        service.detailHandler = { id in
            if id == "po-a" {
                return reviewTestDetail(id: id, status: .confirmed, version: 4)
            }
            if id == "po-b" {
                counter.value += 1
                return reviewTestDetail(
                    id: id,
                    status: counter.value == 1 ? .pendingReview : .confirmed,
                    version: counter.value == 1 ? 4 : 6
                )
            }
            return reviewTestDetail(id: id, status: .pendingReview, version: 4)
        }
        service.prepareHandler = { id, _ in
            reviewTestDetail(id: id, status: .pendingReview, version: 5)
        }
        service.generateHandler = { id, version, _ in
            reviewTestDraftForFake(orderID: id, version: version, id: "draft-\(id)")
        }
        service.imageDraftDataHandler = { _, _ in
            Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        }
        service.reviewHandler = { id, _, _, _ in
            if id == "po-b" {
                throw PurchaseOrderError.network(.api(APIErrorResponse(
                    statusCode: 409,
                    code: "PURCHASE_ORDER_STATE_CHANGED",
                    message: "采购订单已变化，请刷新后重新核对",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            if id == "po-c" {
                throw PurchaseOrderError.network(.api(APIErrorResponse(
                    statusCode: 409,
                    code: "PURCHASE_ORDER_IMAGE_STALE",
                    message: "采购单图片已过期",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return reviewTestDetail(id: id, status: .confirmed, version: 6)
        }

        let model = PurchaseOrderBatchReviewModel(
            orders: [a, b, c],
            service: service,
            onUnauthorized: {}
        )
        await model.initializeIfNeeded()
        await model.runPrimary()
        #expect(model.items[0].status == .blocked)
        #expect(model.items[0].note == "采购订单已审核通过")
        #expect(model.items[1].status == .ready)
        #expect(model.items[2].status == .ready)
        #expect(model.summary.blocked == 1)

        await model.confirmAll()
        #expect(model.items[0].status == .blocked)
        #expect(model.items[1].status == .approved)
        #expect(model.items[1].note == "该订单已完成审核")
        #expect(model.items[2].status == .idle)
        #expect(model.items[2].draft == nil)
        #expect(model.items[2].previewImage == nil)
        #expect(model.items[2].error?.message == "采购订单内容已变化，请重新生成图片")
        #expect(model.items[2].error?.code == "PURCHASE_ORDER_IMAGE_STALE")
    }

    @Test
    func batchModelStopsOnAuthFailureAndBlocksNonPendingAtInit() async {
        let service = FakePurchaseOrdersReviewServing()
        let pending = reviewTestDetailItem(id: "po-1", orderNo: "PO/1", orderStatus: .pendingReview)
        let confirmed = reviewTestDetailItem(id: "po-2", orderNo: "PO/2", orderStatus: .confirmed)
        service.detailHandler = { _ in
            throw PurchaseOrderError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "登录已失效",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var unauthorizedCount = 0
        let model = PurchaseOrderBatchReviewModel(
            orders: [pending, confirmed],
            service: service,
            onUnauthorized: { unauthorizedCount += 1 }
        )
        await model.initializeIfNeeded()
        #expect(model.items[1].status == .blocked)
        #expect(model.items[1].note == "采购订单已不在待审核状态")

        await model.runPrimary()
        #expect(model.items[0].status == .generateFailed)
        #expect(model.actionErrorMessage == "登录已失效，请重新登录")
        #expect(unauthorizedCount == 1)
    }
}

private final class ReviewTestCounter: @unchecked Sendable {
    var value = 0
}

private final class FakePurchaseOrdersReviewServing: PurchaseOrdersReviewServing, @unchecked Sendable {
    var listHandler: (PurchaseOrderReviewListQuery) async throws -> PurchaseOrderPage = { query in
        PurchaseOrderPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }
    var countsHandler: (String?) async throws -> PurchaseOrderReviewCounts = { _ in
        PurchaseOrderReviewCounts()
    }
    var detailHandler: (String) async throws -> PurchaseOrderDetail = { id in
        reviewTestDetail(id: id, status: .pendingReview, version: 4)
    }
    var detailError: Error?
    var listError: Error?
    var contextHandler: (String) async throws -> PurchaseOrderReviewContext = { _ in
        PurchaseOrderReviewContext(available: true, message: nil)
    }
    var imageDraftHandler: (String) async throws -> PurchaseOrderImageDraft? = { _ in nil }
    var imageDraftDataHandler: (String, String) async throws -> Data = { _, _ in Data() }
    var prepareHandler: (String, Int) async throws -> PurchaseOrderDetail = { _, _ in
        reviewTestDetail(id: "po-1", status: .pendingReview, version: 5)
    }
    var generateHandler: (String, Int, Bool) async throws -> PurchaseOrderImageDraft = { orderID, version, regenerate in
        reviewTestDraftForFake(orderID: orderID, version: version, id: regenerate ? "draft-2" : "draft-1")
    }
    var generateError: Error?
    var reviewHandler: (String, Int, String, String?) async throws -> PurchaseOrderDetail = { _, _, _, _ in
        reviewTestDetail(id: "po-1", status: .confirmed, version: 5)
    }
    var reviewError: Error?
    var rejectHandler: (String, Int, String) async throws -> PurchaseOrderDetail = { _, _, _ in
        reviewTestDetail(id: "po-1", status: .cancelled, version: 5, isRejected: true)
    }
    var rejectError: Error?

    private(set) var reviewListQueries: [PurchaseOrderReviewListQuery] = []
    private(set) var reviewCountsKeywords: [String?] = []
    private(set) var detailCalls: [String] = []
    private(set) var contextCalls: [String] = []
    private(set) var imageDraftCalls: [String] = []
    private(set) var imageDraftContentCalls: [(orderID: String, draftID: String)] = []
    private(set) var prepareCalls: [(orderID: String, expectedVersion: Int)] = []
    private(set) var generateCalls: [(orderID: String, expectedVersion: Int, regenerate: Bool)] = []
    private(set) var reviewCalls: [(orderID: String, expectedVersion: Int, imageDraftID: String, reason: String?)] = []
    private(set) var rejectCalls: [(orderID: String, expectedVersion: Int, reason: String)] = []

    func list(query: PurchaseOrderReviewListQuery) async throws -> PurchaseOrderPage {
        reviewListQueries.append(query)
        if let listError { throw listError }
        return try await listHandler(query)
    }

    func detail(orderID: String) async throws -> PurchaseOrderDetail {
        detailCalls.append(orderID)
        if let detailError { throw detailError }
        return try await detailHandler(orderID)
    }

    func counts(keyword: String?) async throws -> PurchaseOrderReviewCounts {
        reviewCountsKeywords.append(keyword)
        return try await countsHandler(keyword)
    }

    func context(orderID: String) async throws -> PurchaseOrderReviewContext {
        contextCalls.append(orderID)
        return try await contextHandler(orderID)
    }

    func imageDraft(orderID: String) async throws -> PurchaseOrderImageDraft? {
        imageDraftCalls.append(orderID)
        return try await imageDraftHandler(orderID)
    }

    func imageDraftData(orderID: String, draftID: String) async throws -> Data {
        imageDraftContentCalls.append((orderID, draftID))
        return try await imageDraftDataHandler(orderID, draftID)
    }

    func prepareShippingMarks(orderID: String, expectedVersion: Int) async throws -> PurchaseOrderDetail {
        prepareCalls.append((orderID, expectedVersion))
        return try await prepareHandler(orderID, expectedVersion)
    }

    func generateImageDraft(
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraft {
        generateCalls.append((orderID, expectedVersion, regenerate))
        if let generateError { throw generateError }
        return try await generateHandler(orderID, expectedVersion, regenerate)
    }

    func reviewOrder(
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetail {
        reviewCalls.append((orderID, expectedVersion, imageDraftID, reason))
        if let reviewError { throw reviewError }
        return try await reviewHandler(orderID, expectedVersion, imageDraftID, reason)
    }

    func rejectOrder(
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetail {
        rejectCalls.append((orderID, expectedVersion, reason))
        if let rejectError { throw rejectError }
        return try await rejectHandler(orderID, expectedVersion, reason)
    }
}

private func reviewTestDraftForFake(
    orderID: String,
    version: Int,
    id: String
) -> PurchaseOrderImageDraft {
    PurchaseOrderImageDraft(
        id: id,
        purchaseOrderID: orderID,
        orderVersion: version,
        templateVersion: "v1",
        generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
        generatedBy: PurchaseOrderActor(id: "u1", name: "张三", avatarURL: ""),
        contentURL: "/api/content",
        isCurrent: true
    )
}

private func reviewTestDetail(
    id: String,
    status: PurchaseOrderOrderStatus,
    version: Int,
    isRejected: Bool = false
) -> PurchaseOrderDetail {
    let actor = PurchaseOrderActor(id: "u1", name: "张三", avatarURL: "")
    return PurchaseOrderDetail(
        id: id,
        orderNo: "PO/20261229-0001",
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
        createdBy: actor,
        lineSummary: PurchaseOrderLineSummary(lineCount: 0, totalQuantity: 0, previews: []),
        orderDate: "2026-12-29",
        currencyCode: "CNY",
        orderStatus: status,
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
        version: version,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_100),
        paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
        documentSummary: PurchaseOrderDocumentSummary(count: 0),
        changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
        reviewSummary: nil,
        rejection: isRejected
            ? PurchaseOrderRejection(
                rejectedAt: Date(timeIntervalSince1970: 1_800_000_200),
                rejectedBy: actor,
                reason: "价格有误"
            )
            : nil,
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

private func reviewTestDetailItem(
    id: String,
    orderNo: String,
    orderStatus: PurchaseOrderOrderStatus,
    shippingMarkText: String? = nil
) -> PurchaseOrderListItem {
    PurchaseOrderListItem(
        id: id,
        orderNo: orderNo,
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
        orderDate: "2026-12-29",
        currencyCode: "CNY",
        purchaseTotalAmount: "100.00",
        depositDueAmount: "0.00",
        balanceDueAmount: "100.00",
        paidAmount: "0.00",
        outstandingAmount: "100.00",
        orderStatus: orderStatus,
        fulfillmentStatus: .ordered,
        paymentStatus: .unpaid,
        shippingMarkText: shippingMarkText,
        shippingMarks: shippingMarkText.map { [$0] } ?? [],
        partCount: 0,
        shippedPartCount: 0,
        pendingPartCount: 0,
        warehouseReceivedPartCount: 0,
        pendingWarehousePartCount: 0,
        remark: nil,
        version: 1,
        createdAt: Date(timeIntervalSince1970: 1_800_000_000),
        updatedAt: Date(timeIntervalSince1970: 1_800_000_100),
        paymentRecordSummary: PurchaseOrderPaymentRecordSummary(totalCount: 0, count: 0),
        documentSummary: PurchaseOrderDocumentSummary(count: 0),
        changeSummary: PurchaseOrderChangeSummary(statusCount: 0, amountCount: 0),
        reviewSummary: nil,
        rejection: nil
    )
}
