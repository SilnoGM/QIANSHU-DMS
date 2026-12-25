import Foundation

/// 业绩排行榜周期网络层枚举；与服务端 `MONTH/YEAR` 枚举值一一对应。
public enum SalesPerformancePeriodValue: String, Sendable, CaseIterable, Equatable {
    case month = "MONTH"
    case year = "YEAR"
}

/// 公告主题网络层枚举；与服务端 `GREEN/BLUE/PURPLE/AMBER` 枚举值一一对应。
public enum AnnouncementThemeValue: String, Sendable, CaseIterable, Equatable {
    case green = "GREEN"
    case blue = "BLUE"
    case purple = "PURPLE"
    case amber = "AMBER"
}

/// 生效公告列表响应类型别名。
public typealias AnnouncementActiveListResponse = Components.Schemas.AnnouncementActiveListDto
/// 公告条目的网络响应类型别名。
public typealias AnnouncementBannerResponse = Components.Schemas.AnnouncementBannerDto
/// 当前销售业绩目标响应类型别名。
public typealias SalesPerformanceCurrentTargetsResponse = Components.Schemas.SalesPerformanceCurrentTargetsDto
/// 单周期业绩目标的网络响应类型别名。
public typealias SalesPerformanceTargetResponse = Components.Schemas.SalesPerformanceTargetDto
/// 业绩目标调整通知的网络负载类型别名。
public typealias SalesPerformanceTargetNoticePayload = Components.Schemas.SalesPerformanceTargetNoticeDto
/// 业绩目标调整明细的网络响应类型别名。
public typealias SalesPerformanceTargetNoticeChangeResponse = Components.Schemas.SalesPerformanceTargetNoticeChangeDto
/// 业绩目标通知查询响应类型别名。
public typealias SalesPerformanceTargetNoticeResponse = Components.Schemas.SalesPerformanceTargetNoticeResponseDto
/// 业绩排行榜响应类型别名。
public typealias SalesPerformanceLeaderboardResponse = Components.Schemas.SalesPerformanceLeaderboardDto
/// 排行榜条目响应类型别名。
public typealias SalesPerformanceLeaderboardItemResponse = Components.Schemas.SalesPerformanceLeaderboardItemDto
/// 出单日历响应类型别名。
public typealias SalesOrderCalendarResponse = Components.Schemas.SalesOrderCalendarDto
/// 出单日历月度汇总响应类型别名。
public typealias SalesOrderCalendarSummaryResponse = Components.Schemas.SalesOrderCalendarSummaryDto
/// 出单日历单日汇总响应类型别名。
public typealias SalesOrderCalendarDayResponse = Components.Schemas.SalesOrderCalendarDayDto
/// 出单日历单日对比响应类型别名。
public typealias SalesOrderCalendarDayComparisonResponse = Components.Schemas.SalesOrderCalendarDayComparisonDto
/// 出单日历订单明细响应类型别名。
public typealias SalesOrderCalendarOrderResponse = Components.Schemas.SalesOrderCalendarOrderDto
/// 出单日历当日对比（历史保留字段）响应类型别名。
public typealias SalesOrderCalendarTodayComparisonResponse = Components.Schemas.SalesOrderCalendarTodayComparisonDto

/// 首页数据接口协议：供 `Home` 领域包注入并做测试替身。
///
/// 所有方法都要求传入当前移动端 Bearer token；写操作由生成客户端注入
/// `X-Qianshu-CSRF: 1`，网络层不保存会话也不记录令牌。
public protocol HomeAPI: Sendable {
    /// 查询当前生效公告列表（最多 5 条，按服务端排序）。
    func activeAnnouncements(token: String) async throws -> AnnouncementActiveListResponse

    /// 查询当前销售业绩目标（运营本人或团队汇总由服务端判定）。
    func currentTargets(token: String) async throws -> SalesPerformanceCurrentTargetsResponse

    /// 设置当前用户尚未锁定周期的业绩目标；nil 字段会被省略，不覆盖已锁定目标。
    func updateOwnTargets(
        token: String,
        monthlyTargetAmount: String?,
        annualTargetAmount: String?
    ) async throws -> SalesPerformanceCurrentTargetsResponse

    /// 查询当前用户的业绩目标调整通知（用于 60 秒轮询）。
    func targetNotice(token: String) async throws -> SalesPerformanceTargetNoticeResponse

    /// 确认当前用户已知晓业绩目标调整；version 必须与待确认通知一致。
    func acknowledgeTargetNotice(token: String, version: Int) async throws

    /// 查询台币销售业绩排行榜（limit 最大 12）。
    func leaderboard(
        token: String,
        period: SalesPerformancePeriodValue,
        limit: Int
    ) async throws -> SalesPerformanceLeaderboardResponse

    /// 查询指定月份的出单日历；传入 date 时附带该日订单明细。
    func orderCalendar(
        token: String,
        month: String,
        date: String?
    ) async throws -> SalesOrderCalendarResponse
}
