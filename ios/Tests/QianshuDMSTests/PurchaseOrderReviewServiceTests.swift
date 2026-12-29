import Auth
import Foundation
import Networking
import Testing
@testable import PurchaseOrders

@Suite("PurchaseOrderReviewService")
struct PurchaseOrderReviewServiceTests {
    private let tokenStore = PurchaseOrderReviewTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            if let date = formatter.date(from: raw) {
                return date
            }
            let fallback = ISO8601DateFormatter()
            if let date = fallback.date(from: raw) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listCountsContextAndDraftMapping() async throws {
        let api = FakePurchaseOrdersReviewAPI()
        api.page = try decode(PurchaseOrderPageResponse.self, Self.pageJSON)
        api.counts = try decode(PurchaseOrderStatusCountsResponse.self, Self.countsJSON)
        api.context = PurchaseOrderReviewContextResponse(available: false, message: " 采购单有待处理付款 ")
        api.draftEnvelope = PurchaseOrderImageDraftEnvelopeResponse(
            draft: .init(value1: Self.makeDraftDTO())
        )
        api.imageData = Data([1, 2, 3])
        let service = PurchaseOrderReviewService(api: api, tokenStore: tokenStore)

        let page = try await service.list(query: PurchaseOrderReviewListQuery(
            view: .approved,
            keyword: "  PO/2026  ",
            page: 2,
            pageSize: 50
        ))
        #expect(api.lastReviewList?.token == "token-1")
        #expect(api.lastReviewList?.reviewView == .approved)
        #expect(api.lastReviewList?.keyword == "PO/2026")
        #expect(api.lastReviewList?.page == 2)
        #expect(api.lastReviewList?.pageSize == 50)
        #expect(page.total == 1)
        #expect(page.items.first?.orderNo == "PO/20261229-0001")
        #expect(page.items.first?.reviewSummary?.decision == .approved)

        let counts = try await service.counts(keyword: "PO")
        #expect(api.lastCountsKeyword == "PO")
        #expect(counts.count(for: .pendingReview) == 3)
        #expect(counts.count(for: .approved) == 6)
        #expect(counts.count(for: .rejected) == 2)
        // 服务端 CANCELLED 包含驳回单：5 - 2 = 3。
        #expect(counts.count(for: .cancelled) == 3)

        let context = try await service.context(orderID: "po-1")
        #expect(api.lastContextOrderID == "po-1")
        #expect(!context.available)
        #expect(context.message == "采购单有待处理付款")
        #expect(context.blockedMessage == "采购单有待处理付款")

        let draft = try #require(try await service.imageDraft(orderID: "po-1"))
        #expect(api.lastDraftOrderID == "po-1")
        #expect(draft.id == "draft-1")
        #expect(draft.purchaseOrderID == "po-1")
        #expect(draft.orderVersion == 4)
        #expect(draft.templateVersion == "v1")
        #expect(draft.generatedBy.name == "张三")
        #expect(draft.isCurrent)

        api.draftEnvelope = PurchaseOrderImageDraftEnvelopeResponse(draft: nil)
        let missingDraft = try await service.imageDraft(orderID: "po-1")
        #expect(missingDraft == nil)

        let data = try await service.imageDraftData(orderID: "po-1", draftID: "draft-1")
        #expect(data == Data([1, 2, 3]))
        #expect(api.lastDraftContentArgs?.orderID == "po-1")
        #expect(api.lastDraftContentArgs?.draftID == "draft-1")
    }

    @Test
    func reviewWritesMapRequestsAndUpdatedDetail() async throws {
        let api = FakePurchaseOrdersReviewAPI()
        api.detail = try decode(PurchaseOrderDetailResponse.self, Self.detailJSON)
        api.generatedDraft = Self.makeDraftDTO()
        let service = PurchaseOrderReviewService(api: api, tokenStore: tokenStore)

        let detail = try await service.detail(orderID: "po-1")
        #expect(api.lastDetailOrderID == "po-1")
        #expect(detail.id == "po-1")
        #expect(detail.orderStatus == .pendingReview)
        #expect(detail.version == 4)

        let afterMarks = try await service.prepareShippingMarks(orderID: "po-1", expectedVersion: 4)
        #expect(api.lastPrepareMarks?.orderID == "po-1")
        #expect(api.lastPrepareMarks?.expectedVersion == 4)
        #expect(afterMarks.id == "po-1")

        let generated = try await service.generateImageDraft(
            orderID: "po-1",
            expectedVersion: 5,
            regenerate: true
        )
        #expect(api.lastGenerateDraft?.orderID == "po-1")
        #expect(api.lastGenerateDraft?.expectedVersion == 5)
        #expect(api.lastGenerateDraft?.regenerate == true)
        #expect(generated.id == "draft-1")
        #expect(generated.orderVersion == 4)

        let reviewed = try await service.reviewOrder(
            orderID: "po-1",
            expectedVersion: 5,
            imageDraftID: "draft-1",
            reason: "核对无误"
        )
        #expect(api.lastReview?.orderID == "po-1")
        #expect(api.lastReview?.expectedVersion == 5)
        #expect(api.lastReview?.imageDraftID == "draft-1")
        #expect(api.lastReview?.reason == "核对无误")
        #expect(reviewed.id == "po-1")

        let rejected = try await service.rejectOrder(
            orderID: "po-1",
            expectedVersion: 5,
            reason: "价格有误"
        )
        #expect(api.lastReject?.orderID == "po-1")
        #expect(api.lastReject?.expectedVersion == 5)
        #expect(api.lastReject?.reason == "价格有误")
        #expect(rejected.id == "po-1")
    }

    @Test
    func errorsAreNormalizedAndMissingTokenReported() async throws {
        let api = FakePurchaseOrdersReviewAPI()
        api.detailError = NetworkError.api(APIErrorResponse(
            statusCode: 401,
            code: "UNAUTHORIZED",
            message: "登录已失效",
            fieldErrors: [:],
            requestId: nil
        ))
        let service = PurchaseOrderReviewService(api: api, tokenStore: tokenStore)
        do {
            _ = try await service.detail(orderID: "po-1")
            Issue.record("应抛出未授权错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error.isUnauthorized)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }

        let missingTokenService = PurchaseOrderReviewService(
            api: api,
            tokenStore: PurchaseOrderReviewTestTokenStore(token: nil)
        )
        do {
            _ = try await missingTokenService.context(orderID: "po-1")
            Issue.record("应抛出缺少 token 错误")
        }
        catch let error as PurchaseOrderError {
            #expect(error == .missingToken)
        }
        catch {
            Issue.record("错误类型不符：\(error)")
        }
    }

    // MARK: - 夹具

    private static func makeDraftDTO() -> PurchaseOrderImageDraftResponse {
        PurchaseOrderImageDraftResponse(
            id: "draft-1",
            purchaseOrderId: "po-1",
            orderVersion: 4,
            templateVersion: "v1",
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            generatedBy: .init(id: "u1", displayName: "张三"),
            contentUrl: "/api/purchase-orders/po-1/order-image-drafts/draft-1/content",
            isCurrent: true
        )
    }

    private static let pageJSON = """
    {
      "items": [{
        "reviewSummary": {"decision":"APPROVED","reviewedAt":"2026-12-29T09:00:00Z","reviewedBy":{"id":"u2","displayName":"李四"},"reason":"通过"},
        "rejection": null,
        "paymentRecordSummary": {"totalCount":0,"count":0,"byType":[]},
        "documentSummary": {"count":0,"byType":[]},
        "changeSummary": {"statusCount":0,"amountCount":0,"latest":null},
        "id":"po-1","orderNo":"PO/20261229-0001","purchaseType":"SALES_LINKED","productMode":"CATALOG",
        "salesOrderNo":"SO/1","customerName":"陈先生",
        "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
        "createdBy":{"id":"u1","displayName":"张三"},
        "lineSummary":{"lineCount":0,"totalQuantity":0,"previews":[]},
        "orderDate":"2026-12-29","currencyCode":"CNY",
        "purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"500.00","outstandingAmount":"1500.00",
        "orderStatus":"CONFIRMED","fulfillmentStatus":"ORDERED","paymentStatus":"UNPAID",
        "shippingMarkText":"MK1","shippingMarks":["MK1"],
        "partCount":0,"shippedPartCount":0,"pendingPartCount":0,"warehouseReceivedPartCount":0,"pendingWarehousePartCount":0,
        "remark":null,"version":4,"createdAt":"2026-12-29T10:00:00Z","updatedAt":"2026-12-29T11:00:00Z"
      }],
      "summariesByCurrency": [],
      "page": 2, "pageSize": 50, "total": 1
    }
    """

    private static let countsJSON = """
    {"view":"all","items":[
      {"value":"ALL","count":20},
      {"value":"PENDING_REVIEW","count":3},
      {"value":"CONFIRMED","count":4},
      {"value":"COMPLETED","count":2},
      {"value":"CANCELLED","count":5},
      {"value":"REJECTED","count":2}
    ]}
    """

    private static let detailJSON = """
    {
      "reviewSummary": null,
      "rejection": null,
      "paymentRecordSummary": {"totalCount":0,"count":0,"byType":[]},
      "documentSummary": {"count":0,"byType":[]},
      "changeSummary": {"statusCount":0,"amountCount":0,"latest":null},
      "id":"po-1","orderNo":"PO/20261229-0001","purchaseType":"SALES_LINKED","productMode":"CATALOG",
      "salesOrderNo":null,"customerName":null,
      "supplier":{"source":"DICTIONARY","value":"supplier-a","label":"供应商A","tone":"DEFAULT","known":true,"effectiveEnabled":true},
      "createdBy":{"id":"u1","displayName":"张三"},
      "lineSummary":{"lineCount":0,"totalQuantity":0,"previews":[]},
      "orderDate":"2026-12-29","currencyCode":"CNY",
      "purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"0.00","outstandingAmount":"2000.00",
      "orderStatus":"PENDING_REVIEW","fulfillmentStatus":"ORDERED","paymentStatus":"UNPAID",
      "shippingMarkText":null,"shippingMarks":[],
      "partCount":0,"shippedPartCount":0,"pendingPartCount":0,"warehouseReceivedPartCount":0,"pendingWarehousePartCount":0,
      "remark":null,"version":4,"createdAt":"2026-12-29T10:00:00Z","updatedAt":"2026-12-29T11:00:00Z",
      "amounts":{"lineSubtotalAmount":"2000.00","purchaseTotalAmount":"2000.00","depositDueAmount":"500.00","balanceDueAmount":"1500.00","paidAmount":"0.00","outstandingAmount":"2000.00"},
      "parts":[],"lines":[],"payments":[],"documents":[],"statusHistory":[],"amountRevisions":[]
    }
    """
}

private final class PurchaseOrderReviewTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}

private final class FakePurchaseOrdersReviewAPI: PurchaseOrdersReviewAPI, @unchecked Sendable {
    struct ListCall {
        let token: String
        let reviewView: PurchaseOrderReviewViewValue
        let keyword: String?
        let page: Int
        let pageSize: Int
    }

    var page: PurchaseOrderPageResponse?
    var counts: PurchaseOrderStatusCountsResponse?
    var detail: PurchaseOrderDetailResponse?
    var detailError: NetworkError?
    var context = PurchaseOrderReviewContextResponse(available: true, message: nil)
    var draftEnvelope = PurchaseOrderImageDraftEnvelopeResponse(draft: nil)
    var generatedDraft: PurchaseOrderImageDraftResponse?
    var imageData = Data()

    private(set) var lastReviewList: ListCall?
    private(set) var lastCountsKeyword: String?
    private(set) var lastDetailOrderID: String?
    private(set) var lastContextOrderID: String?
    private(set) var lastDraftOrderID: String?
    private(set) var lastDraftContentArgs: (orderID: String, draftID: String)?
    private(set) var lastPrepareMarks: (orderID: String, expectedVersion: Int)?
    private(set) var lastGenerateDraft: (orderID: String, expectedVersion: Int, regenerate: Bool)?
    private(set) var lastReview: (orderID: String, expectedVersion: Int, imageDraftID: String, reason: String?)?
    private(set) var lastReject: (orderID: String, expectedVersion: Int, reason: String)?

    func purchaseOrderReviewDetail(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderDetailResponse {
        lastDetailOrderID = orderID
        if let detailError { throw detailError }
        return try #require(detail)
    }

    func listPurchaseOrdersForReview(
        token: String,
        reviewView: PurchaseOrderReviewViewValue,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> PurchaseOrderPageResponse {
        lastReviewList = ListCall(
            token: token,
            reviewView: reviewView,
            keyword: keyword,
            page: page,
            pageSize: pageSize
        )
        return try #require(self.page)
    }

    func reviewStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> PurchaseOrderStatusCountsResponse {
        lastCountsKeyword = keyword
        return try #require(counts)
    }

    func purchaseOrderReviewContext(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderReviewContextResponse {
        lastContextOrderID = orderID
        return context
    }

    func preparePurchaseOrderReviewShippingMarks(
        token: String,
        orderID: String,
        expectedVersion: Int
    ) async throws -> PurchaseOrderDetailResponse {
        lastPrepareMarks = (orderID, expectedVersion)
        return try #require(detail)
    }

    func generatePurchaseOrderImageDraft(
        token: String,
        orderID: String,
        expectedVersion: Int,
        regenerate: Bool
    ) async throws -> PurchaseOrderImageDraftResponse {
        lastGenerateDraft = (orderID, expectedVersion, regenerate)
        return try #require(generatedDraft)
    }

    func purchaseOrderImageDraft(
        token: String,
        orderID: String
    ) async throws -> PurchaseOrderImageDraftEnvelopeResponse {
        lastDraftOrderID = orderID
        return draftEnvelope
    }

    func purchaseOrderImageDraftContent(
        token: String,
        orderID: String,
        draftID: String
    ) async throws -> Data {
        lastDraftContentArgs = (orderID, draftID)
        return imageData
    }

    func reviewPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        imageDraftID: String,
        reason: String?
    ) async throws -> PurchaseOrderDetailResponse {
        lastReview = (orderID, expectedVersion, imageDraftID, reason)
        return try #require(detail)
    }

    func rejectPurchaseOrder(
        token: String,
        orderID: String,
        expectedVersion: Int,
        reason: String
    ) async throws -> PurchaseOrderDetailResponse {
        lastReject = (orderID, expectedVersion, reason)
        return try #require(detail)
    }
}
