import Auth
import Foundation
import Networking
import Testing
@testable import InvoiceRequests

@Suite("InvoiceRequestService")
struct InvoiceRequestServiceTests {
    private let tokenStore = InvoiceRequestTestTokenStore(token: "token-1")

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let value = try container.decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: value) {
                return date
            }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            if let date = plain.date(from: value) {
                return date
            }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid date")
        }
        return try decoder.decode(type, from: Data(json.utf8))
    }

    @Test
    func listMapsQueryAndRecordFields() async throws {
        let api = FakeInvoiceRequestsAPI()
        api.listResult = try decode(InvoiceRequestPageResponse.self, Self.pageJSON)
        let service = InvoiceRequestService(api: api, tokenStore: tokenStore)
        let page = try await service.list(query: InvoiceRequestQuery(
            page: 2,
            pageSize: 20,
            keyword: "INV",
            status: .returned
        ))
        let call = try #require(api.lastList)
        #expect(call.token == "token-1")
        #expect(call.status == .returned)
        #expect(call.keyword == "INV")
        #expect(call.page == 2)
        #expect(call.pageSize == 20)
        #expect(page.page == 2)
        #expect(page.pageSize == 20)
        #expect(page.total == 3)
        let record = try #require(page.items.first)
        #expect(record.id == "ir-1")
        #expect(record.version == 4)
        #expect(record.invoiceNo == "INV/20261201-0001")
        #expect(record.status == .returned)
        #expect(record.buyerName == "测试公司")
        #expect(record.buyerTaxID == "12345678")
        #expect(record.salesOrderID == "so-1")
        #expect(record.salesOrderNo == "SO/1")
        #expect(record.salesOrderCustomerName == "客户甲")
        #expect(record.salesOrderStatus == "CONFIRMED")
        #expect(record.salesAmount == "200")
        #expect(record.taxAmount == "10")
        #expect(record.totalAmount == "210")
        #expect(record.lineCount == 2)
        #expect(record.lineSummary == "设备 等 2 项")
        #expect(record.invoiceRemark == "发票备注")
        #expect(record.internalRemark == "内部备注")
        #expect(record.creatorUserID == "u-1")
        #expect(record.creatorName == "张三")
        #expect(record.creatorAvatarURL == "/api/profile/avatar")
        #expect(record.submittedAt == "2026-12-01T08:00:00.000Z")
        #expect(record.lastSubmittedAt == "2026-12-02T08:00:00.000Z")
        #expect(record.notifiedAt == nil)
        #expect(record.returnedAt == "2026-12-02T09:00:00.000Z")
        #expect(record.latestReturnReason == "金额有误")
        #expect(record.documentUploadedAt == nil)
        #expect(record.settleableAt == nil)
        #expect(record.settledAt == nil)
        #expect(record.settleAmountCNY == nil)
        #expect(record.cancelledAt == nil)
        #expect(record.cancelReason == nil)
        #expect(record.documentMediaAssetID == nil)
        #expect(!record.hasDocument)
        #expect(record.recipientName == "陈先生")
        #expect(record.recipientPhone == "0912345678")
        #expect(record.recipientAddress == "测试地址")
    }

    @Test
    func statusCountsMapsTabsAndIssuedCounters() async throws {
        let api = FakeInvoiceRequestsAPI()
        api.countsResult = try decode(InvoiceRequestStatusCountsResponse.self, Self.countsJSON)
        let service = InvoiceRequestService(api: api, tokenStore: tokenStore)
        let counts = try await service.statusCounts(query: InvoiceRequestStatusQuery(keyword: "INV"))
        let call = try #require(api.lastCounts)
        #expect(call.token == "token-1")
        #expect(call.keyword == "INV")
        #expect(counts.count(for: .all) == 10)
        #expect(counts.count(for: .pendingReview) == 2)
        #expect(counts.count(for: .returned) == 1)
        #expect(counts.count(for: .notified) == 1)
        #expect(counts.count(for: .issued) == 3)
        #expect(counts.count(for: .settled) == 2)
        #expect(counts.count(for: .cancelled) == 1)
        #expect(counts.issuedWaiting == 1)
        #expect(counts.issuedSettleable == 2)
    }

    @Test
    func detailMapsLinesHistoryDocumentDuplicatesAndSettleSnapshot() async throws {
        let api = FakeInvoiceRequestsAPI()
        api.detailResult = try decode(InvoiceRequestDetailResponse.self, Self.detailJSON)
        api.documentResult = Data([0xFF, 0xD8, 0xFF])
        api.exchangeRatesResult = try decode(ExchangeRatePageResponse.self, Self.exchangeRatesJSON)
        let service = InvoiceRequestService(api: api, tokenStore: tokenStore)

        let detail = try await service.detail(id: "ir-1")
        #expect(api.lastDetail == "ir-1")
        #expect(detail.record.status == .issued)
        #expect(detail.record.hasDocument)
        #expect(detail.record.settleAmountCNY == "123.00")
        #expect(detail.lines.count == 2)
        #expect(detail.lines[0] == InvoiceRequestLine(lineNo: 1, productName: "设备", quantity: 2, unitPrice: "100", amount: "200"))
        #expect(detail.history.count == 3)
        #expect(detail.history[0].action == "SUBMIT")
        #expect(detail.history[0].fromStatus == nil)
        #expect(detail.history[0].toStatus == .pendingReview)
        #expect(detail.history[0].transitionText == "开票审核中")
        #expect(detail.history[1].actionTitle == "审核并通知")
        #expect(detail.history[1].transitionText == "开票审核中 → 已通知开票")
        #expect(detail.history[1].reason == nil)
        #expect(detail.history[2].actionTitle == "上传发票照片")
        #expect(detail.latestActor(action: "NOTIFY")?.name == "财务")
        #expect(detail.latestActor(action: "SETTLE") == nil)
        #expect(detail.document == InvoiceRequestDocument(
            mediaAssetID: "media-1",
            fileName: "invoice.png",
            uploadedAt: "2026-12-03T08:00:00.000Z"
        ))
        #expect(detail.duplicateSuspected)
        #expect(detail.duplicateSuspects.count == 1)
        #expect(detail.duplicateSuspects[0].invoiceNo == "INV/20261201-0000")
        #expect(detail.duplicateSuspects[0].status == .issued)
        #expect(detail.foreignUnitsPerCNYSnapshot == "30.00")
        #expect(detail.exchangeRateVersionSnapshot == 2)
        #expect(detail.rateCapturedAt == "2026-12-04T08:00:00.000Z")

        _ = try await service.documentData(id: "ir-1", variant: .thumb)
        #expect(api.lastDocument?.variant == .thumb)
        _ = try await service.documentData(id: "ir-1", variant: .original)
        #expect(api.lastDocument?.variant == nil)

        let rate = try await service.currentTWDExchangeRate()
        #expect(rate == "30.00")
        #expect(api.lastExchangeRates?.page == 1)
        #expect(api.lastExchangeRates?.pageSize == 100)
    }

    @Test
    func mutationsMapSubmissionAndAck() async throws {
        let api = FakeInvoiceRequestsAPI()
        api.createAck = InvoiceRequestMutationAck(id: "ir-new", invoiceNo: "INV/NEW", status: "PENDING_REVIEW", version: 1)
        api.resubmitAck = InvoiceRequestMutationAck(id: "ir-1", invoiceNo: "INV/1", status: "PENDING_REVIEW", version: 5)
        api.linkAck = InvoiceRequestMutationAck(id: "ir-1", invoiceNo: "INV/1", status: "ISSUED", version: 6)
        let service = InvoiceRequestService(api: api, tokenStore: tokenStore)
        let submission = InvoiceRequestSubmission(
            buyerName: "测试公司",
            buyerTaxID: "12345678",
            invoiceRemark: nil,
            internalRemark: "内部",
            salesOrderID: "so-1",
            recipientName: "陈先生",
            recipientPhone: "0912345678",
            recipientAddress: "地址",
            lines: [InvoiceRequestLineSubmission(productName: "设备", quantity: 2, unitPrice: "100")],
            totalAmount: "210",
            duplicateAcknowledged: false
        )

        let created = try await service.create(input: submission, requestKey: "key-1")
        #expect(created == InvoiceRequestMutationResult(id: "ir-new", invoiceNo: "INV/NEW", status: .pendingReview, version: 1))
        let createCall = try #require(api.lastCreate)
        #expect(createCall.token == "token-1")
        #expect(createCall.requestKey == "key-1")
        #expect(createCall.input.buyerName == "测试公司")
        #expect(createCall.input.buyerTaxID == "12345678")
        #expect(createCall.input.lines == [InvoiceRequestLineInput(productName: "设备", quantity: 2, unitPrice: "100")])
        #expect(createCall.input.totalAmount == "210")

        let resubmitted = try await service.resubmit(id: "ir-1", input: submission, expectedVersion: 4)
        #expect(resubmitted.version == 5)
        #expect(api.lastResubmit?.id == "ir-1")
        #expect(api.lastResubmit?.expectedVersion == 4)
        #expect(api.lastResubmit?.input.lines.first?.quantity == 2)

        let linked = try await service.linkSalesOrder(id: "ir-1", salesOrderID: nil, expectedVersion: 5)
        #expect(linked.version == 6)
        #expect(api.lastLink?.salesOrderID == nil)
        #expect(api.lastLink?.expectedVersion == 5)
    }

    @Test
    func errorsWrapAndClassify() async throws {
        let api = FakeInvoiceRequestsAPI()
        let service = InvoiceRequestService(api: api, tokenStore: tokenStore)

        api.listError = .api(APIErrorResponse(statusCode: 401, code: "UNAUTHORIZED", message: "请登录", fieldErrors: [:]))
        await #expect(throws: InvoiceRequestError.self) {
            _ = try await service.list(query: InvoiceRequestQuery(page: 1, pageSize: 20, keyword: nil, status: nil))
        }

        api.detailError = .api(APIErrorResponse(
            statusCode: 409,
            code: "INVOICE_REQUEST_DUPLICATE_SUSPECTED",
            message: "存在疑似重复申请",
            fieldErrors: ["duplicateSuspects": ["INV/1 ｜ RETURNED ｜ 2026-12-01"]]
        ))
        do {
            _ = try await service.detail(id: "ir-1")
            Issue.record("expected error")
        }
        catch let error as InvoiceRequestError {
            #expect(error.isConflict)
            #expect(error.isDuplicateSuspected)
            #expect(error.userMessage == "存在疑似重复申请")
            #expect(error.duplicateSuspects == [InvoiceRequestDuplicateSuspectItem(
                invoiceNo: "INV/1",
                statusRaw: "RETURNED",
                date: "2026-12-01"
            )])
        }

        api.createError = .transport
        do {
            _ = try await service.create(input: makeSubmission(), requestKey: "k")
            Issue.record("expected error")
        }
        catch let error as InvoiceRequestError {
            #expect(error.isOutcomeUnknown)
            #expect(!error.isUnauthorized)
        }

        api.documentError = .api(APIErrorResponse(statusCode: 404, code: "INVOICE_REQUEST_NOT_FOUND", message: "开票申请不存在", fieldErrors: [:]))
        do {
            _ = try await service.documentData(id: "ir-1", variant: .original)
            Issue.record("expected error")
        }
        catch let error as InvoiceRequestError {
            #expect(error.isNotFound)
            #expect(error.apiError?.message == "开票申请不存在")
        }

        let missingTokenService = InvoiceRequestService(api: api, tokenStore: InvoiceRequestTestTokenStore(token: nil))
        do {
            _ = try await missingTokenService.detail(id: "ir-1")
            Issue.record("expected error")
        }
        catch let error as InvoiceRequestError {
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }
    }

    private func makeSubmission() -> InvoiceRequestSubmission {
        InvoiceRequestSubmission(
            buyerName: "公司",
            buyerTaxID: "00000000",
            invoiceRemark: nil,
            internalRemark: nil,
            salesOrderID: nil,
            recipientName: "陈",
            recipientPhone: "09",
            recipientAddress: "址",
            lines: [InvoiceRequestLineSubmission(productName: "品", quantity: 1, unitPrice: "1")],
            totalAmount: nil,
            duplicateAcknowledged: false
        )
    }

    private static let pageJSON = """
    {
      "items": [{
        "id": "ir-1",
        "version": 4,
        "invoiceNo": "INV/20261201-0001",
        "status": "RETURNED",
        "buyerName": "测试公司",
        "buyerTaxId": "12345678",
        "salesOrderId": "so-1",
        "salesOrderNo": "SO/1",
        "salesOrderCustomerName": "客户甲",
        "salesOrderStatus": "CONFIRMED",
        "salesAmount": "200",
        "taxAmount": "10",
        "totalAmount": "210",
        "lineCount": 2,
        "lineSummary": "设备 等 2 项",
        "invoiceRemark": "发票备注",
        "internalRemark": "内部备注",
        "creatorUserId": "u-1",
        "creatorName": "张三",
        "creatorAvatarUrl": "/api/profile/avatar",
        "submittedAt": "2026-12-01T08:00:00.000Z",
        "lastSubmittedAt": "2026-12-02T08:00:00.000Z",
        "returnedAt": "2026-12-02T09:00:00.000Z",
        "latestReturnReason": "金额有误",
        "recipientName": "陈先生",
        "recipientPhone": "0912345678",
        "recipientAddress": "测试地址"
      }],
      "total": 3,
      "page": 2,
      "pageSize": 20
    }
    """

    private static let countsJSON = """
    {
      "statuses": [
        {"value": "ALL", "count": 10},
        {"value": "PENDING_REVIEW", "count": 2},
        {"value": "RETURNED", "count": 1},
        {"value": "NOTIFIED", "count": 1},
        {"value": "ISSUED", "count": 3},
        {"value": "SETTLED", "count": 2},
        {"value": "CANCELLED", "count": 1}
      ],
      "issuedWaiting": 1,
      "issuedSettleable": 2
    }
    """

    private static let detailJSON = """
    {
      "id": "ir-1",
      "version": 3,
      "invoiceNo": "INV/20261201-0001",
      "status": "ISSUED",
      "buyerName": "测试公司",
      "buyerTaxId": "12345678",
      "salesOrderId": "so-1",
      "salesOrderNo": "SO/1",
      "salesOrderCustomerName": "客户甲",
      "salesOrderStatus": "CONFIRMED",
      "salesAmount": "200",
      "taxAmount": "10",
      "totalAmount": "210",
      "lineCount": 2,
      "lineSummary": "设备 等 2 项",
      "invoiceRemark": "发票备注",
      "internalRemark": "内部备注",
      "creatorUserId": "u-1",
      "creatorName": "张三",
      "creatorAvatarUrl": "/api/profile/avatar",
      "submittedAt": "2026-12-01T08:00:00.000Z",
      "lastSubmittedAt": "2026-12-01T08:00:00.000Z",
      "notifiedAt": "2026-12-02T08:00:00.000Z",
      "documentUploadedAt": "2026-12-03T08:00:00.000Z",
      "settleableAt": "2026-12-08T08:00:00.000Z",
      "settledAt": "2026-12-09T08:00:00.000Z",
      "settleAmountCny": "123.00",
      "documentMediaAssetId": "media-1",
      "recipientName": "陈先生",
      "recipientPhone": "0912345678",
      "recipientAddress": "测试地址",
      "duplicateSuspected": true,
      "duplicateSuspects": [{
        "invoiceNo": "INV/20261201-0000",
        "status": "ISSUED",
        "createdAt": "2026-11-30T08:00:00.000Z"
      }],
      "lines": [
        {"lineNo": 1, "productName": "设备", "quantity": 2, "unitPrice": "100", "amount": "200"},
        {"lineNo": 2, "productName": "配件", "quantity": 1, "unitPrice": "10", "amount": "10"}
      ],
      "history": [
        {"action": "SUBMIT", "toStatus": "PENDING_REVIEW", "actorUserId": "u-1", "actorName": "张三", "occurredAt": "2026-12-01T08:00:00.000Z"},
        {"action": "NOTIFY", "fromStatus": "PENDING_REVIEW", "toStatus": "NOTIFIED", "actorUserId": "u-2", "actorName": "财务", "occurredAt": "2026-12-02T08:00:00.000Z"},
        {"action": "UPLOAD_DOCUMENT", "fromStatus": "NOTIFIED", "toStatus": "ISSUED", "actorUserId": "u-2", "actorName": "财务", "occurredAt": "2026-12-03T08:00:00.000Z"}
      ],
      "document": {
        "mediaAssetId": "media-1",
        "fileName": "invoice.png",
        "uploadedAt": "2026-12-03T08:00:00.000Z"
      },
      "foreignUnitsPerCnySnapshot": "30.00",
      "exchangeRateVersionSnapshot": 2,
      "rateCapturedAt": "2026-12-04T08:00:00.000Z"
    }
    """

    private static let exchangeRatesJSON = """
    {
      "items": [{
        "currency": {
          "id": "cur-twd",
          "code": "TWD",
          "name": "新台币",
          "symbol": "NT$",
          "minorUnit": 2,
          "enabled": true,
          "isBase": false,
          "sortOrder": 2
        },
        "currentRate": {
          "id": "rate-1",
          "currencyId": "cur-twd",
          "foreignUnitsPerCny": "30.00",
          "version": 2,
          "createdAt": "2026-12-01T08:00:00.000Z",
          "updatedAt": "2026-12-01T08:00:00.000Z"
        }
      }],
      "page": 1,
      "pageSize": 100,
      "total": 1
    }
    """
}

private final class InvoiceRequestTestTokenStore: TokenStoring, @unchecked Sendable {
    private let token: String?

    init(token: String?) {
        self.token = token
    }

    func read() throws -> String? {
        token
    }

    func save(_ token: String) throws {}

    func delete() throws {}
}

private final class FakeInvoiceRequestsAPI: InvoiceRequestsAPI, @unchecked Sendable {
    var listResult: InvoiceRequestPageResponse?
    var countsResult: InvoiceRequestStatusCountsResponse?
    var detailResult: InvoiceRequestDetailResponse?
    var documentResult = Data()
    var exchangeRatesResult: ExchangeRatePageResponse?
    var createAck = InvoiceRequestMutationAck(id: "ir-1", invoiceNo: "INV/1", status: "PENDING_REVIEW", version: 1)
    var resubmitAck = InvoiceRequestMutationAck(id: "ir-1", invoiceNo: "INV/1", status: "PENDING_REVIEW", version: 2)
    var linkAck = InvoiceRequestMutationAck(id: "ir-1", invoiceNo: "INV/1", status: "ISSUED", version: 3)

    var listError: NetworkError?
    var countsError: NetworkError?
    var detailError: NetworkError?
    var documentError: NetworkError?
    var exchangeRatesError: NetworkError?
    var createError: NetworkError?
    var resubmitError: NetworkError?
    var linkError: NetworkError?

    private(set) var lastList: (token: String, status: InvoiceRequestStatusValue?, keyword: String?, page: Int, pageSize: Int)?
    private(set) var lastCounts: (token: String, keyword: String?)?
    private(set) var lastDetail: String?
    private(set) var lastDocument: (token: String, id: String, variant: InvoiceRequestDocumentVariantValue?)?
    private(set) var lastExchangeRates: (token: String, page: Int, pageSize: Int)?
    private(set) var lastCreate: (token: String, input: InvoiceRequestFormInput, requestKey: String)?
    private(set) var lastResubmit: (token: String, id: String, input: InvoiceRequestFormInput, expectedVersion: Int)?
    private(set) var lastLink: (token: String, id: String, salesOrderID: String?, expectedVersion: Int)?

    func listInvoiceRequests(
        token: String,
        status: InvoiceRequestStatusValue?,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> InvoiceRequestPageResponse {
        lastList = (token, status, keyword, page, pageSize)
        if let listError { throw listError }
        return try #require(listResult)
    }

    func invoiceRequestStatusCounts(
        token: String,
        keyword: String?
    ) async throws -> InvoiceRequestStatusCountsResponse {
        lastCounts = (token, keyword)
        if let countsError { throw countsError }
        return try #require(countsResult)
    }

    func invoiceRequestDetail(token: String, id: String) async throws -> InvoiceRequestDetailResponse {
        lastDetail = id
        if let detailError { throw detailError }
        return try #require(detailResult)
    }

    func invoiceRequestDocumentData(
        token: String,
        id: String,
        variant: InvoiceRequestDocumentVariantValue?
    ) async throws -> Data {
        lastDocument = (token, id, variant)
        if let documentError { throw documentError }
        return documentResult
    }

    func createInvoiceRequest(
        token: String,
        input: InvoiceRequestFormInput,
        requestKey: String
    ) async throws -> InvoiceRequestMutationAck {
        lastCreate = (token, input, requestKey)
        if let createError { throw createError }
        return createAck
    }

    func resubmitInvoiceRequest(
        token: String,
        id: String,
        input: InvoiceRequestFormInput,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck {
        lastResubmit = (token, id, input, expectedVersion)
        if let resubmitError { throw resubmitError }
        return resubmitAck
    }

    func linkInvoiceRequestSalesOrder(
        token: String,
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationAck {
        lastLink = (token, id, salesOrderID, expectedVersion)
        if let linkError { throw linkError }
        return linkAck
    }

    func listExchangeRates(token: String, page: Int, pageSize: Int) async throws -> ExchangeRatePageResponse {
        lastExchangeRates = (token, page, pageSize)
        if let exchangeRatesError { throw exchangeRatesError }
        return try #require(exchangeRatesResult)
    }
}
