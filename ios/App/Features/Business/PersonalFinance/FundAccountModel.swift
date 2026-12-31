import Foundation
import Observation
import PersonalFinance

/// 资金账户页模型：本人账户、本人流水关键词搜索/分页、刷新与操作提示。
@MainActor
@Observable
final class FundAccountModel {
    let service: (any PersonalFinanceServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    static let pageSize = PersonalFinanceLogic.pageSize

    private(set) var account: FundAccount?
    private(set) var isLoadingAccount = false
    private(set) var accountError: String?

    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var transactions: [FundTransaction] = []
    private(set) var transactionTotal = 0
    private(set) var transactionPage = 1
    private(set) var isLoadingTransactions = false
    private(set) var isLoadingMore = false
    private(set) var transactionError: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var noticeMessage: String?

    private var accountGeneration = 0
    private var transactionGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        service: (any PersonalFinanceServing)?,
        permissions: [String] = [],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 是否具备提款申请权限（控制卡片操作区）。
    var canApplyWithdrawal: Bool {
        permissions.contains("fund-withdrawals:create")
    }

    /// 是否还有下一页流水。
    var hasMoreTransactions: Bool {
        transactionPage * Self.pageSize < transactionTotal
    }

    // MARK: - 加载

    /// 首次进入加载账户与第 1 页流水。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadAll(initial: true)
    }

    /// 下拉刷新/顶栏刷新：重拉账户与当前关键词第 1 页流水。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await reloadAll(initial: account == nil && transactions.isEmpty)
        isRefreshing = false
    }

    /// 重试账户卡片。
    func retryAccount() async {
        await loadAccount(showLoading: true)
    }

    /// 重试流水首屏。
    func retryTransactions() async {
        await loadTransactionsFirstPage(showLoading: transactions.isEmpty)
    }

    /// 重试加载更多流水。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 展示一次性成功提示（自动消失）。
    func showNotice(_ message: String) {
        noticeTask?.cancel()
        noticeMessage = message
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled, let self else { return }
            if self.noticeMessage == message {
                self.noticeMessage = nil
            }
        }
    }

    // MARK: - 流水搜索与分页

    /// 输入关键词：300ms 防抖；清空立即恢复全量流水。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        if value.isEmpty {
            searchTask = Task { [weak self] in
                await self?.applyKeyword()
            }
            return
        }
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            await self.applyKeyword()
        }
    }

    /// 回车立即搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await applyKeyword()
    }

    /// 流水加载到末尾时触发下一页。
    func loadMoreIfNeeded(currentItem: FundTransaction) async {
        guard transactions.last?.id == currentItem.id else { return }
        guard hasMoreTransactions, !isLoadingMore, loadMoreErrorMessage == nil else { return }
        await loadNextPage()
    }

    // MARK: - 内部加载

    private func reloadAll(initial: Bool) async {
        await loadAccount(showLoading: account == nil)
        await loadTransactionsFirstPage(showLoading: transactions.isEmpty && initial)
    }

    private func loadAccount(showLoading: Bool) async {
        accountGeneration += 1
        let generation = accountGeneration
        if showLoading {
            isLoadingAccount = true
        }
        accountError = nil
        guard let service else {
            accountError = PersonalFinanceError.notConfigured.userMessage
            isLoadingAccount = false
            return
        }
        do {
            let loaded = try await service.account()
            guard generation == accountGeneration else { return }
            account = loaded
            accountError = nil
            isLoadingAccount = false
        }
        catch is CancellationError {
            if generation == accountGeneration { isLoadingAccount = false }
        }
        catch {
            guard generation == accountGeneration else { return }
            isLoadingAccount = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            accountError = Self.failureMessage(error, fallback: "个人资金账户加载失败")
        }
    }

    private func applyKeyword() async {
        let normalized = PersonalFinanceLogic.normalizedKeyword(draftKeyword) ?? ""
        guard normalized != keyword else { return }
        keyword = normalized
        transactionPage = 1
        transactions = []
        transactionTotal = 0
        transactionError = nil
        loadMoreErrorMessage = nil
        await loadTransactionsFirstPage(showLoading: true)
    }

    private func loadTransactionsFirstPage(showLoading: Bool) async {
        transactionGeneration += 1
        let generation = transactionGeneration
        transactionError = nil
        loadMoreErrorMessage = nil
        if showLoading {
            isLoadingTransactions = true
        }
        guard let service else {
            transactionError = PersonalFinanceError.notConfigured.userMessage
            isLoadingTransactions = false
            return
        }
        do {
            let result = try await service.transactions(
                query: PersonalFinanceLogic.makeTransactionQuery(page: 1, keyword: keyword)
            )
            guard generation == transactionGeneration else { return }
            transactions = result.items
            transactionTotal = result.total
            transactionPage = max(result.page, 1)
            transactionError = nil
            isLoadingTransactions = false
        }
        catch is CancellationError {
            if generation == transactionGeneration { isLoadingTransactions = false }
        }
        catch {
            guard generation == transactionGeneration else { return }
            isLoadingTransactions = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            transactionError = Self.failureMessage(error, fallback: "资金流水加载失败")
        }
    }

    private func loadNextPage() async {
        guard !isLoadingMore, hasMoreTransactions else { return }
        guard let service else {
            loadMoreErrorMessage = PersonalFinanceError.notConfigured.userMessage
            return
        }
        let generation = transactionGeneration
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let nextPage = transactionPage + 1
        do {
            let result = try await service.transactions(
                query: PersonalFinanceLogic.makeTransactionQuery(page: nextPage, keyword: keyword)
            )
            guard generation == transactionGeneration else { return }
            if result.items.isEmpty {
                transactionTotal = transactions.count
            }
            else {
                let existingIDs = Set(transactions.map(\.id))
                transactions.append(contentsOf: result.items.filter { !existingIDs.contains($0.id) })
                transactionTotal = result.total
                transactionPage = max(result.page, nextPage)
            }
            loadMoreErrorMessage = nil
            isLoadingMore = false
        }
        catch is CancellationError {
            if generation == transactionGeneration { isLoadingMore = false }
        }
        catch {
            guard generation == transactionGeneration else { return }
            isLoadingMore = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadMoreErrorMessage = Self.failureMessage(error, fallback: "加载更多失败，请重试")
        }
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let financeError = error as? PersonalFinanceError {
            let message = financeError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}
