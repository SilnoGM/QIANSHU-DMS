import Foundation
import NetworkAds
import Observation
import UIKit

/// 静态续费列表页模型：状态页签计数、搜索防抖、分页、复制信息与提交后刷新。
@MainActor
@Observable
final class ProxyNodeRenewalListModel {
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    let webBaseURL: URL?
    private let onUnauthorized: @MainActor () -> Void

    static let pageSize = NetworkAdsLogic.pageSize

    private(set) var items: [ProxyNodeRenewal] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var selectedFilter: ProxyNodeRenewalFilter = .all
    private(set) var statusCounts: ProxyNodeRenewalStatusCounts?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var noticeMessage: String?

    var draftKeyword: String = ""
    private(set) var keyword: String = ""

    private var listGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        service: (any NetworkAdsServing)?,
        permissions: [String],
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.webBaseURL = webBaseURL
        self.onUnauthorized = onUnauthorized
    }

    /// 是否具备新增申请权限。
    var canCreate: Bool {
        permissions.contains("proxy-node-renewals:create")
    }

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 状态页签标题。
    func tabTitle(for filter: ProxyNodeRenewalFilter) -> String {
        guard let statusCounts else { return filter.title }
        return "\(filter.title) \(statusCounts.count(for: filter))"
    }

    /// 首次进入加载。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await loadFirstPage(initial: true)
    }

    /// 下拉/顶栏刷新。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await loadFirstPage(initial: items.isEmpty)
        isRefreshing = false
    }

    /// 重试首屏。
    func retryInitial() async {
        await loadFirstPage(initial: items.isEmpty)
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 切换状态页签并重新加载第一页。
    func selectFilter(_ filter: ProxyNodeRenewalFilter) async {
        guard selectedFilter != filter else { return }
        selectedFilter = filter
        page = 1
        await loadFirstPage(initial: false)
    }

    /// 输入搜索词：300ms 防抖，清空立即请求。
    func updateKeyword(_ value: String) {
        draftKeyword = value
        searchTask?.cancel()
        if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !keyword.isEmpty {
            keyword = ""
            page = 1
            searchTask = Task { @MainActor [weak self] in
                await self?.loadFirstPage(initial: false)
            }
            return
        }
        searchTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await self?.applyKeyword(value)
        }
    }

    /// 回车立即搜索。
    func submitKeyword() async {
        searchTask?.cancel()
        await applyKeyword(draftKeyword)
    }

    /// 触底加载下一页。
    func loadMoreIfNeeded(currentItem: ProxyNodeRenewal) async {
        guard currentItem.id == items.last?.id, hasMore, !isLoading, !isLoadingMore else { return }
        await loadNextPage()
    }

    /// 新增申请成功后：重置筛选并刷新列表，显示提示。
    func handleSubmitted(message: String) async {
        showNotice(message)
        if selectedFilter != .all || page != 1 {
            selectedFilter = .all
            page = 1
        }
        await loadFirstPage(initial: false)
    }

    /// 详情撤回成功后静默刷新列表。
    func reloadAfterMutation() async {
        await loadFirstPage(initial: false)
    }

    /// 复制给财务的续费信息。
    @discardableResult
    func copyInfo(_ record: ProxyNodeRenewal) -> Bool {
        guard let text = NetworkAdsLogic.buildRenewalCopyText(record, webBaseURL: webBaseURL) else {
            showNotice("当前环境未配置 Web 地址，无法复制续费信息")
            return false
        }
        UIPasteboard.general.string = text
        guard UIPasteboard.general.string == text else {
            showNotice("复制失败，请手动选择文本复制")
            return false
        }
        UIAccessibility.post(notification: .announcement, argument: "续费信息已复制")
        showNotice("续费信息已复制")
        return true
    }

    /// 提示消息。
    func showNotice(_ message: String) {
        noticeTask?.cancel()
        noticeMessage = message
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if self?.noticeMessage == message { self?.noticeMessage = nil }
        }
    }

    /// 页面消失时取消提示计时。
    func cancelNoticeTimer() {
        noticeTask?.cancel()
    }

    private func applyKeyword(_ value: String) async {
        let normalized = String(value.unicodeScalars.prefix(NetworkAdsLogic.keywordMaxLength))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized != keyword else { return }
        keyword = normalized
        page = 1
        await loadFirstPage(initial: false)
    }

    private func loadFirstPage(initial: Bool) async {
        listGeneration += 1
        let generation = listGeneration
        isLoading = true
        errorMessage = nil
        loadMoreErrorMessage = nil
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                if generation == listGeneration { isLoading = false }
                return
            }
            let query = NetworkAdsLogic.makeRenewalQuery(page: 1, filter: selectedFilter, keyword: keyword)
            let response = try await service.proxyNodeRenewals(query: query)
            guard generation == listGeneration else { return }
            items = response.items
            total = response.total
            page = response.page
            statusCounts = response.statusCounts
            errorMessage = nil
        }
        catch is CancellationError {
            if generation == listGeneration { isLoading = false }
            return
        }
        catch let error as NetworkAdsError {
            guard generation == listGeneration else { return }
            if error.isUnauthorized {
                onUnauthorized()
                isLoading = false
                return
            }
            errorMessage = error.userMessage.isEmpty ? "加载静态续费申请失败" : error.userMessage
        }
        catch {
            guard generation == listGeneration else { return }
            errorMessage = "加载静态续费申请失败"
        }
        if generation == listGeneration {
            isLoading = false
        }
    }

    private func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMore else { return }
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let generation = listGeneration
        let nextPage = page + 1
        do {
            guard let service else {
                loadMoreErrorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoadingMore = false
                return
            }
            let query = NetworkAdsLogic.makeRenewalQuery(page: nextPage, filter: selectedFilter, keyword: keyword)
            let response = try await service.proxyNodeRenewals(query: query)
            guard generation == listGeneration else {
                isLoadingMore = false
                return
            }
            items.append(contentsOf: response.items.filter { item in !items.contains { $0.id == item.id } })
            total = response.total
            page = response.page
            statusCounts = response.statusCounts
        }
        catch is CancellationError {
            isLoadingMore = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isLoadingMore = false
                return
            }
            loadMoreErrorMessage = error.userMessage.isEmpty ? "加载更多失败，请重试" : error.userMessage
        }
        catch {
            loadMoreErrorMessage = "加载更多失败，请重试"
        }
        isLoadingMore = false
    }
}

/// 静态续费详情抽屉模型：每次打开刷新最新记录与版本，撤回前校验状态与权限。
@MainActor
@Observable
final class ProxyNodeRenewalDetailModel {
    let record: ProxyNodeRenewal
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    private(set) var detail: ProxyNodeRenewal?
    private(set) var isLoading = false
    private(set) var isWithdrawing = false
    private(set) var errorMessage: String?
    private(set) var actionNotice: String?
    private(set) var actionError: String?
    /// 撤回成功后即使详情刷新失败也不再显示撤回按钮，避免重复提交。
    private var withdrewLocally = false

    init(
        record: ProxyNodeRenewal,
        service: (any NetworkAdsServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.record = record
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 当前展示记录（详情加载完成后用最新记录覆盖）。
    var displayRecord: ProxyNodeRenewal {
        detail ?? record
    }

    /// 是否允许撤回：需具备创建权限且状态处于待补收款码/待付款。
    var canWithdraw: Bool {
        permissions.contains("proxy-node-renewals:create")
            && !withdrewLocally
            && NetworkAdsLogic.canWithdrawRenewal(displayRecord.status)
    }

    /// 打开详情时刷新最新状态。
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoading = false
                return
            }
            detail = try await service.proxyNodeRenewalDetail(id: record.id)
            errorMessage = nil
        }
        catch is CancellationError {
            isLoading = false
            return
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isLoading = false
                return
            }
            errorMessage = error.userMessage.isEmpty ? "加载静态续费申请失败" : error.userMessage
        }
        catch {
            errorMessage = "加载静态续费申请失败"
        }
        isLoading = false
    }

    /// 撤回当前续费申请；成功后重新读取详情并返回 true。
    func withdraw() async -> Bool {
        guard canWithdraw, !isWithdrawing else { return false }
        guard let service else {
            actionError = "网络与广告服务暂不可用，请稍后重试"
            return false
        }
        isWithdrawing = true
        actionError = nil
        actionNotice = nil
        let current = displayRecord
        do {
            _ = try await service.withdrawProxyNodeRenewal(id: current.id, expectedVersion: current.version)
            withdrewLocally = true
            detail = try? await service.proxyNodeRenewalDetail(id: current.id)
            actionNotice = "续费申请已撤回"
            isLoading = false
            isWithdrawing = false
            return true
        }
        catch is CancellationError {
            isWithdrawing = false
            return false
        }
        catch let error as NetworkAdsError {
            if error.isUnauthorized {
                onUnauthorized()
                isWithdrawing = false
                return false
            }
            actionError = error.userMessage.isEmpty ? "撤回静态续费申请失败" : error.userMessage
            if error.isConflict || error.isNotFound {
                if let refreshed = try? await service.proxyNodeRenewalDetail(id: current.id) {
                    detail = refreshed
                }
            }
        }
        catch {
            actionError = "撤回静态续费申请失败"
        }
        isWithdrawing = false
        return false
    }
}
