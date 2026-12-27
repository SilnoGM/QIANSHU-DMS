import Foundation
import MachineViewing
import Observation

/// 看机预约列表模型：状态/关键字/筛选、分页加载与状态计数。
///
/// 列表与状态计数并发但独立失败：计数失败只展示轻量重试，不阻塞列表；
/// 筛选/搜索变化回到第 1 页并同步刷新计数；状态切换只重拉列表（计数不含状态）；
/// 写操作完成后刷新当前页与计数，401 统一交给会话失效处理。
@MainActor
@Observable
final class MachineViewingListModel {
    let service: (any MachineViewingServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var filters: MachineViewingFilter = .defaults
    var draftKeyword: String = ""
    private(set) var items: [MachineViewing] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var statusCounts: MachineViewingStatusCounts?
    private(set) var statusCountsErrorMessage: String?
    private(set) var isCountsLoading = false

    private let pageSize = MachineViewingListQuery.defaultPageSize
    private var loadGeneration = 0
    private var countsGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        service: (any MachineViewingServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        items.count < total
    }

    // MARK: - 加载

    /// 首次进入加载列表与状态计数。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        await reloadPage(1, initial: true)
        await loadStatusCounts()
    }

    /// 下拉刷新：回到第 1 页重拉列表与状态计数。
    func refresh() async {
        page = 1
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 重试首屏失败。
    func retryInitial() async {
        await reloadPage(page, initial: items.isEmpty)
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

    /// 切换状态 Tab：只重拉列表（计数不含状态筛选）。
    func selectStatus(_ status: MachineViewingStatusFilter) async {
        guard status != filters.status else {
            return
        }
        filters.status = status
        await reloadPage(1, initial: items.isEmpty)
    }

    /// 应用筛选 Sheet 的状态/地点/机型/日期条件（保留关键字）。
    func applyFilters(
        status: MachineViewingStatusFilter,
        site: MachineViewingSite?,
        machineType: MachineViewingMachineType?,
        dateFrom: String?,
        dateTo: String?
    ) async {
        filters.status = status
        filters.site = site
        filters.machineType = machineType
        filters.dateFrom = dateFrom
        filters.dateTo = dateTo
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除状态筛选（恢复全部）。
    func removeStatusFilter() async {
        filters.status = .all
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除地点筛选。
    func removeSiteFilter() async {
        filters.site = nil
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除机型筛选。
    func removeMachineTypeFilter() async {
        filters.machineType = nil
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 清除日期筛选。
    func removeDateRangeFilter() async {
        filters.dateFrom = nil
        filters.dateTo = nil
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 重置全部筛选（含关键字与状态），恢复默认并回到第 1 页。
    func resetAllFilters() async {
        searchTask?.cancel()
        draftKeyword = ""
        filters = .defaults
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 触底加载下一页（仅当当前条目是最后一条时触发，避免重复请求）。
    func loadMoreIfNeeded(currentItem: MachineViewing) async {
        guard currentItem.id == items.last?.id else {
            return
        }
        await loadNextPage()
    }

    // MARK: - 写操作后刷新

    /// 新建成功：回到第 1 页刷新列表与计数。
    func handleCreated(_ viewing: MachineViewing) async {
        page = 1
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    /// 编辑/状态流转/手动标记成功：替换本地记录并刷新当前页与计数。
    func handleUpdated(_ viewing: MachineViewing) async {
        if let index = items.firstIndex(where: { $0.id == viewing.id }) {
            items[index] = viewing
        }
        await reloadPage(page, initial: false)
        if items.isEmpty, page > 1 {
            page -= 1
            await reloadPage(page, initial: false)
        }
        await loadStatusCounts()
    }

    /// 收到 409/404 等状态变化时刷新列表与计数，避免展示过期状态。
    func handleStateChanged() async {
        await reloadPage(page, initial: false)
        if items.isEmpty, page > 1 {
            page -= 1
            await reloadPage(page, initial: false)
        }
        await loadStatusCounts()
    }

    // MARK: - 内部

    private func commitKeyword() async {
        let trimmed = draftKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != filters.trimmedKeyword else {
            return
        }
        filters.keyword = trimmed
        await reloadPage(1, initial: items.isEmpty)
        await loadStatusCounts()
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = MachineViewingError.notConfigured.userMessage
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
        let query = MachineViewingListQuery(filter: filters, page: pageToLoad, pageSize: pageSize)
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
            return
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let viewingError = error as? MachineViewingError {
                if viewingError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = viewingError.userMessage
            }
            else {
                errorMessage = "预约列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, hasMore else {
            return
        }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = MachineViewingListQuery(filter: filters, page: nextPage, pageSize: pageSize)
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
            isLoadingMore = false
        }
        catch {
            guard generation == loadGeneration else {
                return
            }
            isLoadingMore = false
            if let viewingError = error as? MachineViewingError {
                if viewingError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = viewingError.userMessage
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
        let query = MachineViewingCountsQuery(filter: filters)
        do {
            let counts = try await service.statusCounts(query: query)
            guard generation == countsGeneration else {
                return
            }
            statusCounts = counts
            isCountsLoading = false
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == countsGeneration else {
                return
            }
            isCountsLoading = false
            if let viewingError = error as? MachineViewingError {
                if viewingError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                statusCountsErrorMessage = "状态数量加载失败：\(viewingError.userMessage)"
            }
            else {
                statusCountsErrorMessage = "状态数量加载失败，请稍后重试"
            }
        }
    }
}
