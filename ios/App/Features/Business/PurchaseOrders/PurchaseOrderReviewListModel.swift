import Foundation
import Observation
import PurchaseOrders

/// 采购审核工作台列表模型：管理四个审核页签、关键字搜索、分页与页签计数。
///
/// 页签切换按审核视图重查列表并回到第 1 页；关键字变化同时刷新列表与计数；
/// 列表与计数请求独立失败，401 统一交由 AppSession 回到登录页。
@MainActor
@Observable
final class PurchaseOrderReviewListModel {
    let service: (any PurchaseOrdersReviewServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var selectedView: PurchaseOrderReviewTab = .pendingReview
    var draftKeyword: String = ""
    private(set) var items: [PurchaseOrderListItem] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var counts: PurchaseOrderReviewCounts?
    private(set) var countsErrorMessage: String?
    private(set) var isCountsLoading = false

    private let pageSize = PurchaseOrderLimits.defaultPageSize
    private var committedKeyword = ""
    private var loadGeneration = 0
    private var countsGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        service: (any PurchaseOrdersReviewServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        items.count < total
    }

    /// 当前关键字是否非空。
    var hasKeyword: Bool {
        !committedKeyword.isEmpty
    }

    /// 页签展示标题（计数未加载时仅显示名称）。
    func tabTitle(for view: PurchaseOrderReviewTab) -> String {
        guard let counts else { return view.title }
        return "\(view.title) \(counts.count(for: view))"
    }

    // MARK: - 加载

    /// 首次进入加载待审核列表与四个页签计数。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadFirstPage(initial: true)
        await loadCounts()
    }

    /// 下拉刷新：重拉当前页签列表与计数。
    func refresh() async {
        await reloadFirstPage(initial: items.isEmpty)
        await loadCounts()
    }

    /// 重试首屏失败。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
        if counts == nil {
            await loadCounts()
        }
    }

    /// 重试加载更多失败。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 重试页签计数。
    func retryCounts() async {
        await loadCounts()
    }

    /// 切换审核页签：重查对应视图并回到第 1 页，计数保持由关键字决定。
    func selectView(_ view: PurchaseOrderReviewTab) async {
        guard view != selectedView else { return }
        selectedView = view
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 搜索输入防抖（300ms）；清空立即查询。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            searchTask = Task { [weak self] in
                await self?.commitKeyword()
            }
            return
        }
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.commitKeyword()
        }
    }

    /// 回车立即查询。
    func submitKeyword() async {
        searchTask?.cancel()
        await commitKeyword()
    }

    /// 清除关键字并刷新列表与计数（空态操作）。
    func clearKeyword() async {
        searchTask?.cancel()
        draftKeyword = ""
        committedKeyword = ""
        await reloadFirstPage(initial: items.isEmpty)
        await loadCounts()
    }

    /// 触底加载下一页（仅当前条目是最后一条时触发）。
    func loadMoreIfNeeded(currentItem: PurchaseOrderListItem) async {
        guard currentItem.id == items.last?.id else { return }
        await loadNextPage()
    }

    // MARK: - 内部

    private func commitKeyword() async {
        let normalized = PurchaseOrdersLogic.normalizedKeyword(draftKeyword)
        guard normalized != committedKeyword else { return }
        committedKeyword = normalized
        await reloadFirstPage(initial: items.isEmpty)
        await loadCounts()
    }

    private func reloadFirstPage(initial: Bool) async {
        page = 1
        await reloadPage(1, initial: initial)
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = PurchaseOrderError.notConfigured.userMessage
            isInitialLoading = false
            isRefreshing = false
            return
        }
        loadGeneration += 1
        let generation = loadGeneration
        let pageToLoad = max(targetPage, 1)
        if initial || items.isEmpty {
            isInitialLoading = true
            isRefreshing = false
        }
        else {
            isRefreshing = true
        }
        errorMessage = nil
        loadMoreErrorMessage = nil
        let query = PurchaseOrderReviewListQuery(
            view: selectedView,
            keyword: committedKeyword,
            page: pageToLoad,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
            items = response.items
            total = response.total
            page = pageToLoad
            isInitialLoading = false
            isRefreshing = false
        }
        catch is CancellationError {
            guard generation == loadGeneration else { return }
            isInitialLoading = false
            isRefreshing = false
        }
        catch {
            guard generation == loadGeneration else { return }
            if Task.isCancelled {
                isInitialLoading = false
                isRefreshing = false
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = purchaseError.userMessage
            }
            else {
                errorMessage = "采购审核列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, !isRefreshing, hasMore else { return }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = PurchaseOrderReviewListQuery(
            view: selectedView,
            keyword: committedKeyword,
            page: nextPage,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
            items.append(contentsOf: response.items)
            total = response.total
            page = nextPage
            isLoadingMore = false
        }
        catch is CancellationError {
            guard generation == loadGeneration else { return }
            isLoadingMore = false
        }
        catch {
            guard generation == loadGeneration else { return }
            if Task.isCancelled {
                isLoadingMore = false
                return
            }
            isLoadingMore = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = purchaseError.userMessage
            }
            else {
                loadMoreErrorMessage = "加载更多失败，请稍后重试"
            }
        }
    }

    private func loadCounts() async {
        guard let service else { return }
        countsGeneration += 1
        let generation = countsGeneration
        isCountsLoading = true
        countsErrorMessage = nil
        do {
            let keyword = committedKeyword.isEmpty ? nil : committedKeyword
            let result = try await service.counts(keyword: keyword)
            guard generation == countsGeneration else { return }
            counts = result
            isCountsLoading = false
        }
        catch is CancellationError {
            guard generation == countsGeneration else { return }
            isCountsLoading = false
        }
        catch {
            guard generation == countsGeneration else { return }
            if Task.isCancelled {
                isCountsLoading = false
                return
            }
            isCountsLoading = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                countsErrorMessage = "页签数量加载失败：\(purchaseError.userMessage)"
            }
            else {
                countsErrorMessage = "页签数量加载失败，请稍后重试"
            }
        }
    }
}
