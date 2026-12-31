import Auth
import Foundation
import Networking
import PersonalFinance

/// 解析测试用 ISO 时间（必须带时区）。
func fundTestDate(_ raw: String) -> Date {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: raw) {
        return date
    }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: raw)!
}

/// 资金账户测试数据工厂。
func fundTestAccount(
    id: String = "acc-1",
    balance: String = "70604.65",
    createdAt: Date = fundTestDate("2026-10-20T13:09:33.36Z"),
    updatedAt: Date = fundTestDate("2026-12-25T01:55:07.198Z")
) -> FundAccount {
    FundAccount(
        id: id,
        currency: "CNY",
        balance: balance,
        createdAt: createdAt,
        updatedAt: updatedAt
    )
}

/// 流水来源测试数据工厂。
func fundTestSource(
    headline: String = "销售收款 SO/1",
    documentNo: String? = "SO/1",
    resolved: Bool = true
) -> FundTransactionSource {
    FundTransactionSource(
        kind: "SALES_RECEIPT",
        headline: headline,
        subjectName: "客户甲",
        actionLabel: "收款",
        customerName: "客户甲",
        supplierName: nil,
        documentNo: documentNo,
        details: [FundTransactionSourceDetail(label: "收款方式", value: "银行转账")],
        resolved: resolved
    )
}

/// 资金流水测试数据工厂。
func fundTestTransaction(
    id: String = "entry-1",
    direction: FundTransactionDirection = .credit,
    amount: String = "100.00",
    batchKind: FundPostingBatchKind = .business,
    reversalStatus: FundTransactionReversalStatus = .none,
    source: FundTransactionSource? = fundTestSource(),
    summary: String = "测试摘要",
    businessNo: String? = "BIZ/1"
) -> FundTransaction {
    FundTransaction(
        entryID: id,
        batchNo: "BATCH/20261201-01",
        batchKind: batchKind,
        postingTypeID: "pt-1",
        postingTypeName: "销售收款分成",
        businessCategory: .revenue,
        businessSourceName: "销售收款",
        direction: direction,
        amount: amount,
        balanceBefore: "1000.00",
        balanceAfter: direction == .credit ? "1100.00" : "900.00",
        accountSequence: "1",
        businessAmount: "500.00",
        userShareRateSnapshot: "30.00",
        businessNo: businessNo,
        summary: summary,
        businessOccurredAt: fundTestDate("2026-12-01T08:00:00.000Z"),
        reversalStatus: reversalStatus,
        postedAt: fundTestDate("2026-12-01T08:05:00.000Z"),
        source: source
    )
}

/// 提款申请测试数据工厂。
func fundTestWithdrawal(
    id: String = "wd-1",
    version: Int = 1,
    withdrawalNo: String = "WD/20261209-0008",
    amount: String = "10000.00",
    status: FundWithdrawalStatus = .pending,
    submittedAt: String = "2026-12-09T08:00:00.000Z",
    reviewedAt: String? = nil,
    reviewerName: String? = nil,
    rejectReason: String? = nil,
    paymentProof: FundWithdrawalProof? = nil,
    fundPostingBatchNo: String? = nil
) -> FundWithdrawal {
    FundWithdrawal(
        id: id,
        version: version,
        withdrawalNo: withdrawalNo,
        userID: "u-1",
        applicantName: "孙伟",
        applicantUsername: "qs-sunwei",
        applicantAvatarURL: nil,
        amount: amount,
        currency: "CNY",
        status: status,
        accountBalance: "70604.65",
        submittedAt: submittedAt,
        reviewedAt: reviewedAt,
        reviewerName: reviewerName,
        reviewerAvatarURL: nil,
        rejectReason: rejectReason,
        paymentProof: paymentProof,
        fundPostingBatchNo: fundPostingBatchNo
    )
}

/// 可直接挂载同步/异步闭包的个人财务服务替身。
final class FakePersonalFinanceServing: PersonalFinanceServing, @unchecked Sendable {
    var accountHandler: (() async throws -> FundAccount?)?
    var transactionsHandler: ((FundTransactionQuery) async throws -> FundTransactionPage)?
    var withdrawalsHandler: ((FundWithdrawalQuery) async throws -> FundWithdrawalPage)?
    var detailHandler: ((String) async throws -> FundWithdrawal)?
    var proofHandler: ((String) async throws -> Data)?
    var createHandler: ((String, String) async throws -> FundWithdrawalMutationResult)?

    private(set) var accountCallCount = 0
    private(set) var transactionQueries: [FundTransactionQuery] = []
    private(set) var withdrawalQueries: [FundWithdrawalQuery] = []
    private(set) var detailIDs: [String] = []
    private(set) var proofIDs: [String] = []
    private(set) var createCalls: [(amount: String, requestKey: String)] = []

    func account() async throws -> FundAccount? {
        accountCallCount += 1
        if let accountHandler {
            return try await accountHandler()
        }
        return fundTestAccount()
    }

    func transactions(query: FundTransactionQuery) async throws -> FundTransactionPage {
        transactionQueries.append(query)
        if let transactionsHandler {
            return try await transactionsHandler(query)
        }
        return FundTransactionPage(items: [], page: query.page, pageSize: query.pageSize, total: 0)
    }

    func withdrawals(query: FundWithdrawalQuery) async throws -> FundWithdrawalPage {
        withdrawalQueries.append(query)
        if let withdrawalsHandler {
            return try await withdrawalsHandler(query)
        }
        return FundWithdrawalPage(
            items: [],
            page: query.page,
            pageSize: query.pageSize,
            total: 0,
            statusCounts: FundWithdrawalStatusCounts(counts: [:])
        )
    }

    func withdrawalDetail(id: String) async throws -> FundWithdrawal {
        detailIDs.append(id)
        if let detailHandler {
            return try await detailHandler(id)
        }
        return fundTestWithdrawal(id: id)
    }

    func withdrawalProofData(id: String) async throws -> Data {
        proofIDs.append(id)
        if let proofHandler {
            return try await proofHandler(id)
        }
        return Data()
    }

    func createWithdrawal(amount: String, requestKey: String) async throws -> FundWithdrawalMutationResult {
        createCalls.append((amount, requestKey))
        if let createHandler {
            return try await createHandler(amount, requestKey)
        }
        return FundWithdrawalMutationResult(id: "wd-new", withdrawalNo: "WD/NEW", status: .pending)
    }
}

/// 资金账户 API 测试 TokenStoring 替身。
final class PersonalFinanceTestTokenStore: TokenStoring, @unchecked Sendable {
    let token: String?

    init(token: String? = "token-1") {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws {}
    func delete() throws {}
}
