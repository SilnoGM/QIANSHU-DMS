import Foundation
import Networking
import PersonalFinance
import Testing
import UIKit
@testable import QianshuDMS

@Suite("FundAccountModel")
@MainActor
struct FundAccountModelTests {
    @Test
    func initialLoadFetchesAccountAndDefaultTransactions() async {
        let service = FakePersonalFinanceServing()
        let account = fundTestAccount()
        let transaction = fundTestTransaction()
        service.accountHandler = { account }
        service.transactionsHandler = { query in
            FundTransactionPage(items: [transaction], page: query.page, pageSize: query.pageSize, total: 1)
        }
        let model = FundAccountModel(
            service: service,
            permissions: ["fund-accounts:read-self", "fund-withdrawals:create"],
            onUnauthorized: {}
        )
        #expect(model.canApplyWithdrawal)
        await model.loadInitialIfNeeded()
        #expect(service.accountCallCount == 1)
        #expect(service.transactionQueries == [FundTransactionQuery(page: 1, pageSize: 20, keyword: nil)])
        #expect(model.account == account)
        #expect(model.accountError == nil)
        #expect(model.transactions.map(\.id) == ["entry-1"])
        #expect(model.transactionTotal == 1)
        #expect(!model.hasMoreTransactions)
        #expect(!model.isLoadingAccount)
        #expect(!model.isLoadingTransactions)
        await model.loadInitialIfNeeded()
        #expect(service.accountCallCount == 1)
        #expect(service.transactionQueries.count == 1)
    }

    @Test
    func searchDebounceClearRefreshAndPagination() async {
        let service = FakePersonalFinanceServing()
        service.accountHandler = { fundTestAccount() }
        let first = fundTestTransaction(id: "e-1")
        let second = fundTestTransaction(id: "e-2")
        let third = fundTestTransaction(id: "e-3")
        service.transactionsHandler = { query in
            if query.page == 1 {
                return FundTransactionPage(items: [first, second], page: 1, pageSize: 20, total: 25)
            }
            return FundTransactionPage(items: [third], page: 2, pageSize: 20, total: 25)
        }
        let model = FundAccountModel(service: service, permissions: [], onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.hasMoreTransactions)

        await model.loadMoreIfNeeded(currentItem: first)
        #expect(service.transactionQueries.count == 1)
        await model.loadMoreIfNeeded(currentItem: second)
        #expect(service.transactionQueries.last?.page == 2)
        #expect(model.transactions.map(\.id) == ["e-1", "e-2", "e-3"])
        #expect(!model.hasMoreTransactions)

        model.updateKeyword("  SO/1  ")
        model.updateKeyword("  SO/2 ")
        try? await Task.sleep(for: .milliseconds(360))
        #expect(model.keyword == "SO/2")
        #expect(service.transactionQueries.last?.keyword == "SO/2")
        #expect(service.transactionQueries.last?.page == 1)

        model.updateKeyword("")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.transactionQueries.last?.keyword == nil)

        model.updateKeyword("SO/3")
        await model.submitKeyword()
        let before = service.transactionQueries.count
        await model.refresh()
        #expect(service.transactionQueries.count == before + 1)
        #expect(service.transactionQueries.last?.keyword == "SO/3")
        #expect(service.accountCallCount == 2)
    }

    @Test
    func accountAndTransactionErrorsAreIndependentAndUnauthorizedNotifies() async {
        let service = FakePersonalFinanceServing()
        var accountFail = true
        service.accountHandler = {
            if accountFail {
                throw PersonalFinanceError.network(.api(APIErrorResponse(
                    statusCode: 500,
                    code: "INTERNAL_ERROR",
                    message: "账户服务异常",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return fundTestAccount()
        }
        service.transactionsHandler = { query in
            FundTransactionPage(items: [fundTestTransaction()], page: 1, pageSize: 20, total: 1)
        }
        let model = FundAccountModel(service: service, permissions: [], onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.account == nil)
        #expect(model.accountError == "账户服务异常")
        #expect(model.transactions.count == 1)
        accountFail = false
        await model.retryAccount()
        #expect(model.account != nil)
        #expect(model.accountError == nil)

        var unauthorized = 0
        let unauthorizedService = FakePersonalFinanceServing()
        unauthorizedService.accountHandler = {
            throw PersonalFinanceError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let expired = FundAccountModel(
            service: unauthorizedService,
            permissions: [],
            onUnauthorized: { unauthorized += 1 }
        )
        await expired.loadInitialIfNeeded()
        #expect(unauthorized >= 1)

        let failing = FakePersonalFinanceServing()
        failing.accountHandler = { nil }
        failing.transactionsHandler = { _ in throw PersonalFinanceError.network(.transport) }
        let failed = FundAccountModel(service: failing, permissions: [], onUnauthorized: {})
        await failed.loadInitialIfNeeded()
        #expect(failed.transactions.isEmpty)
        #expect(failed.transactionError == "网络异常，请检查后重试")
    }

    @Test
    func noticeShowsMessage() {
        let model = FundAccountModel(service: FakePersonalFinanceServing(), permissions: [], onUnauthorized: {})
        model.showNotice("提款申请已提交，等待财务审核")
        #expect(model.noticeMessage == "提款申请已提交，等待财务审核")
    }
}

@Suite("FundWithdrawalListModel")
@MainActor
struct FundWithdrawalListModelTests {
    private func page(
        items: [FundWithdrawal],
        page: Int = 1,
        total: Int? = nil,
        counts: [FundWithdrawalStatus: Int] = [.pending: 1, .approved: 9]
    ) -> FundWithdrawalPage {
        FundWithdrawalPage(
            items: items,
            page: page,
            pageSize: 20,
            total: total ?? items.count,
            statusCounts: FundWithdrawalStatusCounts(counts: counts)
        )
    }

    @Test
    func initialLoadFetchesAccountAndCounts() async {
        let service = FakePersonalFinanceServing()
        service.accountHandler = { fundTestAccount() }
        let item = fundTestWithdrawal()
        service.withdrawalsHandler = { _ in self.page(items: [item]) }
        let model = FundWithdrawalListModel(
            service: service,
            permissions: ["fund-accounts:read-self", "fund-withdrawals:create"],
            onUnauthorized: {}
        )
        #expect(model.canCreate)
        #expect(model.canReadAccount)
        await model.loadInitialIfNeeded()
        #expect(service.accountCallCount == 1)
        #expect(service.withdrawalQueries == [FundWithdrawalQuery(page: 1, pageSize: 20, statusFilter: .all)])
        #expect(model.account != nil)
        #expect(model.items.map(\.id) == ["wd-1"])
        #expect(model.tabTitle(for: .all) == "全部 10")
        #expect(model.tabTitle(for: .pending) == "审核中 1")
        #expect(model.tabTitle(for: .approved) == "已通过 9")
        #expect(model.tabTitle(for: .rejected) == "已拒绝 0")
        #expect(model.applyUnavailableMessage == nil)
    }

    @Test
    func missingReadSelfPermissionMakesApplyUnavailable() async {
        let service = FakePersonalFinanceServing()
        service.withdrawalsHandler = { _ in self.page(items: [], counts: [:]) }
        let model = FundWithdrawalListModel(
            service: service,
            permissions: ["fund-withdrawals:create"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(service.accountCallCount == 0)
        #expect(model.account == nil)
        #expect(model.applyUnavailableMessage == "尚未开立资金账户，请联系财务")
        model.showActionError(model.applyUnavailableMessage ?? "")
        #expect(model.actionErrorMessage == "尚未开立资金账户，请联系财务")

        let noAccount = FakePersonalFinanceServing()
        noAccount.accountHandler = { nil }
        noAccount.withdrawalsHandler = { _ in self.page(items: [], counts: [:]) }
        let noAccountModel = FundWithdrawalListModel(
            service: noAccount,
            permissions: ["fund-accounts:read-self", "fund-withdrawals:create"],
            onUnauthorized: {}
        )
        await noAccountModel.loadInitialIfNeeded()
        #expect(noAccountModel.applyUnavailableMessage == "尚未开立资金账户，请联系财务")
    }

    @Test
    func filterPaginationErrorsAndSubmitReset() async {
        let service = FakePersonalFinanceServing()
        service.accountHandler = { fundTestAccount() }
        let pending = fundTestWithdrawal(id: "wd-p", status: .pending)
        let approved = fundTestWithdrawal(id: "wd-a", status: .approved)
        service.withdrawalsHandler = { query in
            if query.statusFilter == .pending {
                return self.page(items: [pending], total: 1)
            }
            if query.page == 1 {
                return self.page(items: [pending], total: 25)
            }
            return self.page(items: [approved], page: 2, total: 25)
        }
        let model = FundWithdrawalListModel(
            service: service,
            permissions: ["fund-accounts:read-self", "fund-withdrawals:create"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.hasMore)
        await model.loadMoreIfNeeded(currentItem: pending)
        #expect(service.withdrawalQueries.last?.page == 2)
        #expect(model.items.map(\.id) == ["wd-p", "wd-a"])

        await model.selectFilter(.pending)
        #expect(model.selectedFilter == .pending)
        #expect(service.withdrawalQueries.last?.statusFilter == .pending)
        #expect(service.withdrawalQueries.last?.page == 1)
        #expect(model.items.map(\.id) == ["wd-p"])
        #expect(service.withdrawalQueries.last?.statusFilter == .pending)

        await model.handleWithdrawalSubmitted(message: "提款申请已提交，等待财务审核")
        #expect(model.selectedFilter == .all)
        #expect(model.page == 1)
        #expect(service.withdrawalQueries.last?.statusFilter == .all)
        #expect(service.withdrawalQueries.last?.page == 1)
        #expect(model.noticeMessage == "提款申请已提交，等待财务审核")

        let failing = FakePersonalFinanceServing()
        failing.accountHandler = { nil }
        failing.withdrawalsHandler = { _ in throw PersonalFinanceError.network(.transport) }
        let failed = FundWithdrawalListModel(
            service: failing,
            permissions: ["fund-withdrawals:create"],
            onUnauthorized: {}
        )
        await failed.loadInitialIfNeeded()
        #expect(failed.items.isEmpty)
        #expect(failed.errorMessage == "网络异常，请检查后重试")
    }

    @Test
    func accountErrorBecomesApplyUnavailableMessage() async {
        let service = FakePersonalFinanceServing()
        service.accountHandler = {
            throw PersonalFinanceError.network(.api(APIErrorResponse(
                statusCode: 403,
                code: "FORBIDDEN",
                message: "资金账户加载失败",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        service.withdrawalsHandler = { _ in self.page(items: [], counts: [:]) }
        let model = FundWithdrawalListModel(
            service: service,
            permissions: ["fund-accounts:read-self", "fund-withdrawals:create"],
            onUnauthorized: {}
        )
        await model.loadInitialIfNeeded()
        #expect(model.accountError == "资金账户加载失败")
        #expect(model.applyUnavailableMessage == "资金账户加载失败")
    }
}

@Suite("FundWithdrawalDetailModel")
@MainActor
struct FundWithdrawalDetailModelTests {
    @Test
    func loadRefreshesLatestRecordAndHandlesErrors() async {
        let service = FakePersonalFinanceServing()
        let initial = fundTestWithdrawal(id: "wd-1", status: .pending)
        let latest = fundTestWithdrawal(
            id: "wd-1",
            status: .approved,
            reviewedAt: "2026-12-10T08:00:00.000Z",
            reviewerName: "财务甲",
            paymentProof: FundWithdrawalProof(
                mediaAssetID: "media-1",
                fileName: "proof.png",
                uploadedAt: "2026-12-10T08:01:00.000Z"
            )
        )
        service.detailHandler = { _ in latest }
        let model = FundWithdrawalDetailModel(record: initial, service: service, onUnauthorized: {})
        #expect(model.displayRecord.status == .pending)
        await model.load()
        #expect(service.detailIDs == ["wd-1"])
        #expect(model.detail?.status == .approved)
        #expect(model.displayRecord.paymentProof?.mediaAssetID == "media-1")
        #expect(model.errorMessage == nil)

        service.detailHandler = { _ in
            throw PersonalFinanceError.network(.api(APIErrorResponse(
                statusCode: 404,
                code: "FUND_WITHDRAWAL_NOT_FOUND",
                message: "提款申请不存在",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        let failed = FundWithdrawalDetailModel(record: initial, service: service, onUnauthorized: {})
        await failed.load()
        #expect(failed.detail == nil)
        #expect(failed.errorMessage == "提款申请不存在")

        service.detailHandler = { _ in
            throw PersonalFinanceError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var unauthorized = 0
        let expired = FundWithdrawalDetailModel(
            record: initial,
            service: service,
            onUnauthorized: { unauthorized += 1 }
        )
        await expired.load()
        #expect(unauthorized == 1)
    }
}

@Suite("ApplyWithdrawalModel")
@MainActor
struct ApplyWithdrawalModelTests {
    @Test
    func validationErrorsAndNormalization() async {
        let service = FakePersonalFinanceServing()
        let model = ApplyWithdrawalModel(
            service: service,
            balance: "100.00",
            currency: "CNY",
            onUnauthorized: {}
        )
        await model.submit()
        #expect(model.fieldError == .required)
        #expect(service.createCalls.isEmpty)

        model.setAmount("0")
        await model.submit()
        #expect(model.fieldError == .invalid)
        #expect(service.createCalls.isEmpty)

        model.setAmount("12.5")
        #expect(model.fieldError == nil)
        await model.submit()
        #expect(service.createCalls.count == 1)
        #expect(service.createCalls[0].amount == "12.50")
        #expect(model.amount == "12.50")
        #expect(model.completionMessage == "提款申请已提交，等待财务审核")
    }

    @Test
    func unknownResultFreezesRequestAndDefiniteFailureClearsIt() async {
        let service = FakePersonalFinanceServing()
        let model = ApplyWithdrawalModel(
            service: service,
            balance: "100.00",
            currency: "CNY",
            onUnauthorized: {}
        )
        var call = 0
        service.createHandler = { _, _ in
            call += 1
            if call == 1 {
                throw PersonalFinanceError.network(.transport)
            }
            if call == 2 {
                throw PersonalFinanceError.network(.api(APIErrorResponse(
                    statusCode: 422,
                    code: "FUND_WITHDRAWAL_AMOUNT_INVALID",
                    message: "提款金额无效",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return FundWithdrawalMutationResult(id: "wd-new", withdrawalNo: "WD/NEW", status: .pending)
        }
        model.setAmount("10")
        await model.submit()
        #expect(model.isOutcomeUnknown)
        #expect(!model.canClose)
        #expect(model.submitButtonTitle == "重试确认")
        #expect(model.errorMessage == "暂时无法确认提款申请是否已提交，请再次点击“重试确认”核对结果。系统会重试同一次申请。")
        #expect(service.createCalls.count == 1)
        let firstKey = service.createCalls[0].requestKey
        model.setAmount("999")
        #expect(model.amount == "10.00")

        await model.submit()
        #expect(service.createCalls.count == 2)
        #expect(service.createCalls[1].amount == "10.00")
        #expect(service.createCalls[1].requestKey == firstKey)
        #expect(!model.isOutcomeUnknown)
        #expect(model.errorMessage == "提款金额无效")
        #expect(model.canClose)

        model.setAmount("20")
        #expect(model.errorMessage == nil)
        await model.submit()
        #expect(service.createCalls.count == 3)
        #expect(service.createCalls[2].amount == "20.00")
        #expect(service.createCalls[2].requestKey != firstKey)
        #expect(model.completionMessage == "提款申请已提交，等待财务审核")
    }

    @Test
    func unconfiguredServiceShowsErrorWithoutLockingForm() async {
        let model = ApplyWithdrawalModel(
            service: nil,
            balance: "100.00",
            currency: "CNY",
            onUnauthorized: {}
        )
        model.setAmount("10")
        await model.submit()
        #expect(model.errorMessage == PersonalFinanceError.notConfigured.userMessage)
        #expect(!model.isOutcomeUnknown)
        #expect(model.canClose)
        #expect(!model.isSubmitting)
        #expect(model.completionMessage == nil)
    }

    @Test
    func unauthorizedNotifiesAndDoesNotUnlockSuccess() async {
        let service = FakePersonalFinanceServing()
        service.createHandler = { _, _ in
            throw PersonalFinanceError.network(.api(APIErrorResponse(
                statusCode: 401,
                code: "UNAUTHORIZED",
                message: "请登录",
                fieldErrors: [:],
                requestId: nil
            )))
        }
        var unauthorized = 0
        let model = ApplyWithdrawalModel(
            service: service,
            balance: "0.00",
            currency: "CNY",
            onUnauthorized: { unauthorized += 1 }
        )
        model.setAmount("1")
        await model.submit()
        #expect(unauthorized == 1)
        #expect(model.completionMessage == nil)
        #expect(!model.isOutcomeUnknown)
    }
}

@Suite("FundWithdrawalProofImageStore")
@MainActor
struct FundWithdrawalProofImageStoreTests {
    private func pngData() -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1))
        return renderer.pngData { context in
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
    }

    @Test
    func cachesFailuresRetriesAndClears() async {
        let store = FundWithdrawalProofImageStore()
        let data = pngData()
        let recorder = FundProofLoaderRecorder()
        store.configure { id in
            if recorder.record(id: id) {
                throw PersonalFinanceError.network(.transport)
            }
            return data
        }
        #expect(await store.loadImage(withdrawalID: "wd-1") != nil)
        #expect(store.image(withdrawalID: "wd-1") != nil)
        #expect(recorder.ids == ["wd-1"])
        _ = await store.loadImage(withdrawalID: "wd-1")
        #expect(recorder.ids.count == 1)

        recorder.setShouldFail(true)
        #expect(await store.loadImage(withdrawalID: "wd-2") == nil)
        #expect(store.didFail(withdrawalID: "wd-2"))
        _ = await store.loadImage(withdrawalID: "wd-2")
        #expect(recorder.ids.count == 2)

        recorder.setShouldFail(false)
        #expect(await store.retryLoadImage(withdrawalID: "wd-2") != nil)
        #expect(!store.didFail(withdrawalID: "wd-2"))
        #expect(recorder.ids.count == 3)

        store.clear()
        #expect(store.image(withdrawalID: "wd-1") == nil)
        #expect(store.image(withdrawalID: "wd-2") == nil)
    }
}

private final class FundProofLoaderRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedIDs: [String] = []
    private var shouldFail = false

    var ids: [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordedIDs
    }

    func setShouldFail(_ value: Bool) {
        lock.lock()
        shouldFail = value
        lock.unlock()
    }

    func record(id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        recordedIDs.append(id)
        return shouldFail
    }
}
