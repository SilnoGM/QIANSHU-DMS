import Foundation
import Home
import Networking
import Testing

@testable import QianshuDMS

@Suite("OrderCalendarModel")
@MainActor
struct OrderCalendarModelTests {
    /// 默认月份、今天与选中日按 Asia/Shanghai 业务日期初始化。
    @Test
    func initializesWithShanghaiBusinessDate() {
        let clock = HomeTestClock(makeDate("2026-12-03T16:30:00Z"))
        let model = OrderCalendarModel(
            service: FakeHomeService(),
            viewerKind: .management,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        #expect(model.todayKey == "2026-12-04")
        #expect(model.month == "2026-12")
        #expect(model.selectedDate == "2026-12-04")
        #expect(model.isSelectedToday)
        #expect(model.viewerKind == .management)
    }

    /// 首次进入请求当前月与今天明细；再次调用不重复请求。
    @Test
    func loadsCurrentMonthAndTodayDetailOnce() async {
        let clock = HomeTestClock(makeDate("2026-12-03T16:30:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )

        await model.loadInitialIfNeeded()
        #expect(model.calendar?.month == "2026-12")
        #expect(service.calendarCalls.count == 1)
        #expect(service.calendarCalls.first?.month == "2026-12")
        #expect(service.calendarCalls.first?.date == "2026-12-04")
        #expect(!model.isLoading)

        await model.loadInitialIfNeeded()
        #expect(service.calendarCalls.count == 1)
    }

    /// 切月：重置选中日（非当前月选 1 日）、关闭详情 Sheet 并重新加载。
    @Test
    func shiftMonthResetsSelectionAndClosesDetailSheet() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()

        model.selectDate("2026-12-04")
        #expect(model.isShowingDetailSheet)

        model.shiftMonth(by: -1)
        await waitForHomeCondition { model.calendar?.month == "2026-11" && !model.isLoading }
        #expect(model.month == "2026-11")
        #expect(model.selectedDate == "2026-11-01")
        #expect(!model.isShowingDetailSheet)
        #expect(service.calendarCalls.last?.month == "2026-11")
        #expect(service.calendarCalls.last?.date == "2026-11-01")

        model.shiftMonth(by: 1)
        await waitForHomeCondition { model.calendar?.month == "2026-12" && !model.isLoading }
        #expect(model.month == "2026-12")
        #expect(model.selectedDate == "2026-12-04")
        #expect(model.todayKey == "2026-12-04")
    }

    /// 回到今天：从其他月份返回当前业务月与今天。
    @Test
    func goTodayReturnsToCurrentMonthAndToday() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        model.shiftMonth(by: -2)
        await waitForHomeCondition { model.calendar?.month == "2026-10" && !model.isLoading }
        #expect(model.month == "2026-10")
        #expect(model.selectedDate == "2026-10-01")

        model.goToday()
        await waitForHomeCondition { model.calendar?.month == "2026-12" && !model.isLoading }
        #expect(model.month == "2026-12")
        #expect(model.selectedDate == "2026-12-04")
        #expect(model.isSelectedToday)
    }

    /// 日期切换：新日期请求明细并打开 Sheet；同一天再次点击只打开已有明细。
    @Test
    func selectDateLoadsDetailAndSameDateSkipsRequest() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(
                month: month,
                selectedDate: date,
                orders: [
                    OrderCalendarOrder(
                        id: "order-\(date ?? "none")",
                        orderNo: "SO/0001",
                        issuerName: "张三",
                        issuerAvatarUrl: nil,
                        customerName: "王小明",
                        occurredAt: Date(timeIntervalSince1970: 1_796_000_000),
                        amount: Decimal(1)
                    ),
                ]
            )
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        let initialCallCount = service.calendarCalls.count

        model.selectDate("2026-12-03")
        #expect(model.selectedDate == "2026-12-03")
        #expect(model.isShowingDetailSheet)
        await waitForHomeCondition { !model.isDetailLoading && model.calendar?.selectedDate == "2026-12-03" }
        #expect(service.calendarCalls.count == initialCallCount + 1)
        #expect(service.calendarCalls.last?.date == "2026-12-03")
        #expect(model.calendar?.orders.first?.id == "order-2026-12-03")
        #expect(model.isDetailLoading == false)

        // 再次点击同一天：不重复请求明细，仅打开 Sheet。
        model.isShowingDetailSheet = false
        model.selectDate("2026-12-03")
        #expect(model.isShowingDetailSheet)
        #expect(service.calendarCalls.count == initialCallCount + 1)
    }

    /// 明细加载失败只设置 detailError，保留已加载的月历；重试成功恢复。
    @Test
    func detailFailureKeepsCalendarAndRetryRecovers() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            if date == "2026-12-02" {
                throw HomeError.network(.transport)
            }
            return makeCalendarSnapshot(
                month: month,
                selectedDate: date,
                orders: [
                    OrderCalendarOrder(
                        id: "order-\(date ?? "none")",
                        orderNo: "SO/0001",
                        issuerName: "张三",
                        issuerAvatarUrl: nil,
                        customerName: "王小明",
                        occurredAt: Date(timeIntervalSince1970: 1_796_000_000),
                        amount: Decimal(1)
                    ),
                ]
            )
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()

        model.selectDate("2026-12-02")
        await waitForHomeCondition { !model.isDetailLoading }
        #expect(model.detailError == "网络异常，请检查后重试")
        #expect(model.calendar?.month == "2026-12")
        #expect(model.selectedDate == "2026-12-02")

        // 重试仍指向失败日期时再次失败；模拟服务恢复后重试成功。
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(
                month: month,
                selectedDate: date,
                orders: [
                    OrderCalendarOrder(
                        id: "recovered-\(date ?? "none")",
                        orderNo: "SO/0002",
                        issuerName: "李四",
                        issuerAvatarUrl: nil,
                        customerName: "陈大",
                        occurredAt: Date(timeIntervalSince1970: 1_796_000_000),
                        amount: Decimal(2)
                    ),
                ]
            )
        }
        model.retryDetail()
        await waitForHomeCondition { !model.isDetailLoading && model.detailError == nil }
        #expect(model.calendar?.orders.first?.id == "recovered-2026-12-02")
    }

    /// 整月加载失败展示 loadError；重试成功后渲染月历。
    @Test
    func monthFailureAndRetry() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarError = .network(.transport)
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        #expect(model.calendar == nil)
        #expect(model.loadError == "网络异常，请检查后重试")

        service.calendarError = nil
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        await model.retry()
        #expect(model.calendar?.month == "2026-12")
        #expect(model.loadError == nil)
    }

    /// 下拉刷新成功保留月历；失败保留旧数据并设置 loadError。
    @Test
    func refreshKeepsContentAndShowsInlineErrorOnFailure() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()

        service.calendarHandler = nil
        service.calendarError = .network(.transport)
        await model.refresh()
        #expect(model.calendar?.month == "2026-12")
        #expect(model.loadError == "网络异常，请检查后重试")
    }

    /// 跨午夜刷新：跟随今天的选中日与月份自动切到新业务日。
    @Test
    func refreshAfterMidnightFollowsNewBusinessDay() async {
        let clock = HomeTestClock(makeDate("2026-12-31T15:59:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        #expect(model.month == "2026-12")
        #expect(model.selectedDate == "2026-12-31")

        clock.set(makeDate("2026-12-31T16:00:00Z"))
        await model.refresh()
        #expect(model.todayKey == "2027-01-01")
        #expect(model.month == "2027-01")
        #expect(model.selectedDate == "2027-01-01")
        #expect(service.calendarCalls.last?.month == "2027-01")
        #expect(service.calendarCalls.last?.date == "2027-01-01")
    }

    /// 跨午夜但用户当前选中其他日期时不强制跳转今天。
    @Test
    func refreshAfterMidnightKeepsExplicitlySelectedDate() async {
        let clock = HomeTestClock(makeDate("2026-12-31T15:59:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        model.selectDate("2026-12-15")
        await waitForHomeCondition { !model.isDetailLoading && model.calendar?.selectedDate == "2026-12-15" }

        clock.set(makeDate("2026-12-31T16:00:00Z"))
        await model.refresh()
        #expect(model.todayKey == "2027-01-01")
        #expect(model.month == "2026-12")
        #expect(model.selectedDate == "2026-12-15")
    }

    /// 月份切换边界：2000-01 不能再向前、2100-12 不能再向后。
    @Test
    func monthBoundsDisableShiftButtons() {
        let startClock = HomeTestClock(makeDate("2000-01-15T04:00:00Z"))
        let startModel = OrderCalendarModel(
            service: FakeHomeService(),
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { startClock.now() }
        )
        #expect(startModel.month == "2000-01")
        #expect(!startModel.canShiftToPreviousMonth)
        #expect(startModel.canShiftToNextMonth)
        startModel.shiftMonth(by: -1)
        #expect(startModel.month == "2000-01")

        let endClock = HomeTestClock(makeDate("2100-12-15T04:00:00Z"))
        let endModel = OrderCalendarModel(
            service: FakeHomeService(),
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { endClock.now() }
        )
        #expect(endModel.month == "2100-12")
        #expect(endModel.canShiftToPreviousMonth)
        #expect(!endModel.canShiftToNextMonth)
        endModel.shiftMonth(by: 1)
        #expect(endModel.month == "2100-12")
    }

    /// 选中日汇总与涨跌幅从当前快照读取；无数据时返回 0 单。
    @Test
    func selectedDaySummaryAndComparisonLookup() async {
        let clock = HomeTestClock(makeDate("2026-12-03T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarHandler = { month, date in
            makeCalendarSnapshot(month: month, selectedDate: date)
        }
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: {},
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        // 初始选中日为 2026-12-03，与快照内 days/dayComparisons 一致。
        #expect(model.selectedDaySummary.orderCount == 2)
        #expect(model.selectedDaySummary.salesAmount == Decimal(123_456))
        #expect(model.selectedDayComparison?.previousDayDate == "2026-12-02")
        #expect(model.selectedDayComparison?.salesAmountDayOverDayPercent == "12.34")

        model.selectDate("2026-12-05")
        #expect(model.selectedDaySummary.orderCount == 0)
        #expect(model.selectedDaySummary.salesAmount == 0)
        #expect(model.selectedDayComparison == nil)
    }

    /// 401 在整月加载时触发会话失效回调；非法 token 不展示普通错误。
    @Test
    func unauthorizedTriggersSessionExpiry() async {
        let clock = HomeTestClock(makeDate("2026-12-04T04:00:00Z"))
        let service = FakeHomeService()
        service.calendarError = .network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let model = OrderCalendarModel(
            service: service,
            viewerKind: .operations,
            onUnauthorized: { expired = true },
            clock: { clock.now() }
        )
        await model.loadInitialIfNeeded()
        #expect(expired)
        #expect(model.loadError == nil)
    }
}
