import Auth
import Foundation
import Home
import Networking

/// 首页网络 API 测试替身：记录调用参数并按用例返回 DTO 或抛错。
final class FakeHomeAPI: HomeAPI, @unchecked Sendable {
    var announcementsResponse: AnnouncementActiveListResponse?
    var announcementsError: NetworkError?
    private(set) var announcementsCalls: [String] = []

    var targetsResponse: SalesPerformanceCurrentTargetsResponse?
    var targetsError: NetworkError?
    private(set) var targetsCalls: [String] = []

    var updateTargetsResponse: SalesPerformanceCurrentTargetsResponse?
    var updateTargetsError: NetworkError?
    private(set) var updateTargetsInput: (token: String, monthly: String?, annual: String?)?

    var noticeResponse: SalesPerformanceTargetNoticeResponse?
    var noticeError: NetworkError?
    private(set) var noticeCalls: [String] = []

    var acknowledgeError: NetworkError?
    private(set) var acknowledgedVersions: [(token: String, version: Int)] = []

    var leaderboardResponse: SalesPerformanceLeaderboardResponse?
    var leaderboardError: NetworkError?
    private(set) var leaderboardCalls: [(token: String, period: SalesPerformancePeriodValue, limit: Int)] = []

    var calendarResponse: SalesOrderCalendarResponse?
    var calendarError: NetworkError?
    private(set) var calendarCalls: [(token: String, month: String, date: String?)] = []

    func activeAnnouncements(token: String) async throws -> AnnouncementActiveListResponse {
        announcementsCalls.append(token)
        if let announcementsError {
            throw announcementsError
        }
        guard let announcementsResponse else {
            throw NetworkError.transport
        }
        return announcementsResponse
    }

    func currentTargets(token: String) async throws -> SalesPerformanceCurrentTargetsResponse {
        targetsCalls.append(token)
        if let targetsError {
            throw targetsError
        }
        guard let targetsResponse else {
            throw NetworkError.transport
        }
        return targetsResponse
    }

    func updateOwnTargets(
        token: String,
        monthlyTargetAmount: String?,
        annualTargetAmount: String?
    ) async throws -> SalesPerformanceCurrentTargetsResponse {
        updateTargetsInput = (token, monthlyTargetAmount, annualTargetAmount)
        if let updateTargetsError {
            throw updateTargetsError
        }
        guard let updateTargetsResponse else {
            throw NetworkError.transport
        }
        return updateTargetsResponse
    }

    func targetNotice(token: String) async throws -> SalesPerformanceTargetNoticeResponse {
        noticeCalls.append(token)
        if let noticeError {
            throw noticeError
        }
        return noticeResponse ?? SalesPerformanceTargetNoticeResponse(notice: nil)
    }

    func acknowledgeTargetNotice(token: String, version: Int) async throws {
        acknowledgedVersions.append((token, version))
        if let acknowledgeError {
            throw acknowledgeError
        }
    }

    func leaderboard(
        token: String,
        period: SalesPerformancePeriodValue,
        limit: Int
    ) async throws -> SalesPerformanceLeaderboardResponse {
        leaderboardCalls.append((token, period, limit))
        if let leaderboardError {
            throw leaderboardError
        }
        guard let leaderboardResponse else {
            throw NetworkError.transport
        }
        return leaderboardResponse
    }

    func orderCalendar(
        token: String,
        month: String,
        date: String?
    ) async throws -> SalesOrderCalendarResponse {
        calendarCalls.append((token, month, date))
        if let calendarError {
            throw calendarError
        }
        guard let calendarResponse else {
            throw NetworkError.transport
        }
        return calendarResponse
    }
}

/// 首页服务测试替身：可注入异步处理器与错误，覆盖模型状态机测试。
final class FakeHomeService: HomeServing, @unchecked Sendable {
    var announcementsHandler: (() async throws -> [AnnouncementItem])?
    var announcementsResult: [AnnouncementItem] = []
    var announcementsError: HomeError?
    private(set) var announcementCalls = 0

    var targetsHandler: (() async throws -> SalesTargetsSnapshot)?
    var targetsResult: SalesTargetsSnapshot?
    var targetsError: HomeError?
    private(set) var targetCalls = 0

    var updateTargetsHandler: ((String?, String?) async throws -> SalesTargetsSnapshot)?
    var updateTargetsResult: SalesTargetsSnapshot?
    var updateTargetsError: HomeError?
    private(set) var updateTargetsInput: (monthly: String?, annual: String?)?

    var noticeHandler: (() async throws -> SalesTargetNotice?)?
    var noticeResult: SalesTargetNotice?
    var noticeError: HomeError?
    private(set) var noticeCalls = 0

    var ackHandler: ((Int) async throws -> Void)?
    var ackError: HomeError?
    private(set) var acknowledgedVersions: [Int] = []

    var leaderboardHandler: ((SalesPerformancePeriod) async throws -> LeaderboardSnapshot)?
    var leaderboardResult: LeaderboardSnapshot?
    var leaderboardError: HomeError?
    private(set) var leaderboardCalls: [SalesPerformancePeriod] = []

    var calendarHandler: ((String, String?) async throws -> OrderCalendarSnapshot)?
    var calendarResult: OrderCalendarSnapshot?
    var calendarError: HomeError?
    private(set) var calendarCalls: [(month: String, date: String?)] = []

    func loadAnnouncements() async throws -> [AnnouncementItem] {
        announcementCalls += 1
        if let announcementsHandler {
            return try await announcementsHandler()
        }
        if let announcementsError {
            throw announcementsError
        }
        return announcementsResult
    }

    func loadTargets() async throws -> SalesTargetsSnapshot {
        targetCalls += 1
        if let targetsHandler {
            return try await targetsHandler()
        }
        if let targetsError {
            throw targetsError
        }
        guard let targetsResult else {
            throw HomeError.network(.transport)
        }
        return targetsResult
    }

    func updateOwnTargets(
        monthlyTargetAmount: String?,
        annualTargetAmount: String?
    ) async throws -> SalesTargetsSnapshot {
        updateTargetsInput = (monthlyTargetAmount, annualTargetAmount)
        if let updateTargetsHandler {
            return try await updateTargetsHandler(monthlyTargetAmount, annualTargetAmount)
        }
        if let updateTargetsError {
            throw updateTargetsError
        }
        guard let updateTargetsResult else {
            throw HomeError.network(.transport)
        }
        return updateTargetsResult
    }

    func loadTargetNotice() async throws -> SalesTargetNotice? {
        noticeCalls += 1
        if let noticeHandler {
            return try await noticeHandler()
        }
        if let noticeError {
            throw noticeError
        }
        return noticeResult
    }

    func acknowledgeTargetNotice(version: Int) async throws {
        acknowledgedVersions.append(version)
        if let ackHandler {
            try await ackHandler(version)
            return
        }
        if let ackError {
            throw ackError
        }
    }

    func loadLeaderboard(period: SalesPerformancePeriod) async throws -> LeaderboardSnapshot {
        leaderboardCalls.append(period)
        if let leaderboardHandler {
            return try await leaderboardHandler(period)
        }
        if let leaderboardError {
            throw leaderboardError
        }
        guard let leaderboardResult else {
            throw HomeError.network(.transport)
        }
        return leaderboardResult
    }

    func loadOrderCalendar(month: String, date: String?) async throws -> OrderCalendarSnapshot {
        calendarCalls.append((month, date))
        if let calendarHandler {
            return try await calendarHandler(month, date)
        }
        if let calendarError {
            throw calendarError
        }
        guard let calendarResult else {
            throw HomeError.network(.transport)
        }
        return calendarResult
    }
}

final class HomeTestTokenStore: TokenStoring, @unchecked Sendable {
    private var token: String?

    init(token: String? = nil) {
        self.token = token
    }

    func read() throws -> String? { token }
    func save(_ token: String) throws { self.token = token }
    func delete() throws { token = nil }
}

/// 可变的线程安全测试时钟：用于验证跨午夜后的「今天」刷新。
final class HomeTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ date: Date) {
        self.date = date
    }

    func set(_ date: Date) {
        lock.lock()
        self.date = date
        lock.unlock()
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }
}

// MARK: - DTO 工厂

func makeHomeAnnouncementDTO(
    id: String = "00000000-0000-4000-8000-000000000301",
    title: String = "系统维护通知",
    subtitle: String? = "今晚 22:00 进行例行维护",
    badgeText: String? = "重要",
    ctaLabel: String? = "查看详情",
    linkUrl: String? = "https://example.com/notice",
    theme: AnnouncementBannerResponse.ThemePayload = .green
) -> AnnouncementBannerResponse {
    AnnouncementBannerResponse(
        id: id,
        title: title,
        subtitle: subtitle,
        badgeText: badgeText,
        ctaLabel: ctaLabel,
        linkUrl: linkUrl,
        theme: theme
    )
}

func makeHomeTargetDTO(
    periodType: SalesPerformanceTargetResponse.PeriodTypePayload,
    periodStart: String,
    targetAmount: String
) -> SalesPerformanceTargetResponse {
    SalesPerformanceTargetResponse(
        periodType: periodType,
        periodStart: periodStart,
        targetAmount: targetAmount,
        currencyCode: .twd
    )
}

func makeHomeNoticeDTO(
    version: Int = 2,
    changedAt: Date = Date(timeIntervalSince1970: 1_796_000_000),
    changedByName: String = "超级管理员",
    changes: [SalesPerformanceTargetNoticeChangeResponse] = [
        SalesPerformanceTargetNoticeChangeResponse(
            periodType: .month,
            periodStart: "2026-12-01",
            previousAmount: "400000.00",
            newAmount: "500000.00"
        ),
    ]
) -> SalesPerformanceTargetNoticePayload {
    SalesPerformanceTargetNoticePayload(
        version: version,
        changedAt: changedAt,
        changedByName: changedByName,
        changes: changes
    )
}

func makeHomeTargetsDTO(
    monthStart: String = "2026-12-01",
    yearStart: String = "2026-01-01",
    monthly: SalesPerformanceCurrentTargetsResponse.MonthlyPayload? = .init(
        value1: makeHomeTargetDTO(periodType: .month, periodStart: "2026-12-01", targetAmount: "500000.00")
    ),
    annual: SalesPerformanceCurrentTargetsResponse.AnnualPayload? = .init(
        value1: makeHomeTargetDTO(periodType: .year, periodStart: "2026-01-01", targetAmount: "6000000.00")
    ),
    monthlyAchievedAmount: String = "342000.00",
    annualAchievedAmount: String = "2526000.00",
    monthlyProgressPercent: String? = "68.4",
    annualProgressPercent: String? = "42.1",
    isParticipant: Bool = true,
    shouldPromptMonthly: Bool = false,
    monthlySelfEditable: Bool = false,
    annualSelfEditable: Bool = false,
    pendingTargetUpdate: SalesPerformanceCurrentTargetsResponse.PendingTargetUpdatePayload? = nil
) -> SalesPerformanceCurrentTargetsResponse {
    SalesPerformanceCurrentTargetsResponse(
        monthStart: monthStart,
        yearStart: yearStart,
        monthly: monthly,
        annual: annual,
        monthlyAchievedAmount: monthlyAchievedAmount,
        annualAchievedAmount: annualAchievedAmount,
        monthlyProgressPercent: monthlyProgressPercent,
        annualProgressPercent: annualProgressPercent,
        isParticipant: isParticipant,
        shouldPromptMonthly: shouldPromptMonthly,
        monthlySelfEditable: monthlySelfEditable,
        annualSelfEditable: annualSelfEditable,
        pendingTargetUpdate: pendingTargetUpdate
    )
}

func makeHomeLeaderboardItemDTO(
    rank: Int? = 1,
    userId: String = "00000000-0000-4000-8000-000000000401",
    displayName: String = "张三",
    avatarUrl: String? = "/api/profile/avatars/00000000-0000-4000-8000-000000000901/content",
    amount: String = "1234567.00",
    orderCount: Int = 10,
    isCurrentUser: Bool = false
) -> SalesPerformanceLeaderboardItemResponse {
    SalesPerformanceLeaderboardItemResponse(
        rank: rank,
        userId: userId,
        displayName: displayName,
        avatarUrl: avatarUrl,
        amount: amount,
        orderCount: orderCount,
        isCurrentUser: isCurrentUser
    )
}

func makeHomeLeaderboardDTO(
    period: SalesPerformanceLeaderboardResponse.PeriodPayload = .month,
    periodStart: String = "2026-12-01",
    periodEnd: String = "2026-12-31",
    participantCount: Int = 3,
    teamTotalAmount: String = "3000000.00",
    items: [SalesPerformanceLeaderboardItemResponse] = [makeHomeLeaderboardItemDTO()],
    currentUser: SalesPerformanceLeaderboardResponse.CurrentUserPayload? = nil
) -> SalesPerformanceLeaderboardResponse {
    SalesPerformanceLeaderboardResponse(
        period: period,
        periodStart: periodStart,
        periodEnd: periodEnd,
        currencyCode: .twd,
        participantCount: participantCount,
        teamTotalAmount: teamTotalAmount,
        items: items,
        currentUser: currentUser
    )
}

func makeHomeCalendarDTO(
    month: String = "2026-12",
    orderCount: Int = 2,
    salesAmount: String = "123456.00",
    averageOrderValue: String = "61728.00",
    days: [SalesOrderCalendarDayResponse] = [
        SalesOrderCalendarDayResponse(date: "2026-12-03", orderCount: 2, salesAmount: "123456.00"),
    ],
    dayComparisons: [SalesOrderCalendarDayComparisonResponse] = [
        SalesOrderCalendarDayComparisonResponse(
            date: "2026-12-03",
            previousDayDate: "2026-12-02",
            salesAmountDayOverDayPercent: "12.34",
            previousMonthSameDayDate: "2026-11-03",
            salesAmountPreviousMonthSameDayPercent: "-5.60"
        ),
    ],
    selectedDate: String? = "2026-12-03",
    orders: [SalesOrderCalendarOrderResponse] = [
        SalesOrderCalendarOrderResponse(
            id: "00000000-0000-4000-8000-000000000501",
            orderNo: "SO/20261203-0001",
            issuerName: "张三",
            issuerAvatarUrl: "/api/profile/avatars/00000000-0000-4000-8000-000000000901/content",
            customerName: "王小明",
            occurredAt: Date(timeIntervalSince1970: 1_796_000_000),
            amount: "80000.00"
        ),
    ]
) -> SalesOrderCalendarResponse {
    SalesOrderCalendarResponse(
        month: month,
        currencyCode: .twd,
        summary: SalesOrderCalendarSummaryResponse(
            orderCount: orderCount,
            salesAmount: salesAmount,
            averageOrderValue: averageOrderValue,
            salesAmountYearOverYearPercent: "12.3",
            salesAmountMonthOverMonthPercent: "-5.6",
            salesAmountPreviousMonthSamePeriodPercent: nil
        ),
        days: days,
        dayComparisons: dayComparisons,
        selectedDate: selectedDate,
        todayComparison: nil,
        orders: orders
    )
}

// MARK: - 领域模型工厂

func makeAnnouncementItem(
    id: String = "a1",
    title: String = "系统维护通知",
    subtitle: String? = "今晚维护",
    badgeText: String? = "重要",
    ctaLabel: String? = "查看详情",
    linkUrl: String? = "https://example.com/notice",
    theme: AnnouncementTheme = .green
) -> AnnouncementItem {
    AnnouncementItem(
        id: id,
        title: title,
        subtitle: subtitle,
        badgeText: badgeText,
        ctaLabel: ctaLabel,
        linkUrl: linkUrl,
        theme: theme
    )
}

func makeNotice(
    version: Int = 1,
    changedAt: Date = Date(timeIntervalSince1970: 1_796_000_000),
    changedByName: String = "超级管理员",
    changes: [SalesTargetNoticeChange] = [
        SalesTargetNoticeChange(
            periodType: .month,
            periodStart: "2026-12-01",
            previousAmount: Decimal(400_000),
            newAmount: Decimal(500_000)
        ),
    ]
) -> SalesTargetNotice {
    SalesTargetNotice(
        version: version,
        changedAt: changedAt,
        changedByName: changedByName,
        changes: changes
    )
}

func makeTargetsSnapshot(
    monthStart: String = "2026-12-01",
    monthlyTarget: Decimal? = Decimal(500_000),
    annualTarget: Decimal? = Decimal(6_000_000),
    monthlyAchieved: Decimal = Decimal(342_000),
    annualAchieved: Decimal = Decimal(2_526_000),
    monthlyProgress: String? = "68.4",
    annualProgress: String? = "42.1",
    isParticipant: Bool = true,
    shouldPromptMonthly: Bool = false,
    monthlySelfEditable: Bool = false,
    annualSelfEditable: Bool = false,
    pendingNotice: SalesTargetNotice? = nil
) -> SalesTargetsSnapshot {
    SalesTargetsSnapshot(
        monthStart: monthStart,
        yearStart: "2026-01-01",
        monthly: monthlyTarget.map {
            SalesPerformanceTarget(periodType: .month, periodStart: monthStart, targetAmount: $0)
        },
        annual: annualTarget.map {
            SalesPerformanceTarget(periodType: .year, periodStart: "2026-01-01", targetAmount: $0)
        },
        monthlyAchievedAmount: monthlyAchieved,
        annualAchievedAmount: annualAchieved,
        monthlyProgressPercent: monthlyProgress,
        annualProgressPercent: annualProgress,
        isParticipant: isParticipant,
        shouldPromptMonthly: shouldPromptMonthly,
        monthlySelfEditable: monthlySelfEditable,
        annualSelfEditable: annualSelfEditable,
        pendingTargetUpdate: pendingNotice
    )
}

func makeLeaderboardItem(
    rank: Int? = 1,
    userId: String = "u1",
    displayName: String = "张三",
    amount: Decimal = Decimal(1_234_567),
    orderCount: Int = 10,
    isCurrentUser: Bool = false
) -> LeaderboardItem {
    LeaderboardItem(
        rank: rank,
        userId: userId,
        displayName: displayName,
        avatarUrl: nil,
        amount: amount,
        orderCount: orderCount,
        isCurrentUser: isCurrentUser
    )
}

func makeLeaderboardSnapshot(
    period: SalesPerformancePeriod = .month,
    participantCount: Int = 3,
    teamTotalAmount: Decimal = Decimal(3_000_000),
    items: [LeaderboardItem]? = nil,
    currentUser: LeaderboardItem? = nil
) -> LeaderboardSnapshot {
    LeaderboardSnapshot(
        period: period,
        periodStart: "2026-12-01",
        periodEnd: "2026-12-31",
        participantCount: participantCount,
        teamTotalAmount: teamTotalAmount,
        items: items ?? [
            makeLeaderboardItem(rank: 1, userId: "u1", displayName: "张三", amount: Decimal(1_234_567)),
            makeLeaderboardItem(rank: 2, userId: "u2", displayName: "李四", amount: Decimal(800_000)),
            makeLeaderboardItem(rank: 3, userId: "u3", displayName: "王五", amount: Decimal(500_000)),
        ],
        currentUser: currentUser
    )
}

func makeCalendarSnapshot(
    month: String = "2026-12",
    orderCount: Int = 2,
    salesAmount: Decimal = Decimal(123_456),
    averageOrderValue: Decimal = Decimal(61_728),
    days: [OrderCalendarDay]? = nil,
    dayComparisons: [OrderCalendarDayComparison]? = nil,
    selectedDate: String? = "2026-12-03",
    orders: [OrderCalendarOrder]? = nil
) -> OrderCalendarSnapshot {
    OrderCalendarSnapshot(
        month: month,
        summary: OrderCalendarSummary(
            orderCount: orderCount,
            salesAmount: salesAmount,
            averageOrderValue: averageOrderValue,
            salesAmountYearOverYearPercent: "12.3",
            salesAmountMonthOverMonthPercent: "-5.6",
            salesAmountPreviousMonthSamePeriodPercent: nil
        ),
        days: days ?? [
            OrderCalendarDay(date: "2026-12-03", orderCount: orderCount, salesAmount: salesAmount),
        ],
        dayComparisons: dayComparisons ?? [
            OrderCalendarDayComparison(
                date: "2026-12-03",
                previousDayDate: "2026-12-02",
                salesAmountDayOverDayPercent: "12.34",
                previousMonthSameDayDate: "2026-11-03",
                salesAmountPreviousMonthSameDayPercent: "-5.60"
            ),
        ],
        selectedDate: selectedDate,
        orders: orders ?? [
            OrderCalendarOrder(
                id: "o1",
                orderNo: "SO/20261203-0001",
                issuerName: "张三",
                issuerAvatarUrl: nil,
                customerName: "王小明",
                occurredAt: Date(timeIntervalSince1970: 1_796_000_000),
                amount: Decimal(80_000)
            ),
        ]
    )
}

/// 解析固定 UTC ISO 时间，便于构造业务时区边界测试数据。
func makeDate(_ iso8601: String) -> Date {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    guard let date = formatter.date(from: iso8601) else {
        fatalError("Invalid ISO date: \(iso8601)")
    }
    return date
}

/// 等待模型后台任务达到期望条件（最多 1 秒），避免对固定延时产生脆性依赖。
@MainActor
func waitForHomeCondition(
    timeout: Duration = .seconds(1),
    _ condition: () -> Bool
) async {
    let deadline = ContinuousClock.now + timeout
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(5))
    }
}
