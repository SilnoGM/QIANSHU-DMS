import Foundation
import Observation
import PersonalFinance

/// 提款申请列表模型：本人提款记录状态计数、分页、刷新、账户快照与提交后重置刷新。
@MainActor
@Observable
final class FundWithdrawalListModel {
    let service: (any PersonalFinanceServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    static let pageSize = PersonalFinanceLogic.pageSize

    private(set) var account: FundAccount?
    private(set) var isLoadingAccount = false
    private(set) var accountError: String?

    private(set) var items: [FundWithdrawal] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var selectedFilter: FundWithdrawalStatusFilter = .all
    private(set) var statusCounts: FundWithdrawalStatusCounts?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var noticeMessage: String?
    private(set) var actionErrorMessage: String?

    private var listGeneration = 0
    private var accountGeneration = 0
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var actionErrorTask: Task<Void, Never>?

    init(
        service: (any PersonalFinanceServing)?,
        permissions: [String] = [],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 是否可查看本人资金账户（有 read-self 权限时才请求账户）。
    var canReadAccount: Bool {
        permissions.contains("fund-accounts:read-self")
    }

    /// 是否具备新增提款权限（页面入口权限）。
    var canCreate: Bool {
        permissions.contains("fund-withdrawals:create")
    }

    /// 当前申请提款不可用原因；nil 表示可用。
    var applyUnavailableMessage: String? {
        if let accountError, !accountError.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return accountError
        }
        if !canReadAccount || account == nil {
            return "尚未开立资金账户，请联系财务"
        }
        return nil
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 状态页签标题（计数加载成功后附带数量）。
    func tabTitle(for filter: FundWithdrawalStatusFilter) -> String {
        guard let statusCounts else { return filter.title }
        return "\(filter.title) \(statusCounts.count(for: filter))"
    }

    // MARK: - 加载

    /// 首次进入加载账户（有权限时）与提款第 1 页。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadAll(initial: true)
    }

    /// 下拉刷新/重试：重拉账户与当前筛选第 1 页。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await reloadAll(initial: items.isEmpty)
        isRefreshing = false
    }

    /// 重试账户快照。
    func retryAccount() async {
        await loadAccount(showLoading: true)
    }

    /// 重试列表首屏。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 切换状态页签：回第 1 页并重载列表。
    func selectFilter(_ filter: FundWithdrawalStatusFilter) async {
        guard filter != selectedFilter else { return }
        selectedFilter = filter
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 列表滚动到末尾时加载下一页。
    func loadMoreIfNeeded(currentItem: FundWithdrawal) async {
        guard items.last?.id == currentItem.id else { return }
        guard hasMore, !isLoadingMore, loadMoreErrorMessage == nil else { return }
        await loadNextPage()
    }

    /// 创建提款成功：展示提示并回到全部第 1 页刷新列表与账户快照。
    func handleWithdrawalSubmitted(message: String) async {
        showNotice(message)
        if canReadAccount {
            await loadAccount(showLoading: false)
        }
        if selectedFilter != .all || page != 1 {
            selectedFilter = .all
            page = 1
            items = []
            total = 0
        }
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: items.isEmpty)
    }

    /// 展示成功提示（自动消失）。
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

    /// 展示操作错误提示（自动消失）。
    func showActionError(_ message: String) {
        actionErrorTask?.cancel()
        actionErrorMessage = message
        actionErrorTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, let self else { return }
            if self.actionErrorMessage == message {
                self.actionErrorMessage = nil
            }
        }
    }

    // MARK: - 内部加载

    private func reloadAll(initial: Bool) async {
        if canReadAccount {
            await loadAccount(showLoading: account == nil)
        }
        else {
            account = nil
            accountError = nil
            isLoadingAccount = false
        }
        await reloadFirstPage(initial: items.isEmpty && initial)
    }

    private func loadAccount(showLoading: Bool) async {
        guard canReadAccount else {
            account = nil
            accountError = nil
            isLoadingAccount = false
            return
        }
        accountGeneration += 1
        let generation = accountGeneration
        if showLoading {
            isLoadingAccount = true
        }
        accountError = nil
        guard let service else {
            account = nil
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
            account = nil
            isLoadingAccount = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            accountError = Self.failureMessage(error, fallback: "资金账户加载失败")
        }
    }

    private func reloadFirstPage(initial: Bool) async {
        listGeneration += 1
        let generation = listGeneration
        errorMessage = nil
        loadMoreErrorMessage = nil
        if initial {
            isLoading = true
        }
        guard let service else {
            errorMessage = PersonalFinanceError.notConfigured.userMessage
            isLoading = false
            return
        }
        do {
            let response = try await service.withdrawals(
                query: PersonalFinanceLogic.makeWithdrawalQuery(
                    page: 1,
                    statusFilter: selectedFilter
                )
            )
            guard generation == listGeneration else { return }
            items = response.items
            total = response.total
            page = max(response.page, 1)
            statusCounts = response.statusCounts
            errorMessage = nil
            isLoading = false
        }
        catch is CancellationError {
            if generation == listGeneration { isLoading = false }
        }
        catch {
            guard generation == listGeneration else { return }
            isLoading = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error, fallback: "加载提款记录失败")
        }
    }

    private func loadNextPage() async {
        guard !isLoadingMore, hasMore else { return }
        guard let service else {
            loadMoreErrorMessage = PersonalFinanceError.notConfigured.userMessage
            return
        }
        let generation = listGeneration
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let nextPage = page + 1
        do {
            let response = try await service.withdrawals(
                query: PersonalFinanceLogic.makeWithdrawalQuery(
                    page: nextPage,
                    statusFilter: selectedFilter
                )
            )
            guard generation == listGeneration else { return }
            if response.items.isEmpty {
                total = items.count
            }
            else {
                let existingIDs = Set(items.map(\.id))
                items.append(contentsOf: response.items.filter { !existingIDs.contains($0.id) })
                total = response.total
                page = max(response.page, nextPage)
            }
            statusCounts = response.statusCounts
            loadMoreErrorMessage = nil
            isLoadingMore = false
        }
        catch is CancellationError {
            if generation == listGeneration { isLoadingMore = false }
        }
        catch {
            guard generation == listGeneration else { return }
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

/// 提款申请详情模型：每次打开调用 `fund_withdrawals_get_self` 刷新最新状态与凭证。
@MainActor
@Observable
final class FundWithdrawalDetailModel {
    let initialRecord: FundWithdrawal
    let service: (any PersonalFinanceServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: FundWithdrawal?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private var generation = 0

    init(
        record: FundWithdrawal,
        service: (any PersonalFinanceServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.initialRecord = record
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 当前展示记录：详情加载成功后使用最新详情。
    var displayRecord: FundWithdrawal {
        detail ?? initialRecord
    }

    /// 重新读取详情；每次调用清空旧详情并展示加载态。
    func load() async {
        generation += 1
        let current = generation
        detail = nil
        errorMessage = nil
        isLoading = true
        guard let service else {
            isLoading = false
            errorMessage = PersonalFinanceError.notConfigured.userMessage
            return
        }
        do {
            let loaded = try await service.withdrawalDetail(id: initialRecord.id)
            guard current == generation else { return }
            detail = loaded
            isLoading = false
        }
        catch is CancellationError {
            guard current == generation else { return }
            isLoading = false
        }
        catch {
            guard current == generation else { return }
            isLoading = false
            if let financeError = error as? PersonalFinanceError, financeError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error)
        }
    }

    private static func failureMessage(_ error: Error) -> String {
        if let financeError = error as? PersonalFinanceError {
            let message = financeError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return "提款申请加载失败"
    }
}
