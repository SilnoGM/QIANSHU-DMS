import Foundation

/// 涨跌幅展示结构：方向用于配色，文本包含箭头与两位小数百分比。
public struct ComparisonPercent: Sendable, Equatable {
    /// 涨跌方向；`flat` 表示四舍五入后为 0 的持平态。
    public enum Direction: Sendable, Equatable {
        case up
        case down
        case flat
    }

    public let direction: Direction
    public let text: String

    public init(direction: Direction, text: String) {
        self.direction = direction
        self.text = text
    }
}

/// 首页金额、百分比与时间格式化：语义对齐 Web 首页的四套格式化口径。
///
/// 金额全部用 `Decimal` 计算与舍入，避免浮点误差；组合格式器按次构造，
/// 不使用共享 `NumberFormatter` 实例，避免 Swift 6 并发隔离问题。
public enum HomeFormatting {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let zhTWLocale = Locale(identifier: "zh_TW")

    // MARK: - 数值解析与舍入

    /// 解析服务端金额/百分比字符串；空白或非法值返回 nil。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Decimal(string: trimmed, locale: posixLocale), !value.isNaN else {
            return nil
        }
        return value
    }

    /// 将金额按指定小数位四舍五入（halfUp，正数 0.5 进位）。
    public static func round(_ value: Decimal, scale: Int) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, scale, .plain)
        return result
    }

    // MARK: - 首页四套金额口径

    /// 业绩目标卡金额：≥1 万用「万」最多 1 位小数，≥1 亿用「亿」最多 3 位小数。
    public static func formatTwdAmount(_ amount: Decimal?) -> String {
        guard let amount, !amount.isNaN else {
            return "—"
        }
        let absolute = abs(amount)
        let roundedWan = round(absolute / 10_000, scale: 1)
        if absolute >= 100_000_000 || roundedWan >= 10_000 {
            let scaled = amount / 100_000_000
            return "NT$\(formatDecimal(scaled, minimumFractionDigits: 0, maximumFractionDigits: 3))亿"
        }
        if absolute >= 10_000 {
            let scaled = amount / 10_000
            return "NT$\(formatDecimal(scaled, minimumFractionDigits: 0, maximumFractionDigits: 1))万"
        }
        return "NT$\(formatDecimal(amount, minimumFractionDigits: 0, maximumFractionDigits: 2))"
    }

    /// 业绩排行榜金额：≥1 万保留 1 位小数（含 .0）并带空格「万」，0 显示 NT$0。
    public static func formatLeaderboardAmount(_ amount: Decimal?) -> String {
        guard let amount, !amount.isNaN else {
            return "NT$0"
        }
        if amount == 0 {
            return "NT$0"
        }
        let absolute = abs(amount)
        if absolute >= 10_000 {
            let scaled = amount / 10_000
            return "NT$\(formatDecimal(scaled, minimumFractionDigits: 1, maximumFractionDigits: 1)) 万"
        }
        return "NT$\(formatDecimal(amount, minimumFractionDigits: 0, maximumFractionDigits: 0))"
    }

    /// 出单日历金额：可选「万」保留 2 位小数 / 「亿」最多 3 位小数；非缩略保留最多 2 位小数。
    public static func formatCalendarAmount(_ amount: Decimal?, compact: Bool) -> String {
        guard let amount, !amount.isNaN else {
            return "—"
        }
        let absolute = abs(amount)
        if compact && absolute >= 99_995_000 {
            return "NT$\(formatDecimal(amount / 100_000_000, minimumFractionDigits: 0, maximumFractionDigits: 3))亿"
        }
        if compact && absolute >= 10_000 {
            return "NT$\(formatDecimal(amount / 10_000, minimumFractionDigits: 2, maximumFractionDigits: 2))万"
        }
        return "NT$\(formatDecimal(amount, minimumFractionDigits: 0, maximumFractionDigits: 2))"
    }

    /// 完整金额：固定 2 位小数，用于管理员调整目标通知对比。
    public static func formatTwdFull(_ amount: Decimal?) -> String {
        guard let amount, !amount.isNaN else {
            return "—"
        }
        return "NT$\(formatDecimal(amount, minimumFractionDigits: 2, maximumFractionDigits: 2))"
    }

    // MARK: - 百分比

    /// 百分比文案：空值显示「—」，其余原样补 `%`。
    public static func formatPercent(_ value: String?) -> String {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            return "—"
        }
        return "\(trimmed)%"
    }

    /// 百分比数字部分：移除末尾 `%`，空值显示「—」；用于目标卡大号百分比文字。
    public static func formatPercentValue(_ value: String?) -> String {
        let text = formatPercent(value)
        if text.hasSuffix("%") {
            return String(text.dropLast())
        }
        return text
    }

    /// 涨跌幅：两位小数；四舍五入后为 0 按持平处理，空值返回 nil。
    public static func formatComparisonPercent(_ value: String?) -> ComparisonPercent? {
        guard let parsed = parseDecimal(value) else {
            return nil
        }
        let magnitudeText = formatDecimal(abs(parsed), minimumFractionDigits: 2, maximumFractionDigits: 2)
        if parseDecimal(magnitudeText) == 0 {
            return ComparisonPercent(direction: .flat, text: "→0.00%")
        }
        if parsed > 0 {
            return ComparisonPercent(direction: .up, text: "↑\(magnitudeText)%")
        }
        return ComparisonPercent(direction: .down, text: "↓\(magnitudeText)%")
    }

    /// 进度条填充值（0...100）：超过 100 的完成率仍按满条展示，文字保留真实百分比。
    public static func clampProgressPercent(_ value: String?) -> Double {
        guard let parsed = parseDecimal(value) else {
            return 0
        }
        let clamped = min(max(parsed, 0), 100)
        return NSDecimalNumber(decimal: clamped).doubleValue
    }

    // MARK: - 文本与时间

    /// 订单数文案。
    public static func formatOrderCount(_ count: Int) -> String {
        "\(count)单"
    }

    /// 客户名截断：最多保留 limit 个 Unicode code point，超出追加 `...`（对齐 Web `Array.from`）。
    public static func truncateCustomerName(_ value: String, limit: Int = 3) -> String {
        let scalars = Array(value.unicodeScalars)
        guard scalars.count > limit else {
            return value
        }
        var prefix = ""
        for scalar in scalars.prefix(limit) {
            prefix.unicodeScalars.append(scalar)
        }
        return "\(prefix)..."
    }

    /// 将发生时间按业务时区 `Asia/Shanghai` 格式化为 `HH:mm`（24 小时制）。
    public static func formatShanghaiTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    /// 将时间按业务时区格式化为 `yyyy-MM-dd HH:mm`，用于目标调整提醒。
    public static func formatShanghaiDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// 按指定小数位与千分位格式化 Decimal；组合格式器局部构造，保持线程安全。
    private static func formatDecimal(
        _ value: Decimal,
        minimumFractionDigits: Int,
        maximumFractionDigits: Int
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = zhTWLocale
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.usesGroupingSeparator = true
        formatter.minimumFractionDigits = minimumFractionDigits
        formatter.maximumFractionDigits = maximumFractionDigits
        formatter.roundingMode = .halfUp
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "0"
    }
}
