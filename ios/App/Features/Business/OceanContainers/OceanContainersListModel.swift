import Foundation
import Observation
import OceanContainers
import PurchaseShipments

/// 单个柜次展开后的明细加载状态。
struct OceanContainerDetailState: Equatable {
    enum Status: Equatable {
        case loading
        case ready
        case failed
    }

    var status: Status
    var items: [OceanContainerLine]
    var total: Int
    var page: Int
    var pageSize: Int
    var isLoadingMore: Bool
    var errorMessage: String?
    var loadMoreErrorMessage: String?

    /// 是否还有下一页明细（按已加载页码与总数判断）。
    var hasMore: Bool {
        page * pageSize < total
    }
}

/// 装柜明细抽屉定位。
struct OceanContainerDrawerTarget: Identifiable, Equatable {
    let containerID: String
    let containerName: String
    let lineID: String

    var id: String {
        "\(containerID)|\(lineID)"
    }
}

/// 来源订单导航目标（销售/采购详情压栈）。
enum OceanContainerNavigationTarget: Hashable, Identifiable {
    case sales(String)
    case purchase(String)

    var id: String {
        switch self {
        case .sales(let id): "sales-\(id)"
        case .purchase(let id): "purchase-\(id)"
        }
    }
}

/// 海运柜次列表模型（个人页与全部柜次页共用）：列表分页/搜索、按范围展开明细、
/// 明细抽屉重新请求、来源订单复核与复制收件信息协调。
///
/// 个人页 SELF 走个人接口；个人页 ALL 与全部柜次页的明细/详情走全部接口。
/// 列表刷新、搜索或重试会清空展开项、明细缓存与抽屉；明细总数与卡片计数不一致时
/// 回写计数、清空该柜明细并关闭该柜抽屉。
@MainActor
@Observable
final class OceanContainersListModel {
    let mode: OceanContainerListMode
    let service: (any OceanContainersServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    /// 柜次列表固定每页条数。
    static let pageSize = 20
    /// 柜次明细分页每页条数。
    static let detailPageSize = 20

    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var rows: [OceanContainerOverview] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var dataScope: OceanContainerDataScope
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var actionErrorMessage: String?
    private(set) var resolvingSourceKey: String?

    private(set) var expandedIDs: Set<String> = []
    private var details: [String: OceanContainerDetailState] = [:]

    private(set) var drawerTarget: OceanContainerDrawerTarget?
    private(set) var drawerLine: OceanContainerLine?
    private(set) var isLoadingDrawer = false
    private(set) var drawerErrorMessage: String?

    private var listGeneration = 0
    private var contentEpoch = 0
    private var detailGenerations: [String: Int] = [:]
    private var drawerGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?

    init(
        mode: OceanContainerListMode,
        service: (any OceanContainersServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.mode = mode
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
        self.dataScope = mode == .all ? .all : .selfOnly
    }

    // MARK: - 计算属性

    /// 当前数据范围：全部柜次页固定 ALL；个人页取服务端返回的 dataScope。
    var detailScope: OceanContainerDataScope {
        mode == .all ? .all : dataScope
    }

    /// 是否还有下一页柜次。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 列表空态说明。
    var emptyDescription: String {
        OceanContainerLogic.listEmptyDescription(mode: mode, scope: detailScope)
    }

    /// 汇总指标标签（我的/整柜）。
    var summaryLabels: (weight: String, volume: String) {
        OceanContainerLogic.summaryLabels(scope: detailScope)
    }

    /// 是否展示来源列/入口（全部柜次页整列隐藏）。
    var showsSourceColumn: Bool {
        mode == .personal
    }

    /// 个人页且具备销售订单修改权限时，明细行展示修改代收/修改信息/取消代收入口。
    var canModifyLines: Bool {
        mode == .personal && permissions.contains("sales-orders:update")
    }

    /// 当前柜次明细状态（读取以触发观察）。
    func detailState(for containerID: String) -> OceanContainerDetailState? {
        details[containerID]
    }

    /// 柜次是否展开。
    func isExpanded(_ containerID: String) -> Bool {
        expandedIDs.contains(containerID)
    }

    /// 柜次是否有当前范围的明细可加载。
    func hasDetails(_ container: OceanContainerOverview) -> Bool {
        OceanContainerLogic.hasDetails(container: container, scope: detailScope)
    }

    /// 明细行是否归属本人（SELF 恒 true；ALL 看 mine）。
    func isLineMine(_ line: OceanContainerLine) -> Bool {
        OceanContainerLogic.isLineMine(line: line, scope: detailScope)
    }

    /// 是否展示明细行「木架补报」入口：个人页、具备包装费用提报权限且柜次仓库为开放木架提报的仓库。
    func showsPackagingReportAction(container: OceanContainerOverview) -> Bool {
        mode == .personal
            && permissions.contains(PackagingCostLogic.createPermission)
            && PackagingCostLogic.isWoodenPackingWarehouse(container.warehouseValue)
    }

    /// 当前明细是否可点击「木架补报」：入口开放、明细归属本人且存在关联货件。
    func canOpenPackagingReport(
        container: OceanContainerOverview,
        line: OceanContainerLine
    ) -> Bool {
        container.myItemCount > 0
            && showsPackagingReportAction(container: container)
            && isLineMine(line)
            && OceanContainerLogic.nonEmpty(line.shipmentID) != nil
    }

    /// 明细行来源订单是否可点击。
    func canOpenSource(kind: OceanContainerSourceKind, line: OceanContainerLine) -> Bool {
        OceanContainerLogic.canOpenSource(
            kind: kind,
            line: line,
            scope: detailScope,
            mode: mode,
            permissions: permissions
        )
    }

    /// 柜次空明细标题/提示。
    func emptyDetailsTitle(for container: OceanContainerOverview) -> String {
        OceanContainerLogic.emptyDetailsTitle(scope: detailScope, container: container)
    }

    func emptyDetailsHint(for container: OceanContainerOverview) -> String {
        OceanContainerLogic.emptyDetailsHint(scope: detailScope, container: container)
    }

    // MARK: - 列表加载

    /// 首次进入加载第 1 页。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        resetDetailCache()
        await reloadPage(1, initial: true)
    }

    /// 下拉刷新：清空展开/明细缓存并回到第 1 页（与 Web reload 一致）。
    func refresh() async {
        resetDetailCache()
        await reloadPage(1, initial: rows.isEmpty)
    }

    /// 重试首屏失败。
    func retryInitial() async {
        resetDetailCache()
        await reloadPage(1, initial: rows.isEmpty)
    }

    /// 重试加载更多柜次。
    func retryLoadMore() async {
        await loadNextPage()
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

    /// 触底加载下一页柜次。
    func loadMoreIfNeeded(currentItem: OceanContainerOverview) async {
        guard currentItem.id == rows.last?.id else { return }
        await loadNextPage()
    }

    /// 关闭来源跳转错误提示。
    func dismissActionError() {
        actionErrorMessage = nil
    }

    private func commitKeyword() async {
        let normalized = OceanContainerLogic.normalizedSearch(draftKeyword) ?? ""
        guard normalized != keyword else { return }
        keyword = normalized
        resetDetailCache()
        await reloadPage(1, initial: rows.isEmpty)
    }

    private func reloadPage(_ targetPage: Int, initial: Bool) async {
        guard let service else {
            errorMessage = OceanContainerError.notConfigured.userMessage
            isInitialLoading = false
            isRefreshing = false
            return
        }
        listGeneration += 1
        let generation = listGeneration
        let pageToLoad = max(targetPage, 1)
        if initial || rows.isEmpty {
            isInitialLoading = true
            isRefreshing = false
        }
        else {
            isRefreshing = true
        }
        errorMessage = nil
        loadMoreErrorMessage = nil
        actionErrorMessage = nil
        let query = OceanContainerQuery(
            page: pageToLoad,
            pageSize: Self.pageSize,
            search: keyword.isEmpty ? nil : keyword
        )
        do {
            let response = try await service.list(mode: mode, query: query)
            guard generation == listGeneration else { return }
            if pageToLoad > 1, response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(Self.pageSize))))
                if lastPage < pageToLoad {
                    page = lastPage
                    resetDetailCache()
                    await reloadPage(lastPage, initial: false)
                    return
                }
            }
            dataScope = mode == .all ? .all : response.dataScope
            rows = response.items
            total = response.total
            page = pageToLoad
            isInitialLoading = false
            isRefreshing = false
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
            if let containerError = error as? OceanContainerError {
                if containerError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                errorMessage = Self.listErrorMessage(for: containerError, mode: mode)
            }
            else {
                errorMessage = mode == .all
                    ? "全部柜次列表加载失败，请重试。"
                    : "柜次列表加载失败，请重试。"
            }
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
        let query = OceanContainerQuery(
            page: nextPage,
            pageSize: Self.pageSize,
            search: keyword.isEmpty ? nil : keyword
        )
        do {
            let response = try await service.list(mode: mode, query: query)
            guard generation == listGeneration else { return }
            if response.items.isEmpty, response.total > 0 {
                let lastPage = max(1, Int(ceil(Double(response.total) / Double(Self.pageSize))))
                if lastPage < nextPage {
                    isLoadingMore = false
                    page = lastPage
                    resetDetailCache()
                    await reloadPage(lastPage, initial: false)
                    return
                }
            }
            dataScope = mode == .all ? .all : response.dataScope
            rows.append(contentsOf: response.items)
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
            if let containerError = error as? OceanContainerError {
                if containerError.isUnauthorized {
                    onUnauthorized()
                    return
                }
                loadMoreErrorMessage = Self.listErrorMessage(for: containerError, mode: mode)
            }
            else {
                loadMoreErrorMessage = "柜次列表加载失败，请重试。"
            }
        }
    }

    // MARK: - 展开明细

    /// 展开或收起柜次；首次展开时加载明细第 1 页（20 条）。
    func toggleExpanded(_ container: OceanContainerOverview) async {
        if expandedIDs.contains(container.id) {
            expandedIDs.remove(container.id)
            return
        }
        expandedIDs.insert(container.id)
        guard hasDetails(container), details[container.id] == nil else { return }
        await requestDetailPage(containerID: container.id, page: 1, append: false)
    }

    /// 重试该柜次失败的明细首屏。
    func retryDetails(_ container: OceanContainerOverview) async {
        guard hasDetails(container) else { return }
        await requestDetailPage(containerID: container.id, page: 1, append: false)
    }

    /// 加载该柜次下一页明细分页（累加）。
    func loadMoreDetails(_ container: OceanContainerOverview) async {
        guard hasDetails(container),
              let detail = details[container.id],
              detail.status == .ready,
              detail.hasMore,
              !detail.isLoadingMore
        else {
            return
        }
        await requestDetailPage(containerID: container.id, page: detail.page + 1, append: true)
    }

    private func requestDetailPage(
        containerID: String,
        page targetPage: Int,
        append: Bool
    ) async {
        guard let service,
              let container = rows.first(where: { $0.id == containerID }),
              hasDetails(container)
        else {
            return
        }
        let epoch = contentEpoch
        let generation = (detailGenerations[containerID] ?? 0) + 1
        detailGenerations[containerID] = generation
        let pageSize = Self.detailPageSize
        let pageToLoad = max(targetPage, 1)
        let previous = details[containerID]
        if append {
            details[containerID] = OceanContainerDetailState(
                status: .ready,
                items: previous?.items ?? [],
                total: previous?.total ?? 0,
                page: previous?.page ?? 1,
                pageSize: pageSize,
                isLoadingMore: true,
                errorMessage: nil,
                loadMoreErrorMessage: nil
            )
        }
        else {
            details[containerID] = OceanContainerDetailState(
                status: .loading,
                items: [],
                total: previous?.total ?? 0,
                page: pageToLoad,
                pageSize: pageSize,
                isLoadingMore: false,
                errorMessage: nil,
                loadMoreErrorMessage: nil
            )
        }
        do {
            let response = try await service.items(
                containerID: containerID,
                page: pageToLoad,
                pageSize: pageSize,
                scope: detailScope
            )
            guard epoch == contentEpoch, detailGenerations[containerID] == generation else { return }
            let authoritativeTotal = response.total
            let knownTotal = detailScope == .all ? container.itemCount : container.myItemCount
            if authoritativeTotal != knownTotal {
                // 新的权威计数意味着归属或整柜集合变化：更新卡片计数、丢弃该柜本地明细并关闭其抽屉。
                updateContainerItemCount(
                    containerID: containerID,
                    total: authoritativeTotal
                )
                if drawerTarget?.containerID == containerID {
                    closeLineDetail()
                }
                details[containerID] = nil
                detailGenerations[containerID] = generation
                if authoritativeTotal == 0 {
                    details[containerID] = OceanContainerDetailState(
                        status: .ready,
                        items: [],
                        total: 0,
                        page: 1,
                        pageSize: pageSize,
                        isLoadingMore: false,
                        errorMessage: nil,
                        loadMoreErrorMessage: nil
                    )
                    return
                }
                if append || pageToLoad > 1 {
                    // 追加分页遇到总数变化：从第 1 页重新加载，避免拼接旧页。
                    await requestDetailPage(containerID: containerID, page: 1, append: false)
                    return
                }
                // 首屏总数变化按本次响应继续渲染最新第 1 页。
            }
            if authoritativeTotal == 0 {
                details[containerID] = OceanContainerDetailState(
                    status: .ready,
                    items: [],
                    total: 0,
                    page: 1,
                    pageSize: pageSize,
                    isLoadingMore: false,
                    errorMessage: nil,
                    loadMoreErrorMessage: nil
                )
                return
            }
            if pageToLoad > 1, response.items.isEmpty {
                let validPage = max(1, Int(ceil(Double(authoritativeTotal) / Double(pageSize))))
                if validPage != pageToLoad {
                    await requestDetailPage(containerID: containerID, page: validPage, append: append)
                    return
                }
            }
            let items: [OceanContainerLine]
            if append, let previous, authoritativeTotal == knownTotal {
                items = previous.items + response.items
            }
            else {
                items = response.items
            }
            details[containerID] = OceanContainerDetailState(
                status: .ready,
                items: items,
                total: authoritativeTotal,
                page: pageToLoad,
                pageSize: pageSize,
                isLoadingMore: false,
                errorMessage: nil,
                loadMoreErrorMessage: nil
            )
        }
        catch is CancellationError {
            return
        }
        catch {
            guard epoch == contentEpoch, detailGenerations[containerID] == generation else { return }
            if let containerError = error as? OceanContainerError, containerError.isUnauthorized {
                onUnauthorized()
                return
            }
            let message = detailScope == .all
                ? "该柜次的装柜明细加载失败，请重试。"
                : "本柜次的个人明细加载失败，请重试。"
            if append, var current = details[containerID] {
                current.isLoadingMore = false
                current.loadMoreErrorMessage = message
                details[containerID] = current
            }
            else {
                details[containerID] = OceanContainerDetailState(
                    status: .failed,
                    items: [],
                    total: previous?.total ?? 0,
                    page: pageToLoad,
                    pageSize: pageSize,
                    isLoadingMore: false,
                    errorMessage: message,
                    loadMoreErrorMessage: nil
                )
            }
        }
    }

    private func updateContainerItemCount(containerID: String, total: Int) {
        guard let index = rows.firstIndex(where: { $0.id == containerID }) else { return }
        let row = rows[index]
        rows[index] = OceanContainerOverview(
            id: row.id,
            containerBatchNo: row.containerBatchNo,
            containerBatchName: row.containerBatchName,
            loadingDate: row.loadingDate,
            warehouseValue: row.warehouseValue,
            warehouseName: row.warehouseName,
            itemCount: detailScope == .all ? total : row.itemCount,
            myItemCount: detailScope == .selfOnly ? total : row.myItemCount,
            grossWeightKgTotal: row.grossWeightKgTotal,
            volumeCaiTotal: row.volumeCaiTotal
        )
    }

    // MARK: - 装柜明细抽屉

    /// 打开装柜明细抽屉并重新请求明细详情。
    func openLineDetail(container: OceanContainerOverview, line: OceanContainerLine) async {
        drawerTarget = OceanContainerDrawerTarget(
            containerID: container.id,
            containerName: container.containerBatchName,
            lineID: line.id
        )
        drawerLine = nil
        drawerErrorMessage = nil
        await loadDrawerDetail()
    }

    /// 重试读取当前抽屉的明细详情。
    func loadDrawerDetail() async {
        guard let target = drawerTarget, let service else { return }
        drawerGeneration += 1
        let generation = drawerGeneration
        let epoch = contentEpoch
        let scope = detailScope
        isLoadingDrawer = true
        drawerLine = nil
        drawerErrorMessage = nil
        do {
            let line = try await service.lineDetail(
                containerID: target.containerID,
                lineID: target.lineID,
                scope: scope
            )
            guard epoch == contentEpoch, generation == drawerGeneration, drawerTarget == target else { return }
            drawerLine = line
            isLoadingDrawer = false
        }
        catch is CancellationError {
            guard generation == drawerGeneration else { return }
            isLoadingDrawer = false
        }
        catch {
            guard epoch == contentEpoch, generation == drawerGeneration, drawerTarget == target else { return }
            isLoadingDrawer = false
            if let containerError = error as? OceanContainerError, containerError.isUnauthorized {
                onUnauthorized()
                return
            }
            drawerErrorMessage = "明细暂时无法查看，请重试或确认该明细仍归属于本人。"
        }
    }

    /// 关闭明细抽屉。
    func closeLineDetail() {
        drawerGeneration += 1
        drawerTarget = nil
        drawerLine = nil
        isLoadingDrawer = false
        drawerErrorMessage = nil
    }

    // MARK: - 来源订单跳转

    /// 复核最新明细归属与权限后返回来源订单导航目标；失败设置提示并返回 nil。
    func resolveSource(
        containerID: String,
        line: OceanContainerLine,
        kind: OceanContainerSourceKind
    ) async -> OceanContainerNavigationTarget? {
        guard let service,
              canOpenSource(kind: kind, line: line),
              rows.contains(where: { $0.id == containerID })
        else {
            return nil
        }
        let key = "\(line.id)|\(kind == .sales ? "sales" : "purchase")"
        resolvingSourceKey = key
        actionErrorMessage = nil
        let epoch = contentEpoch
        let scope = detailScope
        defer {
            if resolvingSourceKey == key {
                resolvingSourceKey = nil
            }
        }
        do {
            let fresh = try await service.lineDetail(
                containerID: containerID,
                lineID: line.id,
                scope: scope
            )
            guard epoch == contentEpoch else { return nil }
            guard OceanContainerLogic.isLineMine(line: fresh, scope: scope) else {
                actionErrorMessage = Self.sourceErrorMessage
                return nil
            }
            switch kind {
            case .sales:
                guard permissions.contains("sales-orders:read"),
                      let orderID = OceanContainerLogic.nonEmpty(fresh.salesOrderID)
                else {
                    actionErrorMessage = Self.sourceErrorMessage
                    return nil
                }
                return .sales(orderID)
            case .purchase:
                guard permissions.contains("purchase-orders:read"),
                      let orderID = OceanContainerLogic.nonEmpty(fresh.purchaseOrderID)
                else {
                    actionErrorMessage = Self.sourceErrorMessage
                    return nil
                }
                return .purchase(orderID)
            }
        }
        catch is CancellationError {
            return nil
        }
        catch {
            if let containerError = error as? OceanContainerError, containerError.isUnauthorized {
                onUnauthorized()
                return nil
            }
            actionErrorMessage = Self.sourceErrorMessage
            return nil
        }
    }

    /// 修改/撤销成功后刷新该柜次明细：丢弃该柜全部旧页缓存、关闭其抽屉，并按之前已加载的
    /// 页数从第 1 页重新加载，保持柜次展开状态（与 Web refreshItems 口径一致）。
    func refreshContainerDetails(containerID: String) async {
        guard rows.contains(where: { $0.id == containerID }) else { return }
        if drawerTarget?.containerID == containerID {
            closeLineDetail()
        }
        guard let previous = details[containerID] else { return }
        let targetPage = max(previous.page, 1)
        detailGenerations[containerID] = (detailGenerations[containerID] ?? 0) + 1
        details[containerID] = nil
        guard let container = rows.first(where: { $0.id == containerID }),
              hasDetails(container)
        else {
            return
        }
        await requestDetailPage(containerID: containerID, page: 1, append: false)
        var loadedPage = 1
        while loadedPage < targetPage {
            guard let current = details[containerID],
                  current.status == .ready,
                  current.hasMore,
                  current.page == loadedPage
            else {
                return
            }
            await requestDetailPage(containerID: containerID, page: loadedPage + 1, append: true)
            guard details[containerID]?.status == .ready, details[containerID]?.page == loadedPage + 1 else {
                return
            }
            loadedPage += 1
        }
    }

    // MARK: - 清理与错误文案

    private func resetDetailCache() {
        contentEpoch += 1
        detailGenerations.removeAll()
        expandedIDs.removeAll()
        details.removeAll()
        closeLineDetail()
        resolvingSourceKey = nil
        actionErrorMessage = nil
    }

    private static let sourceErrorMessage = "来源订单暂时无法查看，请重试或确认该明细仍归属于本人且具有订单查看权限。"

    private static func listErrorMessage(for error: OceanContainerError, mode: OceanContainerListMode) -> String {
        if error.isUnauthorized || error.userMessage == "登录已失效，请重新登录" {
            return error.userMessage
        }
        return mode == .all
            ? "全部柜次列表加载失败，请重试。"
            : "柜次列表加载失败，请重试。"
    }
}
