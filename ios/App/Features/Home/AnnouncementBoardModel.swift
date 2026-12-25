import Foundation
import Home
import Observation

/// 首页公告区模型：读取生效公告并维护加载、错误与刷新状态。
///
/// 只通过 `HomeServing` 调用接口；401 通过 `onUnauthorized` 交给 `AppSession` 统一登出。
@MainActor
@Observable
final class AnnouncementBoardModel {
    private(set) var items: [AnnouncementItem] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let service: (any HomeServing)?
    private let onUnauthorized: @MainActor () -> Void
    private var hasLoaded = false
    private var generation = 0

    init(
        service: (any HomeServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 首次进入时加载；成功后不再重复加载（失败后保留重试入口）。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        await load(showLoading: true)
    }

    /// 下拉刷新；已有内容时不显示整卡骨架。
    func refresh() async {
        await load(showLoading: items.isEmpty)
    }

    /// 错误态重试。
    func retry() async {
        await load(showLoading: true)
    }

    private func load(showLoading: Bool) async {
        generation += 1
        let currentGeneration = generation
        guard let service else {
            errorMessage = "登录服务尚未配置"
            isLoading = false
            hasLoaded = true
            return
        }
        if showLoading {
            isLoading = true
        }
        errorMessage = nil
        defer {
            if currentGeneration == generation {
                isLoading = false
            }
        }
        do {
            let next = try await service.loadAnnouncements()
            guard currentGeneration == generation, !Task.isCancelled else {
                return
            }
            items = next
            errorMessage = nil
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            guard currentGeneration == generation else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            errorMessage = error.userMessage
            hasLoaded = true
        }
        catch {
            guard currentGeneration == generation else {
                return
            }
            errorMessage = "公告加载失败，请稍后重试"
            hasLoaded = true
        }
    }
}
