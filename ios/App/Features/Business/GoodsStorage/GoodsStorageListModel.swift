import Foundation
import Observation
import ShipmentStorage

/// 货物寄仓列表模型：状态页签计数、关键词防抖搜索、位置/仓库筛选、分页加载与下拉刷新。
///
/// 数据范围由服务端按 `shipment-storage:read` 全量返回，客户端不传范围参数；
/// 状态计数独立请求且不带状态条件，失败不阻塞列表，可单独重试；仓库词典按需加载。
/// 寄仓卡片上可触发的写操作类别（用于按钮忙碌态）。
enum GoodsStorageClaimAction: Equatable {
    case apply
    case withdraw
}

@MainActor
@Observable
final class GoodsStorageListModel {
    let service: (any ShipmentStorageServing)?
    let permissions: [String]
    let currentUserID: String
    private let onUnauthorized: @MainActor () -> Void

    /// 固定每页条数。
    static let pageSize = ShipmentStorageLogic.pageSize

    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var selectedStatus: ShipmentStorageStatusTab = ShipmentStorageLogic.defaultTab
    private(set) var selectedScope: ShipmentStorageScopeFilter = .all
    private(set) var selectedWarehouseValue: String?
    private(set) var items: [ShipmentStorageRecord] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var statusCounts: ShipmentStorageStatusCounts?
    private(set) var countsErrorMessage: String?
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var warehouseDictionaries: ShipmentStorageWarehouseDictionaries?
    private(set) var isLoadingDictionaries = false
    private(set) var dictionaryErrorMessage: String?
    private(set) var claimBusyRecordID: String?
    private(set) var claimBusyAction: GoodsStorageClaimAction?
    private(set) var actionNotice: String?
    private(set) var actionErrorMessage: String?

    private var listGeneration = 0
    private var countsGeneration = 0
    private var dictionaryGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var feedbackDismissTask: Task<Void, Never>?

    init(
        service: (any ShipmentStorageServing)?,
        permissions: [String] = [],
        currentUserID: String = "",
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.currentUserID = currentUserID
        self.onUnauthorized = onUnauthorized
    }

    // MARK: - 计算属性

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 当前生效筛选数量（位置范围 + 仓库）。
    var activeFilterCount: Int {
        (selectedScope == .all ? 0 : 1) + (selectedWarehouseValue == nil ? 0 : 1)
    }

    /// 当前位置筛选文案。
    var selectedScopeTitle: String {
        selectedScope.title
    }

    /// 当前仓库筛选文案：优先词典标签，否则回退稳定值。
    var selectedWarehouseTitle: String {
        guard let value = selectedWarehouseValue else { return "全部仓库" }
        return warehouseTitle(for: value)
    }

    /// 仓库值展示名（词典标签或回退值）。
    func warehouseTitle(for value: String) -> String {
        let all = warehouseDictionaries.map { $0.mainland + $0.overseas } ?? []
        return all.first { $0.value == value }?.label ?? value
    }

    /// 当前位置范围可选的仓库（词典未加载或失败时为空）。
    var availableWarehouseOptions: [ShipmentStorageWarehouseOption] {
        warehouseDictionaries?.options(for: selectedScope) ?? []
    }

    /// 指定位置范围可选的仓库（筛选抽屉草稿使用）。
    func warehouseOptions(for scope: ShipmentStorageScopeFilter) -> [ShipmentStorageWarehouseOption] {
        warehouseDictionaries?.options(for: scope) ?? []
    }


    /// 是否具备申请/撤回调货申请权限。
    var canRequestClaim: Bool {
        ShipmentStorageClaimLogic.hasClaimRequestPermission(permissions)
    }

    /// 当前是否有任一调货申请操作在途。
    var isClaimActionBusy: Bool {
        claimBusyRecordID != nil
    }

    /// 指定记录的申请调货禁用原因（nil 表示可申请）。
    func claimApplyDisabledReason(for record: ShipmentStorageRecord) -> String? {
        ShipmentStorageClaimLogic.claimApplyDisabledReason(record: record, permissions: permissions)
    }

    /// 指定记录的调货申请是否可由当前用户撤回。
    func canWithdrawClaim(for record: ShipmentStorageRecord) -> Bool {
        ShipmentStorageClaimLogic.canWithdrawClaim(
            record: record,
            permissions: permissions,
            currentUserID: currentUserID
        )
    }

    /// 该记录当前忙碌的操作类别；非本记录或空闲返回 nil。
    func busyClaimAction(for recordID: String) -> GoodsStorageClaimAction? {
        claimBusyRecordID == recordID ? claimBusyAction : nil
    }

    /// 状态页签标题（计数加载成功后附带数量）。
    func tabTitle(for tab: ShipmentStorageStatusTab) -> String {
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

    /// 下拉刷新：保留当前筛选与页签，重拉第 1 页与计数。
    func refresh() async {
        await reloadFirstPage(initial: items.isEmpty)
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

    /// 切换状态页签：清空列表回到第 1 页并重载。
    func selectStatus(_ tab: ShipmentStorageStatusTab) async {
        guard tab != selectedStatus else { return }
        selectedStatus = tab
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 应用位置范围与仓库筛选：回第 1 页并重载列表与计数。
    func applyFilters(
        scopeFilter: ShipmentStorageScopeFilter,
        warehouseValue: String?
    ) async {
        let normalizedWarehouse: String?
        if let raw = warehouseValue {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed == "ALL" {
                normalizedWarehouse = nil
            }
            else if let dictionaries = warehouseDictionaries {
                let allowed = Set(dictionaries.options(for: scopeFilter).map(\.value))
                normalizedWarehouse = allowed.contains(trimmed) ? trimmed : nil
            }
            else {
                normalizedWarehouse = trimmed
            }
        }
        else {
            normalizedWarehouse = nil
        }
        guard scopeFilter != selectedScope
            || normalizedWarehouse != selectedWarehouseValue
        else {
            return
        }
        selectedScope = scopeFilter
        selectedWarehouseValue = normalizedWarehouse
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 移除位置范围筛选（保留已选仓库）。
    func clearScopeFilter() async {
        guard selectedScope != .all else { return }
        selectedScope = .all
        page = 1
        items = []
        total = 0
        errorMessage = nil
        loadMoreErrorMessage = nil
        await reloadFirstPage(initial: true)
    }

    /// 移除仓库筛选。
    func clearWarehouseFilter() async {
        guard selectedWarehouseValue != nil else { return }
        selectedWarehouseValue = nil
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

    /// 触底加载下一页。
    func loadMoreIfNeeded(currentItem: ShipmentStorageRecord) async {
        guard currentItem.id == items.last?.id else { return }
        await loadNextPage()
    }

    /// 按需加载内地/海外仓筛选词典（筛选抽屉打开时调用）。
    func loadDictionariesIfNeeded(force: Bool = false) async {
        guard !isLoadingDictionaries else { return }
        if !force, warehouseDictionaries != nil { return }
        guard let service else {
            dictionaryErrorMessage = ShipmentStorageError.notConfigured.userMessage
            return
        }
        dictionaryGeneration += 1
        let generation = dictionaryGeneration
        isLoadingDictionaries = true
        dictionaryErrorMessage = nil
        defer {
            if generation == dictionaryGeneration {
                isLoadingDictionaries = false
            }
        }
        do {
            let dictionaries = try await service.warehouseDictionaries()
            guard generation == dictionaryGeneration else { return }
            warehouseDictionaries = dictionaries
            dictionaryErrorMessage = nil
            // 词典到达后收敛当前仓库筛选（避免保留不属于当前范围的旧值）。
            if let value = selectedWarehouseValue {
                let allowed = Set(dictionaries.options(for: selectedScope).map(\.value))
                if !allowed.isEmpty, !allowed.contains(value) {
                    selectedWarehouseValue = nil
                }
            }
        }
        catch is CancellationError {
            return
        }
        catch {
            guard generation == dictionaryGeneration else { return }
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return
            }
            dictionaryErrorMessage = "仓库筛选加载失败，请重试。"
        }
    }

    /// 重试仓库词典。
    func retryDictionaries() async {
        await loadDictionariesIfNeeded(force: true)
    }

    // MARK: - 调货申请与撤回

    /// 打开申请抽屉前重新读取最新明细并复核可申请资格；不满足时给出提示并刷新列表。
    func prepareClaim(record: ShipmentStorageRecord) async -> ShipmentStorageDetail? {
        guard canRequestClaim else {
            showActionError("无申请调货权限")
            return nil
        }
        guard claimBusyRecordID == nil else { return nil }
        if record.claimRequest != nil {
            showActionError(ShipmentStorageLogic.claimLockText)
            return nil
        }
        guard record.status == .inStorage else {
            showActionError("当前状态为「\(record.status.title)」，不能申请调货")
            return nil
        }
        guard let service else {
            showActionError(ShipmentStorageError.notConfigured.userMessage)
            return nil
        }
        claimBusyRecordID = record.id
        claimBusyAction = .apply
        clearActionFeedback()
        defer {
            claimBusyRecordID = nil
            claimBusyAction = nil
        }
        do {
            let detail = try await service.detail(id: record.id)
            if let reason = ShipmentStorageClaimLogic.claimApplyDisabledReason(
                record: detail.record,
                permissions: permissions
            ) {
                showActionError(reason)
                await refresh()
                return nil
            }
            return detail
        }
        catch is CancellationError {
            return nil
        }
        catch {
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return nil
            }
            showActionError(Self.failureMessage(error, fallback: "寄仓详情加载失败"))
            return nil
        }
    }

    /// 撤回调货申请：成功/失败均刷新列表与计数，成功提示「调货申请已撤回」。
    func withdrawClaim(record: ShipmentStorageRecord, requestID: String) async {
        guard canWithdrawClaim(for: record), record.claimRequest?.id == requestID else {
            return
        }
        guard claimBusyRecordID == nil else { return }
        guard let service else {
            showActionError(ShipmentStorageError.notConfigured.userMessage)
            return
        }
        claimBusyRecordID = record.id
        claimBusyAction = .withdraw
        clearActionFeedback()
        do {
            try await service.withdrawClaimRequest(
                storageRecordID: record.id,
                requestID: requestID
            )
            showActionNotice("调货申请已撤回")
        }
        catch is CancellationError {
            claimBusyRecordID = nil
            claimBusyAction = nil
            return
        }
        catch {
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                claimBusyRecordID = nil
                claimBusyAction = nil
                onUnauthorized()
                return
            }
            showActionError(Self.failureMessage(error, fallback: "撤回调货申请失败"))
        }
        claimBusyRecordID = nil
        claimBusyAction = nil
        // 失败多因申请已被他处处理：同样刷新列表，避免停留在过期锁定态。
        await refresh()
    }

    /// 展示短暂成功提示（4 秒自动消失）。
    func showActionNotice(_ message: String) {
        feedbackDismissTask?.cancel()
        actionErrorMessage = nil
        actionNotice = message
        scheduleFeedbackDismiss(message: message, isError: false)
    }

    /// 展示短暂错误提示（5 秒自动消失）。
    func showActionError(_ message: String) {
        feedbackDismissTask?.cancel()
        actionNotice = nil
        actionErrorMessage = message
        scheduleFeedbackDismiss(message: message, isError: true)
    }

    /// 清除操作提示。
    func clearActionFeedback() {
        feedbackDismissTask?.cancel()
        feedbackDismissTask = nil
        actionNotice = nil
        actionErrorMessage = nil
    }

    private func scheduleFeedbackDismiss(message: String, isError: Bool) {
        feedbackDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isError ? 5 : 4))
            guard !Task.isCancelled, let self else { return }
            if isError, self.actionErrorMessage == message {
                self.actionErrorMessage = nil
            }
            else if !isError, self.actionNotice == message {
                self.actionNotice = nil
            }
        }
    }

    private func commitKeyword() async {
        let normalized = ShipmentStorageLogic.normalizedKeyword(draftKeyword) ?? ""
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
        page = 1
        await reloadPage(1, initial: initial)
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = ShipmentStorageError.notConfigured.userMessage
            isInitialLoading = false
            isRefreshing = false
            return
        }
        listGeneration += 1
        let generation = listGeneration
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
        let query = ShipmentStorageLogic.makeQuery(
            page: pageToLoad,
            keyword: keyword,
            statusTab: selectedStatus,
            scopeFilter: selectedScope,
            warehouseValue: selectedWarehouseValue
        )
        do {
            let response = try await service.list(query: query)
            guard generation == listGeneration else { return }
            if pageToLoad > 1, response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(Self.pageSize))))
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
            await loadCounts()
        }
        catch is CancellationError {
            guard generation == listGeneration else { return }
            isInitialLoading = false
            isRefreshing = false
        }
        catch {
            guard generation == listGeneration else { return }
            if Task.isCancelled {
                isInitialLoading = false
                isRefreshing = false
                return
            }
            isInitialLoading = false
            isRefreshing = false
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = Self.failureMessage(error, fallback: "寄仓记录加载失败")
        }
    }

    private func loadNextPage() async {
        guard let service,
              !isLoadingMore,
              !isInitialLoading,
              !isRefreshing,
              hasMore
        else {
            return
        }
        let generation = listGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = ShipmentStorageLogic.makeQuery(
            page: nextPage,
            keyword: keyword,
            statusTab: selectedStatus,
            scopeFilter: selectedScope,
            warehouseValue: selectedWarehouseValue
        )
        do {
            let response = try await service.list(query: query)
            guard generation == listGeneration else { return }
            if response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(Self.pageSize))))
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
            guard generation == listGeneration else { return }
            isLoadingMore = false
        }
        catch {
            guard generation == listGeneration else { return }
            if Task.isCancelled {
                isLoadingMore = false
                return
            }
            isLoadingMore = false
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return
            }
            loadMoreErrorMessage = Self.failureMessage(error, fallback: "寄仓记录加载失败")
        }
    }

    private func loadCounts() async {
        guard let service else { return }
        countsGeneration += 1
        let generation = countsGeneration
        let query = ShipmentStorageLogic.makeStatusQuery(
            keyword: keyword,
            scopeFilter: selectedScope,
            warehouseValue: selectedWarehouseValue
        )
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
            if let storageError = error as? ShipmentStorageError, storageError.isUnauthorized {
                onUnauthorized()
                return
            }
            countsErrorMessage = Self.failureMessage(error, fallback: "状态数量加载失败")
        }
    }

    private static func failureMessage(_ error: Error, fallback: String) -> String {
        if let storageError = error as? ShipmentStorageError,
           let apiError = storageError.apiError
        {
            let message = apiError.message.trimmingCharacters(in: .whitespacesAndNewlines)
            if !message.isEmpty {
                return message
            }
        }
        return fallback
    }
}
