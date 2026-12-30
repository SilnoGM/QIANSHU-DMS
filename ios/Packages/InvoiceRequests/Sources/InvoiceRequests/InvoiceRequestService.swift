import Auth
import Foundation
import Networking

/// 开票申请领域错误：统一网络、登录状态、数据映射与未配置错误。
public enum InvoiceRequestError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage
    case notConfigured

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示的文案；优先展示服务端返回的中文业务提示。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            let message = response.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
            return response.statusCode == 403 ? "当前账号没有执行该操作的权限" : "操作失败，请稍后重试"
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        case .notConfigured:
            return "开票申请服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 开票申请不存在或不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 当前账号缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 状态/版本/业务规则冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 是否为提交/重提命中的疑似重复申请（409）。
    public var isDuplicateSuspected: Bool {
        apiError?.statusCode == 409
            && apiError?.code == "INVOICE_REQUEST_DUPLICATE_SUSPECTED"
    }

    /// 从结构化字段错误解析疑似重复申请（单号 ｜ 状态 ｜ 日期）。
    public var duplicateSuspects: [InvoiceRequestDuplicateSuspectItem] {
        guard let fieldErrors = apiError?.fieldErrors else { return [] }
        return InvoiceRequestLogic.parseDuplicateSuspects(fieldErrors: fieldErrors)
    }

    /// 写操作是否结果未知（传输失败、响应解码失败或服务端 5xx）。
    public var isOutcomeUnknown: Bool {
        switch self {
        case .network(.transport), .network(.decoding):
            return true
        case .network(.api(let response)):
            return response.statusCode >= 500
        default:
            return false
        }
    }
}

/// 开票申请服务协议：列表、计数、详情、照片、汇率与新建/重提/关联销售单。
public protocol InvoiceRequestsServing: Sendable {
    /// 分页查询开票申请列表。
    func list(query: InvoiceRequestQuery) async throws -> InvoiceRequestPage
    /// 查询状态计数（仅关键词生效）。
    func statusCounts(query: InvoiceRequestStatusQuery) async throws -> InvoiceRequestStatusCounts
    /// 读取开票申请详情。
    func detail(id: String) async throws -> InvoiceRequestDetail
    /// 读取发票照片字节。
    func documentData(id: String, variant: InvoiceRequestDocumentVariant) async throws -> Data
    /// 读取台币当前汇率（1 人民币 = 多少台币）；未配置返回 nil。
    func currentTWDExchangeRate() async throws -> String?
    /// 创建开票申请。
    func create(
        input: InvoiceRequestSubmission,
        requestKey: String
    ) async throws -> InvoiceRequestMutationResult
    /// 重新提交已退回的开票申请。
    func resubmit(
        id: String,
        input: InvoiceRequestSubmission,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult
    /// 关联/清空开票申请销售单。
    func linkSalesOrder(
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult
}

/// 开票申请服务实现：token 读取、DTO 映射与错误归一化。
public struct InvoiceRequestService: InvoiceRequestsServing, Sendable {
    let api: any InvoiceRequestsAPI
    let tokenStore: any TokenStoring

    public init(api: any InvoiceRequestsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func list(query: InvoiceRequestQuery) async throws -> InvoiceRequestPage {
        try await perform { token in
            let response = try await api.listInvoiceRequests(
                token: token,
                status: query.status.flatMap { InvoiceRequestStatusValue(rawValue: $0.rawValue) },
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            return InvoiceRequestPage(
                items: response.items.map(Self.mapRecord),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total)
            )
        }
    }

    public func statusCounts(query: InvoiceRequestStatusQuery) async throws -> InvoiceRequestStatusCounts {
        try await perform { token in
            let response = try await api.invoiceRequestStatusCounts(token: token, keyword: query.keyword)
            var counts: [InvoiceRequestStatusTab: Int] = [:]
            for item in response.statuses {
                guard let tab = InvoiceRequestStatusTab(rawValue: item.value.rawValue) else { continue }
                counts[tab] = Int(item.count)
            }
            return InvoiceRequestStatusCounts(
                counts: counts,
                issuedWaiting: response.issuedWaiting,
                issuedSettleable: response.issuedSettleable
            )
        }
    }

    public func detail(id: String) async throws -> InvoiceRequestDetail {
        try await perform { token in
            let response = try await api.invoiceRequestDetail(token: token, id: id)
            return Self.mapDetail(response)
        }
    }

    public func documentData(id: String, variant: InvoiceRequestDocumentVariant) async throws -> Data {
        try await perform { token in
            try await api.invoiceRequestDocumentData(
                token: token,
                id: id,
                variant: variant == .thumb ? .thumb : nil
            )
        }
    }

    public func currentTWDExchangeRate() async throws -> String? {
        try await perform { token in
            let response = try await api.listExchangeRates(token: token, page: 1, pageSize: 100)
            return response.items.first { item in
                item.currency.code == "TWD"
            }?.currentRate?.value1.foreignUnitsPerCny
        }
    }

    public func create(
        input submission: InvoiceRequestSubmission,
        requestKey: String
    ) async throws -> InvoiceRequestMutationResult {
        try await perform { token in
            let ack = try await api.createInvoiceRequest(
                token: token,
                input: Self.mapSubmission(submission),
                requestKey: requestKey
            )
            return try Self.mapMutationResult(ack)
        }
    }

    public func resubmit(
        id: String,
        input submission: InvoiceRequestSubmission,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult {
        try await perform { token in
            let ack = try await api.resubmitInvoiceRequest(
                token: token,
                id: id,
                input: Self.mapSubmission(submission),
                expectedVersion: expectedVersion
            )
            return try Self.mapMutationResult(ack)
        }
    }

    public func linkSalesOrder(
        id: String,
        salesOrderID: String?,
        expectedVersion: Int
    ) async throws -> InvoiceRequestMutationResult {
        try await perform { token in
            let ack = try await api.linkInvoiceRequestSalesOrder(
                token: token,
                id: id,
                salesOrderID: salesOrderID,
                expectedVersion: expectedVersion
            )
            return try Self.mapMutationResult(ack)
        }
    }

    // MARK: - DTO 映射

    private static func mapSubmission(_ submission: InvoiceRequestSubmission) -> InvoiceRequestFormInput {
        InvoiceRequestFormInput(
            buyerName: submission.buyerName,
            buyerTaxID: submission.buyerTaxID,
            invoiceRemark: submission.invoiceRemark,
            internalRemark: submission.internalRemark,
            salesOrderID: submission.salesOrderID,
            recipientName: submission.recipientName,
            recipientPhone: submission.recipientPhone,
            recipientAddress: submission.recipientAddress,
            lines: submission.lines.map {
                InvoiceRequestLineInput(
                    productName: $0.productName,
                    quantity: $0.quantity,
                    unitPrice: $0.unitPrice
                )
            },
            totalAmount: submission.totalAmount,
            duplicateAcknowledged: submission.duplicateAcknowledged
        )
    }

    private static func mapMutationResult(
        _ ack: InvoiceRequestMutationAck
    ) throws -> InvoiceRequestMutationResult {
        guard let status = InvoiceRequestStatus(rawValue: ack.status) else {
            throw NetworkError.decoding
        }
        return InvoiceRequestMutationResult(
            id: ack.id,
            invoiceNo: ack.invoiceNo,
            status: status,
            version: ack.version
        )
    }

    private static func mapRecord(_ dto: Components.Schemas.InvoiceRequestListItemDto) -> InvoiceRequestRecord {
        makeRecord(
            id: dto.id,
            version: dto.version,
            invoiceNo: dto.invoiceNo,
            status: mapStatus(dto.status.rawValue),
            buyerName: dto.buyerName,
            buyerTaxID: dto.buyerTaxId,
            salesOrderID: dto.salesOrderId,
            salesOrderNo: dto.salesOrderNo,
            salesOrderCustomerName: dto.salesOrderCustomerName,
            salesOrderStatus: dto.salesOrderStatus,
            salesAmount: dto.salesAmount,
            taxAmount: dto.taxAmount,
            totalAmount: dto.totalAmount,
            lineCount: Int(dto.lineCount),
            lineSummary: dto.lineSummary,
            invoiceRemark: dto.invoiceRemark,
            internalRemark: dto.internalRemark,
            creatorUserID: dto.creatorUserId,
            creatorName: dto.creatorName,
            creatorAvatarURL: dto.creatorAvatarUrl,
            submittedOnBehalfByUserID: dto.submittedOnBehalfByUserId,
            submittedOnBehalfByName: dto.submittedOnBehalfByName,
            submittedAt: dto.submittedAt,
            lastSubmittedAt: dto.lastSubmittedAt,
            notifiedAt: dto.notifiedAt,
            returnedAt: dto.returnedAt,
            latestReturnReason: dto.latestReturnReason,
            documentUploadedAt: dto.documentUploadedAt,
            settleableAt: dto.settleableAt,
            settledAt: dto.settledAt,
            settleAmountCNY: dto.settleAmountCny,
            cancelledAt: dto.cancelledAt,
            cancelReason: dto.cancelReason,
            documentMediaAssetID: dto.documentMediaAssetId,
            recipientName: dto.recipientName,
            recipientPhone: dto.recipientPhone,
            recipientAddress: dto.recipientAddress
        )
    }

    private static func mapRecord(_ dto: InvoiceRequestDetailResponse) -> InvoiceRequestRecord {
        makeRecord(
            id: dto.id,
            version: dto.version,
            invoiceNo: dto.invoiceNo,
            status: mapStatus(dto.status.rawValue),
            buyerName: dto.buyerName,
            buyerTaxID: dto.buyerTaxId,
            salesOrderID: dto.salesOrderId,
            salesOrderNo: dto.salesOrderNo,
            salesOrderCustomerName: dto.salesOrderCustomerName,
            salesOrderStatus: dto.salesOrderStatus,
            salesAmount: dto.salesAmount,
            taxAmount: dto.taxAmount,
            totalAmount: dto.totalAmount,
            lineCount: Int(dto.lineCount),
            lineSummary: dto.lineSummary,
            invoiceRemark: dto.invoiceRemark,
            internalRemark: dto.internalRemark,
            creatorUserID: dto.creatorUserId,
            creatorName: dto.creatorName,
            creatorAvatarURL: dto.creatorAvatarUrl,
            submittedOnBehalfByUserID: dto.submittedOnBehalfByUserId,
            submittedOnBehalfByName: dto.submittedOnBehalfByName,
            submittedAt: dto.submittedAt,
            lastSubmittedAt: dto.lastSubmittedAt,
            notifiedAt: dto.notifiedAt,
            returnedAt: dto.returnedAt,
            latestReturnReason: dto.latestReturnReason,
            documentUploadedAt: dto.documentUploadedAt,
            settleableAt: dto.settleableAt,
            settledAt: dto.settledAt,
            settleAmountCNY: dto.settleAmountCny,
            cancelledAt: dto.cancelledAt,
            cancelReason: dto.cancelReason,
            documentMediaAssetID: dto.documentMediaAssetId,
            recipientName: dto.recipientName,
            recipientPhone: dto.recipientPhone,
            recipientAddress: dto.recipientAddress
        )
    }

    private static func makeRecord(
        id: String,
        version: Int,
        invoiceNo: String,
        status: InvoiceRequestStatus,
        buyerName: String,
        buyerTaxID: String,
        salesOrderID: String?,
        salesOrderNo: String?,
        salesOrderCustomerName: String?,
        salesOrderStatus: String?,
        salesAmount: String,
        taxAmount: String,
        totalAmount: String,
        lineCount: Int,
        lineSummary: String?,
        invoiceRemark: String?,
        internalRemark: String?,
        creatorUserID: String,
        creatorName: String,
        creatorAvatarURL: String?,
        submittedOnBehalfByUserID: String?,
        submittedOnBehalfByName: String?,
        submittedAt: String,
        lastSubmittedAt: String,
        notifiedAt: String?,
        returnedAt: String?,
        latestReturnReason: String?,
        documentUploadedAt: String?,
        settleableAt: String?,
        settledAt: String?,
        settleAmountCNY: String?,
        cancelledAt: String?,
        cancelReason: String?,
        documentMediaAssetID: String?,
        recipientName: String,
        recipientPhone: String,
        recipientAddress: String
    ) -> InvoiceRequestRecord {
        InvoiceRequestRecord(
            id: id,
            version: version,
            invoiceNo: invoiceNo,
            status: status,
            buyerName: buyerName,
            buyerTaxID: buyerTaxID,
            salesOrderID: salesOrderID,
            salesOrderNo: salesOrderNo,
            salesOrderCustomerName: salesOrderCustomerName,
            salesOrderStatus: salesOrderStatus,
            salesAmount: salesAmount,
            taxAmount: taxAmount,
            totalAmount: totalAmount,
            lineCount: lineCount,
            lineSummary: lineSummary,
            invoiceRemark: invoiceRemark,
            internalRemark: internalRemark,
            creatorUserID: creatorUserID,
            creatorName: creatorName,
            creatorAvatarURL: creatorAvatarURL,
            submittedOnBehalfByUserID: submittedOnBehalfByUserID,
            submittedOnBehalfByName: submittedOnBehalfByName,
            submittedAt: submittedAt,
            lastSubmittedAt: lastSubmittedAt,
            notifiedAt: notifiedAt,
            returnedAt: returnedAt,
            latestReturnReason: latestReturnReason,
            documentUploadedAt: documentUploadedAt,
            settleableAt: settleableAt,
            settledAt: settledAt,
            settleAmountCNY: settleAmountCNY,
            cancelledAt: cancelledAt,
            cancelReason: cancelReason,
            documentMediaAssetID: documentMediaAssetID,
            recipientName: recipientName,
            recipientPhone: recipientPhone,
            recipientAddress: recipientAddress
        )
    }

    private static func mapDetail(_ dto: InvoiceRequestDetailResponse) -> InvoiceRequestDetail {
        let document = dto.document.map { payload in
            InvoiceRequestDocument(
                mediaAssetID: payload.value1.mediaAssetId,
                fileName: payload.value1.fileName,
                uploadedAt: payload.value1.uploadedAt
            )
        } ?? dto.documentMediaAssetId.flatMap { mediaAssetID in
            dto.documentUploadedAt.map {
                InvoiceRequestDocument(
                    mediaAssetID: mediaAssetID,
                    fileName: "",
                    uploadedAt: $0
                )
            }
        }
        return InvoiceRequestDetail(
            record: mapRecord(dto),
            lines: dto.lines.map {
                InvoiceRequestLine(
                    lineNo: Int($0.lineNo),
                    productName: $0.productName,
                    quantity: Int($0.quantity),
                    unitPrice: $0.unitPrice,
                    amount: $0.amount
                )
            },
            history: dto.history.map {
                InvoiceRequestHistoryEntry(
                    action: $0.action,
                    fromStatus: $0.fromStatus.flatMap { InvoiceRequestStatus(rawValue: $0) },
                    toStatus: mapStatus($0.toStatus),
                    reason: $0.reason,
                    actorUserID: $0.actorUserId,
                    actorName: $0.actorName,
                    actorAvatarURL: $0.actorAvatarUrl,
                    actingForUserID: $0.actingForUserId,
                    actingForName: $0.actingForName,
                    occurredAt: $0.occurredAt
                )
            },
            document: document,
            duplicateSuspected: dto.duplicateSuspected ?? false,
            duplicateSuspects: (dto.duplicateSuspects ?? []).map {
                InvoiceRequestDuplicateSuspect(
                    invoiceNo: $0.invoiceNo,
                    status: mapStatus($0.status.rawValue),
                    createdAt: $0.createdAt
                )
            },
            foreignUnitsPerCNYSnapshot: dto.foreignUnitsPerCnySnapshot,
            exchangeRateVersionSnapshot: dto.exchangeRateVersionSnapshot,
            rateCapturedAt: dto.rateCapturedAt,
            fundPostingBatchID: dto.fundPostingBatchId
        )
    }

    private static func mapStatus(_ rawValue: String) -> InvoiceRequestStatus {
        InvoiceRequestStatus(rawValue: rawValue) ?? .cancelled
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw InvoiceRequestError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as InvoiceRequestError {
            throw error
        }
        catch let error as NetworkError {
            throw InvoiceRequestError.network(error)
        }
        catch {
            throw InvoiceRequestError.storage
        }
    }
}
