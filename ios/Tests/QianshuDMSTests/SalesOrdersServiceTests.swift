import Foundation
import Networking
import SalesOrders
import Testing
import UIKit

@testable import QianshuDMS

@Suite("销售订单服务与列表/详情模型")
@MainActor
struct SalesOrdersServiceTests {
    /// 服务层请求参数映射与核心 DTO 回映射（列表/计数/出单人/详情/收款申请/媒体）。
    @Test
    func serviceMapsRequestsAndResponses() async throws {
        let api = FakeSalesOrdersAPI()
        api.listPage = try decode(SalesOrderPageResponse.self, Self.listPageJSON)
        api.counts = try decode(SalesOrderStatusCountsResponse.self, Self.countsJSON)
        api.issuerOptions = try decode(SalesOrderIssuerOptionsResponse.self, Self.issuerOptionsJSON)
        api.detail = try decode(SalesOrderDetailResponse.self, Self.detailJSON)
        api.receiptPage = try decode(SalesReceiptRequestPageResponse.self, Self.receiptPageJSON)
        api.lineImage = Data([1, 2, 3])
        api.documentData = Data([4, 5])
        api.voucherData = Data([6])
        let service = SalesOrderService(api: api, tokenStore: SalesOrderTestTokenStore(token: "token-1"))

        let filter = SalesOrderFilter(
            viewMode: .pending,
            keyword: " SO/20261227-0001 ",
            statusSelection: .awaitingPurchaseReview,
            currency: .twd,
            issuer: SalesOrderIssuerOption(id: "u-1", displayName: "张三", isDisabled: false),
            dateFrom: "2026-12-01",
            dateTo: "2026-12-31"
        )
        let page = try await service.list(query: SalesOrderListQuery(viewMode: .pending, filter: filter, page: 2))
        #expect(api.lastList?.token == "token-1")
        #expect(api.lastList?.view == .pending)
        #expect(api.lastList?.statusSelection == .awaitingPurchaseReview)
        #expect(api.lastList?.keyword == "SO/20261227-0001")
        #expect(api.lastList?.currency == .twd)
        #expect(api.lastList?.issuerUserID == "u-1")
        #expect(api.lastList?.paymentStatus == nil)
        #expect(api.lastList?.orderDateFrom == "2026-12-01")
        #expect(api.lastList?.orderDateTo == "2026-12-31")
        #expect(api.lastList?.page == 2)
        #expect(api.lastList?.pageSize == 20)

        #expect(page.total == 1)
        #expect(page.page == 1)
        #expect(page.items.count == 1)
        let item = try #require(page.items.first)
        #expect(item.orderNo == "SO/20261227-0001")
        #expect(item.currency == .twd)
        #expect(item.orderStatus == .confirmed)
        #expect(item.fulfillmentStatus == .pending)
        #expect(item.paymentStatus == .unpaid)
        #expect(item.purchaseHold?.pendingReviewOrderCount == 2)
        #expect(item.completionHold == nil)
        #expect(item.lineSummary.lineCount == 2)
        #expect(item.lineSummary.visibleImages.count == 1)
        #expect(item.lineSummary.visibleImages.first?.mainImage?.mediaID == "media-1")
        #expect(item.remark == "尽快发货")
        #expect(item.pendingReceiptRequestCount == 2)
        #expect(item.createdAt == Date(timeIntervalSince1970: 1_798_358_400))
        let counts = try await service.statusCounts(query: SalesOrderCountsQuery(viewMode: .pending, filter: filter))
        #expect(api.lastCounts?.view == .pending)
        #expect(api.lastCounts?.keyword == "SO/20261227-0001")
        #expect(api.lastCounts?.paymentStatus == nil)
        #expect(counts.viewMode == .pending)
        #expect(counts.count(for: .all) == 5)
        #expect(counts.count(for: .awaitingPurchaseReview) == 1)
        #expect(counts.count(for: .waitingPayment) == 1)

        let issuers = try await service.issuerOptions()
        #expect(issuers.map(\.displayName) == ["张三", "李四"])
        #expect(issuers.map(\.isDisabled) == [false, true])
        #expect(issuers.last?.title == "李四（已停用）")

        let detail = try await service.detail(id: "order-1")
        #expect(api.lastDetailID == "order-1")
        #expect(detail.customer.provinceStateName == "广东省")
        #expect(detail.customer.socialNames == "FB · Chen")
        #expect(detail.amounts.agreedTotalAmount == "2000.00")
        #expect(detail.lines.count == 1)
        let line = try #require(detail.lines.first)
        #expect(line.productNo == "P-001")
        #expect(line.attributes.map(\.title).sorted() == ["数量", "颜色"])
        #expect(Set(line.attributes.map(\.value)) == Set(["2", "黑色"]))
        #expect(line.hasPriceDifference)
        #expect(detail.payments.count == 1)
        #expect(detail.payments.first?.paymentType == .deposit)
        #expect(detail.payments.first?.origin == .reviewed)
        #expect(detail.activeDocuments.count == 1)
        #expect(detail.activeDocuments.first?.documentType == .orderIssuanceVoucher)
        #expect(detail.statusHistory.first?.dimension == .fulfillment)
        #expect(detail.statusHistory.first?.changedAt == Date(timeIntervalSince1970: 1_798_362_000))

        let receiptPage = try await service.receiptRequests(orderID: "order-1", page: 1, pageSize: 20)
        #expect(api.lastReceiptRequests?.salesOrderID == "order-1")
        #expect(receiptPage.pendingAmount == "1500.00")
        let receipt = try #require(receiptPage.items.first)
        #expect(receipt.collectionNo == "SR/001")
        #expect(receipt.status == .pendingReview)
        #expect(receipt.paymentType == .deposit)
        #expect(receipt.voucher?.mimeType == "image/jpeg")
        #expect(receipt.submittedBy.name == "张三")

        let lineImage = try await service.linePreviewImageData(
            orderID: "order-1",
            lineID: "line-1",
            productMediaID: "media-1"
        )
        #expect(lineImage == Data([1, 2, 3]))
        #expect(api.lastLineImage?.productMediaID == "media-1")
        let documentData = try await service.documentData(orderID: "order-1", documentID: "doc-1")
        #expect(documentData == Data([4, 5]))
        #expect(api.lastDocumentID == "doc-1")
        let voucherData = try await service.receiptVoucherData(orderID: "order-1", requestID: "req-1")
        #expect(voucherData == Data([6]))
        #expect(api.lastVoucherRequestID == "req-1")
    }

    /// 错误归一化：缺少 token、401/403/404/409 与取消错误。
    @Test
    func serviceNormalizesErrors() async throws {
        let api = FakeSalesOrdersAPI()
        let missingTokenService = SalesOrderService(api: api, tokenStore: SalesOrderTestTokenStore(token: nil))
        await #expect(throws: SalesOrderError.missingToken) {
            _ = try await missingTokenService.detail(id: "order-1")
        }

        let service = SalesOrderService(api: api, tokenStore: SalesOrderTestTokenStore(token: "token"))

        api.error = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "order-1")
            Issue.record("应当抛出 401 错误")
        }
        catch let error as SalesOrderError {
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }

        api.error = NetworkError.api(APIErrorResponse(
            statusCode: 403,
            code: "FORBIDDEN",
            message: "无权限",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "order-1")
            Issue.record("应当抛出 403 错误")
        }
        catch let error as SalesOrderError {
            #expect(error.isForbidden)
            #expect(error.userMessage == "当前账号没有访问销售订单的权限")
        }

        api.error = NetworkError.api(APIErrorResponse(
            statusCode: 404,
            code: "SALES_ORDER_NOT_FOUND",
            message: "订单不存在",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "order-1")
            Issue.record("应当抛出 404 错误")
        }
        catch let error as SalesOrderError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "订单不存在")
        }

        api.error = NetworkError.api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_ORDER_STATE_CHANGED",
            message: "订单状态已变化",
            fieldErrors: [:],
            requestId: nil
        ))
        do {
            _ = try await service.detail(id: "order-1")
            Issue.record("应当抛出 409 错误")
        }
        catch let error as SalesOrderError {
            #expect(error.isConflict)
            #expect(error.userMessage == "订单状态已变化")
        }

        api.error = CancellationError()
        do {
            _ = try await service.detail(id: "order-1")
            Issue.record("应当抛出取消错误")
        }
        catch is CancellationError {
            // 取消错误必须原样透传，便于筛选切换时取消旧请求。
        }
    }

    /// 列表模型：首屏加载列表与计数；筛选应用/移除刷新列表与计数；搜索防抖提交；401 交给会话。
    @Test
    func listModelLoadsFiltersCountsAndPagination() async throws {
        let service = FakeSalesOrdersServing()
        let first = salesOrderTestItem(id: "order-1")
        let second = salesOrderTestItem(id: "order-2")
        service.listHandler = { query in
            SalesOrderPage(
                items: query.page == 1 ? [first] : [second],
                page: query.page,
                pageSize: query.pageSize,
                total: 2
            )
        }
        service.countsHandler = { query in
            SalesOrderStatusCounts(viewMode: query.viewMode, counts: [.all: 2, .pending: 1, .waitingPayment: 1])
        }

        var unauthorizedCount = 0
        let model = SalesOrderListModel(
            viewMode: .pending,
            service: service,
            onUnauthorized: { unauthorizedCount += 1 }
        )

        await model.loadInitialIfNeeded()
        #expect(model.hasLoaded)
        #expect(model.items.map(\.id) == ["order-1"])
        #expect(model.total == 2)
        #expect(model.hasMore)
        #expect(model.filters.statusSelection == .all)
        #expect(service.listQueries.first?.viewMode == .pending)
        #expect(service.listQueries.first?.statusSelection == .all)
        #expect(service.countsQueries.count == 1)
        #expect(service.countsQueries.first?.viewMode == .pending)

        await model.loadMoreIfNeeded(currentItem: first)
        #expect(model.items.map(\.id) == ["order-1", "order-2"])
        #expect(model.page == 2)
        #expect(!model.hasMore)
        #expect(service.listQueries.last?.page == 2)

        // 出单人选项懒加载一次后复用；强制刷新不会重复。
        await model.loadIssuerOptionsIfNeeded()
        await model.loadIssuerOptionsIfNeeded()
        #expect(service.issuerOptionsCallCount == 1)

        var next = SalesOrderFilter.defaults(for: .pending)
        next.statusSelection = .waitingPayment
        next.paymentStatus = .unpaid
        next.currency = .twd
        next.issuer = SalesOrderIssuerOption(id: "u-1", displayName: "张三", isDisabled: false)
        await model.applyFilters(next)
        #expect(model.filters.paymentStatus == nil)
        #expect(model.filters.statusSelection == .waitingPayment)
        #expect(service.listQueries.last?.page == 1)
        #expect(service.listQueries.last?.statusSelection == .waitingPayment)
        #expect(service.listQueries.last?.paymentStatus == nil)
        #expect(service.countsQueries.last?.paymentStatus == nil)
        #expect(service.countsQueries.count == 2)

        await model.removeStatusFilter()
        #expect(model.filters.statusSelection == .all)
        await model.removeCurrencyFilter()
        #expect(model.filters.currency == nil)
        await model.removeIssuerFilter()
        #expect(model.filters.issuer == nil)
        await model.resetAllFilters()
        #expect(model.filters == .defaults(for: .pending))
        #expect(model.draftKeyword.isEmpty)

        // 搜索防抖提交（回车立即提交）。
        model.updateKeyword("  SO-2  ")
        await model.submitKeyword()
        #expect(model.filters.keyword == "SO-2")
        #expect(service.listQueries.last?.keyword == "SO-2")
        #expect(unauthorizedCount == 0)
    }

    /// 列表模型：401 触发会话失效；详情模型：收款申请失败不阻塞主详情，可单独重试。
    @Test
    func modelsHandleUnauthorizedAndPartialFailure() async throws {
        let listService = FakeSalesOrdersServing()
        listService.listHandler = { _ in throw SalesOrderError.missingToken }
        var listUnauthorized = 0
        let listModel = SalesOrderListModel(
            viewMode: .all,
            service: listService,
            onUnauthorized: { listUnauthorized += 1 }
        )
        await listModel.loadInitialIfNeeded()
        #expect(listUnauthorized == 1)
        #expect(listModel.errorMessage == nil)

        let detailService = FakeSalesOrdersServing()
        detailService.detailHandler = { id in salesOrderTestDetail(id: id) }
        var failReceipts = true
        detailService.receiptRequestsHandler = { _, _, _ in
            if failReceipts {
                throw SalesOrderError.network(.api(APIErrorResponse(
                    statusCode: 403,
                    code: "FORBIDDEN",
                    message: "无权限",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return SalesReceiptRequestPage(
                items: [],
                pendingAmount: nil,
                total: 0,
                page: 1,
                pageSize: 20
            )
        }
        var detailUnauthorized = 0
        let detailModel = SalesOrderDetailModel(
            orderID: "order-1",
            service: detailService,
            onUnauthorized: { detailUnauthorized += 1 }
        )
        await detailModel.loadInitialIfNeeded()
        #expect(detailModel.detail?.id == "order-1")
        #expect(detailModel.errorMessage == nil)
        #expect(detailModel.receiptPage == nil)
        #expect(detailModel.receiptErrorMessage != nil)
        #expect(detailService.detailIDs == ["order-1"])
        #expect(detailService.receiptRequestsCalls.first?.0 == "order-1")

        failReceipts = false
        await detailModel.retryReceiptRequests()
        #expect(detailModel.receiptErrorMessage == nil)
        #expect(detailModel.receiptPage != nil)
        #expect(detailUnauthorized == 0)

        let detailNotFound = FakeSalesOrdersServing()
        detailNotFound.detailHandler = { _ in
            throw SalesOrderError.network(.api(APIErrorResponse(
                statusCode: 404,
                code: "SALES_ORDER_NOT_FOUND",
                message: "订单不存在",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let notFoundModel = SalesOrderDetailModel(
            orderID: "missing",
            service: detailNotFound,
            onUnauthorized: {}
        )
        await notFoundModel.loadInitialIfNeeded()
        #expect(notFoundModel.isNotFound)
        #expect(notFoundModel.errorMessage == "订单不存在或已不可见")
        #expect(detailNotFound.receiptRequestsCalls.isEmpty)
    }

    /// 搜索防抖取消在途请求时，即使传输层把取消包装成 transport 错误，也不应展示网络异常。
    @Test
    func cancelledSearchDoesNotShowTransportError() async throws {
        let service = FakeSalesOrdersServing()
        let item = salesOrderTestItem(id: "order-1")
        service.listHandler = { query in
            if query.keyword == "陈" {
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled {
                    throw SalesOrderError.network(.transport)
                }
            }
            return SalesOrderPage(
                items: [item],
                page: query.page,
                pageSize: query.pageSize,
                total: 1
            )
        }
        let model = SalesOrderListModel(viewMode: .pending, service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.updateKeyword("陈")
        try await Task.sleep(for: .milliseconds(380))
        model.updateKeyword("陈先生")
        try await Task.sleep(for: .milliseconds(80))
        #expect(model.errorMessage == nil)

        try await Task.sleep(for: .milliseconds(500))
        #expect(model.filters.keyword == "陈先生")
        #expect(model.errorMessage == nil)
        #expect(service.listQueries.last?.keyword == "陈先生")
    }

    /// Phase 2 服务层：字典、临时上传、签收、表外收款、取消申请、取消订单的请求映射与响应回映射。
    @Test
    func phase2WriteServiceMapsRequestsAndResponses() async throws {
        let api = FakeSalesOrdersAPI()
        api.detail = try decode(SalesOrderDetailResponse.self, Self.detailJSON)
        api.receiptPage = try decode(SalesReceiptRequestPageResponse.self, Self.receiptPageJSON)
        api.submittedDetail = api.detail
        api.submittedReceipt = try #require(api.receiptPage?.items.first)
        api.temporaryDocument = try decode(
            SalesOrderTemporaryDocumentResponse.self,
            """
            {"mediaAssetId":"asset-upload","mediaType":"IMAGE","mimeType":"image/jpeg","sizeBytes":"1024","originalFilename":"upload.jpg"}
            """
        )
        api.paymentMethodCatalog = try decode(
            DictionaryCatalogResponse.self,
            """
            {"code":"payment.method","name":"收款方式","enabled":true,"items":[
              {"value":"BANK_TRANSFER","label":"银行转账","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
              {"value":"CASH","label":"现金","tone":"DEFAULT","enabled":false,"effectiveEnabled":false,"sortOrder":2}
            ]}
            """
        )
        let service = SalesOrderService(api: api, tokenStore: SalesOrderTestTokenStore(token: "token-1"))

        let methods = try await service.paymentMethodOptions()
        #expect(api.lastDictionaryCode == "payment.method")
        #expect(methods == [
            SalesOrderPaymentMethodOption(value: "BANK_TRANSFER", label: "银行转账", isEnabled: true),
            SalesOrderPaymentMethodOption(value: "CASH", label: "现金", isEnabled: false),
        ])

        let uploaded = try await service.uploadTemporaryDocument(
            purpose: .deliveryReceipt,
            data: Data([1, 2, 3]),
            fileName: "receipt.jpg",
            mimeType: "image/jpeg"
        )
        #expect(api.lastUploadCall?.token == "token-1")
        #expect(api.lastUploadCall?.count == 3)
        #expect(api.lastUploadCall?.purpose == .deliveryReceipt)
        #expect(uploaded.mediaAssetID == "asset-upload")
        #expect(uploaded.originalFilename == "upload.jpg")

        let signed = try await service.submitDeliveryReceipt(
            orderID: "order-1",
            input: SalesOrderDeliveryReceiptSubmission(mediaAssetID: "asset-upload", remark: "已签收")
        )
        #expect(api.lastDeliveryReceipt?.token == "token-1")
        #expect(api.lastDeliveryReceipt?.orderID == "order-1")
        #expect(api.lastDeliveryReceipt?.input.mediaAssetID == "asset-upload")
        #expect(api.lastDeliveryReceipt?.input.remark == "已签收")
        #expect(signed.id == "order-1")

        let receivedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let submitted = try await service.submitReceiptRequest(
            orderID: "order-1",
            idempotencyKey: "key-1",
            input: SalesOrderReceiptRequestSubmission(
                paymentType: .balance,
                amount: "1200.00",
                receivedAt: receivedAt,
                paymentMethod: "BANK_TRANSFER",
                remark: "尾款",
                voucherMediaAssetID: "asset-v"
            )
        )
        #expect(api.lastReceiptRequest?.token == "token-1")
        #expect(api.lastReceiptRequest?.orderID == "order-1")
        #expect(api.lastReceiptRequest?.idempotencyKey == "key-1")
        #expect(api.lastReceiptRequest?.input.paymentType == .balance)
        #expect(api.lastReceiptRequest?.input.amount == "1200.00")
        #expect(api.lastReceiptRequest?.input.receivedAt == receivedAt)
        #expect(api.lastReceiptRequest?.input.paymentMethod == "BANK_TRANSFER")
        #expect(api.lastReceiptRequest?.input.voucherMediaAssetID == "asset-v")
        #expect(submitted.version == 1)
        #expect(!submitted.voucherSendSkipped)

        _ = try await service.cancelReceiptRequest(
            orderID: "order-1",
            requestID: "request-1",
            expectedVersion: 2,
            reason: "重复提交"
        )
        #expect(api.lastReceiptCancel?.orderID == "order-1")
        #expect(api.lastReceiptCancel?.requestID == "request-1")
        #expect(api.lastReceiptCancel?.input.expectedVersion == 2)
        #expect(api.lastReceiptCancel?.input.reason == "重复提交")

        let cancelled = try await service.cancelOrder(orderID: "order-1", reason: "客户取消")
        #expect(api.lastOrderStatus?.token == "token-1")
        #expect(api.lastOrderStatus?.orderID == "order-1")
        #expect(api.lastOrderStatus?.toStatus == .cancelled)
        #expect(api.lastOrderStatus?.reason == "客户取消")
        #expect(cancelled.id == "order-1")
    }

    /// 表外收款表单：网络结果未知时冻结原 payload 与幂等键，显式重试复用同一键。
    @Test
    func receiptRequestFormFreezesIdempotencyKeyOnUnknownOutcome() async throws {
        let service = FakeSalesOrdersServing()
        service.paymentMethodOptionsHandler = {
            [SalesOrderPaymentMethodOption(value: "BANK_TRANSFER", label: "银行转账", isEnabled: true)]
        }
        service.uploadTemporaryDocumentHandler = { _, _, _, mimeType in
            SalesOrderTemporaryDocument(
                mediaAssetID: "asset-v",
                mimeType: mimeType,
                sizeBytes: "1024",
                originalFilename: "voucher.jpg"
            )
        }
        var attempts = 0
        var keys: [String] = []
        service.submitReceiptRequestHandler = { _, key, _ in
            attempts += 1
            keys.append(key)
            if attempts == 1 {
                throw SalesOrderError.network(.transport)
            }
            return salesOrderTestReceiptRequest(version: 1)
        }

        let detail = salesOrderTestDetail(paymentStatus: .unpaid)
        let model = SalesOrderReceiptRequestFormModel(
            detail: detail,
            availableAmount: SalesOrderActionLogic.availableReceiptAmount(
                detail: detail,
                pendingAmount: "300.00"
            ),
            service: service,
            onUnauthorized: {}
        )
        await model.loadPaymentMethodsIfNeeded()
        model.paymentType = .balance
        model.amount = "1000"
        model.receivedAt = Date().addingTimeInterval(-10)
        model.paymentMethod = "BANK_TRANSFER"

        let size = CGSize(width: 2, height: 2)
        let renderer = UIGraphicsImageRenderer(size: size)
        let imageData = try #require(renderer.image { context in
            UIColor.systemRed.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }.jpegData(compressionQuality: 0.8))
        await model.uploadVoucher(data: imageData)
        #expect(model.uploadedVoucher?.mediaAssetID == "asset-v")

        let first = await model.submit()
        #expect(first == nil)
        #expect(model.isOutcomeUnknown)
        #expect(model.isLockedForUnknownResult)
        #expect(model.submitTitle == "重试原提交")

        let second = await model.submit()
        #expect(second?.id == "request-1")
        #expect(keys.count == 2)
        #expect(keys[0] == keys[1])
        #expect(!model.isLockedForUnknownResult)
        let submission = try #require(service.receiptRequestSubmissions.first)
        #expect(submission.0 == "order-1")
        #expect(submission.1 == keys[0])
        #expect(submission.2.paymentType == .balance)
        #expect(submission.2.amount == "1000.00")
        #expect(submission.2.remark == nil)
        #expect(submission.2.voucherMediaAssetID == "asset-v")
    }

    /// Phase 3：币种/地区/产品选项/编辑上下文/开单/改单服务映射与请求参数。
    @Test
    func phase3EditingServiceMapsRequestsAndResponses() async throws {
        let api = FakeSalesOrdersAPI()
        api.detail = try decode(SalesOrderDetailResponse.self, Self.detailJSON)
        api.submittedDetail = api.detail
        api.currencyCatalogResponse = try decode(
            [SalesOrderCurrencyCatalogResponse].self,
            Self.currencyCatalogJSON
        )
        api.regionOptionsResponse = try decode(
            [SalesOrderRegionOptionResponse].self,
            Self.regionOptionsJSON
        )
        api.regionSearchResponse = try decode(
            SalesOrderRegionSearchResponse.self,
            Self.regionSearchJSON
        )
        api.paymentMethodCatalog = try decode(
            DictionaryCatalogResponse.self,
            """
            {"code":"service_provider.supplier","name":"供应商","enabled":true,"items":[
              {"value":"supplier-a","label":"供应商A","tone":"DEFAULT","enabled":true,"effectiveEnabled":true,"sortOrder":1},
              {"value":"supplier-b","label":"供应商B","tone":"DEFAULT","enabled":true,"effectiveEnabled":false,"sortOrder":2}
            ]}
            """
        )
        api.productOptionsResponse = try decode(
            SalesOrderProductOptionsResponse.self,
            Self.productOptionsJSON
        )
        api.productEditOptionsResponse = api.productOptionsResponse
        api.productOptionImage = Data([1, 2])
        api.productEditOptionImage = Data([3, 4])
        api.editContextResponse = try decode(
            SalesOrderEditContextResponse.self,
            Self.editContextJSON
        )
        api.productEditContextResponse = try decode(
            SalesOrderProductEditContextResponse.self,
            Self.productEditContextJSON
        )
        api.productsUpdateResponse = try decode(
            SalesOrderProductsUpdateResponse.self,
            Self.productsUpdateJSON
        )
        api.infoUpdateResponse = try decode(
            SalesOrderEditContextResponse.self,
            Self.editContextJSON.replacingOccurrences(of: "\"version\": 4", with: "\"version\": 5")
        )
        api.temporaryDocument = try decode(
            SalesOrderTemporaryDocumentResponse.self,
            """
            {"mediaAssetId":"asset-upload","mediaType":"IMAGE","mimeType":"image/jpeg","sizeBytes":"1024","originalFilename":"upload.jpg"}
            """
        )
        let service = SalesOrderService(api: api, tokenStore: SalesOrderTestTokenStore(token: "token-1"))

        let currencies = try await service.currencyCatalog()
        #expect(currencies.first?.code == "TWD")
        #expect(currencies.first?.isEnabled == true)
        #expect(currencies.last?.code == "MYR")
        #expect(currencies.last?.isEnabled == false)

        let regions = try await service.regionOptions(parentID: "region-root")
        #expect(api.lastRegionOptionsParentID == "region-root")
        #expect(regions.first?.level == .countryRegion)
        #expect(regions.first?.isSelectable == true)
        #expect(regions.first?.hasChildren == true)
        let search = try await service.regionSearch(query: "台北", limit: 20)
        #expect(search.items.first?.cityID == "city-1")
        #expect(search.items.first?.path.map(\.name) == ["中国台湾", "台湾", "臺北市"])

        let suppliers = try await service.supplierOptions()
        #expect(api.lastDictionaryCode == "service_provider.supplier")
        #expect(suppliers == [
            SalesOrderSupplierOption(value: "supplier-a", label: "供应商A", isEnabled: true),
            SalesOrderSupplierOption(value: "supplier-b", label: "供应商B", isEnabled: false),
        ])

        let productQuery = SalesOrderProductOptionsQuery(
            currency: .twd,
            keyword: "破",
            supplierValue: "supplier-a",
            categoryName: "机械",
            productHeadName: nil,
            unclassified: nil,
            page: 1,
            pageSize: 12
        )
        let page = try await service.productOptions(query: productQuery)
        #expect(api.lastProductOptionsQuery?.currency == .twd)
        #expect(api.lastProductOptionsQuery?.query.keyword == "破")
        #expect(api.lastProductOptionsQuery?.query.supplierValue == "supplier-a")
        #expect(page.total == 1)
        #expect(page.items.first?.name == "破碎机")
        #expect(page.items.first?.standardUnitPriceAmount == "1900.00")
        #expect(page.items.first?.currency == .twd)
        #expect(page.items.first?.mainImage?.mediaID == "media-1")
        #expect(page.categories.first?.productHeads.first?.name == "破碎")

        let editQuery = SalesOrderProductOptionsQuery(
            keyword: nil,
            supplierValue: "supplier-a",
            page: 1,
            pageSize: 20
        )
        _ = try await service.productEditOptions(orderID: "order-1", query: editQuery)
        #expect(api.lastProductEditOptionsQuery?.orderID == "order-1")
        #expect(api.lastProductEditOptionsQuery?.query.supplierValue == "supplier-a")

        #expect(try await service.productOptionImageData(
            productID: "product-1",
            mediaID: "media-1",
            currency: .twd
        ) == Data([1, 2]))
        #expect(try await service.productEditOptionImageData(
            orderID: "order-1",
            productID: "product-1",
            mediaID: "media-1"
        ) == Data([3, 4]))

        let editContext = try await service.editContext(orderID: "order-1")
        #expect(editContext.version == 4)
        #expect(editContext.customer.fbName == "Chen")
        #expect(editContext.customer.lineName == "")
        #expect(editContext.customer.city.name == "臺北市")
        #expect(editContext.remark == "尽快发货")

        let upload = try await service.uploadTemporaryDocument(
            purpose: .issuanceVoucher,
            data: Data([1]),
            fileName: "voucher.jpg",
            mimeType: "image/jpeg"
        )
        #expect(upload.mediaAssetID == "asset-upload")
        #expect(api.lastUploadCall?.purpose == nil)

        let createInput = SalesOrderCreateInput(
            orderDate: "2026-12-27",
            currency: .twd,
            customer: SalesOrderCustomerPayload(
                name: "陈先生",
                phone: "0912345678",
                countryRegionID: "country-1",
                provinceStateID: "province-1",
                cityID: "city-1",
                addressDetail: "信义路1号",
                fbName: nil,
                lineName: nil
            ),
            lines: [
                SalesOrderLinePayload(
                    lineType: .custom,
                    name: "临时产品",
                    description: nil,
                    actualUnitPriceAmount: "100.00",
                    quantity: 1
                ),
            ],
            agreedTotalAmount: "100.00",
            depositDueAmount: "0.00",
            balanceDueAmount: "100.00",
            voucherMediaAssetID: "asset-upload",
            remark: nil,
            isReplacementParts: false
        )
        let created = try await service.createOrder(idempotencyKey: "key-1", input: createInput)
        #expect(created.orderNo == "SO/20261227-0001")
        #expect(api.lastCreateOrder?.token == "token-1")
        #expect(api.lastCreateOrder?.idempotencyKey == "key-1")
        #expect(api.lastCreateOrder?.input == createInput)

        let infoInput = SalesOrderInfoUpdateInput(
            expectedVersion: 4,
            reason: "客户更正",
            customer: createInput.customer,
            orderDate: "2026-12-27",
            remark: nil
        )
        let updatedInfo = try await service.updateInfo(orderID: "order-1", input: infoInput)
        #expect(updatedInfo.version == 5)
        #expect(api.lastInfoUpdate?.input == infoInput)

        let productEditContext = try await service.productEditContext(orderID: "order-1")
        #expect(productEditContext.availableLineCapacity == 99)
        #expect(productEditContext.existingLines.first?.productName == "破碎机")
        #expect(productEditContext.existingLines.first?.activePurchasedQuantity == 1)
        #expect(productEditContext.existingLines.first?.canDecrease == false)

        let productsInput = SalesOrderProductsUpdateInput(
            expectedVersion: 4,
            reason: "客户调整产品",
            confirmDepositReduction: false,
            existingLines: [
                SalesOrderExistingLineTarget(
                    lineID: "line-1",
                    name: "破碎机",
                    description: nil,
                    actualUnitPriceAmount: "2000.00",
                    desiredQuantity: 1
                ),
            ],
            newLines: []
        )
        let updateResult = try await service.updateProducts(orderID: "order-1", input: productsInput)
        #expect(updateResult.version == 5)
        #expect(updateResult.previousVersion == 4)
        #expect(updateResult.amountDelta == "100.00")
        #expect(updateResult.amounts.agreedTotalAmount == "2100.00")
        #expect(api.lastProductsUpdate?.input == productsInput)
    }

    // MARK: - 私有

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(type, from: Data(json.utf8))
    }

    private static let listPageJSON = """
    {
      "items": [{
        "id": "order-1",
        "orderNo": "SO/20261227-0001",
        "orderDate": "2026-12-27",
        "issuer": {"id": "u-1", "displayName": "张三", "avatarUrl": "/avatar/u-1"},
        "currencyCode": "TWD",
        "customerName": "陈先生",
        "customerPhone": "0912345678",
        "customerProvinceStateName": "广东省",
        "customerCityName": "深圳市",
        "customerFullAddress": "南山区测试路 1 号",
        "standardSubtotalAmount": "2000.00",
        "lineSubtotalAmount": "1900.00",
        "agreedTotalAmount": "2000.00",
        "depositDueAmount": "500.00",
        "balanceDueAmount": "1500.00",
        "receivedAmount": "500.00",
        "outstandingAmount": "1500.00",
        "remark": "尽快发货",
        "isReplacementParts": false,
        "orderStatus": "CONFIRMED",
        "fulfillmentStatus": "PENDING",
        "paymentStatus": "UNPAID",
        "completionHold": null,
        "purchaseHold": {"reason": "AWAITING_PURCHASE_REVIEW", "pendingReviewOrderCount": 2},
        "activePurchaseOrderCount": 1,
        "paymentRecordCount": 1,
        "validPaymentRecordCount": 1,
        "pendingReceiptRequestCount": 2,
        "statusChangeRecordCount": 3,
        "amountChangeRecordCount": 1,
        "version": 4,
        "lineSummary": {
          "lineCount": 2,
          "totalQuantity": 3,
          "catalogCount": 1,
          "customCount": 1,
          "previews": [{
            "lineId": "line-1",
            "productName": "产品 1",
            "mainImage": {"id": "media-1", "contentUrl": "/api/sales-orders/order-1/lines/line-1/main-image/media-1/content"}
          }]
        },
        "documentSummary": {"count": 1, "imageCount": 1, "previews": []},
        "createdAt": "2026-12-27T08:00:00Z",
        "updatedAt": "2026-12-27T09:30:00Z"
      }],
      "summariesByCurrency": [{
        "currencyCode": "TWD",
        "orderCount": 1,
        "standardSubtotalAmount": "2000.00",
        "agreedTotalAmount": "2000.00",
        "depositDueAmount": "500.00",
        "balanceDueAmount": "1500.00",
        "receivedAmount": "500.00",
        "outstandingAmount": "1500.00"
      }],
      "page": 1,
      "pageSize": 20,
      "total": 1
    }
    """

    private static let countsJSON = """
    {
      "view": "pending",
      "items": [
        {"value": "ALL", "count": 5},
        {"value": "PENDING", "count": 2},
        {"value": "AWAITING_PURCHASE_REVIEW", "count": 1},
        {"value": "PREPARING", "count": 1},
        {"value": "LAND_TRANSIT", "count": 0},
        {"value": "WAREHOUSE_ARRIVED", "count": 0},
        {"value": "SEA_TRANSIT", "count": 0},
        {"value": "WAITING_PAYMENT", "count": 1}
      ]
    }
    """

    private static let issuerOptionsJSON = """
    {
      "items": [
        {"id": "u-1", "displayName": "张三", "status": "ACTIVE"},
        {"id": "u-2", "displayName": "李四", "status": "DISABLED"}
      ]
    }
    """

    private static let detailJSON = """
    {
      "id": "order-1",
      "orderNo": "SO/20261227-0001",
      "orderDate": "2026-12-27",
      "issuer": {"id": "u-1", "displayName": "张三", "avatarUrl": null},
      "currencyCode": "TWD",
      "customer": {
        "name": "陈先生",
        "phone": "0912345678",
        "fbName": "Chen",
        "lineName": null,
        "countryRegion": {"id": "r-1", "code": "CN", "name": "中国"},
        "provinceState": {"id": "r-2", "code": "GD", "name": "广东省"},
        "city": {"id": "r-3", "code": "SZ", "name": "深圳市"},
        "addressDetail": "测试路 1 号",
        "fullAddress": "广东省深圳市南山区测试路 1 号"
      },
      "amounts": {
        "lineSubtotalAmount": "1900.00",
        "agreedTotalAmount": "2000.00",
        "depositDueAmount": "500.00",
        "balanceDueAmount": "1500.00",
        "receivedAmount": "500.00",
        "outstandingAmount": "1500.00"
      },
      "orderStatus": "CONFIRMED",
      "fulfillmentStatus": "PREPARING",
      "paymentStatus": "PARTIALLY_PAID",
      "completionHold": null,
      "remark": "尽快发货",
      "isReplacementParts": false,
      "version": 5,
      "lines": [{
        "id": "line-1",
        "lineNumber": 1,
        "lineType": "CATALOG",
        "productId": "p-1",
        "productNo": "P-001",
        "productName": "产品 A",
        "productAttributes": [{"颜色": "黑色", "数量": 2}],
        "description": "行备注",
        "standardUnitPriceAmount": "100.00",
        "actualUnitPriceAmount": "95.00",
        "quantity": 2,
        "lineTotalAmount": "190.00"
      }],
      "payments": [{
        "origin": "REVIEWED",
        "fundPostingBatchId": null,
        "fundReversalBatchId": null,
        "foreignUnitsPerCnySnapshot": null,
        "exchangeRateCapturedAt": null,
        "id": "pay-1",
        "paymentType": "DEPOSIT",
        "amount": "500.00",
        "receivedAt": "2026-12-27T08:00:00Z",
        "paymentMethod": "银行转账",
        "remark": "首款",
        "createdBy": {"id": "u-1", "displayName": "张三", "avatarUrl": null},
        "createdAt": "2026-12-27T08:05:00Z",
        "voidedAt": null,
        "voidedBy": null,
        "voidReason": null,
        "voucher": null
      }],
      "documents": [{
        "id": "doc-1",
        "mediaAssetId": "asset-1",
        "paymentId": null,
        "documentType": "ORDER_ISSUANCE_VOUCHER",
        "title": "出单凭证",
        "remark": null,
        "originalFilename": "voucher.jpg",
        "mimeType": "image/jpeg",
        "mediaType": "IMAGE",
        "sizeBytes": "1024",
        "contentUrl": "/api/sales-orders/order-1/documents/doc-1/content",
        "createdBy": {"id": "u-1", "displayName": "张三", "avatarUrl": null},
        "createdAt": "2026-12-27T08:00:00Z",
        "detachedAt": null,
        "detachedBy": null
      }],
      "statusHistory": [{
        "id": "h-1",
        "dimension": "FULFILLMENT",
        "fromStatus": "PENDING",
        "toStatus": "PREPARING",
        "reason": "采购完成",
        "changedBy": {"id": "u-1", "displayName": "张三", "avatarUrl": null},
        "changedAt": "2026-12-27T09:00:00Z"
      }],
      "amountRevisions": [],
      "createdAt": "2026-12-27T08:00:00Z",
      "updatedAt": "2026-12-27T09:00:00Z"
    }
    """

    private static let receiptPageJSON = """
    {
      "pendingAmount": "1500.00",
      "items": [{
        "numberingIssuanceId": null,
        "collectionNo": "SR/001",
        "id": "req-1",
        "salesOrderId": "order-1",
        "paymentType": "DEPOSIT",
        "amount": "500.00",
        "currencyCode": "TWD",
        "receivedAt": "2026-12-27T08:00:00Z",
        "paymentMethod": "BANK",
        "paymentMethodNameSnapshot": "银行转账",
        "remark": "首款",
        "status": "PENDING_REVIEW",
        "submittedAt": "2026-12-27T08:10:00Z",
        "voucherSendSkipped": false,
        "voucherSentAt": null,
        "confirmedAt": null,
        "reviewedAt": null,
        "reviewRemark": null,
        "cancelledAt": null,
        "cancelReason": null,
        "version": 1.0,
        "resubmittedFromId": null,
        "salesOrder": {
          "id": "order-1",
          "orderNo": "SO/20261227-0001",
          "version": 4.0,
          "customerName": "陈先生",
          "orderStatus": "CONFIRMED"
        },
        "accountOwner": {"id": "u-1", "name": "张三", "avatarUrl": null},
        "submittedBy": {"id": "u-1", "name": "张三", "avatarUrl": null},
        "voucherSentBy": null,
        "confirmedBy": null,
        "reviewedBy": null,
        "cancelledBy": null,
        "voucher": {
          "mediaType": "IMAGE",
          "mimeType": "image/jpeg",
          "mediaAssetId": "asset-v",
          "title": "收款凭证"
        },
        "approvedPayment": null
      }],
      "total": 1,
      "page": 1,
      "pageSize": 20,
      "statusCounts": {
        "PENDING_REVIEW": 1,
        "PENDING_CONFIRM": 0,
        "PENDING_POSTING": 0,
        "APPROVED": 0,
        "REJECTED": 0,
        "CANCELLED": 0,
        "VOIDED": 0
      }
    }
    """

    private static let currencyCatalogJSON = """
    [
      {"id": "currency-twd", "code": "TWD", "name": "新台币", "englishName": "Taiwan Dollar", "symbol": "NT$", "minorUnit": 2, "enabled": true, "isBase": false, "sortOrder": 1},
      {"id": "currency-myr", "code": "MYR", "name": "马来西亚林吉特", "englishName": "Malaysian Ringgit", "symbol": "RM", "minorUnit": 2, "enabled": false, "isBase": false, "sortOrder": 2}
    ]
    """

    private static let regionOptionsJSON = """
    [
      {"id": "region-root", "parentId": null, "code": "TW", "name": "中国台湾", "englishName": "Taiwan", "level": "COUNTRY_REGION", "enabled": true, "effectiveEnabled": true, "hasChildren": true}
    ]
    """

    private static let regionSearchJSON = """
    {
      "items": [{
        "cityId": "city-1",
        "path": [
          {"id": "country-1", "parentId": null, "code": "TW", "name": "中国台湾", "englishName": "Taiwan", "level": "COUNTRY_REGION", "enabled": true, "effectiveEnabled": true, "hasChildren": true},
          {"id": "province-1", "parentId": "country-1", "code": "TW-TW", "name": "台湾", "englishName": null, "level": "PROVINCE_STATE", "enabled": true, "effectiveEnabled": true, "hasChildren": true},
          {"id": "city-1", "parentId": "province-1", "code": "TW-TPE", "name": "臺北市", "englishName": null, "level": "CITY", "enabled": true, "effectiveEnabled": true, "hasChildren": false}
        ]
      }],
      "limit": 20,
      "hasMore": false
    }
    """

    private static let productOptionsJSON = """
    {
      "items": [{
        "id": "product-1",
        "productNo": "P-001",
        "name": "破碎机",
        "categoryName": "机械",
        "productHeadName": "破碎",
        "supplierValue": "supplier-a",
        "attributes": [],
        "standardUnitPriceAmount": "1900.00",
        "currencyCode": "TWD",
        "mainImage": {"id": "media-1", "contentUrl": "/api/sales-orders/product-options/product-1/main-image/media-1/content"}
      }],
      "categories": [{"name": "机械", "count": 1, "productHeads": [{"name": "破碎", "count": 1}]}],
      "unclassifiedCount": 0,
      "page": 1,
      "pageSize": 12,
      "total": 1
    }
    """

    private static let editContextJSON = """
    {
      "salesOrderId": "order-1",
      "orderNo": "SO/20261227-0001",
      "version": 4,
      "orderStatus": "CONFIRMED",
      "fulfillmentStatus": "PREPARING",
      "paymentStatus": "PARTIALLY_PAID",
      "customer": {
        "name": "陈先生",
        "phone": "0912345678",
        "fbName": "Chen",
        "lineName": null,
        "countryRegion": {"id": "country-1", "code": "TW", "name": "中国台湾"},
        "provinceState": {"id": "province-1", "code": "TW-TW", "name": "台湾"},
        "city": {"id": "city-1", "code": "TW-TPE", "name": "臺北市"},
        "addressDetail": "信义路1号",
        "fullAddress": "中国台湾台湾臺北市信义路1号"
      },
      "salesInfo": {"orderDate": "2026-12-27", "remark": "尽快发货"}
    }
    """

    private static let productEditContextJSON = """
    {
      "salesOrder": {
        "id": "order-1",
        "orderNo": "SO/20261227-0001",
        "customerName": "陈先生",
        "currencyCode": "TWD",
        "orderStatus": "CONFIRMED",
        "fulfillmentStatus": "PREPARING",
        "paymentStatus": "PARTIALLY_PAID",
        "version": 4
      },
      "amounts": {
        "lineSubtotalAmount": "1900.00",
        "agreedTotalAmount": "2000.00",
        "depositDueAmount": "500.00",
        "balanceDueAmount": "1500.00",
        "paidAmount": "500.00",
        "outstandingAmount": "1500.00"
      },
      "existingLines": [{
        "id": "line-1",
        "lineNumber": 1,
        "lineType": "CATALOG",
        "productId": "product-1",
        "productNo": "P-001",
        "productName": "破碎机",
        "supplierValue": "supplier-a",
        "description": "旧备注",
        "standardUnitPriceAmount": "2000.00",
        "actualUnitPriceAmount": "1900.00",
        "quantity": 1,
        "lineTotalAmount": "1900.00",
        "activePurchasedQuantity": 1,
        "canDecrease": false,
        "mainImage": null
      }],
      "availableLineCapacity": 99
    }
    """

    private static let productsUpdateJSON = """
    {
      "salesOrderId": "order-1",
      "previousVersion": 4,
      "version": 5,
      "addedLineIds": [],
      "updatedLineIds": ["line-1"],
      "removedLineIds": [],
      "amountDelta": "100.00",
      "fulfillmentStatus": "PREPARING",
      "paymentStatus": "PARTIALLY_PAID",
      "depositReduced": false,
      "amounts": {
        "lineSubtotalAmount": "2000.00",
        "agreedTotalAmount": "2100.00",
        "depositDueAmount": "500.00",
        "balanceDueAmount": "1600.00",
        "paidAmount": "500.00",
        "outstandingAmount": "1600.00"
      }
    }
    """
}

private enum FakeAPIError: Error {
    case missingResponse
}

private final class FakeSalesOrdersAPI: SalesOrdersAPI, @unchecked Sendable {
    struct ListCall {
        let token: String
        let view: SalesOrderListViewValue
        let statusSelection: SalesOrderStatusSelectionValue
        let keyword: String?
        let currency: SalesOrderCurrencyValue?
        let issuerUserID: String?
        let paymentStatus: SalesOrderPaymentStatusValue?
        let orderDateFrom: String?
        let orderDateTo: String?
        let page: Int
        let pageSize: Int
    }

    struct CountsCall {
        let token: String
        let view: SalesOrderListViewValue
        let keyword: String?
        let currency: SalesOrderCurrencyValue?
        let issuerUserID: String?
        let paymentStatus: SalesOrderPaymentStatusValue?
        let orderDateFrom: String?
        let orderDateTo: String?
    }

    var listPage: SalesOrderPageResponse?
    var counts: SalesOrderStatusCountsResponse?
    var issuerOptions: SalesOrderIssuerOptionsResponse?
    var detail: SalesOrderDetailResponse?
    var receiptPage: SalesReceiptRequestPageResponse?
    var lineImage = Data()
    var documentData = Data()
    var voucherData = Data()
    var paymentMethodCatalog: DictionaryCatalogResponse?
    var temporaryDocument: SalesOrderTemporaryDocumentResponse?
    var submittedDetail: SalesOrderDetailResponse?
    var submittedReceipt: SalesReceiptRequestDetailResponse?
    var currencyCatalogResponse: [SalesOrderCurrencyCatalogResponse]?
    var regionOptionsResponse: [SalesOrderRegionOptionResponse]?
    var regionSearchResponse: SalesOrderRegionSearchResponse?
    var productOptionsResponse: SalesOrderProductOptionsResponse?
    var productOptionImage = Data()
    var editContextResponse: SalesOrderEditContextResponse?
    var infoUpdateResponse: SalesOrderEditContextResponse?
    var productEditContextResponse: SalesOrderProductEditContextResponse?
    var productEditOptionsResponse: SalesOrderProductOptionsResponse?
    var productEditOptionImage = Data()
    var productsUpdateResponse: SalesOrderProductsUpdateResponse?
    var error: Error?
    private(set) var lastProductOptionsQuery: (currency: SalesOrderCurrencyValue, query: SalesOrderProductOptionsQuery)?
    private(set) var lastProductEditOptionsQuery: (orderID: String, query: SalesOrderProductOptionsQuery)?
    private(set) var lastRegionOptionsParentID: String?
    private(set) var lastCreateOrder: (token: String, idempotencyKey: String, input: SalesOrderCreateInput)?
    private(set) var lastInfoUpdate: (token: String, orderID: String, input: SalesOrderInfoUpdateInput)?
    private(set) var lastProductsUpdate: (token: String, orderID: String, input: SalesOrderProductsUpdateInput)?

    private(set) var lastList: ListCall?
    private(set) var lastCounts: CountsCall?
    private(set) var lastDetailID: String?
    private(set) var lastReceiptRequests: (salesOrderID: String, page: Int, pageSize: Int)?
    private(set) var lastLineImage: (salesOrderID: String, lineID: String, productMediaID: String)?
    private(set) var lastDocumentID: String?
    private(set) var lastVoucherRequestID: String?
    private(set) var lastDictionaryCode: String?
    private(set) var lastUploadCall: (token: String, count: Int, fileName: String, mimeType: String, purpose: SalesOrderTemporaryDocumentPurpose?)?
    private(set) var lastDeliveryReceipt: (token: String, orderID: String, input: SalesOrderDeliveryReceiptInput)?
    private(set) var lastReceiptRequest: (token: String, orderID: String, idempotencyKey: String, input: SalesOrderReceiptRequestInput)?
    private(set) var lastReceiptCancel: (token: String, orderID: String, requestID: String, input: SalesOrderReceiptCancelInput)?
    private(set) var lastOrderStatus: (token: String, orderID: String, toStatus: SalesOrderOrderStatusValue, reason: String?)?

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
    ) async throws -> SalesOrderPageResponse {
        if let error { throw error }
        lastList = ListCall(
            token: token,
            view: view,
            statusSelection: statusSelection,
            keyword: keyword,
            currency: currency,
            issuerUserID: issuerUserID,
            paymentStatus: paymentStatus,
            orderDateFrom: orderDateFrom,
            orderDateTo: orderDateTo,
            page: page,
            pageSize: pageSize
        )
        guard let listPage else { throw FakeAPIError.missingResponse }
        return listPage
    }

    func salesOrderStatusCounts(
        token: String,
        view: SalesOrderListViewValue,
        keyword: String?,
        currency: SalesOrderCurrencyValue?,
        issuerUserID: String?,
        paymentStatus: SalesOrderPaymentStatusValue?,
        orderDateFrom: String?,
        orderDateTo: String?
    ) async throws -> SalesOrderStatusCountsResponse {
        if let error { throw error }
        lastCounts = CountsCall(
            token: token,
            view: view,
            keyword: keyword,
            currency: currency,
            issuerUserID: issuerUserID,
            paymentStatus: paymentStatus,
            orderDateFrom: orderDateFrom,
            orderDateTo: orderDateTo
        )
        guard let counts else { throw FakeAPIError.missingResponse }
        return counts
    }

    func salesOrderIssuerOptions(token: String) async throws -> SalesOrderIssuerOptionsResponse {
        if let error { throw error }
        guard let issuerOptions else { throw FakeAPIError.missingResponse }
        return issuerOptions
    }

    func getSalesOrder(token: String, id: String) async throws -> SalesOrderDetailResponse {
        if let error { throw error }
        lastDetailID = id
        guard let detail else { throw FakeAPIError.missingResponse }
        return detail
    }

    func listSalesOrderReceiptRequests(
        token: String,
        salesOrderID: String,
        page: Int,
        pageSize: Int
    ) async throws -> SalesReceiptRequestPageResponse {
        if let error { throw error }
        lastReceiptRequests = (salesOrderID, page, pageSize)
        guard let receiptPage else { throw FakeAPIError.missingResponse }
        return receiptPage
    }

    func salesOrderLinePreviewImageData(
        token: String,
        salesOrderID: String,
        lineID: String,
        productMediaID: String
    ) async throws -> Data {
        if let error { throw error }
        lastLineImage = (salesOrderID, lineID, productMediaID)
        return lineImage
    }

    func salesOrderDocumentData(
        token: String,
        salesOrderID: String,
        documentID: String
    ) async throws -> Data {
        if let error { throw error }
        lastDocumentID = documentID
        return documentData
    }

    func salesOrderReceiptVoucherData(
        token: String,
        salesOrderID: String,
        requestID: String
    ) async throws -> Data {
        if let error { throw error }
        lastVoucherRequestID = requestID
        return voucherData
    }

    func dictionaryCatalog(token: String, code: String) async throws -> DictionaryCatalogResponse {
        if let error { throw error }
        lastDictionaryCode = code
        guard let paymentMethodCatalog else { throw FakeAPIError.missingResponse }
        return paymentMethodCatalog
    }

    func uploadSalesOrderTemporaryDocument(
        token: String,
        data: Data,
        fileName: String,
        mimeType: String,
        purpose: SalesOrderTemporaryDocumentPurpose?
    ) async throws -> SalesOrderTemporaryDocumentResponse {
        if let error { throw error }
        lastUploadCall = (token, data.count, fileName, mimeType, purpose)
        guard let temporaryDocument else { throw FakeAPIError.missingResponse }
        return temporaryDocument
    }

    func submitSalesOrderDeliveryReceipt(
        token: String,
        salesOrderID: String,
        input: SalesOrderDeliveryReceiptInput
    ) async throws -> SalesOrderDetailResponse {
        if let error { throw error }
        lastDeliveryReceipt = (token, salesOrderID, input)
        guard let response = submittedDetail ?? detail else { throw FakeAPIError.missingResponse }
        return response
    }

    func submitSalesOrderReceiptRequest(
        token: String,
        salesOrderID: String,
        idempotencyKey: String,
        input: SalesOrderReceiptRequestInput
    ) async throws -> SalesReceiptRequestDetailResponse {
        if let error { throw error }
        lastReceiptRequest = (token, salesOrderID, idempotencyKey, input)
        guard let submittedReceipt else { throw FakeAPIError.missingResponse }
        return submittedReceipt
    }

    func cancelSalesOrderReceiptRequest(
        token: String,
        salesOrderID: String,
        requestID: String,
        input: SalesOrderReceiptCancelInput
    ) async throws -> SalesReceiptRequestDetailResponse {
        if let error { throw error }
        lastReceiptCancel = (token, salesOrderID, requestID, input)
        guard let submittedReceipt else { throw FakeAPIError.missingResponse }
        return submittedReceipt
    }

    func updateSalesOrderStatus(
        token: String,
        salesOrderID: String,
        toStatus: SalesOrderOrderStatusValue,
        reason: String?
    ) async throws -> SalesOrderDetailResponse {
        if let error { throw error }
        lastOrderStatus = (token, salesOrderID, toStatus, reason)
        guard let response = submittedDetail ?? detail else { throw FakeAPIError.missingResponse }
        return response
    }

    func currencyCatalog(token: String) async throws -> [SalesOrderCurrencyCatalogResponse] {
        if let error { throw error }
        guard let currencyCatalogResponse else { throw FakeAPIError.missingResponse }
        return currencyCatalogResponse
    }

    func regionSelectionOptions(
        token: String,
        parentID: String?
    ) async throws -> [SalesOrderRegionOptionResponse] {
        if let error { throw error }
        lastRegionOptionsParentID = parentID
        guard let regionOptionsResponse else { throw FakeAPIError.missingResponse }
        return regionOptionsResponse
    }

    func regionSelectionSearch(
        token: String,
        query: String,
        limit: Int
    ) async throws -> SalesOrderRegionSearchResponse {
        if let error { throw error }
        guard let regionSearchResponse else { throw FakeAPIError.missingResponse }
        return regionSearchResponse
    }

    func salesOrderProductOptions(
        token: String,
        currency: SalesOrderCurrencyValue,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionsResponse {
        if let error { throw error }
        lastProductOptionsQuery = (currency, query)
        guard let productOptionsResponse else { throw FakeAPIError.missingResponse }
        return productOptionsResponse
    }

    func salesOrderProductOptionImageData(
        token: String,
        productID: String,
        mediaID: String,
        currency: SalesOrderCurrencyValue
    ) async throws -> Data {
        if let error { throw error }
        return productOptionImage
    }

    func createSalesOrder(
        token: String,
        idempotencyKey: String,
        input: SalesOrderCreateInput
    ) async throws -> SalesOrderDetailResponse {
        if let error { throw error }
        lastCreateOrder = (token, idempotencyKey, input)
        guard let response = submittedDetail ?? detail else { throw FakeAPIError.missingResponse }
        return response
    }

    func salesOrderEditContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderEditContextResponse {
        if let error { throw error }
        guard let editContextResponse else { throw FakeAPIError.missingResponse }
        return editContextResponse
    }

    func updateSalesOrderInfo(
        token: String,
        orderID: String,
        input: SalesOrderInfoUpdateInput
    ) async throws -> SalesOrderEditContextResponse {
        if let error { throw error }
        lastInfoUpdate = (token, orderID, input)
        guard let response = infoUpdateResponse ?? editContextResponse else {
            throw FakeAPIError.missingResponse
        }
        return response
    }

    func salesOrderProductEditContext(
        token: String,
        orderID: String
    ) async throws -> SalesOrderProductEditContextResponse {
        if let error { throw error }
        guard let productEditContextResponse else { throw FakeAPIError.missingResponse }
        return productEditContextResponse
    }

    func salesOrderProductEditOptions(
        token: String,
        orderID: String,
        query: SalesOrderProductOptionsQuery
    ) async throws -> SalesOrderProductOptionsResponse {
        if let error { throw error }
        lastProductEditOptionsQuery = (orderID, query)
        guard let response = productEditOptionsResponse ?? productOptionsResponse else {
            throw FakeAPIError.missingResponse
        }
        return response
    }

    func salesOrderProductEditOptionImageData(
        token: String,
        orderID: String,
        productID: String,
        mediaID: String
    ) async throws -> Data {
        if let error { throw error }
        return productEditOptionImage
    }

    func updateSalesOrderProducts(
        token: String,
        orderID: String,
        input: SalesOrderProductsUpdateInput
    ) async throws -> SalesOrderProductsUpdateResponse {
        if let error { throw error }
        lastProductsUpdate = (token, orderID, input)
        guard let productsUpdateResponse else { throw FakeAPIError.missingResponse }
        return productsUpdateResponse
    }
}
