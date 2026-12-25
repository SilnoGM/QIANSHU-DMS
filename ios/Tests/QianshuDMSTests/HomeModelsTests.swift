import Foundation
import Home
import Networking
import Testing

@Suite("Home 领域模型")
struct HomeModelsTests {
    /// 差额与超额判定：未设目标返回 nil；目标减已完成为负判定超额。
    @Test
    func targetRemainingAndOverachieved() {
        let normal = makeTargetsSnapshot(monthlyTarget: Decimal(500_000), monthlyAchieved: Decimal(342_000))
        #expect(normal.remainingAmount(for: .month) == Decimal(158_000))
        #expect(!normal.isOverachieved(for: .month))
        #expect(normal.remainingAmount(for: .year) == Decimal(3_474_000))
        #expect(!normal.isOverachieved(for: .year))

        let over = makeTargetsSnapshot(monthlyTarget: Decimal(100_000), monthlyAchieved: Decimal(120_000))
        #expect(over.remainingAmount(for: .month) == Decimal(-20_000))
        #expect(over.isOverachieved(for: .month))

        let unset = makeTargetsSnapshot(monthlyTarget: nil, annualTarget: nil)
        #expect(unset.remainingAmount(for: .month) == nil)
        #expect(!unset.isOverachieved(for: .month))
        #expect(unset.targetAmount(for: .year) == nil)
    }

    /// 自助编辑权限：仅运营参与人且至少一个周期尚未锁定。
    @Test
    func targetEditabilityRequiresParticipantAndUnlockedPeriod() {
        #expect(!makeTargetsSnapshot(isParticipant: true, monthlySelfEditable: false, annualSelfEditable: false).canEditTarget)
        #expect(makeTargetsSnapshot(isParticipant: true, monthlySelfEditable: true, annualSelfEditable: false).canEditTarget)
        #expect(makeTargetsSnapshot(isParticipant: true, monthlySelfEditable: false, annualSelfEditable: true).canEditTarget)
        #expect(!makeTargetsSnapshot(isParticipant: false, monthlySelfEditable: true, annualSelfEditable: true).canEditTarget)
    }

    /// 解析 monthStart 的月份数字。
    @Test
    func monthNumberParsesMonthStart() {
        #expect(makeTargetsSnapshot(monthStart: "2026-12-01").monthNumber == 12)
        #expect(makeTargetsSnapshot(monthStart: "2026-01-01").monthNumber == 1)
        #expect(makeTargetsSnapshot(monthStart: "bad").monthNumber == nil)
    }

    /// 当前用户不在 Top N 时才生成置底行；非参与者（currentUser 为 nil）不生成。
    @Test
    func leaderboardOutsideTopRowOnlyWhenCurrentUserMissingFromItems() {
        let outside = makeLeaderboardItem(rank: 15, userId: "me", displayName: "我", isCurrentUser: true)
        let topItems = [
            makeLeaderboardItem(rank: 1, userId: "u1"),
            makeLeaderboardItem(rank: 2, userId: "u2"),
        ]
        #expect(makeLeaderboardSnapshot(items: topItems, currentUser: outside).currentUserOutsideTop == outside)
        #expect(makeLeaderboardSnapshot(items: topItems, currentUser: nil).currentUserOutsideTop == nil)

        let inside = makeLeaderboardItem(rank: 1, userId: "u1", displayName: "张三", isCurrentUser: true)
        #expect(makeLeaderboardSnapshot(items: [inside], currentUser: inside).currentUserOutsideTop == nil)
    }

    /// 错误归一化：401 视为会话失效；锁定与通知过期按业务码判定。
    @Test
    func homeErrorFlagsMapExpectedCodes() {
        let unauthorized = HomeError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        #expect(unauthorized.isUnauthorized)
        #expect(unauthorized.userMessage == "登录已失效，请重新登录")

        let locked = HomeError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_PERFORMANCE_TARGET_LOCKED",
            message: "目标已锁定"
        )))
        #expect(locked.isTargetLocked)
        #expect(!locked.isTargetNoticeStale)
        #expect(locked.userMessage == "目标已锁定")

        let stale = HomeError.network(.api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_PERFORMANCE_TARGET_NOTICE_STALE",
            message: "目标已被再次调整"
        )))
        #expect(stale.isTargetNoticeStale)

        let participantOnly = HomeError.network(.api(APIErrorResponse(
            statusCode: 403,
            code: "SALES_PERFORMANCE_PARTICIPANT_ONLY",
            message: "仅运营人员可设置业绩目标"
        )))
        #expect(participantOnly.isParticipantOnly)

        #expect(HomeError.missingToken.isUnauthorized)
        #expect(HomeError.missingToken.userMessage == "登录已失效，请重新登录")
        #expect(HomeError.network(.transport).userMessage == "网络异常，请检查后重试")
        #expect(HomeError.storage.userMessage == "无法读取登录状态，请重试")
    }
}
