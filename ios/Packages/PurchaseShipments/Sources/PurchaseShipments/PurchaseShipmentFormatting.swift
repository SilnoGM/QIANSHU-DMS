import Foundation

/// 货件日期与时间格式化：统一按 Asia/Shanghai 展示，不进行时区换算。
public enum ShipmentFormatting {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static let shortDateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    /// 完整时间展示：`yyyy-MM-dd HH:mm`。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// 紧凑时间展示：`MM-dd HH:mm`。
    public static func formatShortDateTime(_ date: Date) -> String {
        shortDateTimeFormatter.string(from: date)
    }

    /// 可选时间展示：nil 返回「—」。
    public static func formatDateTime(_ date: Date?) -> String {
        guard let date else { return "—" }
        return dateTimeFormatter.string(from: date)
    }
}
