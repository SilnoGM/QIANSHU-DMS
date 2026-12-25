import Foundation
import Networking

/// 公告主题：与 Web 首页公告四种主题色一一对应。
public enum AnnouncementTheme: String, Sendable, CaseIterable, Equatable {
    case green = "GREEN"
    case blue = "BLUE"
    case purple = "PURPLE"
    case amber = "AMBER"
}

/// 首页公告条目；顺序由服务端按 sortOrder / createdAt 决定。
public struct AnnouncementItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let badgeText: String?
    public let ctaLabel: String?
    public let linkUrl: String?
    public let theme: AnnouncementTheme

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        badgeText: String? = nil,
        ctaLabel: String? = nil,
        linkUrl: String? = nil,
        theme: AnnouncementTheme
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.badgeText = badgeText
        self.ctaLabel = ctaLabel
        self.linkUrl = linkUrl
        self.theme = theme
    }
}

/// 业绩目标 / 排行榜周期。
public enum SalesPerformancePeriod: String, Sendable, CaseIterable, Equatable {
    case month = "MONTH"
    case year = "YEAR"

    /// 排行榜周期切换文案（与 Web 首页一致）。
    public var title: String {
        switch self {
        case .month: "本月度"
        case .year: "本年度"
        }
    }

    /// 网络层枚举值。
    public var apiValue: SalesPerformancePeriodValue {
        switch self {
        case .month: .month
        case .year: .year
        }
    }
}

/// 单个周期（月/年）的业绩目标。
public struct SalesPerformanceTarget: Sendable, Equatable {
    public let periodType: SalesPerformancePeriod
    public let periodStart: String
    public let targetAmount: Decimal

    public init(periodType: SalesPerformancePeriod, periodStart: String, targetAmount: Decimal) {
        self.periodType = periodType
        self.periodStart = periodStart
        self.targetAmount = targetAmount
    }
}

/// 管理员调整目标后待运营确认的一项周期变更。
public struct SalesTargetNoticeChange: Sendable, Equatable, Identifiable {
    public let periodType: SalesPerformancePeriod
    public let periodStart: String
    public let previousAmount: Decimal?
    public let newAmount: Decimal?

    public var id: String {
        "\(periodType.rawValue):\(periodStart)"
    }

    public init(
        periodType: SalesPerformancePeriod,
        periodStart: String,
        previousAmount: Decimal?,
        newAmount: Decimal?
    ) {
        self.periodType = periodType
        self.periodStart = periodStart
        self.previousAmount = previousAmount
        self.newAmount = newAmount
    }
}

/// 管理员调整目标后的待确认通知；必须携带 version 回传确认。
public struct SalesTargetNotice: Sendable, Equatable {
    public let version: Int
    public let changedAt: Date
    public let changedByName: String
    public let changes: [SalesTargetNoticeChange]

    public init(
        version: Int,
        changedAt: Date,
        changedByName: String,
        changes: [SalesTargetNoticeChange]
    ) {
        self.version = version
        self.changedAt = changedAt
        self.changedByName = changedByName
        self.changes = changes
    }
}

/// 当前销售业绩目标快照：运营参与人为本人，持 read-team 的非参与人为团队汇总。
public struct SalesTargetsSnapshot: Sendable, Equatable {
    public let monthStart: String
    public let yearStart: String
    public let monthly: SalesPerformanceTarget?
    public let annual: SalesPerformanceTarget?
    public let monthlyAchievedAmount: Decimal
    public let annualAchievedAmount: Decimal
    /// 服务端保留 1 位小数的原始百分比字符串；无目标时为 nil，保留原始文案避免尾零丢失。
    public let monthlyProgressPercent: String?
    public let annualProgressPercent: String?
    public let isParticipant: Bool
    public let shouldPromptMonthly: Bool
    public let monthlySelfEditable: Bool
    public let annualSelfEditable: Bool
    public let pendingTargetUpdate: SalesTargetNotice?

    public init(
        monthStart: String,
        yearStart: String,
        monthly: SalesPerformanceTarget?,
        annual: SalesPerformanceTarget?,
        monthlyAchievedAmount: Decimal,
        annualAchievedAmount: Decimal,
        monthlyProgressPercent: String?,
        annualProgressPercent: String?,
        isParticipant: Bool,
        shouldPromptMonthly: Bool,
        monthlySelfEditable: Bool,
        annualSelfEditable: Bool,
        pendingTargetUpdate: SalesTargetNotice?
    ) {
        self.monthStart = monthStart
        self.yearStart = yearStart
        self.monthly = monthly
        self.annual = annual
        self.monthlyAchievedAmount = monthlyAchievedAmount
        self.annualAchievedAmount = annualAchievedAmount
        self.monthlyProgressPercent = monthlyProgressPercent
        self.annualProgressPercent = annualProgressPercent
        self.isParticipant = isParticipant
        self.shouldPromptMonthly = shouldPromptMonthly
        self.monthlySelfEditable = monthlySelfEditable
        self.annualSelfEditable = annualSelfEditable
        self.pendingTargetUpdate = pendingTargetUpdate
    }

    /// 是否仍允许运营本人自助设置目标（至少有一个周期尚未锁定）。
    public var canEditTarget: Bool {
        isParticipant && (monthlySelfEditable || annualSelfEditable)
    }

    /// 目标所在月份数字（来自 monthStart；解析失败返回 nil）。
    public var monthNumber: Int? {
        Self.monthNumber(from: monthStart)
    }

    /// 按周期读取目标金额。
    public func targetAmount(for period: SalesPerformancePeriod) -> Decimal? {
        switch period {
        case .month: monthly?.targetAmount
        case .year: annual?.targetAmount
        }
    }

    /// 按周期读取已完成金额。
    public func achievedAmount(for period: SalesPerformancePeriod) -> Decimal {
        switch period {
        case .month: monthlyAchievedAmount
        case .year: annualAchievedAmount
        }
    }

    /// 按周期读取完成率原始字符串。
    public func progressPercent(for period: SalesPerformancePeriod) -> String? {
        switch period {
        case .month: monthlyProgressPercent
        case .year: annualProgressPercent
        }
    }

    /// 按周期计算距目标差额；未设目标返回 nil，负值表示超额完成。
    public func remainingAmount(for period: SalesPerformancePeriod) -> Decimal? {
        guard let target = targetAmount(for: period) else {
            return nil
        }
        return HomeFormatting.round(target - achievedAmount(for: period), scale: 2)
    }

    /// 是否已超额完成：剩余差额为负。
    public func isOverachieved(for period: SalesPerformancePeriod) -> Bool {
        guard let remaining = remainingAmount(for: period) else {
            return false
        }
        return remaining < 0
    }

    /// 解析 YYYY-MM-DD 的月份数字。
    static func monthNumber(from dateText: String) -> Int? {
        let parts = dateText.split(separator: "-")
        guard parts.count >= 2, let month = Int(parts[1]), (1...12).contains(month) else {
            return nil
        }
        return month
    }
}

/// 业绩排行榜条目。
public struct LeaderboardItem: Sendable, Equatable, Identifiable {
    public let rank: Int?
    public let userId: String
    public let displayName: String
    public let avatarUrl: String?
    public let amount: Decimal
    public let orderCount: Int
    public let isCurrentUser: Bool

    public var id: String { userId }

    public init(
        rank: Int?,
        userId: String,
        displayName: String,
        avatarUrl: String?,
        amount: Decimal,
        orderCount: Int,
        isCurrentUser: Bool
    ) {
        self.rank = rank
        self.userId = userId
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.amount = amount
        self.orderCount = orderCount
        self.isCurrentUser = isCurrentUser
    }
}

/// 业绩排行榜快照；`items` 为服务端返回的前 N 名（当前固定请求 12）。
public struct LeaderboardSnapshot: Sendable, Equatable {
    public let period: SalesPerformancePeriod
    public let periodStart: String
    public let periodEnd: String
    public let participantCount: Int
    public let teamTotalAmount: Decimal
    public let items: [LeaderboardItem]
    public let currentUser: LeaderboardItem?

    public init(
        period: SalesPerformancePeriod,
        periodStart: String,
        periodEnd: String,
        participantCount: Int,
        teamTotalAmount: Decimal,
        items: [LeaderboardItem],
        currentUser: LeaderboardItem?
    ) {
        self.period = period
        self.periodStart = periodStart
        self.periodEnd = periodEnd
        self.participantCount = participantCount
        self.teamTotalAmount = teamTotalAmount
        self.items = items
        self.currentUser = currentUser
    }

    /// 当前用户在榜单之外时的置底展示行；已在榜单内或当前用户不是运营人员时为 nil。
    public var currentUserOutsideTop: LeaderboardItem? {
        guard let currentUser else {
            return nil
        }
        if items.contains(where: { $0.userId == currentUser.userId }) {
            return nil
        }
        return currentUser
    }
}

/// 日历热力视角：运营本人视角与管理（财务/采运/管理员）视角使用不同金额阈值。
public enum OrderCalendarViewerKind: Sendable, Equatable {
    case operations
    case management
}

/// 日历热力档位；由领域逻辑按阈值判定，视图再映射到 DesignSystem 配色。
public enum CalendarHeatLevel: Sendable, Equatable, CaseIterable {
    case none
    case low
    case mid
    case high
    case gold
}

/// 出单日历月度汇总。
public struct OrderCalendarSummary: Sendable, Equatable {
    public let orderCount: Int
    public let salesAmount: Decimal
    public let averageOrderValue: Decimal
    public let salesAmountYearOverYearPercent: String?
    public let salesAmountMonthOverMonthPercent: String?
    public let salesAmountPreviousMonthSamePeriodPercent: String?

    public init(
        orderCount: Int,
        salesAmount: Decimal,
        averageOrderValue: Decimal,
        salesAmountYearOverYearPercent: String?,
        salesAmountMonthOverMonthPercent: String?,
        salesAmountPreviousMonthSamePeriodPercent: String?
    ) {
        self.orderCount = orderCount
        self.salesAmount = salesAmount
        self.averageOrderValue = averageOrderValue
        self.salesAmountYearOverYearPercent = salesAmountYearOverYearPercent
        self.salesAmountMonthOverMonthPercent = salesAmountMonthOverMonthPercent
        self.salesAmountPreviousMonthSamePeriodPercent = salesAmountPreviousMonthSamePeriodPercent
    }
}

/// 单日汇总；服务端只返回有出单的日期。
public struct OrderCalendarDay: Sendable, Equatable {
    public let date: String
    public let orderCount: Int
    public let salesAmount: Decimal

    public init(date: String, orderCount: Int, salesAmount: Decimal) {
        self.date = date
        self.orderCount = orderCount
        self.salesAmount = salesAmount
    }
}

/// 单日涨跌幅；由服务端按「前一日 + 上月同日」下发。
public struct OrderCalendarDayComparison: Sendable, Equatable {
    public let date: String
    public let previousDayDate: String
    public let salesAmountDayOverDayPercent: String?
    public let previousMonthSameDayDate: String?
    public let salesAmountPreviousMonthSameDayPercent: String?

    public init(
        date: String,
        previousDayDate: String,
        salesAmountDayOverDayPercent: String?,
        previousMonthSameDayDate: String?,
        salesAmountPreviousMonthSameDayPercent: String?
    ) {
        self.date = date
        self.previousDayDate = previousDayDate
        self.salesAmountDayOverDayPercent = salesAmountDayOverDayPercent
        self.previousMonthSameDayDate = previousMonthSameDayDate
        self.salesAmountPreviousMonthSameDayPercent = salesAmountPreviousMonthSameDayPercent
    }
}

/// 出单日历中的订单明细行。
public struct OrderCalendarOrder: Sendable, Equatable, Identifiable {
    public let id: String
    public let orderNo: String
    public let issuerName: String
    public let issuerAvatarUrl: String?
    public let customerName: String
    public let occurredAt: Date
    public let amount: Decimal

    public init(
        id: String,
        orderNo: String,
        issuerName: String,
        issuerAvatarUrl: String?,
        customerName: String,
        occurredAt: Date,
        amount: Decimal
    ) {
        self.id = id
        self.orderNo = orderNo
        self.issuerName = issuerName
        self.issuerAvatarUrl = issuerAvatarUrl
        self.customerName = customerName
        self.occurredAt = occurredAt
        self.amount = amount
    }
}

/// 出单日历响应快照。
public struct OrderCalendarSnapshot: Sendable, Equatable {
    public let month: String
    public let summary: OrderCalendarSummary
    public let days: [OrderCalendarDay]
    public let dayComparisons: [OrderCalendarDayComparison]
    public let selectedDate: String?
    public let orders: [OrderCalendarOrder]

    public init(
        month: String,
        summary: OrderCalendarSummary,
        days: [OrderCalendarDay],
        dayComparisons: [OrderCalendarDayComparison],
        selectedDate: String?,
        orders: [OrderCalendarOrder]
    ) {
        self.month = month
        self.summary = summary
        self.days = days
        self.dayComparisons = dayComparisons
        self.selectedDate = selectedDate
        self.orders = orders
    }

    /// 按日期索引单日汇总。
    public var daysByDate: [String: OrderCalendarDay] {
        Dictionary(days.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
    }

    /// 按日期索引单日涨跌幅。
    public var dayComparisonsByDate: [String: OrderCalendarDayComparison] {
        Dictionary(dayComparisons.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
    }
}

/// 首页数据统一错误：保留业务码与字段错误，并给出稳定界面文案。
public enum HomeError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示给用户的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        }
    }

    /// 是否为登录失效，需要 AppSession 回到登录页。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken:
            return true
        default:
            return apiError?.statusCode == 401
        }
    }

    /// 自助目标已被锁定（管理员修改后运营不能再改）。
    public var isTargetLocked: Bool {
        apiError?.code == "SALES_PERFORMANCE_TARGET_LOCKED"
    }

    /// 目标调整通知版本过期，需要重新拉取最新内容。
    public var isTargetNoticeStale: Bool {
        apiError?.code == "SALES_PERFORMANCE_TARGET_NOTICE_STALE"
    }

    /// 仅运营人员可设置目标。
    public var isParticipantOnly: Bool {
        apiError?.code == "SALES_PERFORMANCE_PARTICIPANT_ONLY"
    }

    /// 字段级校验错误映射。
    public var fieldErrors: [String: [String]] {
        apiError?.fieldErrors ?? [:]
    }
}
