import Foundation
import Observation
import SalesOrders

/// 销售订单列表页模型：按视图模式管理筛选、分页、状态计数、金额汇总与出单人选项。
///
/// 列表使用单个 `view + statusSelection` 请求拿到服务端去重后的条目、总数与完整筛选汇总；
/// 状态计数与列表并发但独立失败，计数不包含状态选择；筛选/搜索变化回到第 1 页并刷新计数；
/// 出单人选项仅在筛选抽屉打开时懒加载，失败不影响列表与筛选应用。
@MainActor
@Observable
final class SalesOrderListModel {
    let viewMode: SalesOrderViewMode
    let service: (any SalesOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var filters: SalesOrderFilter
    var draftKeyword: String = ""
    private(set) var items: [SalesOrderListItem] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var statusCounts: SalesOrderStatusCounts?
    private(set) var statusCountsErrorMessage: String?
    private(set) var isCountsLoading = false
    private(set) var issuerOptions: [SalesOrderIssuerOption] = []
    private(set) var issuerOptionsErrorMessage: String?
    private(set) var isIssuerOptionsLoading = false

    private let pageSize = SalesOrderLimits.defaultPageSize
    private var loadGeneration = 0
    private var countsGeneration = 0
    private var issuerOptionsLoaded = false
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        viewMode: SalesOrderViewMode,
        service: (any SalesOrdersServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.viewMode = viewMode
        self.service = service
        self.onUnauthorized = onUnauthorized
        self.filters = .defaults(for: viewMode)
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        items.count < total
    }

    /// 当前视图模式允许的状态分桶（按服务端固定顺序）。
    var statusOptions: [SalesOrderStatusSelection] {
        SalesOrderStatusSelection.options(for: viewMode)
    }

    // MARK: - 加载

    /// 首次进入加载列表与状态计数。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        await reloadFirstPage(initial: true)
        await loadStatusCounts()
    }

    /// 下拉刷新：回到第 1 页重拉列表、计数，并刷新已加载的出单人选项。
    func refresh() async {
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
        if issuerOptionsLoaded {
            await loadIssuerOptions(force: true)
        }
    }

    /// 重试首屏失败。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 重试加载更多失败。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 重试状态计数。
    func retryStatusCounts() async {
        await loadStatusCounts()
    }

    /// 筛选抽屉打开时加载出单人选项（已成功加载则复用）。
    func loadIssuerOptionsIfNeeded() async {
        guard !issuerOptionsLoaded else {
            return
        }
        await loadIssuerOptions(force: false)
    }

    /// 重试出单人选项加载。
    func retryIssuerOptions() async {
        await loadIssuerOptions(force: true)
    }

    /// 输入框关键字变化防抖（300ms）后查询；清空立即查询。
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
            guard !Task.isCancelled else {
                return
            }
            await self?.commitKeyword()
        }
    }

    /// 回车立即查询。
    func submitKeyword() async {
        searchTask?.cancel()
        await commitKeyword()
    }

    /// 应用筛选抽屉草稿：收敛非法状态/日期后回到第 1 页并刷新状态计数。
    func applyFilters(_ next: SalesOrderFilter) async {
        searchTask?.cancel()
        let normalized = SalesOrdersLogic.normalizedFilter(next, for: viewMode)
        filters = normalized
        draftKeyword = normalized.keyword
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 重置全部筛选（含关键字），恢复当前视图默认状态。
    func resetAllFilters() async {
        searchTask?.cancel()
        draftKeyword = ""
        filters = .defaults(for: viewMode)
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 移除状态筛选（恢复默认）。
    func removeStatusFilter() async {
        filters.statusSelection = .defaultSelection(for: viewMode)
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除币种筛选。
    func removeCurrencyFilter() async {
        filters.currency = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除出单人筛选。
    func removeIssuerFilter() async {
        filters.issuer = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除付款状态筛选（仅全部订单视图生效）。
    func removePaymentStatusFilter() async {
        filters.paymentStatus = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除下单日期范围筛选。
    func removeDateRangeFilter() async {
        filters.dateFrom = nil
        filters.dateTo = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 触底加载下一页（仅当当前条目是最后一条时触发，避免重复请求）。
    func loadMoreIfNeeded(currentItem: SalesOrderListItem) async {
        guard currentItem.id == items.last?.id else {
            return
        }
        await loadNextPage()
    }

    // MARK: - 内部

    private func commitKeyword() async {
        let keyword = SalesOrdersLogic.normalizedKeyword(draftKeyword)
        guard keyword != filters.trimmedKeyword else {
            return
        }
        filters.keyword = keyword
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    private func reloadFirstPage(initial: Bool) async {
        page = 1
        await reloadPage(1, initial: initial)
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = SalesOrderError.notConfigured.userMessage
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
        let query = SalesOrderListQuery(
            viewMode: viewMode,
            filter: filters,
            page: pageToLoad,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else {
                return
            }
            items = response.items
            total = response.total
            page = pageToLoad
            isInitialLoading = false
            isRefreshing = false
        }
        catch is CancellationError {
            guard generation == loadGeneration else {
                return
            }
            isInitialLoading = false
            isRefreshing = false
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            if Task.isCancelled {
                isInitialLoading = false
                isRefreshing = false
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = salesOrderError.userMessage
            }
            else {
                errorMessage = "销售订单列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, !isRefreshing, hasMore else {
            return
        }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = SalesOrderListQuery(
            viewMode: viewMode,
            filter: filters,
            page: nextPage,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else {
                return
            }
            items.append(contentsOf: response.items)
            total = response.total
            page = nextPage
            isLoadingMore = false
        }
        catch is CancellationError {
            guard generation == loadGeneration else {
                return
            }
            isLoadingMore = false
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            if Task.isCancelled {
                isLoadingMore = false
                return
            }
            isLoadingMore = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = salesOrderError.userMessage
            }
            else {
                loadMoreErrorMessage = "加载更多失败，请稍后重试"
            }
        }
    }

    private func loadStatusCounts() async {
        guard let service else {
            return
        }
        countsGeneration += 1
        let generation = countsGeneration
        isCountsLoading = true
        statusCountsErrorMessage = nil
        let query = SalesOrderCountsQuery(viewMode: viewMode, filter: filters)
        do {
            let counts = try await service.statusCounts(query: query)
            guard generation == countsGeneration else {
                return
            }
            statusCounts = counts
            isCountsLoading = false
        }
        catch is CancellationError {
            guard generation == countsGeneration else {
                return
            }
            isCountsLoading = false
        }
        catch {
            guard generation == countsGeneration else {
                return
            }
            if Task.isCancelled {
                isCountsLoading = false
                return
            }
            isCountsLoading = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                statusCountsErrorMessage = "状态数量加载失败：\(salesOrderError.userMessage)"
            }
            else {
                statusCountsErrorMessage = "状态数量加载失败，请稍后重试"
            }
        }
    }

    private func loadIssuerOptions(force: Bool) async {
        guard let service else {
            issuerOptionsErrorMessage = SalesOrderError.notConfigured.userMessage
            return
        }
        if isIssuerOptionsLoading {
            return
        }
        if issuerOptionsLoaded, !force, !issuerOptions.isEmpty {
            return
        }
        isIssuerOptionsLoading = true
        issuerOptionsErrorMessage = nil
        do {
            let options = try await service.issuerOptions()
            issuerOptions = options
            issuerOptionsLoaded = true
            isIssuerOptionsLoading = false
        }
        catch is CancellationError {
            isIssuerOptionsLoading = false
        }
        catch {
            if Task.isCancelled {
                isIssuerOptionsLoading = false
                return
            }
            isIssuerOptionsLoading = false
            if let salesOrderError = error as? SalesOrderError {
                if salesOrderError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if salesOrderError.isForbidden {
                    issuerOptionsErrorMessage = "当前账号无权查看出单人选项"
                }
                else {
                    issuerOptionsErrorMessage = "出单人选项加载失败：\(salesOrderError.userMessage)"
                }
            }
            else {
                issuerOptionsErrorMessage = "出单人选项加载失败，请稍后重试"
            }
        }
    }
}
