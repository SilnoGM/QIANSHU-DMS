import Foundation
import Observation
import PurchaseShipments
import UIKit

/// 木架付款列表模型：状态筛选、关键词防抖搜索、分页/下拉刷新、凭证图片读取协调、
/// 复制付款申请与待付款金额修改状态机。
///
/// 数据范围由服务端判定（客户端不传范围参数）；列表与状态计数来自同一接口；
/// 金额修改保存失败或结果未知时必须先重新加载列表，同步最新版本后再进入编辑，
/// 若记录已付款/已取消/不在当前列表则关闭弹窗。
@MainActor
@Observable
final class PackagingPaymentsListModel {
    let service: (any PackagingPaymentsServing)?
    let costsService: (any PackagingCostsServing)?
    let permissions: [String]
    let webBaseURL: URL?
    private let onUnauthorized: @MainActor () -> Void

    /// 固定每页条数。
    static let pageSize = 20

    private(set) var selectedStatus: PackagingPaymentStatusFilter = .all
    var draftKeyword: String = ""
    private(set) var keyword: String = ""
    private(set) var items: [PackagingPaymentRecord] = []
    private(set) var total = 0
    private(set) var page = 1
    private(set) var statusCounts: PackagingPaymentStatusCounts?
    private(set) var isInitialLoading = false
    private(set) var isRefreshing = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var loadMoreErrorMessage: String?
    private(set) var actionNotice: String?

    // MARK: - 金额修改弹窗状态

    private(set) var amountEditTarget: PackagingPaymentRecord?
    private(set) var amountInput = ""
    private(set) var amountInputError: String?
    private(set) var amountSaveError: String?
    private(set) var amountNeedsReload = false
    private(set) var amountReloadErrorMessage: String?
    private(set) var isSavingAmount = false

    private var loadGeneration = 0
    @ObservationIgnored private var searchTask: Task<Void, Never>?
    @ObservationIgnored private var noticeDismissTask: Task<Void, Never>?

    init(
        service: (any PackagingPaymentsServing)?,
        costsService: (any PackagingCostsServing)?,
        permissions: [String],
        webBaseURL: URL?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.costsService = costsService
        self.permissions = permissions
        self.webBaseURL = webBaseURL
        self.onUnauthorized = onUnauthorized
    }

    // MARK: - 计算属性

    /// 是否还有下一页。
    var hasMore: Bool {
        page * Self.pageSize < total
    }

    /// 是否处于筛选状态。
    var hasAnyFilter: Bool {
        !keyword.isEmpty || selectedStatus != .all
    }

    /// 当前是否正在重新加载金额弹窗对应列表。
    var isReloadingAmount: Bool {
        isInitialLoading || isRefreshing
    }

    /// 金额修改是否可以保存（结果未知待重载时禁止保存）。
    var canSaveAmount: Bool {
        amountEditTarget != nil && !isSavingAmount && !amountNeedsReload
    }

    /// 页签标题（含已加载计数）。
    func tabTitle(for filter: PackagingPaymentStatusFilter) -> String {
        PackagingPaymentLogic.tabTitle(for: filter, counts: statusCounts)
    }

    /// 当前账号是否可修改该记录金额。
    func canChangeAmount(_ record: PackagingPaymentRecord) -> Bool {
        PackagingPaymentLogic.canChangeAmount(record: record, permissions: permissions)
    }

    /// 记录应展示的凭证分类。
    func proofKinds(for record: PackagingPaymentRecord) -> [PackagingProofKind] {
        PackagingPaymentLogic.availableProofKinds(for: record)
    }

    // MARK: - 列表加载

    /// 首次进入加载当前筛选第 1 页。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await reloadFirstPage(initial: true)
    }

    /// 下拉刷新：重拉第 1 页与状态计数。
    func refresh() async {
        await reloadFirstPage(initial: items.isEmpty)
    }

    /// 重试首屏加载。
    func retryInitial() async {
        await reloadFirstPage(initial: items.isEmpty)
    }

    /// 重试加载更多。
    func retryLoadMore() async {
        await loadNextPage()
    }

    /// 切换状态页签：回第 1 页并保留关键词。
    func selectStatus(_ filter: PackagingPaymentStatusFilter) async {
        guard filter != selectedStatus else { return }
        selectedStatus = filter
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
    func loadMoreIfNeeded(currentItem: PackagingPaymentRecord) async {
        guard currentItem.id == items.last?.id else { return }
        await loadNextPage()
    }

    private func commitKeyword() async {
        let normalized = PackagingPaymentLogic.normalizedKeyword(draftKeyword)
        guard normalized != keyword else { return }
        keyword = normalized
        page = 1
        await reloadFirstPage(initial: items.isEmpty)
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
        let query = PackagingPaymentQuery(
            page: pageToLoad,
            pageSize: Self.pageSize,
            status: selectedStatus,
            keyword: keyword.isEmpty ? nil : keyword
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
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
            statusCounts = response.statusCounts
            isInitialLoading = false
            isRefreshing = false
            syncAmountEditTargetAfterLoad()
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
                errorMessage = "木架付款列表加载失败，请稍后重试"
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
        let generation = loadGeneration
        let nextPage = page + 1
        isLoadingMore = true
        loadMoreErrorMessage = nil
        let query = PackagingPaymentQuery(
            page: nextPage,
            pageSize: Self.pageSize,
            status: selectedStatus,
            keyword: keyword.isEmpty ? nil : keyword
        )
        do {
            let response = try await service.list(query: query)
            guard generation == loadGeneration else { return }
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
            statusCounts = response.statusCounts
            isLoadingMore = false
            syncAmountEditTargetAfterLoad()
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

    // MARK: - 复制申请

    /// 复制付款申请文案到剪贴板；缺少 Web 地址时仅展示提示。
    @discardableResult
    func copyRequest(_ record: PackagingPaymentRecord) -> Bool {
        guard let text = PackagingPaymentLogic.copyText(for: record, webBaseURL: webBaseURL) else {
            showNotice("当前环境未配置 Web 地址，无法复制付款申请")
            return false
        }
        UIPasteboard.general.string = text
        UIAccessibility.post(notification: .announcement, argument: PackagingPaymentLogic.copySuccessMessage)
        showNotice(PackagingPaymentLogic.copySuccessMessage)
        return true
    }

    private func showNotice(_ message: String) {
        noticeDismissTask?.cancel()
        actionNotice = message
        noticeDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if actionNotice == message {
                actionNotice = nil
            }
        }
    }

    /// 取消提示计时（页面消失时调用）。
    func cancelNoticeTimer() {
        noticeDismissTask?.cancel()
    }

    // MARK: - 金额修改

    /// 打开修改金额抽屉（仅待付款且具备提报权限）。
    func openAmountEdit(_ record: PackagingPaymentRecord) {
        guard canChangeAmount(record), !isSavingAmount else { return }
        amountEditTarget = record
        amountInput = PackagingCostLogic.formatAmount(record.amount)
        amountInputError = nil
        amountSaveError = nil
        amountNeedsReload = false
        amountReloadErrorMessage = nil
    }

    /// 关闭修改金额抽屉（保存中禁止关闭）。
    func closeAmountEdit() {
        guard !isSavingAmount else { return }
        amountEditTarget = nil
        resetAmountEditorState()
    }

    /// 更新金额输入并清除旧校验错误。
    func updateAmountInput(_ value: String) {
        guard !isSavingAmount, !amountNeedsReload else { return }
        amountInput = value
        if amountInputError != nil {
            amountInputError = nil
        }
    }

    /// 保存金额：PATCH 成功后关闭抽屉、提示并刷新列表；失败/未知时锁定为重新加载。
    func saveAmount() async {
        guard !isSavingAmount, !amountNeedsReload, let record = amountEditTarget else { return }
        guard let normalized = PackagingCostLogic.normalizePositiveMoney(amountInput) else {
            amountInputError = PackagingPaymentLogic.invalidAmountMessage
            return
        }
        guard let costsService else {
            amountSaveError = ShipmentError.notConfigured.userMessage
            amountNeedsReload = true
            return
        }
        isSavingAmount = true
        amountInputError = nil
        amountSaveError = nil
        amountReloadErrorMessage = nil
        do {
            _ = try await costsService.updateAmount(
                requestID: record.id,
                amount: normalized,
                expectedVersion: record.version
            )
            isSavingAmount = false
            amountEditTarget = nil
            resetAmountEditorState()
            showNotice(PackagingPaymentLogic.amountUpdatedMessage)
            await reloadFirstPage(initial: items.isEmpty)
        }
        catch is CancellationError {
            isSavingAmount = false
        }
        catch {
            isSavingAmount = false
            if let shipmentError = error as? ShipmentError, shipmentError.isUnauthorized {
                onUnauthorized()
                return
            }
            amountSaveError = message(for: error, fallback: "保存金额失败，请稍后重试")
            // 网络中断可能已保存；冲突也需先读取最新付款状态与金额。
            amountNeedsReload = true
        }
    }

    /// 金额修改失败/结果未知后的重新加载：成功时同步最新记录版本或关闭抽屉。
    func reloadAfterAmountFailure() async {
        guard !isSavingAmount, amountEditTarget != nil else { return }
        amountReloadErrorMessage = nil
        await reloadPage(page, initial: false)
        if errorMessage != nil, amountEditTarget != nil {
            amountReloadErrorMessage = errorMessage ?? "重新加载失败，请重试"
        }
    }

    private func syncAmountEditTargetAfterLoad() {
        guard let target = amountEditTarget else { return }
        guard let updated = items.first(where: { $0.id == target.id }),
              updated.status == .pendingPayment
        else {
            // 记录已付款、取消、移除或不在当前页：关闭弹窗，避免按旧版本继续修改。
            amountEditTarget = nil
            resetAmountEditorState()
            return
        }
        amountEditTarget = updated
        if amountNeedsReload || amountReloadErrorMessage != nil {
            amountNeedsReload = false
            amountReloadErrorMessage = nil
            amountSaveError = nil
            amountInputError = nil
            amountInput = PackagingCostLogic.formatAmount(updated.amount)
        }
    }

    private func resetAmountEditorState() {
        amountInput = ""
        amountInputError = nil
        amountSaveError = nil
        amountNeedsReload = false
        amountReloadErrorMessage = nil
    }

    private func message(for error: Error, fallback: String) -> String {
        if let validation = error as? ShipmentActionValidationError {
            return validation.message
        }
        if let shipmentError = error as? ShipmentError {
            return shipmentError.userMessage
        }
        return fallback
    }
}
