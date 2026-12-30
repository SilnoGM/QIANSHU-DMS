import Foundation
import InvoiceRequests
import Networking

/// 开票申请测试记录工厂。
func invoiceTestRecord(
    id: String = "ir-1",
    version: Int = 1,
    invoiceNo: String = "INV/20261201-0001",
    status: InvoiceRequestStatus = .pendingReview,
    latestReturnReason: String? = nil,
    salesOrderID: String? = "so-1",
    salesOrderNo: String? = "SO/1",
    documentMediaAssetID: String? = nil,
    settleAmountCNY: String? = nil
) -> InvoiceRequestRecord {
    InvoiceRequestRecord(
        id: id,
        version: version,
        invoiceNo: invoiceNo,
        status: status,
        buyerName: "测试公司",
        buyerTaxID: "12345678",
        salesOrderID: salesOrderID,
        salesOrderNo: salesOrderNo,
        salesOrderCustomerName: salesOrderID == nil ? nil : "客户甲",
        salesOrderStatus: salesOrderID == nil ? nil : "CONFIRMED",
        salesAmount: "200",
        taxAmount: "10",
        totalAmount: "210",
        lineCount: 1,
        lineSummary: "设备",
        invoiceRemark: "发票备注",
        internalRemark: "内部备注",
        creatorUserID: "u-1",
        creatorName: "张三",
        creatorAvatarURL: nil,
        submittedOnBehalfByUserID: nil,
        submittedOnBehalfByName: nil,
        submittedAt: "2026-12-01T08:00:00.000Z",
        lastSubmittedAt: "2026-12-01T08:00:00.000Z",
        notifiedAt: status == .notified || status == .issued || status == .settled ? "2026-12-02T08:00:00.000Z" : nil,
        returnedAt: status == .returned ? "2026-12-02T09:00:00.000Z" : nil,
        latestReturnReason: latestReturnReason,
        documentUploadedAt: documentMediaAssetID == nil ? nil : "2026-12-03T08:00:00.000Z",
        settleableAt: documentMediaAssetID == nil ? nil : "2026-12-08T08:00:00.000Z",
        settledAt: settleAmountCNY == nil ? nil : "2026-12-09T08:00:00.000Z",
        settleAmountCNY: settleAmountCNY,
        cancelledAt: nil,
        cancelReason: nil,
        documentMediaAssetID: documentMediaAssetID,
        recipientName: "陈先生",
        recipientPhone: "0912345678",
        recipientAddress: "测试地址"
    )
}

/// 开票申请详情工厂。
func invoiceTestDetail(
    record: InvoiceRequestRecord = invoiceTestRecord(),
    lines: [InvoiceRequestLine] = [
        InvoiceRequestLine(lineNo: 1, productName: "设备", quantity: 2, unitPrice: "100", amount: "200"),
    ],
    history: [InvoiceRequestHistoryEntry] = [],
    document: InvoiceRequestDocument? = nil,
    duplicateSuspected: Bool = false,
    duplicateSuspects: [InvoiceRequestDuplicateSuspect] = [],
    foreignUnitsPerCNYSnapshot: String? = nil
) -> InvoiceRequestDetail {
    InvoiceRequestDetail(
        record: record,
        lines: lines,
        history: history,
        document: document,
        duplicateSuspected: duplicateSuspected,
        duplicateSuspects: duplicateSuspects,
        foreignUnitsPerCNYSnapshot: foreignUnitsPerCNYSnapshot,
        exchangeRateVersionSnapshot: nil,
        rateCapturedAt: nil,
        fundPostingBatchID: nil
    )
}

/// 可直接挂载同步/异步闭包的开票申请服务替身。
final class FakeInvoiceRequestsServing: InvoiceRequestsServing, @unchecked Sendable {
    var listHandler: ((InvoiceRequestQuery) async throws -> InvoiceRequestPage)?
    var statusCountsHandler: ((InvoiceRequestStatusQuery) async throws -> InvoiceRequestStatusCounts)?
    var detailHandler: ((String) async throws -> InvoiceRequestDetail)?
    var documentHandler: ((String, InvoiceRequestDocumentVariant) async throws -> Data)?
    var exchangeRateHandler: (() async throws -> String?)?
    var createHandler: ((InvoiceRequestSubmission, String) async throws -> InvoiceRequestMutationResult)?
    var resubmitHandler: ((String, InvoiceRequestSubmission, Int) async throws -> InvoiceRequestMutationResult)?
    var linkHandler: ((String, String?, Int) async throws -> InvoiceRequestMutationResult)?

    private(set) var listQueries: [InvoiceRequestQuery] = []
    private(set) var statusCountsQueries: [InvoiceRequestStatusQuery] = []
    private(set) var detailIDs: [String] = []
    private(set) var documentCalls: [(String, InvoiceRequestDocumentVariant)] = []
    private(set) var exchangeRateCallCount = 0
    private(set) var createCalls: [(submission: InvoiceRequestSubmission, requestKey: String)] = []
    private(set) var resubmitCalls: [(id: String, submission: InvoiceRequestSubmission, expectedVersion: Int)] = []
    private(set) var linkCalls: [(id: String, salesOrderID: String?, expectedVersion: Int)] = []

    func list(query: InvoiceRequestQuery) async throws -> InvoiceRequestPage {
        listQueries.append(query)
        return try await listHandler?(query) ?? InvoiceRequestPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }

    func statusCounts(query: InvoiceRequestStatusQuery) async throws -> InvoiceRequestStatusCounts {
        statusCountsQueries.append(query)
        return try await statusCountsHandler?(query) ?? InvoiceRequestStatusCounts(counts: [:])
    }

    func detail(id: String) async throws -> InvoiceRequestDetail {
        detailIDs.append(id)
        if let detailHandler {
            return try await detailHandler(id)
        }
        return invoiceTestDetail(record: invoiceTestRecord(id: id))
    }

    func documentData(id: String, variant: InvoiceRequestDocumentVariant) async throws -> Data {
        documentCalls.append((id, variant))
        return try await documentHandler?(id, variant) ?? Data()
    }

    func currentTWDExchangeRate() async throws -> String? {
        exchangeRateCallCount += 1
        return try await exchangeRateHandler?()
    }

    func create(
        input: InvoiceRequestSubmission,
        requestKey: String
    ) async throws -> InvoiceRequestMutationResult {
        createCalls.append((input, requestKey))
        if let createHandler {
            return try await createHandler(input, requestKey)
        }
        return InvoiceRequestMutationResult(id: "ir-new", invoiceNo: "INV/NEW", status: .pendingReview, version: 1)
    }

    func resubmit(
        id: String,
        input: InvoiceRequestSubmission,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult {
        resubmitCalls.append((id, input, expectedVersion))
        if let resubmitHandler {
            return try await resubmitHandler(id, input, expectedVersion)
        }
        return InvoiceRequestMutationResult(id: id, invoiceNo: "INV/1", status: .pendingReview, version: expectedVersion + 1)
    }

    func linkSalesOrder(
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult {
        linkCalls.append((id, salesOrderID, expectedVersion))
        if let linkHandler {
            return try await linkHandler(id, salesOrderID, expectedVersion)
        }
        return InvoiceRequestMutationResult(id: id, invoiceNo: "INV/1", status: .issued, version: expectedVersion + 1)
    }
}
