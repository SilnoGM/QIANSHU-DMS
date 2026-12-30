import Foundation
import InvoiceRequests
import Observation

/// 开票记录列表模型：状态页签计数、关键词防抖搜索、分页加载与刷新。
///
/// 数据范围由服务端按 `invoice-requests:read` 与归属判定（无 `:read-all`/`data-scope:all`
/// 时仅返回本人记录），客户端不传范围参数；状态计数独立请求且仅受关键词影响，失败不阻塞列表。
@MainActor
@Observable
final class InvoiceRequestListModel {
    let service: (any InvoiceRequestsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    static let pageSize = InvoiceRequestLogic.pageSize

    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var selectedTab: InvoiceRequestStatusTab = InvoiceRequestLogic.defaultTab
    private(set) var items: [InvoiceRequestRecord] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var statusCounts: InvoiceRequestStatusCounts?
    private(set) var countsErrorMessage: String?
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var noticeMessage: String?

    private var listGeneration = 0
    private var countsGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        service: (any InvoiceRequestsServing)?,
        permissions: [String] = [],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 是否具备开票申请创建权限。
    var canCreate: Bool {
        permissions.contains("invoice-requests:create")
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 状态页签标题（计数加载成功后附带数量）。
    func tabTitle(for tab: InvoiceRequestStatusTab) -> String {
        guard let statusCounts else { return tab.title }
        return "\(tab.title) \(statusCounts.count(for: tab))"
    }

    // MARK: - 列表加载

    /// 首次进入加载第 1 页与状态计数。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadFirstPage(initial: true)
    }

    /// 下拉刷新：保留页签/关键词，重拉第 1 页与计数。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await reloadFirstPage(initial: items.isEmpty)
        isRefreshing = false
    }

    /// 重试首屏列表加载。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
    }

    /// 重试状态计数（不重载列表）。
    func retryCounts() async {
        await loadCounts()
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 切换状态页签：回到第 1 页并重载列表与计数。
    func selectTab(_ tab: InvoiceRequestStatusTab) async {
        guard tab != selectedTab else { return }
        searchTask?.cancel()
        selectedTab = tab
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 输入关键词：300ms 防抖后提交搜索；清空立即恢复全量列表。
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

    /// 回车立即提交搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await applyKeyword()
    }

    /// 清空关键词立即恢复全量列表与计数。
    func clearKeyword() async {
        searchTask?.cancel()
        guard !draftKeyword.isEmpty || keyword != "" else { return }
        draftKeyword = ""
        keyword = ""
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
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

    /// 当前列表项加载到末尾时触发下一页。
    func loadMoreIfNeeded(currentItem: InvoiceRequestRecord) async {
        guard items.last?.id == currentItem.id else { return }
        guard hasMore, !isLoadingMore, loadMoreErrorMessage == nil else { return }
        await loadNextPage()
    }

    // MARK: - 内部加载

    private func applyKeyword() async {
        let normalized = InvoiceRequestLogic.normalizedKeyword(draftKeyword) ?? ""
        guard normalized != keyword else { return }
        keyword = normalized
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    private func reloadFirstPage(initial: Bool) async {
        listGeneration += 1
        let generation = listGeneration
        errorMessage = nil
        loadMoreErrorMessage = nil
        if initial {
            isInitialLoading = true
        }
        await loadListFirstPage(generation: generation)
        await loadCounts()
        if generation == listGeneration {
            isInitialLoading = false
        }
    }

    private func loadListFirstPage(generation: Int) async {
        guard let service else {
            errorMessage = InvoiceRequestError.notConfigured.userMessage
            return
        }
        let query = InvoiceRequestLogic.makeQuery(
            page: 1,
            keyword: keyword,
            tab: selectedTab
        )
        do {
            let result = try await service.list(query: query)
            guard generation == listGeneration else { return }
            items = result.items
            total = result.total
            page = max(result.page, 1)
            errorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == listGeneration else { return }
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error, fallback: "开票记录加载失败，请重试")
        }
    }

    private func loadCounts() async {
        guard let service else {
            countsErrorMessage = InvoiceRequestError.notConfigured.userMessage
            return
        }
        countsGeneration += 1
        let generation = countsGeneration
        let query = InvoiceRequestLogic.makeStatusQuery(keyword: keyword)
        do {
            let counts = try await service.statusCounts(query: query)
            guard generation == countsGeneration else { return }
            statusCounts = counts
            countsErrorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == countsGeneration else { return }
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return
            }
            countsErrorMessage = Self.failureMessage(error, fallback: "状态数量加载失败")
        }
    }

    private func loadNextPage() async {
        guard !isLoadingMore, hasMore else { return }
        guard let service else {
            loadMoreErrorMessage = InvoiceRequestError.notConfigured.userMessage
            return
        }
        let generation = listGeneration
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let nextPage = page + 1
        let query = InvoiceRequestLogic.makeQuery(
            page: nextPage,
            keyword: keyword,
            tab: selectedTab
        )
        do {
            let result = try await service.list(query: query)
            guard generation == listGeneration else { return }
            if result.items.isEmpty {
                // 数据在翻页期间被删减时收敛总数，避免无限触发加载更多。
                total = items.count
            }
            else {
                let existingIDs = Set(items.map(\.id))
                items.append(contentsOf: result.items.filter { !existingIDs.contains($0.id) })
                total = result.total
                page = max(result.page, nextPage)
            }
            loadMoreErrorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == listGeneration else { return }
            if let invoiceError = error as? InvoiceRequestError, invoiceError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadMoreErrorMessage = Self.failureMessage(error, fallback: "加载更多失败，请重试")
        }
        if generation == listGeneration {
            isLoadingMore = false
        }
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let invoiceError = error as? InvoiceRequestError {
            let message = invoiceError.userMessage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}
