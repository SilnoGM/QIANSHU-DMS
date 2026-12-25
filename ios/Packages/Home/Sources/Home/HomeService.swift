import Auth
import Foundation
import Networking

/// 首页业务服务协议：视图模型只依赖此协议，便于注入测试替身。
public protocol HomeServing: Sendable {
    /// 读取当前生效公告（服务端最多返回 5 条）。
    func loadAnnouncements() async throws -> [AnnouncementItem]

    /// 读取当前销售业绩目标（本人或团队汇总由服务端判定）。
    func loadTargets() async throws -> SalesTargetsSnapshot

    /// 设置本人尚未锁定周期的目标；nil 字段不提交。
    func updateOwnTargets(
        monthlyTargetAmount: String?,
        annualTargetAmount: String?
    ) async throws -> SalesTargetsSnapshot

    /// 查询待确认的目标调整通知；无待确认时返回 nil。
    func loadTargetNotice() async throws -> SalesTargetNotice?

    /// 确认目标调整通知（回传版本号，过期时抛出 `HomeError.isTargetNoticeStale`）。
    func acknowledgeTargetNotice(version: Int) async throws

    /// 读取业绩排行榜；固定请求前 12 名。
    func loadLeaderboard(period: SalesPerformancePeriod) async throws -> LeaderboardSnapshot

    /// 读取指定月份出单日历；传入 date 时附带该日订单明细。
    func loadOrderCalendar(month: String, date: String?) async throws -> OrderCalendarSnapshot
}

/// 首页服务实现：负责 token 读取、DTO 映射与错误归一化，不持有页面状态。
public struct HomeService: HomeServing, Sendable {
    /// 排行榜请求条目上限（与服务端最大 limit 和 Web 口径一致）。
    public static let leaderboardLimit = 12

    private let api: any HomeAPI
    private let tokenStore: any TokenStoring

    public init(api: any HomeAPI, tokenStore: any TokenStoring) {
        self.api = api
        self.tokenStore = tokenStore
    }

    public func loadAnnouncements() async throws -> [AnnouncementItem] {
        try await perform { token in
            let response = try await api.activeAnnouncements(token: token)
            return response.items.map(Self.mapAnnouncement)
        }
    }

    public func loadTargets() async throws -> SalesTargetsSnapshot {
        try await perform { token in
            Self.mapTargets(try await api.currentTargets(token: token))
        }
    }

    public func updateOwnTargets(
        monthlyTargetAmount: String?,
        annualTargetAmount: String?
    ) async throws -> SalesTargetsSnapshot {
        try await perform { token in
            let response = try await api.updateOwnTargets(
                token: token,
                monthlyTargetAmount: monthlyTargetAmount,
                annualTargetAmount: annualTargetAmount
            )
            return Self.mapTargets(response)
        }
    }

    public func loadTargetNotice() async throws -> SalesTargetNotice? {
        try await perform { token in
            let response = try await api.targetNotice(token: token)
            return response.notice.map { Self.mapNotice($0.value1) }
        }
    }

    public func acknowledgeTargetNotice(version: Int) async throws {
        try await perform { token in
            try await api.acknowledgeTargetNotice(token: token, version: version)
        }
    }

    public func loadLeaderboard(period: SalesPerformancePeriod) async throws -> LeaderboardSnapshot {
        try await perform { token in
            let response = try await api.leaderboard(
                token: token,
                period: period.apiValue,
                limit: Self.leaderboardLimit
            )
            return Self.mapLeaderboard(response)
        }
    }

    public func loadOrderCalendar(month: String, date: String?) async throws -> OrderCalendarSnapshot {
        try await perform { token in
            let response = try await api.orderCalendar(token: token, month: month, date: date)
            return Self.mapCalendar(response)
        }
    }

    // MARK: - DTO 映射

    private static func mapAnnouncement(_ dto: AnnouncementBannerResponse) -> AnnouncementItem {
        AnnouncementItem(
            id: dto.id,
            title: dto.title,
            subtitle: normalizedText(dto.subtitle),
            badgeText: normalizedText(dto.badgeText),
            ctaLabel: normalizedText(dto.ctaLabel),
            linkUrl: normalizedText(dto.linkUrl),
            theme: mapTheme(dto.theme)
        )
    }

    private static func mapTheme(_ payload: AnnouncementBannerResponse.ThemePayload) -> AnnouncementTheme {
        switch payload {
        case .green: .green
        case .blue: .blue
        case .purple: .purple
        case .amber: .amber
        }
    }

    private static func mapTargets(_ dto: SalesPerformanceCurrentTargetsResponse) -> SalesTargetsSnapshot {
        SalesTargetsSnapshot(
            monthStart: dto.monthStart,
            yearStart: dto.yearStart,
            monthly: dto.monthly.map { mapTarget($0.value1) },
            annual: dto.annual.map { mapTarget($0.value1) },
            monthlyAchievedAmount: parseAmount(dto.monthlyAchievedAmount),
            annualAchievedAmount: parseAmount(dto.annualAchievedAmount),
            monthlyProgressPercent: normalizedText(dto.monthlyProgressPercent),
            annualProgressPercent: normalizedText(dto.annualProgressPercent),
            isParticipant: dto.isParticipant,
            shouldPromptMonthly: dto.shouldPromptMonthly,
            monthlySelfEditable: dto.monthlySelfEditable,
            annualSelfEditable: dto.annualSelfEditable,
            pendingTargetUpdate: dto.pendingTargetUpdate.map { mapNotice($0.value1) }
        )
    }

    private static func mapTarget(_ dto: SalesPerformanceTargetResponse) -> SalesPerformanceTarget {
        SalesPerformanceTarget(
            periodType: mapTargetPeriod(dto.periodType),
            periodStart: dto.periodStart,
            targetAmount: parseAmount(dto.targetAmount)
        )
    }

    private static func mapTargetPeriod(
        _ payload: SalesPerformanceTargetResponse.PeriodTypePayload
    ) -> SalesPerformancePeriod {
        switch payload {
        case .month: .month
        case .year: .year
        }
    }

    private static func mapNotice(_ dto: SalesPerformanceTargetNoticePayload) -> SalesTargetNotice {
        SalesTargetNotice(
            version: dto.version,
            changedAt: dto.changedAt,
            changedByName: dto.changedByName,
            changes: dto.changes.map { change in
                SalesTargetNoticeChange(
                    periodType: mapNoticeChangePeriod(change.periodType),
                    periodStart: change.periodStart,
                    previousAmount: parseOptionalAmount(change.previousAmount),
                    newAmount: parseOptionalAmount(change.newAmount)
                )
            }
        )
    }

    private static func mapNoticeChangePeriod(
        _ payload: SalesPerformanceTargetNoticeChangeResponse.PeriodTypePayload
    ) -> SalesPerformancePeriod {
        switch payload {
        case .month: .month
        case .year: .year
        }
    }

    private static func mapLeaderboard(
        _ dto: SalesPerformanceLeaderboardResponse
    ) -> LeaderboardSnapshot {
        LeaderboardSnapshot(
            period: mapLeaderboardPeriod(dto.period),
            periodStart: dto.periodStart,
            periodEnd: dto.periodEnd,
            participantCount: dto.participantCount,
            teamTotalAmount: parseAmount(dto.teamTotalAmount),
            items: dto.items.map(mapLeaderboardItem),
            currentUser: dto.currentUser.map { mapLeaderboardItem($0.value1) }
        )
    }

    private static func mapLeaderboardPeriod(
        _ payload: SalesPerformanceLeaderboardResponse.PeriodPayload
    ) -> SalesPerformancePeriod {
        switch payload {
        case .month: .month
        case .year: .year
        }
    }

    private static func mapLeaderboardItem(
        _ dto: SalesPerformanceLeaderboardItemResponse
    ) -> LeaderboardItem {
        LeaderboardItem(
            rank: dto.rank,
            userId: dto.userId,
            displayName: dto.displayName,
            avatarUrl: normalizedText(dto.avatarUrl),
            amount: parseAmount(dto.amount),
            orderCount: dto.orderCount,
            isCurrentUser: dto.isCurrentUser
        )
    }

    private static func mapCalendar(_ dto: SalesOrderCalendarResponse) -> OrderCalendarSnapshot {
        OrderCalendarSnapshot(
            month: dto.month,
            summary: OrderCalendarSummary(
                orderCount: dto.summary.orderCount,
                salesAmount: parseAmount(dto.summary.salesAmount),
                averageOrderValue: parseAmount(dto.summary.averageOrderValue),
                salesAmountYearOverYearPercent: normalizedText(dto.summary.salesAmountYearOverYearPercent),
                salesAmountMonthOverMonthPercent: normalizedText(dto.summary.salesAmountMonthOverMonthPercent),
                salesAmountPreviousMonthSamePeriodPercent: normalizedText(dto.summary.salesAmountPreviousMonthSamePeriodPercent)
            ),
            days: dto.days.map { day in
                OrderCalendarDay(
                    date: day.date,
                    orderCount: day.orderCount,
                    salesAmount: parseAmount(day.salesAmount)
                )
            },
            dayComparisons: dto.dayComparisons.map { comparison in
                OrderCalendarDayComparison(
                    date: comparison.date,
                    previousDayDate: comparison.previousDayDate,
                    salesAmountDayOverDayPercent: normalizedText(comparison.salesAmountDayOverDayPercent),
                    previousMonthSameDayDate: normalizedText(comparison.previousMonthSameDayDate),
                    salesAmountPreviousMonthSameDayPercent: normalizedText(comparison.salesAmountPreviousMonthSameDayPercent)
                )
            },
            selectedDate: normalizedText(dto.selectedDate),
            // todayComparison 是服务端历史保留字段，Web 已改为消费 dayComparisons，这里同样忽略。
            orders: dto.orders.map { order in
                OrderCalendarOrder(
                    id: order.id,
                    orderNo: order.orderNo,
                    issuerName: order.issuerName,
                    issuerAvatarUrl: normalizedText(order.issuerAvatarUrl),
                    customerName: order.customerName,
                    occurredAt: order.occurredAt,
                    amount: parseAmount(order.amount)
                )
            }
        )
    }

    private static func normalizedText(_ value: String?) -> String? {
        guard let value else {
            return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func parseAmount(_ value: String) -> Decimal {
        HomeFormatting.parseDecimal(value) ?? 0
    }

    private static func parseOptionalAmount(_ value: String?) -> Decimal? {
        guard let value = normalizedText(value) else {
            return nil
        }
        return HomeFormatting.parseDecimal(value)
    }

    /// 统一读取本地 token 并转换错误；取消错误原样抛出，避免切月/切周期时被误判为失败。
    private func perform<T>(_ operation: (String) async throws -> T) async throws -> T {
        do {
            guard let token = try tokenStore.read() else {
                throw HomeError.missingToken
            }
            return try await operation(token)
        }
        catch is CancellationError {
            throw CancellationError()
        }
        catch let error as HomeError {
            throw error
        }
        catch let error as NetworkError {
            throw HomeError.network(error)
        }
        catch {
            throw HomeError.storage
        }
    }
}
