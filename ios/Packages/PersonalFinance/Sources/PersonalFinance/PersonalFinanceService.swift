import Auth
import Foundation
import Networking

/// 个人财务领域错误：统一网络、登录状态、权限、未配置与存储错误。
public enum PersonalFinanceError: Error, Sendable, Equatable {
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

    /// 可直接展示的文案；优先展示服务端中文业务提示。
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
            return "个人财务服务暂不可用，请稍后重试"
        }
    }

    /// 是否登录失效。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken: true
        default: apiError?.statusCode == 401
        }
    }

    /// 提款申请不存在或不可见（404）。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 缺少操作权限（403）。
    public var isForbidden: Bool {
        apiError?.statusCode == 403
    }

    /// 状态/幂等冲突（409）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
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

/// 个人财务服务协议：本人账户、本人流水、提款列表/详情/付款截图与提款申请创建。
public protocol PersonalFinanceServing: Sendable {
    /// 查询我的资金账户；未开户返回 nil。
    func account() async throws -> FundAccount?
    /// 查询我的资金流水。
    func transactions(query: FundTransactionQuery) async throws -> FundTransactionPage
    /// 查询我的提款申请列表。
    func withdrawals(query: FundWithdrawalQuery) async throws -> FundWithdrawalPage
    /// 查询我的提款申请详情。
    func withdrawalDetail(id: String) async throws -> FundWithdrawal
    /// 读取我的提款申请付款截图。
    func withdrawalProofData(id: String) async throws -> Data
    /// 创建提款申请（调用方冻结金额与幂等键，结果未知时复用同一请求）。
    func createWithdrawal(amount: String, requestKey: String) async throws -> FundWithdrawalMutationResult
}

/// 个人财务服务实现：token 读取、DTO 映射与错误归一化。
public struct PersonalFinanceService: PersonalFinanceServing, Sendable {
    let api: any FundAccountsAPI
    let tokenStore: any TokenStoring

    public init(api: any FundAccountsAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func account() async throws -> FundAccount? {
        try await perform { token in
            let response = try await api.getSelfFundAccount(token: token)
            return response.account.map { Self.mapAccount($0.value1) }
        }
    }

    public func transactions(query: FundTransactionQuery) async throws -> FundTransactionPage {
        try await perform { token in
            let response = try await api.listSelfFundTransactions(
                token: token,
                keyword: query.keyword,
                page: query.page,
                pageSize: query.pageSize
            )
            return FundTransactionPage(
                items: response.items.map(Self.mapTransaction),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total)
            )
        }
    }

    public func withdrawals(query: FundWithdrawalQuery) async throws -> FundWithdrawalPage {
        try await perform { token in
            let response = try await api.listSelfFundWithdrawals(
                token: token,
                status: query.statusFilter.status.map { value in
                    FundWithdrawalStatusFilterValue(rawValue: value.rawValue) ?? .all
                },
                page: query.page,
                pageSize: query.pageSize
            )
            var counts: [FundWithdrawalStatus: Int] = [:]
            for item in response.statusCounts {
                guard let status = FundWithdrawalStatus(rawValue: item.status.rawValue) else { continue }
                counts[status] = item.count
            }
            return FundWithdrawalPage(
                items: response.items.map(Self.mapWithdrawal),
                page: Int(response.page),
                pageSize: Int(response.pageSize),
                total: Int(response.total),
                statusCounts: FundWithdrawalStatusCounts(counts: counts)
            )
        }
    }

    public func withdrawalDetail(id: String) async throws -> FundWithdrawal {
        try await perform { token in
            let response = try await api.getSelfFundWithdrawal(token: token, id: id)
            return Self.mapWithdrawal(response)
        }
    }

    public func withdrawalProofData(id: String) async throws -> Data {
        try await perform { token in
            try await api.fundWithdrawalPaymentProofData(token: token, id: id)
        }
    }

    public func createWithdrawal(amount: String, requestKey: String) async throws -> FundWithdrawalMutationResult {
        try await perform { token in
            let ack = try await api.createFundWithdrawal(
                token: token,
                amount: amount,
                requestKey: requestKey
            )
            guard let status = FundWithdrawalStatus(rawValue: ack.status) else {
                throw NetworkError.decoding
            }
            return FundWithdrawalMutationResult(
                id: ack.id,
                withdrawalNo: ack.withdrawalNo,
                status: status
            )
        }
    }

    // MARK: - DTO 映射

    private static func mapAccount(_ dto: Components.Schemas.FundSelfAccountDto) -> FundAccount {
        FundAccount(
            id: dto.id,
            currency: dto.currency.rawValue,
            balance: dto.balance,
            createdAt: dto.createdAt,
            updatedAt: dto.updatedAt
        )
    }

    private static func mapTransaction(_ dto: Components.Schemas.FundSelfTransactionDto) -> FundTransaction {
        FundTransaction(
            entryID: dto.entryId,
            batchNo: dto.batchNo,
            batchKind: FundPostingBatchKind(rawValue: dto.batchKind.rawValue) ?? .business,
            postingTypeID: dto.postingTypeId,
            postingTypeName: dto.postingTypeName,
            businessCategory: FundBusinessCategory(rawValue: dto.businessCategory.rawValue) ?? .neutral,
            businessSourceName: dto.businessSourceName,
            direction: FundTransactionDirection(rawValue: dto.direction.rawValue) ?? .credit,
            amount: dto.amount,
            balanceBefore: dto.balanceBefore,
            balanceAfter: dto.balanceAfter,
            accountSequence: dto.accountSequence,
            businessAmount: dto.businessAmount,
            userShareRateSnapshot: dto.userShareRateSnapshot,
            businessNo: dto.businessNo,
            summary: dto.summary,
            businessOccurredAt: dto.businessOccurredAt,
            reversalStatus: FundTransactionReversalStatus(rawValue: dto.reversalStatus.rawValue) ?? .none,
            postedAt: dto.postedAt,
            source: dto.source.map { mapSource($0.value1) }
        )
    }

    private static func mapSource(_ dto: Components.Schemas.FundTransactionSourceDto) -> FundTransactionSource {
        FundTransactionSource(
            kind: dto.kind.rawValue,
            headline: dto.headline,
            subjectName: dto.subjectName,
            actionLabel: dto.actionLabel,
            customerName: dto.customerName,
            supplierName: dto.supplierName,
            documentNo: dto.documentNo,
            details: dto.details.map {
                FundTransactionSourceDetail(label: $0.label, value: $0.value)
            },
            resolved: dto.resolved
        )
    }

    private static func mapWithdrawal(_ dto: FundWithdrawalResponse) -> FundWithdrawal {
        FundWithdrawal(
            id: dto.id,
            version: dto.version,
            withdrawalNo: dto.withdrawalNo,
            userID: dto.userId,
            applicantName: dto.applicantName,
            applicantUsername: dto.applicantUsername,
            applicantAvatarURL: dto.applicantAvatarUrl,
            amount: dto.amount,
            currency: dto.currency,
            status: FundWithdrawalStatus(rawValue: dto.status.rawValue) ?? .pending,
            accountBalance: dto.accountBalance,
            submittedAt: dto.submittedAt,
            reviewedAt: dto.reviewedAt,
            reviewerName: dto.reviewerName,
            reviewerAvatarURL: dto.reviewerAvatarUrl,
            rejectReason: dto.rejectReason,
            paymentProof: dto.paymentProof.map { payload in
                FundWithdrawalProof(
                    mediaAssetID: payload.value1.mediaAssetId,
                    fileName: payload.value1.fileName,
                    uploadedAt: payload.value1.uploadedAt
                )
            },
            fundPostingBatchNo: dto.fundPostingBatchNo
        )
    }

    // MARK: - 错误归一化

    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw PersonalFinanceError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as PersonalFinanceError {
            throw error
        }
        catch let error as NetworkError {
            throw PersonalFinanceError.network(error)
        }
        catch {
            throw PersonalFinanceError.storage
        }
    }
}
