import Community
import DesignSystem
import Foundation

/// 社群页面展示格式与语义映射工具。
enum CommunityFormat {
    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MM-dd"
        return formatter
    }()

    private static let yearMonthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// 列表相对时间：对齐 Web 的刚刚 / 分钟前 / 小时前 / 月日 / 年月日规则。
    static func relativeTime(_ date: Date, now: Date = Date()) -> String {
        let diff = now.timeIntervalSince(date)
        if diff < 60 {
            return "刚刚"
        }
        if diff < 3_600 {
            return "\(Int(diff / 60)) 分钟前"
        }
        if diff < 86_400 {
            return "\(Int(diff / 3_600)) 小时前"
        }
        let sameYear = Calendar.current.component(.year, from: date)
            == Calendar.current.component(.year, from: now)
        return sameYear
            ? monthDayFormatter.string(from: date)
            : yearMonthDayFormatter.string(from: date)
    }

    /// 详情页完整发布时间。
    static func timestamp(_ date: Date) -> String {
        timestampFormatter.string(from: date)
    }

    /// 分类标签语义色：沿用五档令牌，不引入额外紫色/红色分类色。
    static func categoryTone(_ category: CommunityCategory) -> QsStatusTagTone {
        switch category {
        case .industryNews: .info
        case .experience: .success
        case .tips: .warning
        case .chatter: .neutral
        }
    }
}
