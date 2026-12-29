import Foundation

/// 采购订单金额、日期与文件大小格式化：金额只做展示，不换算汇率。
///
/// 采购金额通常两位小数，但历史参考采购价可能保留四位小数，因此参考价使用
/// `formatReferenceAmount` 保留最多 4 位；订单日期为 date-only 字符串，不经过时区换算。
public enum PurchaseOrdersFormatting {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current

    private static let shortDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static let dateOnlyFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let displayDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy年M月d日"
        return formatter
    }()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "M月d日"
        return formatter
    }()

    /// 解析金额字符串；空白或非法值返回 nil。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !trimmed.isEmpty,
            let value = Decimal(string: trimmed, locale: posixLocale),
            !value.isNaN
        else {
            return nil
        }
        return value
    }

    /// 按千分位与固定小数位格式化金额数值；空值返回「—」。
    public static func formatDecimal(
        _ value: Decimal?,
        minimumFractionDigits: Int = 2,
        maximumFractionDigits: Int = 2
    ) -> String {
        guard let value, !value.isNaN else {
            return "—"
        }
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = minimumFractionDigits
        formatter.maximumFractionDigits = maximumFractionDigits
        formatter.roundingMode = .halfUp
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    /// 金额字符串展示（两位小数）；无法解析时保留原值，避免异常金额显示成 0。
    public static func formatAmount(_ raw: String) -> String {
        guard let value = parseDecimal(raw) else {
            return raw.isEmpty ? "—" : raw
        }
        return formatDecimal(value)
    }

    /// 参考采购价展示：至少两位、最多四位小数，兼容历史四位小数快照。
    public static func formatReferenceAmount(_ raw: String) -> String {
        guard let value = parseDecimal(raw) else {
            return raw.isEmpty ? "—" : raw
        }
        return formatDecimal(value, minimumFractionDigits: 2, maximumFractionDigits: 4)
    }

    /// 已付/采购总价进度比例（0...1）；非法或总额 ≤ 0 返回 0。
    public static func progressFraction(paid: String, total: String) -> Double {
        guard
            let paidValue = parseDecimal(paid),
            let totalValue = parseDecimal(total),
            totalValue > 0
        else {
            return 0
        }
        let ratio = paidValue / totalValue
        let doubleValue = NSDecimalNumber(decimal: ratio).doubleValue
        guard doubleValue.isFinite else { return 0 }
        return min(max(doubleValue, 0), 1)
    }

    /// 服务端 date-only 字符串展示：`yyyy年M月d日`；非法值回退原字符串。
    public static func formatOrderDate(_ raw: String) -> String {
        guard let date = parseDateOnly(raw) else {
            return raw
        }
        return displayDateFormatter.string(from: date)
    }

    /// 采购日期短格式：`M月d日`；非法值回退原字符串。
    public static func formatShortOrderDate(_ raw: String) -> String {
        guard let date = parseDateOnly(raw) else {
            return raw
        }
        return monthDayFormatter.string(from: date)
    }

    /// 将 `YYYY-MM-DD` 转为上海自然日中午 Date。
    public static func parseDateOnly(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "-")
        guard
            parts.count == 3,
            let year = Int(parts[0]),
            let month = Int(parts[1]),
            let day = Int(parts[2]),
            (1...12).contains(month),
            (1...31).contains(day)
        else {
            return nil
        }
        var components = DateComponents()
        components.calendar = Calendar(identifier: .gregorian)
        components.timeZone = shanghaiTimeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        return components.date
    }

    /// 界面日期转服务端 date-only 字符串（Asia/Shanghai）。
    public static func dateString(from date: Date) -> String {
        dateOnlyFormatter.string(from: date)
    }

    /// date-only 字符串转 DatePicker 初始值。
    public static func date(fromDateString raw: String) -> Date? {
        parseDateOnly(raw)
    }

    /// 完整时间展示：`yyyy-MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// 紧凑时间展示：`MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatShortDateTime(_ date: Date) -> String {
        shortDateTimeFormatter.string(from: date)
    }

    /// 文件大小展示（服务端为十进制字节字符串）。
    public static func formatFileSize(_ rawBytes: String?) -> String {
        guard let rawBytes else { return "—" }
        guard let bytes = Double(rawBytes.trimmingCharacters(in: .whitespacesAndNewlines)), bytes >= 0 else {
            return rawBytes
        }
        if bytes < 1024 {
            return "\(Int(bytes)) B"
        }
        let kilobytes = bytes / 1024
        if kilobytes < 1024 {
            return String(format: "%.1f KB", kilobytes)
        }
        let megabytes = kilobytes / 1024
        return String(format: "%.1f MB", megabytes)
    }
}
