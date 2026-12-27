import Foundation

/// 产品库金额与日期格式化：金额保持 `Decimal` 展示，不换算汇率。
public enum ProductFormatting {
    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current

    /// 解析服务端金额字符串；空白或非法值返回 nil。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Decimal(string: trimmed, locale: posixLocale), !value.isNaN else {
            return nil
        }
        return value
    }

    /// 金额展示：空值显示「—」；格式为「币种 金额（两位小数，千分位）」。
    public static func formatMoney(_ money: ProductMoney) -> String {
        guard let amount = money.amount, !amount.isNaN else {
            return "—"
        }
        let formatted = formatDecimal(amount)
        let currency = money.currency.trimmingCharacters(in: .whitespacesAndNewlines)
        return currency.isEmpty ? formatted : "\(currency) \(formatted)"
    }

    /// 按固定两位小数与千分位格式化 `Decimal`。
    public static func formatDecimal(
        _ value: Decimal,
        minimumFractionDigits: Int = 2,
        maximumFractionDigits: Int = 2
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = minimumFractionDigits
        formatter.maximumFractionDigits = maximumFractionDigits
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    /// 按业务时区（Asia/Shanghai）格式化时间：`yyyy-MM-dd HH:mm`。
    public static func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
