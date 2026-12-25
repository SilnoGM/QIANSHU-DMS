import Foundation
import Home
import Testing

@Suite("HomeCalendarLogic")
struct HomeCalendarLogicTests {
    /// 业务今天按 Asia/Shanghai 计算，UTC 16:00 已跨入次日。
    @Test
    func shanghaiTodayKeyCrossesMidnightAtUTCSixteen() {
        #expect(HomeCalendarLogic.shanghaiTodayKey(now: makeDate("2026-12-31T15:59:59Z")) == "2026-12-31")
        #expect(HomeCalendarLogic.shanghaiTodayKey(now: makeDate("2026-12-31T16:00:00Z")) == "2027-01-01")
    }

    /// 热力视角由权限集合决定：仅 read-team 或 manage 走管理阈值。
    @Test
    func viewerKindDependsOnTeamOrManagePermission() {
        #expect(HomeCalendarLogic.viewerKind(permissions: []) == .operations)
        #expect(HomeCalendarLogic.viewerKind(permissions: ["sales-orders:read"]) == .operations)
        #expect(HomeCalendarLogic.viewerKind(permissions: ["sales-performance:read-team"]) == .management)
        #expect(HomeCalendarLogic.viewerKind(permissions: ["sales-performance:manage"]) == .management)
    }

    /// 运营视角热力边界：0 无、<4 万低、4–10 万中、10–20 万高、>20 万金。
    @Test
    func operationsHeatThresholdsMatchWebBoundaries() {
        func level(_ value: String) -> CalendarHeatLevel {
            HomeCalendarLogic.heatLevel(
                salesAmount: Decimal(string: value)!,
                viewerKind: .operations
            )
        }
        #expect(level("-1") == .none)
        #expect(level("0") == .none)
        #expect(level("0.01") == .low)
        #expect(level("39999.99") == .low)
        #expect(level("40000") == .mid)
        #expect(level("100000") == .mid)
        #expect(level("100000.01") == .high)
        #expect(level("200000") == .high)
        #expect(level("200000.01") == .gold)
    }

    /// 管理视角热力边界：<20 万低、20–45 万中、45–80 万高、>80 万金。
    @Test
    func managementHeatThresholdsMatchWebBoundaries() {
        func level(_ value: String) -> CalendarHeatLevel {
            HomeCalendarLogic.heatLevel(
                salesAmount: Decimal(string: value)!,
                viewerKind: .management
            )
        }
        #expect(level("199999.99") == .low)
        #expect(level("200000") == .mid)
        #expect(level("450000") == .mid)
        #expect(level("450000.01") == .high)
        #expect(level("800000") == .high)
        #expect(level("800000.01") == .gold)
    }

    /// 月份标题与切换：跨年进位、非法输入返回 nil、范围限定 2000-01 ~ 2100-12。
    @Test
    func monthLabelAndShiftHandleYearRollover() {
        #expect(HomeCalendarLogic.monthLabel(for: "2026-12") == "2026年 12月")
        #expect(HomeCalendarLogic.monthLabel(for: "bad") == "bad")
        #expect(HomeCalendarLogic.shiftMonth("2026-12", by: 1) == "2027-01")
        #expect(HomeCalendarLogic.shiftMonth("2026-01", by: -1) == "2025-12")
        #expect(HomeCalendarLogic.shiftMonth("2026-13", by: 1) == nil)
        #expect(HomeCalendarLogic.isMonthInRange("2000-01"))
        #expect(!HomeCalendarLogic.isMonthInRange("1999-12"))
        #expect(HomeCalendarLogic.isMonthInRange("2100-12"))
        #expect(!HomeCalendarLogic.isMonthInRange("2100-13"))
        #expect(HomeCalendarLogic.selectedDate(afterChangingMonthTo: "2026-12", todayKey: "2026-12-04") == "2026-12-04")
        #expect(HomeCalendarLogic.selectedDate(afterChangingMonthTo: "2026-11", todayKey: "2026-12-04") == "2026-11-01")
    }

    /// 月历网格周一开始：2026-12-01 为周二，月首前空 1 格；2026-06-01 为周一，无空位。
    @Test
    func calendarCellsUseMondayFirstGrid() throws {
        let days = [
            "2026-12-01": OrderCalendarDay(date: "2026-12-01", orderCount: 1, salesAmount: Decimal(50_000)),
            "2026-12-03": OrderCalendarDay(date: "2026-12-03", orderCount: 2, salesAmount: Decimal(300_000)),
        ]
        let daysByDate = Dictionary(uniqueKeysWithValues: days.map { ($0.key, $0.value) })
        let cells = HomeCalendarLogic.calendarCells(
            month: "2026-12",
            daysByDate: daysByDate,
            selectedDate: "2026-12-03",
            todayKey: "2026-12-01",
            viewerKind: .operations
        )
        #expect(cells.count == 32)
        #expect(cells[0] == nil)
        let first = try #require(cells[1])
        #expect(first.day == 1)
        #expect(first.date == "2026-12-01")
        #expect(first.isToday)
        #expect(!first.isSelected)
        #expect(first.orderCount == 1)
        #expect(first.heatLevel == .mid)

        let third = try #require(cells[3])
        #expect(third.day == 3)
        #expect(third.isSelected)
        #expect(third.orderCount == 2)
        #expect(third.heatLevel == .gold)

        let second = try #require(cells[2])
        #expect(second.orderCount == 0)
        #expect(second.heatLevel == .none)

        let juneCells = HomeCalendarLogic.calendarCells(
            month: "2026-06",
            daysByDate: [:],
            selectedDate: "2026-06-01",
            todayKey: "2026-06-02",
            viewerKind: .management
        )
        #expect(juneCells.count == 30)
        #expect(juneCells[0]?.day == 1)
        #expect(HomeCalendarLogic.calendarCells(
            month: "bad",
            daysByDate: [:],
            selectedDate: "2026-12-01",
            todayKey: "2026-12-01",
            viewerKind: .operations
        ).isEmpty)
    }

    /// 同一笔 5 万订单在运营视角为中档、管理视角为低档，验证视角传入生效。
    @Test
    func calendarCellsApplyViewerKindThresholds() {
        let daysByDate = [
            "2026-12-03": OrderCalendarDay(date: "2026-12-03", orderCount: 1, salesAmount: Decimal(50_000)),
        ]
        let operationsCell = HomeCalendarLogic.calendarCells(
            month: "2026-12",
            daysByDate: daysByDate,
            selectedDate: "2026-12-03",
            todayKey: "2026-12-04",
            viewerKind: .operations
        )[3]
        let managementCell = HomeCalendarLogic.calendarCells(
            month: "2026-12",
            daysByDate: daysByDate,
            selectedDate: "2026-12-03",
            todayKey: "2026-12-04",
            viewerKind: .management
        )[3]
        #expect(operationsCell?.heatLevel == .mid)
        #expect(managementCell?.heatLevel == .low)
    }

    /// 星期中文单字与周末列判定。
    @Test
    func weekdayLabelAndWeekendColumns() {
        #expect(HomeCalendarLogic.weekdayLabel(forDayKey: "2026-12-01") == "二")
        #expect(HomeCalendarLogic.weekdayLabel(forDayKey: "2026-12-03") == "四")
        #expect(HomeCalendarLogic.weekdayLabel(forDayKey: "2026-03-01") == "日")
        #expect(HomeCalendarLogic.weekdayLabel(forDayKey: "2026-02-30") == nil)
        #expect(HomeCalendarLogic.weekdayLabel(forDayKey: "bad") == nil)
        #expect(HomeCalendarLogic.monthDayLabel(forDayKey: "2026-11-01") == "11月1日")
        #expect(HomeCalendarLogic.monthDayLabel(forDayKey: "2026-12-25") == "12月25日")
        #expect(HomeCalendarLogic.monthDayLabel(forDayKey: "2026-02-30") == nil)
        #expect(HomeCalendarLogic.monthDayLabel(forDayKey: "bad") == nil)
        #expect(HomeCalendarLogic.weekdayHeaders == ["一", "二", "三", "四", "五", "六", "日"])
        #expect(!HomeCalendarLogic.isWeekendColumn(4))
        #expect(HomeCalendarLogic.isWeekendColumn(5))
        #expect(HomeCalendarLogic.isWeekendColumn(6))
    }

    /// 时间进度刻度：按月/年已过比例计算，包含业务当天；非当前周期返回 nil。
    @Test
    func timeProgressFractionMatchesElapsedPeriod() throws {
        func month(_ start: String, today: String) -> Double? {
            HomeCalendarLogic.timeProgressFraction(
                for: .month,
                monthStart: start,
                yearStart: "2026-01-01",
                todayKey: today
            )
        }
        func year(_ start: String, today: String) -> Double? {
            HomeCalendarLogic.timeProgressFraction(
                for: .year,
                monthStart: "2026-12-01",
                yearStart: start,
                todayKey: today
            )
        }

        // 12 月 25 日：25 / 31 ≈ 0.806（含当天）。
        let dec25 = try #require(month("2026-12-01", today: "2026-12-25"))
        #expect(abs(dec25 - 25.0 / 31.0) < 0.0001)
        let dec1 = try #require(month("2026-12-01", today: "2026-12-01"))
        #expect(abs(dec1 - 1.0 / 31.0) < 0.0001)
        #expect(month("2026-12-01", today: "2026-12-31") == 1.0)
        // 闰年 2 月 29 天与平年 2 月 28 天。
        let leapFebruary = try #require(month("2024-02-01", today: "2024-02-29"))
        #expect(leapFebruary == 1.0)
        let normalFebruary = try #require(month("2026-02-01", today: "2026-02-14"))
        #expect(abs(normalFebruary - 14.0 / 28.0) < 0.0001)
        // 非当前月/年不画刻度，非法日期返回 nil。
        #expect(month("2026-11-01", today: "2026-12-25") == nil)
        #expect(month("bad", today: "2026-12-25") == nil)
        #expect(year("2025-01-01", today: "2026-12-25") == nil)
        #expect(HomeCalendarLogic.timeProgressFraction(
            for: .month,
            monthStart: "2026-12-01",
            yearStart: "2026-01-01",
            todayKey: "bad"
        ) == nil)

        // 年度：2026-12-25 为第 359 天 / 365；2024-12-31 为闰年最后一天 = 1。
        let dec25Year = try #require(year("2026-01-01", today: "2026-12-25"))
        #expect(abs(dec25Year - 359.0 / 365.0) < 0.0001)
        let jan1Year = try #require(year("2026-01-01", today: "2026-01-01"))
        #expect(abs(jan1Year - 1.0 / 365.0) < 0.0001)
        let leapYearEnd = try #require(year("2024-01-01", today: "2024-12-31"))
        #expect(leapYearEnd == 1.0)
    }
}
