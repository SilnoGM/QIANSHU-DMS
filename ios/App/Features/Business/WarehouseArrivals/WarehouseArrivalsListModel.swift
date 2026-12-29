import Foundation
import Observation
import PurchaseShipments

/// 到仓货件列表模型：双视图页签、仓库筛选与逐仓库计数、搜索、分页与目的地仓库字典。
///
/// 列表、状态计数与仓库字典并行且独立失败；视图/仓库/搜索变化回到第 1 页；
/// 列表与计数固定排除寄仓池（服务层固定传 `excludeStoragePool=true`）；401 交会话失效。
@MainActor
@Observable
final class WarehouseArrivalsListModel {
    let service: (any PurchaseShipmentsServing)?
    private let onUnauthorized: @MainActor () -> Void

    private(set) var selectedView: ShipmentView = .warehouseReceived
    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var selectedWarehouseValue: String?
    private(set) var items: [ShipmentListItem] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var counts: ShipmentStatusCounts?
    private(set) var countsErrorMessage: String?
    private(set) var warehouseDictionary: [ShipmentWarehouseDictionaryItem]?
    private(set) var warehouseDictionaryErrorMessage: String?
    private(set) var isWarehouseDictionaryMissing = false

    private let pageSize = ShipmentLimits.defaultPageSize
    private var loadGeneration = 0
    private var countsGeneration = 0
    private var dictionaryGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        service: (any PurchaseShipmentsServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 是否还有下一页：以页码与总数判断，覆盖末页回退重载后的非累计列表。
    var hasMore: Bool {
        page * pageSize < total
    }

    /// 是否存在关键词或仓库筛选。
    var hasAnyFilter: Bool {
        !keyword.isEmpty || selectedWarehouseValue != nil
    }

    /// 当前仓库筛选页签选项。
    var warehouseOptions: [ShipmentWarehouseOption] {
        ShipmentLogic.warehouseOptions(
            dictionary: warehouseDictionary,
            selectedValue: selectedWarehouseValue
        )
    }

    /// 视图页签展示标题。
    func tabTitle(for view: ShipmentView) -> String {
        guard let count = ShipmentLogic.viewTabCount(
            view: view,
            counts: counts,
            countsFailed: countsErrorMessage != nil
        ) else {
            return view.title
        }
        return "\(view.title) \(count)"
    }

    /// 仓库筛选选项计数：失败/加载中/仓库无数据返回 nil。
    func warehouseTabCount(for option: ShipmentWarehouseOption) -> Int? {
        ShipmentLogic.warehouseTabCount(
            warehouseValue: option.value,
            view: selectedView,
            counts: counts,
            countsFailed: countsErrorMessage != nil
        )
    }

    /// 仓库页签展示标题。
    func warehouseTabTitle(for option: ShipmentWarehouseOption) -> String {
        guard let count = warehouseTabCount(for: option) else {
            return option.title
        }
        return "\(option.title) \(count)"
    }

    /// 当前已选仓库筛选展示名；未选时为「全部仓库」。
    var selectedWarehouseTitle: String {
        guard let selectedWarehouseValue else { return "全部仓库" }
        return warehouseOptions.first { $0.value == selectedWarehouseValue }?.title
            ?? selectedWarehouseValue
    }

    // MARK: - 加载

    /// 首次进入并行加载列表、状态计数与目的地仓库字典。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        async let list: Void = reloadFirstPage(initial: true)
        async let count: Void = loadCounts()
        async let dictionary: Void = loadWarehouseDictionary(force: false)
        _ = await (list, count, dictionary)
    }

    /// 下拉刷新：重拉当前列表与计数；字典缺失/失败时补拉。
    func refresh() async {
        let shouldReloadDictionary = warehouseDictionary == nil || warehouseDictionaryErrorMessage != nil
        async let list: Void = reloadFirstPage(initial: items.isEmpty)
        async let count: Void = loadCounts()
        if shouldReloadDictionary {
            async let dictionary: Void = loadWarehouseDictionary(force: true)
            _ = await (list, count, dictionary)
        }
        else {
            _ = await (list, count)
        }
    }

    /// 重试首屏失败。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
        if counts == nil || countsErrorMessage != nil {
            await loadCounts()
        }
        if warehouseDictionary == nil || warehouseDictionaryErrorMessage != nil {
            await loadWarehouseDictionary(force: true)
        }
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 重试状态计数。
    func retryCounts() async {
        await loadCounts()
    }

    /// 重试目的地仓库字典。
    func retryWarehouseDictionary() async {
        await loadWarehouseDictionary(force: true)
    }

    /// 切换视图页签：回第 1 页并刷新列表（计数覆盖全部视图无需重拉）。
    func selectView(_ view: ShipmentView) async {
        guard view != selectedView else { return }
        selectedView = view
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 切换仓库筛选：回第 1 页并刷新列表（全局与逐仓库计数不随仓库选择变化）。
    func selectWarehouse(_ value: String?) async {
        let normalized = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        let next = normalized?.isEmpty == false ? normalized : nil
        guard next != selectedWarehouseValue else { return }
        selectedWarehouseValue = next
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

    /// 清除关键词与仓库筛选并刷新列表与计数。
    func clearFilters() async {
        searchTask?.cancel()
        draftKeyword = ""
        keyword = ""
        selectedWarehouseValue = nil
        page = 1
        items = []
        total = 0
        errorMessage = nil
        await reloadFirstPage(initial: true)
        await loadCounts()
    }

    /// 触底加载下一页。
    func loadMoreIfNeeded(currentItem: ShipmentListItem) async {
        guard currentItem.id == items.last?.id else { return }
        await loadNextPage()
    }

    // MARK: - 内部

    private func commitKeyword() async {
        let normalized = ShipmentLogic.normalizedKeyword(draftKeyword)
        guard normalized != keyword else { return }
        keyword = normalized
        await reloadFirstPage(initial: items.isEmpty)
        await loadCounts()
    }

    private func reloadFirstPage(initial: Bool) async {
        page = 1
        await reloadPage(1, initial: initial)
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = ShipmentError.notConfigured.userMessage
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
        let query = ShipmentListQuery(
            view: selectedView,
            keyword: keyword,
            destinationWarehouseValue: selectedWarehouseValue,
            page: pageToLoad,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
            if pageToLoad > 1, response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(pageSize))))
                if lastPage < pageToLoad {
                    page = lastPage
                    await reloadPage(lastPage, initial: false)
                    return
                }
            }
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
            if let shipmentError = error as? ShipmentError {
                if shipmentError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = shipmentError.userMessage
            }
            else {
                errorMessage = "到仓货件列表加载失败，请稍后重试"
            }
        }
    }

    private func loadNextPage() async {
        guard let service, !isLoadingMore, !isInitialLoading, !isRefreshing, hasMore else { return }
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = ShipmentListQuery(
            view: selectedView,
            keyword: keyword,
            destinationWarehouseValue: selectedWarehouseValue,
            page: nextPage,
            pageSize: pageSize
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
            if response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(pageSize))))
                if lastPage < nextPage {
                    isLoadingMore = false
                    page = lastPage
                    await reloadPage(lastPage, initial: false)
                    return
                }
            }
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
            if let shipmentError = error as? ShipmentError {
                if shipmentError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = shipmentError.userMessage
            }
            else {
                loadMoreErrorMessage = "加载更多失败，请稍后重试"
            }
        }
    }

    private func loadCounts() async {
        guard let service else {
            countsErrorMessage = "视图数量加载失败"
            return
        }
        countsGeneration += 1
        let generation = countsGeneration
        countsErrorMessage = nil
        do {
            let keywordValue = keyword.isEmpty ? nil : keyword
            let result = try await service.statusCounts(keyword: keywordValue)
            guard generation == countsGeneration else { return }
            counts = result
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == countsGeneration else { return }
            if Task.isCancelled { return }
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            countsErrorMessage = "视图数量加载失败"
        }
    }

    private func loadWarehouseDictionary(force: Bool) async {
        guard let service else {
            warehouseDictionaryErrorMessage = "仓库筛选加载失败"
            return
        }
        if !force, warehouseDictionary != nil || isWarehouseDictionaryMissing {
            return
        }
        dictionaryGeneration += 1
        let generation = dictionaryGeneration
        warehouseDictionaryErrorMessage = nil
        do {
            let items = try await service.warehouseDictionary()
            guard generation == dictionaryGeneration else { return }
            warehouseDictionary = items
            isWarehouseDictionaryMissing = items.isEmpty
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == dictionaryGeneration else { return }
            if Task.isCancelled { return }
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            warehouseDictionary = nil
            isWarehouseDictionaryMissing = false
            warehouseDictionaryErrorMessage = "仓库筛选加载失败"
        }
    }
}
