import Foundation
import Home
import Observation

/// 首页出单日历模型：管理月份切换、选中日、月历加载与当日明细 Sheet 状态。
///
/// 月份与明细共用同一条在途请求：后发请求会取消旧请求并递增 generation，
/// 过期响应直接丢弃；明细请求失败只影响 Sheet 错误态，不清空已加载的月历。
@MainActor
@Observable
final class OrderCalendarModel {
    private(set) var month: String
    private(set) var selectedDate: String
    private(set) var todayKey: String
    private(set) var calendar: OrderCalendarSnapshot?
    private(set) var isLoading = false
    private(set) var loadError: String?
    private(set) var isDetailLoading = false
    private(set) var detailError: String?
    var isShowingDetailSheet = false
    let viewerKind: OrderCalendarViewerKind

    private let service: (any HomeServing)?
    private let onUnauthorized: @MainActor () -> Void
    private let clock: @Sendable () -> Date
    private var hasLoaded = false
    private var loadTask: Task<Void, Never>?
    private var generation = 0

    init(
        service: (any HomeServing)?,
        viewerKind: OrderCalendarViewerKind,
        onUnauthorized: @escaping @MainActor () -> Void,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.service = service
        self.viewerKind = viewerKind
        self.onUnauthorized = onUnauthorized
        self.clock = clock
        let today = HomeCalendarLogic.shanghaiTodayKey(now: clock())
        self.todayKey = today
        self.month = String(today.prefix(7))
        self.selectedDate = today
    }

    /// 是否允许切到上一个月（服务端仅接受 2000-01 ~ 2100-12）。
    var canShiftToPreviousMonth: Bool {
        guard let previous = HomeCalendarLogic.shiftMonth(month, by: -1) else {
            return false
        }
        return HomeCalendarLogic.isMonthInRange(previous)
    }

    /// 是否允许切到下一个月。
    var canShiftToNextMonth: Bool {
        guard let next = HomeCalendarLogic.shiftMonth(month, by: 1) else {
            return false
        }
        return HomeCalendarLogic.isMonthInRange(next)
    }

    /// 选中日汇总；月份数据未返回时按 0 单展示（由加载/错误态遮挡）。
    var selectedDaySummary: OrderCalendarDay {
        calendar?.daysByDate[selectedDate] ?? OrderCalendarDay(date: selectedDate, orderCount: 0, salesAmount: 0)
    }

    /// 选中日涨跌幅；未来日期或月份数据未返回时为 nil。
    var selectedDayComparison: OrderCalendarDayComparison? {
        calendar?.dayComparisonsByDate[selectedDate]
    }

    /// 当前选中日是否为业务今天。
    var isSelectedToday: Bool {
        selectedDate == todayKey
    }

    /// 首次进入加载当前月与今天的明细。
    func loadInitialIfNeeded() async {
        guard !hasLoaded else {
            return
        }
        hasLoaded = true
        loadTask?.cancel()
        _ = beginLoad(mode: .month, preserveContent: false)
        await loadTask?.value
    }

    /// 下拉刷新：保留当前月历，失败时在卡片内展示错误并可重试。
    func refresh() async {
        updateTodayKeyIfNeeded()
        loadTask?.cancel()
        _ = beginLoad(mode: .month, preserveContent: calendar != nil)
        await loadTask?.value
    }

    /// 整月加载失败后的重试。
    func retry() async {
        loadTask?.cancel()
        _ = beginLoad(mode: .month, preserveContent: false)
        await loadTask?.value
    }

    /// 切换到上/下个月，并重置选中日（当前月选今天，其余选 1 日）。
    func shiftMonth(by offset: Int) {
        updateTodayKeyIfNeeded()
        guard let next = HomeCalendarLogic.shiftMonth(month, by: offset),
              HomeCalendarLogic.isMonthInRange(next),
              next != month
        else {
            return
        }
        month = next
        selectedDate = HomeCalendarLogic.selectedDate(afterChangingMonthTo: next, todayKey: todayKey)
        isShowingDetailSheet = false
        loadTask?.cancel()
        _ = beginLoad(mode: .month, preserveContent: false)
    }

    /// 回到当前业务月与今天；与 Web 一致，即使已在今天也重新加载当月数据。
    func goToday() {
        let today = HomeCalendarLogic.shanghaiTodayKey(now: clock())
        todayKey = today
        month = String(today.prefix(7))
        selectedDate = today
        isShowingDetailSheet = false
        loadTask?.cancel()
        _ = beginLoad(mode: .month, preserveContent: false)
    }

    /// 点选日期：同一天直接打开已有明细，跨天时请求该日明细并打开 Sheet。
    func selectDate(_ date: String) {
        guard date.hasPrefix("\(month)-") else {
            return
        }
        if date == selectedDate, calendar != nil {
            detailError = nil
            isShowingDetailSheet = true
            return
        }
        selectedDate = date
        isShowingDetailSheet = true
        loadTask?.cancel()
        _ = beginLoad(mode: .detail, preserveContent: true)
    }

    /// 明细加载失败后的重试。
    func retryDetail() {
        loadTask?.cancel()
        _ = beginLoad(mode: .detail, preserveContent: true)
    }

    // MARK: - 内部加载

    private enum LoadMode {
        case month
        case detail
    }

    /// 启动一次月/明细请求；返回 generation 用于测试与调用方判断。
    @discardableResult
    private func beginLoad(mode: LoadMode, preserveContent: Bool) -> Int {
        generation += 1
        let currentGeneration = generation
        let targetMonth = month
        let targetDate = selectedDate
        if mode == .month {
            if !preserveContent {
                calendar = nil
            }
            loadError = nil
            isLoading = true
            isDetailLoading = false
            detailError = nil
        }
        else {
            // 明细请求接管在途月请求时同步收口整月加载态（Web 同口径）。
            isLoading = false
            detailError = nil
            isDetailLoading = true
        }
        let task = Task { [weak self] in
            guard let self else {
                return
            }
            await self.performLoad(
                mode: mode,
                generation: currentGeneration,
                targetMonth: targetMonth,
                targetDate: targetDate
            )
        }
        loadTask = task
        return currentGeneration
    }

    private func performLoad(
        mode: LoadMode,
        generation currentGeneration: Int,
        targetMonth: String,
        targetDate: String
    ) async {
        defer {
            if currentGeneration == generation {
                if mode == .month {
                    isLoading = false
                }
                else {
                    isDetailLoading = false
                }
                loadTask = nil
            }
        }
        guard let service else {
            if mode == .month {
                loadError = "登录服务尚未配置"
            }
            else {
                detailError = "登录服务尚未配置"
            }
            return
        }
        do {
            let next = try await service.loadOrderCalendar(month: targetMonth, date: targetDate)
            guard currentGeneration == generation,
                  targetMonth == month,
                  targetDate == selectedDate,
                  !Task.isCancelled
            else {
                return
            }
            calendar = next
            if mode == .month {
                loadError = nil
            }
            else {
                detailError = nil
            }
            hasLoaded = true
        }
        catch is CancellationError {
            return
        }
        catch let error as HomeError {
            guard currentGeneration == generation, targetMonth == month, targetDate == selectedDate else {
                return
            }
            if error.isUnauthorized {
                onUnauthorized()
                return
            }
            if mode == .month {
                loadError = error.userMessage
            }
            else {
                detailError = error.userMessage
            }
        }
        catch {
            guard currentGeneration == generation, targetMonth == month, targetDate == selectedDate else {
                return
            }
            if mode == .month {
                loadError = "出单日历加载失败，请稍后重试"
            }
            else {
                detailError = "出单明细加载失败，请稍后重试"
            }
        }
    }

    /// 跨午夜或回前台时更新业务今天；若用户正跟随今天则连带切到新的今天与月份。
    private func updateTodayKeyIfNeeded() {
        let nextToday = HomeCalendarLogic.shanghaiTodayKey(now: clock())
        guard nextToday != todayKey else {
            return
        }
        let wasFollowingToday = selectedDate == todayKey
        let wasCurrentMonth = month == String(todayKey.prefix(7))
        todayKey = nextToday
        if wasFollowingToday {
            selectedDate = nextToday
            if wasCurrentMonth {
                month = String(nextToday.prefix(7))
            }
        }
    }
}
