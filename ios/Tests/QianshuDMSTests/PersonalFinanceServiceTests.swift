import Foundation
import Networking
import Testing
@testable import PersonalFinance

@Suite("PersonalFinanceService")
struct PersonalFinanceServiceTests {
    private let tokenStore = PersonalFinanceTestTokenStore()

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
    func accountMapsPresentAndAbsent() async throws {
        let api = FakeFundAccountsAPI()
        api.accountResult = try decode(FundSelfAccountResponse.self, Self.accountJSON)
        let service = PersonalFinanceService(api: api, tokenStore: tokenStore)
        let account = try await service.account()
        #expect(api.lastAccountToken == "token-1")
        #expect(account?.id == "acc-1")
        #expect(account?.currency == "CNY")
        #expect(account?.balance == "-2701.17")
        #expect(account?.createdAt == fundTestDate("2026-10-20T13:09:33.360Z"))
        #expect(account?.updatedAt == fundTestDate("2026-12-25T01:55:07.198Z"))

        api.accountResult = try decode(FundSelfAccountResponse.self, #"{"account":null}"#)
        let missing = try await service.account()
        #expect(missing == nil)
    }

    @Test
    func transactionsMapsPageSourceAndEnums() async throws {
        let api = FakeFundAccountsAPI()
        api.transactionsResult = try decode(FundSelfTransactionPageResponse.self, Self.transactionsJSON)
        let service = PersonalFinanceService(api: api, tokenStore: tokenStore)
        let page = try await service.transactions(query: FundTransactionQuery(page: 2, pageSize: 20, keyword: "SO/1"))
        #expect(api.lastTransactions?.keyword == "SO/1")
        #expect(api.lastTransactions?.page == 2)
        #expect(api.lastTransactions?.pageSize == 20)
        #expect(page.page == 2)
        #expect(page.pageSize == 20)
        #expect(page.total == 3)
        let item = try #require(page.items.first)
        #expect(item.entryID == "entry-1")
        #expect(item.batchNo == "BATCH/20261201-01")
        #expect(item.batchKind == .reversal)
        #expect(item.postingTypeID == "pt-1")
        #expect(item.postingTypeName == "销售退款")
        #expect(item.businessCategory == .cost)
        #expect(item.businessSourceName == "采购退款")
        #expect(item.direction == .debit)
        #expect(item.amount == "50.00")
        #expect(item.balanceBefore == "1000.00")
        #expect(item.balanceAfter == "950.00")
        #expect(item.accountSequence == "7")
        #expect(item.businessAmount == "500.00")
        #expect(item.userShareRateSnapshot == "30.00")
        #expect(item.businessNo == "BIZ/1")
        #expect(item.summary == "测试摘要")
        #expect(item.businessOccurredAt == fundTestDate("2026-12-01T08:00:00.000Z"))
        #expect(item.reversalStatus == .partial)
        #expect(item.postedAt == fundTestDate("2026-12-01T08:05:00.000Z"))
        let source = try #require(item.source)
        #expect(source.kind == "PURCHASE_PAYMENT")
        #expect(source.headline == "采购退款 供应商甲")
        #expect(source.subjectName == "供应商甲")
        #expect(source.actionLabel == "退款")
        #expect(source.customerName == nil)
        #expect(source.supplierName == "供应商甲")
        #expect(source.documentNo == "PO/1")
        #expect(source.details == [FundTransactionSourceDetail(label: "退款方式", value: "银行转账")])
        #expect(!source.resolved)
    }

    @Test
    func withdrawalsDetailProofAndCreateMapping() async throws {
        let api = FakeFundAccountsAPI()
        api.withdrawalsResult = try decode(FundWithdrawalPageResponse.self, Self.withdrawalsJSON)
        api.detailResult = try decode(FundWithdrawalResponse.self, Self.withdrawalDetailJSON)
        api.proofResult = Data([0xFF, 0xD8, 0xFF])
        api.createAck = FundWithdrawalMutationAck(
            id: "wd-new",
            withdrawalNo: "WD/NEW",
            status: "PENDING",
            version: 1
        )
        let service = PersonalFinanceService(api: api, tokenStore: tokenStore)

        let page = try await service.withdrawals(query: FundWithdrawalQuery(
            page: 1,
            pageSize: 20,
            statusFilter: .approved
        ))
        #expect(api.lastWithdrawals?.status == .approved)
        #expect(api.lastWithdrawals?.page == 1)
        #expect(api.lastWithdrawals?.pageSize == 20)
        #expect(page.total == 2)
        #expect(page.statusCounts.count(for: .all) == 10)
        #expect(page.statusCounts.count(for: .approved) == 8)
        #expect(page.statusCounts.count(for: .rejected) == 2)
        #expect(page.statusCounts.count(for: .pending) == 0)
        let item = try #require(page.items.first)
        #expect(item.id == "wd-1")
        #expect(item.version == 3)
        #expect(item.withdrawalNo == "WD/20261209-0008")
        #expect(item.applicantName == "孙伟")
        #expect(item.amount == "10000.00")
        #expect(item.currency == "CNY")
        #expect(item.status == .approved)
        #expect(item.accountBalance == "70604.65")
        #expect(item.reviewedAt == "2026-12-10T08:00:00.000Z")
        #expect(item.reviewerName == "财务甲")
        #expect(item.paymentProof == FundWithdrawalProof(
            mediaAssetID: "media-1",
            fileName: "孙伟-提款10000元-20261210.png",
            uploadedAt: "2026-12-10T08:01:00.000Z"
        ))
        #expect(item.fundPostingBatchNo == "BATCH/20261210-01")

        let detail = try await service.withdrawalDetail(id: "wd-1")
        #expect(api.lastDetail == "wd-1")
        #expect(detail.status == .approved)
        #expect(detail.paymentProof?.mediaAssetID == "media-1")

        let proof = try await service.withdrawalProofData(id: "wd-1")
        #expect(api.lastProof == "wd-1")
        #expect(proof == Data([0xFF, 0xD8, 0xFF]))

        let created = try await service.createWithdrawal(amount: "100.00", requestKey: "key-1")
        #expect(created == FundWithdrawalMutationResult(id: "wd-new", withdrawalNo: "WD/NEW", status: .pending))
        #expect(api.lastCreate?.amount == "100.00")
        #expect(api.lastCreate?.requestKey == "key-1")
    }

    @Test
    func errorsWrapAndClassify() async throws {
        let api = FakeFundAccountsAPI()
        let service = PersonalFinanceService(api: api, tokenStore: tokenStore)

        api.accountError = .api(APIErrorResponse(statusCode: 401, code: "UNAUTHORIZED", message: "请登录", fieldErrors: [:]))
        do {
            _ = try await service.account()
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }

        api.detailError = .api(APIErrorResponse(statusCode: 404, code: "FUND_WITHDRAWAL_NOT_FOUND", message: "提款申请不存在", fieldErrors: [:]))
        do {
            _ = try await service.withdrawalDetail(id: "wd-1")
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isNotFound)
            #expect(error.userMessage == "提款申请不存在")
        }

        api.createError = .api(APIErrorResponse(statusCode: 409, code: "FUND_WITHDRAWAL_IDEMPOTENCY_CONFLICT", message: "同一个幂等键已用于不同的提款金额", fieldErrors: [:]))
        do {
            _ = try await service.createWithdrawal(amount: "1.00", requestKey: "k")
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isConflict)
            #expect(!error.isOutcomeUnknown)
        }

        api.proofError = .api(APIErrorResponse(statusCode: 500, code: "INTERNAL_ERROR", message: "服务异常", fieldErrors: [:]))
        do {
            _ = try await service.withdrawalProofData(id: "wd-1")
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isOutcomeUnknown)
        }

        api.transactionsError = .transport
        do {
            _ = try await service.transactions(query: FundTransactionQuery(page: 1, pageSize: 20, keyword: nil))
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isOutcomeUnknown)
        }

        let missingToken = PersonalFinanceService(api: api, tokenStore: PersonalFinanceTestTokenStore(token: nil))
        do {
            _ = try await missingToken.account()
            Issue.record("expected error")
        }
        catch let error as PersonalFinanceError {
            #expect(error.isUnauthorized)
        }
    }

    private static let accountJSON = """
    {
      "account": {
        "id": "acc-1",
        "currency": "CNY",
        "balance": "-2701.17",
        "userShareRate": "30.00",
        "shareRateUpdatedAt": "2026-10-20T13:09:33.360Z",
        "createdAt": "2026-10-20T13:09:33.360Z",
        "updatedAt": "2026-12-25T01:55:07.198Z"
      }
    }
    """

    private static let transactionsJSON = """
    {
      "items": [{
        "entryId": "entry-1",
        "batchNo": "BATCH/20261201-01",
        "batchKind": "REVERSAL",
        "postingTypeId": "pt-1",
        "postingTypeName": "销售退款",
        "businessCategory": "COST",
        "businessSourceName": "采购退款",
        "direction": "DEBIT",
        "amount": "50.00",
        "balanceBefore": "1000.00",
        "balanceAfter": "950.00",
        "accountSequence": "7",
        "businessAmount": "500.00",
        "userShareRateSnapshot": "30.00",
        "businessNo": "BIZ/1",
        "summary": "测试摘要",
        "businessOccurredAt": "2026-12-01T08:00:00.000Z",
        "reversalStatus": "PARTIAL",
        "postedAt": "2026-12-01T08:05:00.000Z",
        "source": {
          "kind": "PURCHASE_PAYMENT",
          "headline": "采购退款 供应商甲",
          "subjectName": "供应商甲",
          "actionLabel": "退款",
          "customerName": null,
          "supplierName": "供应商甲",
          "documentNo": "PO/1",
          "link": null,
          "details": [{"label": "退款方式", "value": "银行转账"}],
          "resolved": false
        }
      }],
      "page": 2,
      "pageSize": 20,
      "total": 3
    }
    """

    private static let withdrawalsJSON = """
    {
      "items": [{
        "id": "wd-1",
        "version": 3,
        "withdrawalNo": "WD/20261209-0008",
        "userId": "u-1",
        "applicantName": "孙伟",
        "applicantUsername": "qs-sunwei",
        "applicantAvatarUrl": null,
        "amount": "10000.00",
        "currency": "CNY",
        "status": "APPROVED",
        "accountBalance": "70604.65",
        "submittedAt": "2026-12-09T08:00:00.000Z",
        "reviewedAt": "2026-12-10T08:00:00.000Z",
        "reviewerName": "财务甲",
        "reviewerAvatarUrl": null,
        "rejectReason": null,
        "paymentProof": {
          "mediaAssetId": "media-1",
          "fileName": "孙伟-提款10000元-20261210.png",
          "uploadedAt": "2026-12-10T08:01:00.000Z"
        },
        "fundPostingBatchNo": "BATCH/20261210-01"
      }, {
        "id": "wd-2",
        "version": 1,
        "withdrawalNo": "WD/20261201-0001",
        "userId": "u-1",
        "applicantName": "孙伟",
        "applicantUsername": "qs-sunwei",
        "amount": "500.00",
        "currency": "CNY",
        "status": "REJECTED",
        "accountBalance": "0.00",
        "submittedAt": "2026-12-01T08:00:00.000Z",
        "rejectReason": "信息有误"
      }],
      "total": 2,
      "page": 1,
      "pageSize": 20,
      "statusCounts": [
        {"status": "APPROVED", "count": 8},
        {"status": "REJECTED", "count": 2}
      ]
    }
    """

    private static let withdrawalDetailJSON = """
    {
      "id": "wd-1",
      "version": 3,
      "withdrawalNo": "WD/20261209-0008",
      "userId": "u-1",
      "applicantName": "孙伟",
      "applicantUsername": "qs-sunwei",
      "amount": "10000.00",
      "currency": "CNY",
      "status": "APPROVED",
      "accountBalance": "70604.65",
      "submittedAt": "2026-12-09T08:00:00.000Z",
      "reviewedAt": "2026-12-10T08:00:00.000Z",
      "reviewerName": "财务甲",
      "paymentProof": {
        "mediaAssetId": "media-1",
        "fileName": "孙伟-提款10000元-20261210.png",
        "uploadedAt": "2026-12-10T08:01:00.000Z"
      },
      "fundPostingBatchNo": "BATCH/20261210-01"
    }
    """
}

private final class FakeFundAccountsAPI: FundAccountsAPI, @unchecked Sendable {
    var accountResult: FundSelfAccountResponse?
    var transactionsResult: FundSelfTransactionPageResponse?
    var withdrawalsResult: FundWithdrawalPageResponse?
    var detailResult: FundWithdrawalResponse?
    var proofResult = Data()
    var createAck = FundWithdrawalMutationAck(id: "wd-new", withdrawalNo: "WD/NEW", status: "PENDING", version: 1)

    var accountError: NetworkError?
    var transactionsError: NetworkError?
    var withdrawalsError: NetworkError?
    var detailError: NetworkError?
    var proofError: NetworkError?
    var createError: NetworkError?

    private(set) var lastAccountToken: String?
    private(set) var lastTransactions: (token: String, keyword: String?, page: Int, pageSize: Int)?
    private(set) var lastWithdrawals: (token: String, status: FundWithdrawalStatusFilterValue?, page: Int, pageSize: Int)?
    private(set) var lastDetail: String?
    private(set) var lastProof: String?
    private(set) var lastCreate: (token: String, amount: String, requestKey: String)?

    func getSelfFundAccount(token: String) async throws -> FundSelfAccountResponse {
        lastAccountToken = token
        if let accountError { throw accountError }
        return try #require(accountResult)
    }

    func listSelfFundTransactions(
        token: String,
        keyword: String?,
        page: Int,
        pageSize: Int
    ) async throws -> FundSelfTransactionPageResponse {
        lastTransactions = (token, keyword, page, pageSize)
        if let transactionsError { throw transactionsError }
        return try #require(transactionsResult)
    }

    func listSelfFundWithdrawals(
        token: String,
        status: FundWithdrawalStatusFilterValue?,
        page: Int,
        pageSize: Int
    ) async throws -> FundWithdrawalPageResponse {
        lastWithdrawals = (token, status, page, pageSize)
        if let withdrawalsError { throw withdrawalsError }
        return try #require(withdrawalsResult)
    }

    func getSelfFundWithdrawal(token: String, id: String) async throws -> FundWithdrawalResponse {
        lastDetail = id
        if let detailError { throw detailError }
        return try #require(detailResult)
    }

    func fundWithdrawalPaymentProofData(token: String, id: String) async throws -> Data {
        lastProof = id
        if let proofError { throw proofError }
        return proofResult
    }

    func createFundWithdrawal(
        token: String,
        amount: String,
        requestKey: String
    ) async throws -> FundWithdrawalMutationAck {
        lastCreate = (token, amount, requestKey)
        if let createError { throw createError }
        return createAck
    }
}
