import Foundation
import Home
import Observation

/// 首页业绩排行榜模型：管理月度/年度周期切换、加载、下拉刷新与 60 秒静默刷新。
///
/// 周期切换会取消旧请求并丢弃过期响应；已加载过的周期优先复用缓存快照并后台刷新，
/// 避免切换时卡片高度塌缩导致首页滚动跳位；静默轮询失败不覆盖当前榜单与错误态。
@MainActor
@Observable
final class LeaderboardModel {
    private(set) var period: SalesPerformancePeriod = .month
    private(set) var snapshot: LeaderboardSnapshot?
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let service: (any HomeServing)?
    private let onUnauthorized: @MainActor () -> Void
    private var hasLoaded = false
    private var loadTask: Task<Void, Never>?
    private var generation = 0
    /// 两个周期各自最近一次成功快照；只用于切换时立即还原内容与高度，不作为持久化缓存。
    private var snapshotCache: [SalesPerformancePeriod: LeaderboardSnapshot] = [:]

    init(
        service: (any HomeServing)?,
        onUnauthorized: @escaping @MainActor () -> Void
    ) {
        self.service = service
        self.onUnauthorized = onUnauthorized
    }

    /// 首次进入时加载当前周期榜单。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        let currentGeneration = beginLoad(clearSnapshot: snapshot == nil)
        await performLoad(generation: currentGeneration)
    }

    /// 下拉刷新：保留当前榜单避免闪烁，失败时展示内联错误。
    func refresh() async {
        let currentGeneration = beginLoad(clearSnapshot: snapshot == nil)
        await performLoad(generation: currentGeneration)
    }

    /// 错误态重试。
    func retry() async {
        let currentGeneration = beginLoad(clearSnapshot: snapshot == nil)
        await performLoad(generation: currentGeneration)
    }

    /// 切换周期：有缓存时立即展示缓存并后台刷新，首次进入的周期清空旧榜单后加载。
    ///
    /// 不清空另一周期的缓存，列表高度由缓存或视图层的最小高度占位保持，避免外层滚动跳动。
    func selectPeriod(_ next: SalesPerformancePeriod) {
        guard next != period else {
            return
        }
        loadTask?.cancel()
        loadTask = nil
        generation += 1
        period = next
        errorMessage = nil
        isLoading = true
        // 未缓存周期必须清掉当前快照，防止把月榜数据挂在年度标签下。
        snapshot = snapshotCache[next]
        let currentGeneration = generation
        loadTask = Task { [weak self] in
            guard let self else {
                return
            }
            await self.performLoad(generation: currentGeneration)
        }
    }

    /// 60 秒静默刷新：不展示加载态，失败或过期响应直接忽略；401 仍触发统一登出。
    func refreshSilently() async {
        guard let service, snapshot != nil, !isLoading else {
            return
        }
        let currentGeneration = generation
        let targetPeriod = period
        do {
            let next = try await service.loadLeaderboard(period: targetPeriod)
            guard currentGeneration == generation, targetPeriod == period, !Task.isCancelled else {
                return
            }
            snapshot = next
            snapshotCache[targetPeriod] = next
            errorMessage = nil
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            if error.isUnauthorized {
                onUnauthorized()
            }
        }
        catch {
            // 静默轮询失败不打断当前榜单，下一轮继续。
        }
    }

    private func beginLoad(clearSnapshot: Bool) -> Int {
        loadTask?.cancel()
        loadTask = nil
        generation += 1
        if clearSnapshot {
            snapshot = nil
        }
        errorMessage = nil
        isLoading = true
        return generation
    }

    private func performLoad(generation currentGeneration: Int) async {
        let targetPeriod = period
        defer {
            if currentGeneration == generation {
                isLoading = false
                loadTask = nil
            }
        }
        guard let service else {
            errorMessage = "登录服务尚未配置"
            hasLoaded = true
            return
        }
        do {
            let next = try await service.loadLeaderboard(period: targetPeriod)
            guard currentGeneration == generation, targetPeriod == period, !Task.isCancelled else {
                return
            }
            snapshot = next
            snapshotCache[targetPeriod] = next
            errorMessage = nil
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            guard currentGeneration == generation, targetPeriod == period else {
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
            guard currentGeneration == generation, targetPeriod == period else {
                return
            }
            errorMessage = "排行榜加载失败，请稍后重试"
            hasLoaded = true
        }
    }
}
