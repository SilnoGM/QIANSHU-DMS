import Auth
import Foundation
import Home
import Networking
import Testing

@Suite("HomeService")
struct HomeServiceTests {
    /// 公告映射：主题、可空文本空白归一化与 token 透传；空列表保持为空。
    @Test
    func announcementsMapFieldsAndNormalizeBlankText() async throws {
        let api = FakeHomeAPI()
        api.announcementsResponse = AnnouncementActiveListResponse(items: [
            makeHomeAnnouncementDTO(subtitle: "  今晚维护  ", badgeText: "  ", theme: .purple),
            makeHomeAnnouncementDTO(
                id: "00000000-0000-4000-8000-000000000302",
                title: "第二条",
                subtitle: nil,
                linkUrl: "/notifications",
                theme: .amber
            ),
        ])
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "mobile-token"))

        let items = try await service.loadAnnouncements()

        #expect(api.announcementsCalls == ["mobile-token"])
        #expect(items.count == 2)
        #expect(items[0].title == "系统维护通知")
        #expect(items[0].subtitle == "今晚维护")
        #expect(items[0].badgeText == nil)
        #expect(items[0].theme == .purple)
        #expect(items[0].linkUrl == "https://example.com/notice")
        #expect(items[1].subtitle == nil)
        #expect(items[1].theme == .amber)
        #expect(items[1].linkUrl == "/notifications")
    }

    /// 缺少 token 时立即抛出 missingToken，不发起请求。
    @Test
    func missingTokenFailsWithoutCallingAPI() async {
        let api = FakeHomeAPI()
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore())

        do {
            _ = try await service.loadTargets()
            Issue.record("Expected missing token")
        }
        catch let error as HomeError {
            #expect(error == .missingToken)
            #expect(error.isUnauthorized)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(api.targetsCalls.isEmpty)
        #expect(api.calendarCalls.isEmpty)
    }

    /// 当前目标映射：allOf 包装拆解、金额 Decimal、完成率原文保留、通知变更空值保留 nil。
    @Test
    func targetsMapAllOfPayloadsAndNotice() async throws {
        let api = FakeHomeAPI()
        let notice = makeHomeNoticeDTO(
            version: 3,
            changes: [
                SalesPerformanceTargetNoticeChangeResponse(
                    periodType: .month,
                    periodStart: "2026-12-01",
                    previousAmount: nil,
                    newAmount: "500000.00"
                ),
                SalesPerformanceTargetNoticeChangeResponse(
                    periodType: .year,
                    periodStart: "2026-01-01",
                    previousAmount: "6000000.00",
                    newAmount: nil
                ),
            ]
        )
        api.targetsResponse = makeHomeTargetsDTO(
            monthlyProgressPercent: "68.4",
            annualProgressPercent: nil,
            monthlySelfEditable: false,
            annualSelfEditable: true,
            pendingTargetUpdate: .init(value1: notice)
        )
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))

        let snapshot = try await service.loadTargets()

        #expect(snapshot.monthStart == "2026-12-01")
        #expect(snapshot.yearStart == "2026-01-01")
        #expect(snapshot.monthly?.targetAmount == Decimal(500_000))
        #expect(snapshot.monthly?.periodType == .month)
        #expect(snapshot.annual?.targetAmount == Decimal(6_000_000))
        #expect(snapshot.monthlyAchievedAmount == Decimal(342_000))
        #expect(snapshot.annualAchievedAmount == Decimal(2_526_000))
        #expect(snapshot.monthlyProgressPercent == "68.4")
        #expect(snapshot.annualProgressPercent == nil)
        #expect(snapshot.isParticipant)
        #expect(!snapshot.monthlySelfEditable)
        #expect(snapshot.annualSelfEditable)
        #expect(snapshot.pendingTargetUpdate?.version == 3)
        #expect(snapshot.pendingTargetUpdate?.changedByName == "超级管理员")
        #expect(snapshot.pendingTargetUpdate?.changes.first?.previousAmount == nil)
        #expect(snapshot.pendingTargetUpdate?.changes.first?.newAmount == Decimal(500_000))
        #expect(snapshot.pendingTargetUpdate?.changes.last?.previousAmount == Decimal(6_000_000))
        #expect(snapshot.pendingTargetUpdate?.changes.last?.newAmount == nil)
        #expect(api.targetsCalls == ["token"])
    }

    /// 自助设置目标：nil 字段原样透传（生成客户端省略未提交字段），返回最新映射。
    @Test
    func updateOwnTargetsPassesNullableFieldsAndMapsResult() async throws {
        let api = FakeHomeAPI()
        api.updateTargetsResponse = makeHomeTargetsDTO(monthlySelfEditable: true)
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))

        let snapshot = try await service.updateOwnTargets(
            monthlyTargetAmount: "500000",
            annualTargetAmount: nil
        )

        #expect(api.updateTargetsInput?.token == "token")
        #expect(api.updateTargetsInput?.monthly == "500000")
        #expect(api.updateTargetsInput?.annual == nil)
        #expect(snapshot.monthStart == "2026-12-01")
    }

    /// 目标锁定 409 与无权限 403 保留业务码供模型判定。
    @Test
    func targetWriteErrorsPreserveBusinessCodes() async {
        let api = FakeHomeAPI()
        api.updateTargetsError = .api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_PERFORMANCE_TARGET_LOCKED",
            message: "目标已锁定"
        ))
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))
        do {
            _ = try await service.updateOwnTargets(monthlyTargetAmount: "1", annualTargetAmount: nil)
            Issue.record("Expected locked error")
        }
        catch let error as HomeError {
            #expect(error.isTargetLocked)
            #expect(error.userMessage == "目标已锁定")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }

        let noticeAPI = FakeHomeAPI()
        noticeAPI.acknowledgeError = .api(APIErrorResponse(
            statusCode: 409,
            code: "SALES_PERFORMANCE_TARGET_NOTICE_STALE",
            message: "目标已被再次调整"
        ))
        let noticeService = HomeService(api: noticeAPI, tokenStore: HomeTestTokenStore(token: "token"))
        do {
            try await noticeService.acknowledgeTargetNotice(version: 2)
            Issue.record("Expected stale error")
        }
        catch let error as HomeError {
            #expect(error.isTargetNoticeStale)
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(noticeAPI.acknowledgedVersions.first?.version == 2)
    }

    /// 目标通知查询：空通知返回 nil，非空拆解 allOf 包装。
    @Test
    func targetNoticeResponseMapsNullableNotice() async throws {
        let api = FakeHomeAPI()
        api.noticeResponse = SalesPerformanceTargetNoticeResponse(notice: nil)
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))
        #expect(try await service.loadTargetNotice() == nil)

        api.noticeResponse = SalesPerformanceTargetNoticeResponse(
            notice: .init(value1: makeHomeNoticeDTO(version: 5))
        )
        let notice = try #require(try await service.loadTargetNotice())
        #expect(notice.version == 5)
        #expect(notice.changes.count == 1)
        #expect(notice.changes.first?.periodType == .month)
        #expect(notice.changes.first?.newAmount == Decimal(500_000))
    }

    /// 排行榜：固定 limit=12，周期透传，金额 Decimal 与当前用户拆包。
    @Test
    func leaderboardMapsItemsAndCurrentUser() async throws {
        let api = FakeHomeAPI()
        let current = makeHomeLeaderboardItemDTO(
            rank: 15,
            userId: "me",
            displayName: "我",
            amount: "0.00",
            orderCount: 0,
            isCurrentUser: true
        )
        api.leaderboardResponse = makeHomeLeaderboardDTO(
            period: .year,
            participantCount: 8,
            teamTotalAmount: "12345678.90",
            items: [
                makeHomeLeaderboardItemDTO(rank: 1, userId: "u1", displayName: "张三", amount: "1234567.00"),
                makeHomeLeaderboardItemDTO(rank: 2, userId: "u2", displayName: "李四", avatarUrl: " ", amount: "800000.00"),
            ],
            currentUser: .init(value1: current)
        )
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))

        let board = try await service.loadLeaderboard(period: .year)

        #expect(api.leaderboardCalls.count == 1)
        #expect(api.leaderboardCalls.first?.token == "token")
        #expect(api.leaderboardCalls.first?.period == .year)
        #expect(api.leaderboardCalls.first?.limit == 12)
        #expect(board.period == .year)
        #expect(board.periodStart == "2026-12-01")
        #expect(board.periodEnd == "2026-12-31")
        #expect(board.participantCount == 8)
        #expect(board.teamTotalAmount == Decimal(string: "12345678.90"))
        #expect(board.items.count == 2)
        #expect(board.items[0].rank == 1)
        #expect(board.items[0].amount == Decimal(1_234_567))
        #expect(board.items[1].avatarUrl == nil)
        #expect(board.currentUser?.rank == 15)
        #expect(board.currentUser?.amount == Decimal(0))
        #expect(board.currentUserOutsideTop?.userId == "me")
    }

    /// 出单日历：汇总、按日数据、涨跌幅与订单明细映射；todayComparison 忽略。
    @Test
    func orderCalendarMapsSummaryDaysComparisonsAndOrders() async throws {
        let api = FakeHomeAPI()
        api.calendarResponse = makeHomeCalendarDTO()
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))

        let calendar = try await service.loadOrderCalendar(month: "2026-12", date: "2026-12-03")

        #expect(api.calendarCalls.count == 1)
        #expect(api.calendarCalls.first?.month == "2026-12")
        #expect(api.calendarCalls.first?.date == "2026-12-03")
        #expect(calendar.month == "2026-12")
        #expect(calendar.summary.orderCount == 2)
        #expect(calendar.summary.salesAmount == Decimal(123_456))
        #expect(calendar.summary.averageOrderValue == Decimal(61_728))
        #expect(calendar.summary.salesAmountYearOverYearPercent == "12.3")
        #expect(calendar.summary.salesAmountMonthOverMonthPercent == "-5.6")
        #expect(calendar.summary.salesAmountPreviousMonthSamePeriodPercent == nil)
        #expect(calendar.days.first?.date == "2026-12-03")
        #expect(calendar.days.first?.salesAmount == Decimal(123_456))
        #expect(calendar.dayComparisons.first?.previousDayDate == "2026-12-02")
        #expect(calendar.dayComparisons.first?.salesAmountDayOverDayPercent == "12.34")
        #expect(calendar.dayComparisons.first?.previousMonthSameDayDate == "2026-11-03")
        #expect(calendar.dayComparisons.first?.salesAmountPreviousMonthSameDayPercent == "-5.60")
        #expect(calendar.selectedDate == "2026-12-03")
        #expect(calendar.orders.count == 1)
        #expect(calendar.orders.first?.orderNo == "SO/20261203-0001")
        #expect(calendar.orders.first?.issuerName == "张三")
        #expect(calendar.orders.first?.customerName == "王小明")
        #expect(calendar.orders.first?.amount == Decimal(80_000))
        #expect(calendar.orders.first?.occurredAt == Date(timeIntervalSince1970: 1_796_000_000))
    }

    /// 网络错误归一化为 HomeError.network；401 标记未授权。
    @Test
    func networkErrorsMapToHomeError() async {
        let api = FakeHomeAPI()
        api.calendarError = .api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        ))
        let service = HomeService(api: api, tokenStore: HomeTestTokenStore(token: "token"))
        do {
            _ = try await service.loadOrderCalendar(month: "2026-12", date: nil)
            Issue.record("Expected error")
        }
        catch let error as HomeError {
            #expect(error.isUnauthorized)
            #expect(error.userMessage == "登录已失效，请重新登录")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }

        let transportAPI = FakeHomeAPI()
        transportAPI.leaderboardError = .transport
        let transportService = HomeService(api: transportAPI, tokenStore: HomeTestTokenStore(token: "token"))
        do {
            _ = try await transportService.loadLeaderboard(period: .month)
            Issue.record("Expected error")
        }
        catch let error as HomeError {
            #expect(error == .network(.transport))
            #expect(error.userMessage == "网络异常，请检查后重试")
        }
        catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
