import Foundation
import NetworkAds
import Observation
import UIKit

/// 猎豹广告户页模型：本人绑定账户加载、风险筛选计数、账户信息复制与充值带入文案。
@MainActor
@Observable
final class LeopardAdAccountsModel {
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    private(set) var accounts: [AdAccount] = []
    private(set) var isLoading = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?

    var selectedFilter: AdAccountFilter = .all
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(
        service: (any NetworkAdsServing)?,
        permissions: [String],
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.permissions = permissions
        self.onUnauthorized = onUnauthorized
    }

    /// 是否具备提交广告充值权限。
    var canCreateRecharge: Bool {
        permissions.contains("advertising-recharges:create")
    }

    /// 当前筛选下的可见账户。
    var visibleAccounts: [AdAccount] {
        NetworkAdsLogic.filterAdAccounts(accounts, filter: selectedFilter)
    }

    /// 各筛选数量。
    func counts(for filter: AdAccountFilter) -> Int {
        NetworkAdsLogic.adAccountCounts(accounts)[filter] ?? 0
    }

    /// 首次进入加载；已加载不重复请求。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        await load()
    }

    /// 下拉/顶栏刷新。
    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        await load()
        isRefreshing = false
    }

    /// 重试加载。
    func retry() async {
        await load()
    }

    /// 复制账户名称与编号两行文案。
    @discardableResult
    func copyAccountInfo(_ account: AdAccount) -> Bool {
        let text = NetworkAdsLogic.adAccountCopyText(account)
        UIPasteboard.general.string = text
        guard UIPasteboard.general.string == text else {
            showNotice("账户信息复制失败")
            return false
        }
        UIAccessibility.post(notification: .announcement, argument: "账户信息已复制")
        showNotice("账户信息已复制")
        return true
    }

    /// 猎豹广告户卡片「充值」：先尝试复制账户信息并返回充值页粘贴识别文本。
    ///
    /// 复制失败不阻断跳转，带入文本仍会传给充值页自动识别。
    func prepareRechargePasteText(_ account: AdAccount) -> String {
        let text = NetworkAdsLogic.adAccountCopyText(account)
        let copied = copyAccountInfo(account)
        if copied {
            showNotice("账户信息已复制")
        }
        else {
            showNotice("复制失败，已在充值页自动填入")
        }
        return text
    }

    /// 提示消息（4 秒自动消失）。
    func showNotice(_ message: String) {
        noticeTask?.cancel()
        noticeMessage = message
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            if self?.noticeMessage == message {
                self?.noticeMessage = nil
            }
        }
    }

    /// 页面消失时取消提示计时。
    func cancelNoticeTimer() {
        noticeTask?.cancel()
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoading = false
                return
            }
            accounts = try await service.adAccounts()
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
            errorMessage = error.userMessage.isEmpty ? "加载猎豹广告户失败" : error.userMessage
        }
        catch {
            errorMessage = "加载猎豹广告户失败"
        }
        isLoading = false
    }
}
