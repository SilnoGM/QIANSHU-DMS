import Foundation
import Observation
import PurchaseOrders

/// 采购订单列表页模型：按视图模式管理筛选、分页、状态计数与供应商选项。
///
/// 待办采购与全部采购共用同一模型；列表请求与状态计数并发且独立失败，筛选/搜索变化
/// 回到第 1 页并刷新计数；供应商选项仅在筛选抽屉打开时懒加载，失败不影响列表应用。
@MainActor
@Observable
final class PurchaseOrderListModel {
    let viewMode: PurchaseOrderViewMode
    let service: (any PurchaseOrdersServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var filters: PurchaseOrderFilter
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
    private(set) var statusCounts: PurchaseOrderStatusCounts?
    private(set) var statusCountsErrorMessage: String?
    private(set) var isCountsLoading = false
    private(set) var supplierOptions: [PurchaseOrderSupplierOption] = []
    private(set) var supplierOptionsErrorMessage: String?
    private(set) var isSupplierOptionsLoading = false

    private let pageSize = PurchaseOrderLimits.defaultPageSize
    private var loadGeneration = 0
    private var countsGeneration = 0
    private var supplierOptionsLoaded = false
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        viewMode: PurchaseOrderViewMode,
        service: (any PurchaseOrdersServing)?,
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

    /// 当前视图允许的状态选项。
    var statusOptions: [PurchaseOrderStatusSelection] {
        PurchaseOrderStatusSelection.options(for: viewMode)
    }

    // MARK: - 加载

    /// 首次进入加载列表与状态计数。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadFirstPage(initial: true)
        await loadStatusCounts()
    }

    /// 下拉刷新：重拉列表、计数，并刷新已加载的供应商选项。
    func refresh() async {
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
        if supplierOptionsLoaded {
            await loadSupplierOptions(force: true)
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

    /// 筛选抽屉打开时加载供应商选项。
    func loadSupplierOptionsIfNeeded() async {
        guard !supplierOptionsLoaded else { return }
        await loadSupplierOptions(force: false)
    }

    /// 重试供应商选项。
    func retrySupplierOptions() async {
        await loadSupplierOptions(force: true)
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

    /// 应用筛选抽屉草稿：收敛非法状态/日期后回到第 1 页并刷新计数。
    func applyFilters(_ next: PurchaseOrderFilter) async {
        searchTask?.cancel()
        let normalized = PurchaseOrdersLogic.normalizedFilter(next, for: viewMode)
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

    /// 清除供应商筛选。
    func removeSupplierFilter() async {
        filters.supplier = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除采购类型筛选。
    func removePurchaseTypeFilter() async {
        filters.purchaseType = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除履约状态筛选。
    func removeFulfillmentFilter() async {
        filters.fulfillmentStatus = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除付款状态筛选。
    func removePaymentStatusFilter() async {
        filters.paymentStatus = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除采购日期范围筛选。
    func removeDateRangeFilter() async {
        filters.orderDateFrom = nil
        filters.orderDateTo = nil
        await reloadFirstPage(initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 触底加载下一页（仅当前条目是最后一条时触发）。
    func loadMoreIfNeeded(currentItem: PurchaseOrderListItem) async {
        guard currentItem.id == items.last?.id else { return }
        await loadNextPage()
    }

    // MARK: - 内部

    private func commitKeyword() async {
        let keyword = PurchaseOrdersLogic.normalizedKeyword(draftKeyword)
        guard keyword != filters.trimmedKeyword else { return }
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
        let query = PurchaseOrderListQuery(
            viewMode: viewMode,
            filter: filters,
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
                errorMessage = "采购订单列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, !isRefreshing, hasMore else { return }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = PurchaseOrderListQuery(
            viewMode: viewMode,
            filter: filters,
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

    private func loadStatusCounts() async {
        guard let service else { return }
        countsGeneration += 1
        let generation = countsGeneration
        isCountsLoading = true
        statusCountsErrorMessage = nil
        let query = PurchaseOrderCountsQuery(viewMode: viewMode, filter: filters)
        do {
            let counts = try await service.statusCounts(query: query)
            guard generation == countsGeneration else { return }
            statusCounts = counts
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
                statusCountsErrorMessage = "状态数量加载失败：\(purchaseError.userMessage)"
            }
            else {
                statusCountsErrorMessage = "状态数量加载失败，请稍后重试"
            }
        }
    }

    private func loadSupplierOptions(force: Bool) async {
        guard let service else {
            supplierOptionsErrorMessage = PurchaseOrderError.notConfigured.userMessage
            return
        }
        if isSupplierOptionsLoading {
            return
        }
        if supplierOptionsLoaded, !force, !supplierOptions.isEmpty {
            return
        }
        isSupplierOptionsLoading = true
        supplierOptionsErrorMessage = nil
        do {
            let options = try await service.supplierOptions()
            supplierOptions = options
            supplierOptionsLoaded = true
            isSupplierOptionsLoading = false
        }
        catch is CancellationError {
            isSupplierOptionsLoading = false
        }
        catch {
            if Task.isCancelled {
                isSupplierOptionsLoading = false
                return
            }
            isSupplierOptionsLoading = false
            if let purchaseError = error as? PurchaseOrderError {
                if purchaseError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                if purchaseError.apiError?.statusCode == 403 {
                    supplierOptionsErrorMessage = "当前账号无权查看供应商选项"
                }
                else {
                    supplierOptionsErrorMessage = "供应商选项加载失败：\(purchaseError.userMessage)"
                }
            }
            else {
                supplierOptionsErrorMessage = "供应商选项加载失败，请稍后重试"
            }
        }
    }
}
