import Foundation

/// 出单日历纯逻辑：业务今日、月份切换、月历网格、热力阈值与星期计算。
///
/// 日历日期键统一使用 `YYYY-MM` / `YYYY-MM-DD` 字符串；「今天」与订单时间按
/// 业务时区 `Asia/Shanghai` 计算，网格排布与星期按 UTC 自然日计算（对齐 Web
/// `Date.UTC` 的纯日期算法，不受设备时区与夏令时影响）。
public enum HomeCalendarLogic {
    /// 服务端允许查询的最小月份。
    public static let minMonth = "2000-01"
    /// 服务端允许查询的最大月份。
    public static let maxMonth = "2100-12"
    /// 月历星期表头（周一开始，与 Web 一致）。
    public static let weekdayHeaders = ["一", "二", "三", "四", "五", "六", "日"]

    /// 热力阈值：运营视角与管理视角两套（与服务端/Web 同口径）。
    public struct HeatThresholds: Sendable, Equatable {
        /// 小于该值（且大于 0）为低档。
        public let redMax: Decimal
        /// 小于等于该值为中档。
        public let amberMax: Decimal
        /// 小于等于该值为高档；严格大于该值为金色档。
        public let goldMin: Decimal
    }

    /// 运营视角阈值：低 <4 万、中 4–10 万、高 10–20 万、金 >20 万。
    public static let operationsThresholds = HeatThresholds(
        redMax: Decimal(40_000),
        amberMax: Decimal(100_000),
        goldMin: Decimal(200_000)
    )

    /// 管理视角阈值：低 <20 万、中 20–45 万、高 45–80 万、金 >80 万。
    public static let managementThresholds = HeatThresholds(
        redMax: Decimal(200_000),
        amberMax: Decimal(450_000),
        goldMin: Decimal(800_000)
    )

    /// 月历单元格视图模型；nil 槽位表示月首前的空位。
    public struct CalendarCell: Sendable, Equatable, Identifiable {
        public let date: String
        public let day: Int
        public let orderCount: Int
        public let salesAmount: Decimal
        public let heatLevel: CalendarHeatLevel
        public let isToday: Bool
        public let isSelected: Bool

        public var id: String { date }
    }

    /// 当前业务日期（Asia/Shanghai）的 `YYYY-MM-DD` 键。
    public static func shanghaiTodayKey(now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        let components = calendar.dateComponents([.year, .month, .day], from: now)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    /// 按权限集合判定热力视角：持 read-team 或 manage 用管理阈值，其余用运营阈值。
    public static func viewerKind(permissions: [String]) -> OrderCalendarViewerKind {
        if permissions.contains("sales-performance:read-team") || permissions.contains("sales-performance:manage") {
            return .management
        }
        return .operations
    }

    /// 按销售额与视角判定热力档位；0 或负值属于无档。
    public static func heatLevel(
        salesAmount: Decimal,
        viewerKind: OrderCalendarViewerKind
    ) -> CalendarHeatLevel {
        if salesAmount <= 0 {
            return .none
        }
        let thresholds = viewerKind == .management ? managementThresholds : operationsThresholds
        if salesAmount < thresholds.redMax {
            return .low
        }
        if salesAmount <= thresholds.amberMax {
            return .mid
        }
        if salesAmount <= thresholds.goldMin {
            return .high
        }
        return .gold
    }

    /// 月份标题 `2026年 12月`（对齐 Web i18n `{year}年 {month}月`）。
    public static func monthLabel(for month: String) -> String {
        guard let parsed = parseMonth(month) else {
            return month
        }
        return "\(parsed.year)年 \(parsed.month)月"
    }

    /// 判断月份是否在服务端允许的 2000-01 ~ 2100-12 范围内。
    public static func isMonthInRange(_ month: String) -> Bool {
        guard parseMonth(month) != nil else {
            return false
        }
        return month >= minMonth && month <= maxMonth
    }

    /// 按偏移量切换月份（跨年自动进位），输入非法返回 nil。
    public static func shiftMonth(_ month: String, by offset: Int) -> String? {
        guard let parsed = parseMonth(month) else {
            return nil
        }
        let total = parsed.year * 12 + (parsed.month - 1) + offset
        let newYear = total / 12
        let newMonth = total % 12 + 1
        guard newYear >= 1, newYear <= 9999 else {
            return nil
        }
        return String(format: "%04d-%02d", newYear, newMonth)
    }

    /// 切月后默认选中日：切到当前业务月选今天，其他月份选 1 日。
    public static func selectedDate(afterChangingMonthTo month: String, todayKey: String) -> String {
        if month == String(todayKey.prefix(7)) {
            return todayKey
        }
        return "\(month)-01"
    }

    /// 生成月历网格：周一开始，月首前用 nil 占位；每日按服务端汇总与阈值生成热力档位。
    public static func calendarCells(
        month: String,
        daysByDate: [String: OrderCalendarDay],
        selectedDate: String,
        todayKey: String,
        viewerKind: OrderCalendarViewerKind
    ) -> [CalendarCell?] {
        guard let parsed = parseMonth(month) else {
            return []
        }
        let calendar = utcCalendar()
        var components = DateComponents()
        components.year = parsed.year
        components.month = parsed.month
        components.day = 1
        guard let firstDay = calendar.date(from: components) else {
            return []
        }
        let weekday = calendar.component(.weekday, from: firstDay)
        // 周一开始：周一偏移 0、周日偏移 6（Calendar weekday 为 1=周日…7=周六）。
        let startOffset = (weekday + 5) % 7
        let daysInMonth = calendar.range(of: .day, in: .month, for: firstDay)?.count ?? 30

        var cells: [CalendarCell?] = Array(repeating: nil, count: startOffset)
        cells.reserveCapacity(startOffset + daysInMonth)
        for day in 1...daysInMonth {
            let date = String(format: "%04d-%02d-%02d", parsed.year, parsed.month, day)
            let stats = daysByDate[date]
            let amount = stats?.salesAmount ?? 0
            cells.append(CalendarCell(
                date: date,
                day: day,
                orderCount: stats?.orderCount ?? 0,
                salesAmount: amount,
                heatLevel: heatLevel(salesAmount: amount, viewerKind: viewerKind),
                isToday: date == todayKey,
                isSelected: date == selectedDate
            ))
        }
        return cells
    }

    /// 取 `YYYY-MM-DD` 对应的星期中文单字（日/一/…/六）；非法日期返回 nil。
    public static func weekdayLabel(forDayKey date: String) -> String? {
        guard let parsed = parseDay(date) else {
            return nil
        }
        let calendar = utcCalendar()
        var components = DateComponents()
        components.year = parsed.year
        components.month = parsed.month
        components.day = parsed.day
        guard let day = calendar.date(from: components) else {
            return nil
        }
        let labels = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = calendar.component(.weekday, from: day)
        guard weekday >= 1, weekday <= 7 else {
            return nil
        }
        return labels[weekday - 1]
    }

    /// 月历列号（0=周一…6=周日）是否为周末列。
    public static func isWeekendColumn(_ index: Int) -> Bool {
        index == 5 || index == 6
    }

    /// 将 `YYYY-MM-DD` 格式化为「M月D日」（不补零）；非法日期返回 nil。
    public static func monthDayLabel(forDayKey date: String) -> String? {
        guard let parsed = parseDay(date) else {
            return nil
        }
        return "\(parsed.month)月\(parsed.day)日"
    }

    /// 当前周期已过去的时间比例（0…1），用于业绩进度条上的时间进度刻度线。
    ///
    /// 月周期按「业务今天日号 ÷ 当月天数」，年周期按「当年第几日 ÷ 当年天数」，
    /// 包含今天（例如 12 月 25 日 = 25/31 ≈ 0.806）。`monthStart` / `yearStart`
    /// 不是当前业务周期或日期非法时返回 nil，避免非当期目标画出误导刻度。
    public static func timeProgressFraction(
        for period: SalesPerformancePeriod,
        monthStart: String,
        yearStart: String,
        todayKey: String = shanghaiTodayKey()
    ) -> Double? {
        guard let today = parseDay(todayKey) else {
            return nil
        }
        let calendar = utcCalendar()
        switch period {
        case .month:
            guard let parsedMonth = parseMonth(String(monthStart.prefix(7))),
                  parsedMonth.year == today.year,
                  parsedMonth.month == today.month
            else {
                return nil
            }
            var firstComponents = DateComponents()
            firstComponents.year = parsedMonth.year
            firstComponents.month = parsedMonth.month
            firstComponents.day = 1
            guard let firstDay = calendar.date(from: firstComponents),
                  let daysInMonth = calendar.range(of: .day, in: .month, for: firstDay)?.count,
                  daysInMonth > 0
            else {
                return nil
            }
            return min(max(Double(today.day) / Double(daysInMonth), 0), 1)

        case .year:
            let yearParts = yearStart.split(separator: "-", omittingEmptySubsequences: false)
            guard let first = yearParts.first, first.count == 4,
                  let year = Int(first), year == today.year
            else {
                return nil
            }
            var components = DateComponents()
            components.year = year
            components.month = today.month
            components.day = today.day
            guard let date = calendar.date(from: components),
                  let dayOfYear = calendar.ordinality(of: .day, in: .year, for: date),
                  let daysInYear = calendar.range(of: .day, in: .year, for: date)?.count,
                  daysInYear > 0
            else {
                return nil
            }
            return min(max(Double(dayOfYear) / Double(daysInYear), 0), 1)
        }
    }

    // MARK: - 内部日期解析

    /// 解析 `YYYY-MM`；格式非法返回 nil。
    static func parseMonth(_ month: String) -> (year: Int, month: Int)? {
        let parts = month.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 2,
              let year = Int(parts[0]), let monthNumber = Int(parts[1]),
              (1...12).contains(monthNumber)
        else {
            return nil
        }
        return (year: year, month: monthNumber)
    }

    /// 解析 `YYYY-MM-DD` 并校验真实历法日期（例如 2026-02-30 返回 nil）。
    static func parseDay(_ date: String) -> (year: Int, month: Int, day: Int)? {
        let parts = date.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else {
            return nil
        }
        let calendar = utcCalendar()
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let parsed = calendar.date(from: components) else {
            return nil
        }
        let verified = calendar.dateComponents([.year, .month, .day], from: parsed)
        guard verified.year == year, verified.month == month, verified.day == day else {
            return nil
        }
        return (year: year, month: month, day: day)
    }

    /// 纯日期运算使用的 UTC 公历（避免设备时区与夏令时影响星期）。
    private static func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }
}
