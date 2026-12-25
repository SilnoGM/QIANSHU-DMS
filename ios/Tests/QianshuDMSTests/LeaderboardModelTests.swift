import Foundation
import Home
import Networking
import Testing

@testable import QianshuDMS

@Suite("LeaderboardModel")
@MainActor
struct LeaderboardModelTests {
    /// 首次加载请求月度榜单；再次进入不重复请求。
    @Test
    func loadsMonthlyLeaderboardOnce() async {
        let service = FakeHomeService()
        service.leaderboardResult = makeLeaderboardSnapshot(period: .month)
        let model = LeaderboardModel(service: service, onUnauthorized: {})

        await model.loadInitialIfNeeded()
        #expect(model.period == .month)
        #expect(model.snapshot?.items.count == 3)
        #expect(service.leaderboardCalls == [.month])

        await model.loadInitialIfNeeded()
        #expect(service.leaderboardCalls.count == 1)
    }

    /// 首次切到未缓存周期时不能把旧周期数据挂在新区间标签下，加载期间应先显示空快照占位。
    @Test
    func selectUncachedPeriodDoesNotShowPreviousPeriodSnapshot() async {
        let service = FakeHomeService()
        service.leaderboardHandler = { period in
            if period == .year {
                try? await Task.sleep(for: .milliseconds(100))
                return makeLeaderboardSnapshot(period: .year, teamTotalAmount: Decimal(9_999))
            }
            return makeLeaderboardSnapshot(period: .month, teamTotalAmount: Decimal(1_111))
        }
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.selectPeriod(.year)
        #expect(model.period == .year)
        #expect(model.snapshot == nil)
        #expect(model.isLoading)

        await waitForHomeCondition { model.snapshot?.period == .year && !model.isLoading }
        #expect(model.snapshot?.teamTotalAmount == Decimal(9_999))
    }

    /// 切回已加载过的周期时立即显示缓存快照并在后台刷新，避免列表塌缩导致页面跳回顶部。
    @Test
    func selectCachedPeriodShowsCachedSnapshotAndRefreshesInBackground() async {
        let service = FakeHomeService()
        service.leaderboardHandler = { period in
            makeLeaderboardSnapshot(period: period, teamTotalAmount: period == .year ? Decimal(9_999) : Decimal(1_111))
        }
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        model.selectPeriod(.year)
        await waitForHomeCondition { model.snapshot?.period == .year && !model.isLoading }

        service.leaderboardHandler = { period in
            try? await Task.sleep(for: .milliseconds(80))
            return makeLeaderboardSnapshot(period: period, teamTotalAmount: Decimal(2_222))
        }
        model.selectPeriod(.month)
        #expect(model.period == .month)
        #expect(model.snapshot?.period == .month)
        #expect(model.snapshot?.teamTotalAmount == Decimal(1_111))
        #expect(model.isLoading)

        await waitForHomeCondition { model.snapshot?.teamTotalAmount == Decimal(2_222) && !model.isLoading }
        #expect(service.leaderboardCalls == [.month, .year, .month])
        #expect(model.errorMessage == nil)
    }

    /// 缓存周期后台刷新失败时保留缓存榜单并展示内联错误，不清空内容造成跳位。
    @Test
    func cachedPeriodRefreshFailureKeepsCachedSnapshot() async {
        let service = FakeHomeService()
        service.leaderboardHandler = { period in
            makeLeaderboardSnapshot(period: period, teamTotalAmount: period == .year ? Decimal(9_999) : Decimal(1_111))
        }
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        model.selectPeriod(.year)
        await waitForHomeCondition { model.snapshot?.period == .year && !model.isLoading }

        service.leaderboardHandler = { _ in
            throw HomeError.network(.transport)
        }
        model.selectPeriod(.month)
        await waitForHomeCondition { !model.isLoading }
        #expect(model.period == .month)
        #expect(model.snapshot?.period == .month)
        #expect(model.snapshot?.teamTotalAmount == Decimal(1_111))
        #expect(model.errorMessage == "网络异常，请检查后重试")
    }

    /// 切换周期清空旧榜单并请求年度榜单。
    @Test
    func selectPeriodClearsSnapshotAndLoadsYear() async {
        let service = FakeHomeService()
        service.leaderboardHandler = { period in
            makeLeaderboardSnapshot(period: period, teamTotalAmount: period == .year ? Decimal(9_999) : Decimal(1_111))
        }
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.selectPeriod(.year)
        await waitForHomeCondition { model.snapshot?.period == .year && !model.isLoading }
        #expect(model.period == .year)
        #expect(model.snapshot?.teamTotalAmount == Decimal(9_999))
        #expect(service.leaderboardCalls == [.month, .year])

        // 重复选择当前周期不发请求。
        model.selectPeriod(.year)
        #expect(service.leaderboardCalls.count == 2)
    }

    /// 周期快速切换：旧请求被取消或丢弃，最终结果必须属于最后选择的周期。
    @Test
    func rapidPeriodSwitchDropsStaleResponse() async {
        let service = FakeHomeService()
        service.leaderboardHandler = { period in
            if period == .year {
                try? await Task.sleep(for: .milliseconds(120))
                return makeLeaderboardSnapshot(period: .year, teamTotalAmount: Decimal(9_999))
            }
            return makeLeaderboardSnapshot(period: .month, teamTotalAmount: Decimal(1_111))
        }
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        model.selectPeriod(.year)
        model.selectPeriod(.month)
        await waitForHomeCondition { model.snapshot != nil && !model.isLoading }
        try? await Task.sleep(for: .milliseconds(150))

        #expect(model.period == .month)
        #expect(model.snapshot?.period == .month)
        #expect(model.snapshot?.teamTotalAmount == Decimal(1_111))
    }

    /// 下拉刷新失败保留旧榜单并展示错误；重试成功清理错误。
    @Test
    func refreshFailureKeepsSnapshotAndRetryRecovers() async {
        let service = FakeHomeService()
        service.leaderboardResult = makeLeaderboardSnapshot(teamTotalAmount: Decimal(1_111))
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        service.leaderboardError = .network(.transport)
        await model.refresh()
        #expect(model.snapshot?.teamTotalAmount == Decimal(1_111))
        #expect(model.errorMessage == "网络异常，请检查后重试")

        service.leaderboardError = nil
        service.leaderboardResult = makeLeaderboardSnapshot(teamTotalAmount: Decimal(2_222))
        await model.retry()
        #expect(model.snapshot?.teamTotalAmount == Decimal(2_222))
        #expect(model.errorMessage == nil)
    }

    /// 首次加载失败展示错误态；重试后恢复。
    @Test
    func initialFailureShowsErrorAndRetryRecovers() async {
        let service = FakeHomeService()
        service.leaderboardError = .network(.transport)
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()
        #expect(model.snapshot == nil)
        #expect(model.errorMessage == "网络异常，请检查后重试")

        service.leaderboardError = nil
        service.leaderboardResult = makeLeaderboardSnapshot()
        await model.retry()
        #expect(model.snapshot != nil)
        #expect(model.errorMessage == nil)
    }

    /// 60 秒静默刷新：成功替换榜单；失败不覆盖当前快照与错误态；401 触发登出。
    @Test
    func silentRefreshUpdatesSnapshotAndIgnoresFailures() async {
        let service = FakeHomeService()
        service.leaderboardResult = makeLeaderboardSnapshot(teamTotalAmount: Decimal(1_111))
        let model = LeaderboardModel(service: service, onUnauthorized: {})
        await model.loadInitialIfNeeded()

        service.leaderboardResult = makeLeaderboardSnapshot(teamTotalAmount: Decimal(2_222))
        await model.refreshSilently()
        #expect(model.snapshot?.teamTotalAmount == Decimal(2_222))

        service.leaderboardError = .network(.transport)
        service.leaderboardResult = nil
        await model.refreshSilently()
        #expect(model.snapshot?.teamTotalAmount == Decimal(2_222))
        #expect(model.errorMessage == nil)

        service.leaderboardError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let expiringModel = LeaderboardModel(service: service, onUnauthorized: { expired = true })
        service.leaderboardResult = makeLeaderboardSnapshot()
        service.leaderboardError = nil
        await expiringModel.loadInitialIfNeeded()
        service.leaderboardResult = nil
        service.leaderboardError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        await expiringModel.refreshSilently()
        #expect(expired)
    }

    /// 首次加载期间 401 触发会话失效回调。
    @Test
    func unauthorizedTriggersSessionExpiry() async {
        let service = FakeHomeService()
        service.leaderboardError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let model = LeaderboardModel(service: service, onUnauthorized: { expired = true })
        await model.loadInitialIfNeeded()
        #expect(expired)
        #expect(model.errorMessage == nil)
    }
}
