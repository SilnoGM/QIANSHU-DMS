import Foundation
import NetworkAds
import Observation
import UIKit

/// 静态代理（静态节点）页模型：本人节点加载、按服务端时间校准的到期筛选/计数与配置复制。
@MainActor
@Observable
final class StaticNodesModel {
    let service: (any NetworkAdsServing)?
    let permissions: [String]
    private let onUnauthorized: @MainActor () -> Void

    private(set) var nodes: [ProxyNode] = []
    private(set) var isLoading = false
    private(set) var isRefreshing = false
    private(set) var hasLoaded = false
    private(set) var errorMessage: String?
    private(set) var noticeMessage: String?

    var selectedFilter: ProxyNodeFilter = .active

    /// 服务端时间相对本机时钟的偏移（秒），用于倒计时与状态分档校准。
    private(set) var clockOffset: TimeInterval = 0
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

    /// 是否具备提交续费申请权限。
    var canCreateRenewal: Bool {
        permissions.contains("proxy-node-renewals:create")
    }

    /// 当前校准后的服务端时间。
    func currentNow(at deviceNow: Date = Date()) -> Date {
        deviceNow.addingTimeInterval(clockOffset)
    }

    /// 当前筛选下的可见节点。
    func visibleNodes(at now: Date) -> [ProxyNode] {
        NetworkAdsLogic.filterProxyNodes(nodes, filter: selectedFilter, now: now)
    }

    /// 各筛选计数。
    func counts(at now: Date) -> [ProxyNodeFilter: Int] {
        NetworkAdsLogic.proxyNodeCounts(nodes, now: now)
    }

    /// 7 天内到期数量（提示条）。
    func expiringCount(at now: Date) -> Int {
        counts(at: now)[.expiring] ?? 0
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

    /// 复制完整节点配置；凭据不可用或剪贴板写入失败时给出明确提示。
    @discardableResult
    func copyConfig(_ node: ProxyNode) -> Bool {
        guard let text = NetworkAdsLogic.proxyNodeCopyText(node) else {
            showNotice("凭据不可用，请重新维护或同步")
            return false
        }
        UIPasteboard.general.string = text
        guard UIPasteboard.general.string == text else {
            showNotice("复制失败，请手动选择字段")
            return false
        }
        UIAccessibility.post(notification: .announcement, argument: "节点配置已复制")
        showNotice("节点配置已复制")
        return true
    }

    /// 复制失败或提示消息（4 秒自动消失）。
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
        let localNow = Date()
        do {
            guard let service else {
                errorMessage = "网络与广告服务暂不可用，请稍后重试"
                isLoading = false
                return
            }
            let response = try await service.proxyNodes()
            nodes = response.items
            clockOffset = response.serverNow.timeIntervalSince(localNow)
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
            errorMessage = error.userMessage.isEmpty ? "静态节点加载失败" : error.userMessage
        }
        catch {
            errorMessage = "静态节点加载失败"
        }
        isLoading = false
    }
}
