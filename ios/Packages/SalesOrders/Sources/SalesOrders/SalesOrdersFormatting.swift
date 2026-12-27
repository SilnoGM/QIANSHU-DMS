import Foundation

/// 销售订单金额、日期与文件大小格式化：金额只做展示，不换算汇率。
///
/// 服务端金额为十进制字符串，解析统一使用 POSIX locale 的 `Decimal`，避免 `Double`
/// 精度损失；订单日期是 date-only 字符串，不经过时区转换，防止跨日偏移。
public enum SalesOrdersFormatting {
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

    /// 解析服务端金额字符串；空白或非法值返回 nil。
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

    /// 按千分位与固定两位小数格式化金额数值；空值返回「—」。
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

    /// 金额字符串展示：无法解析时保留原值，避免把异常金额显示成 0。
    public static func formatAmount(_ raw: String) -> String {
        guard let value = parseDecimal(raw) else {
            return raw.isEmpty ? "—" : raw
        }
        return formatDecimal(value)
    }

    /// 带币种代码的金额展示：`TWD 12,345.00`。
    public static func formatAmount(_ raw: String, currency: SalesOrderCurrency) -> String {
        "\(currency.rawValue) \(formatAmount(raw))"
    }

    /// 已收/约定进度的 0...1 比例；含税金额按 Decimal 计算，非法或总额 ≤ 0 返回 0。
    public static func progressFraction(received: String, agreed: String) -> Double {
        guard
            let receivedValue = parseDecimal(received),
            let agreedValue = parseDecimal(agreed),
            agreedValue > 0
        else {
            return 0
        }
        let ratio = receivedValue / agreedValue
        let doubleValue = NSDecimalNumber(decimal: ratio).doubleValue
        guard doubleValue.isFinite else { return 0 }
        return min(max(doubleValue, 0), 1)
    }

    /// 收款进度分段：已入账与在途申请分别占约定总额的 0...1 比例，合计不超过 1。
    ///
    /// 在途金额可能因历史或并发数据超过未结金额，这里以已入账后的剩余比例封顶，
    /// 保证双色进度条不会越过轨道右边界；非法值按 0 处理。
    public static func progressSegments(
        received: String,
        pending: String?,
        agreed: String
    ) -> (received: Double, pending: Double) {
        let receivedFraction = progressFraction(received: received, agreed: agreed)
        let remaining = max(1 - receivedFraction, 0)
        guard
            remaining > 0,
            let pendingRaw = pending,
            let pendingValue = parseDecimal(pendingRaw),
            pendingValue > 0,
            let agreedValue = parseDecimal(agreed),
            agreedValue > 0
        else {
            return (receivedFraction, 0)
        }
        let ratio = pendingValue / agreedValue
        let pendingFraction = NSDecimalNumber(decimal: ratio).doubleValue
        guard pendingFraction.isFinite else {
            return (receivedFraction, 0)
        }
        return (receivedFraction, min(max(pendingFraction, 0), remaining))
    }

    /// 服务端 date-only 字符串展示：`yyyy年M月d日`；非法值回退原字符串。
    public static func formatOrderDate(_ raw: String) -> String {
        guard let date = parseDateOnly(raw) else {
            return raw
        }
        return displayDateFormatter.string(from: date)
    }

    /// 订单日期短格式：`M月d日`；非法值回退原字符串。
    public static func formatShortOrderDate(_ raw: String) -> String {
        guard let date = parseDateOnly(raw) else {
            return raw
        }
        return monthDayFormatter.string(from: date)
    }

    /// 将 `YYYY-MM-DD` 转为 Date（上海自然日中午，避免夏令时/时区边界）。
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

    /// 将界面日期转换为服务端 date-only 字符串（Asia/Shanghai）。
    public static func dateString(from date: Date) -> String {
        dateOnlyFormatter.string(from: date)
    }

    /// 解析 DatePicker 初始值（date-only 字符串 → 上海自然日 Date）。
    public static func date(fromDateString raw: String) -> Date? {
        parseDateOnly(raw)
    }

    /// 提交/变更时间展示：`yyyy-MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// 列表审计栏/紧凑位置时间：`MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatShortDateTime(_ date: Date) -> String {
        shortDateTimeFormatter.string(from: date)
    }

    /// 文件大小展示（服务端为十进制字节字符串）：`1.2 MB`；无法解析返回原始值。
    public static func formatFileSize(_ rawBytes: String) -> String {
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

    /// 电话号码展示格式化：台湾手机 `09xx xxx xxx`、带 `+886` 号码分段，其余保留原值。
    ///
    /// 仅影响展示；拨号仍由调用方从原始号码提取数字，避免格式化字符进入 `tel:`。
    public static func formatPhone(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return trimmed
        }
        let digits = trimmed.filter(\.isNumber)
        guard !digits.isEmpty else {
            return trimmed
        }
        if trimmed.hasPrefix("+") {
            if digits.hasPrefix("886"), digits.count == 12 {
                let local = String(digits.dropFirst(3))
                if let grouped = groupTaiwanMobile(local) {
                    return "+886 \(grouped)"
                }
            }
            return trimmed
        }
        return groupLocalPhone(digits) ?? trimmed
    }

    /// 列表地址行拼接：省市只显示一次，并去除完整地址前缀中重复的省/市快照。
    ///
    /// 例：省「台湾」、市「臺中市」、完整地址「中国台湾台湾臺中市烏日區…」→
    /// 「台湾 · 臺中市 · 烏日區…」；完整地址为空时返回「未填写地址」。
    public static func formatAddressLine(
        province: String,
        city: String,
        fullAddress: String
    ) -> String {
        let provinceText = province.trimmingCharacters(in: .whitespacesAndNewlines)
        let cityText = city.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullText = fullAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let regionParts = [provinceText, cityText].filter { !$0.isEmpty }
        guard !fullText.isEmpty else {
            return regionParts.isEmpty ? "未填写地址" : regionParts.joined(separator: " · ")
        }
        var remainder = fullText
        let anchors = [cityText, provinceText].filter { !$0.isEmpty }
        let scanWindow = regionParts.joined().count + 12
        for anchor in anchors {
            guard let range = remainder.range(of: anchor) else {
                continue
            }
            let distance = remainder.distance(from: remainder.startIndex, to: range.lowerBound)
            guard distance <= scanWindow else {
                continue
            }
            remainder = trimAddressSeparators(String(remainder[range.upperBound...]))
            break
        }
        // 去掉残留的重复省市前缀（如完整地址为「台湾台湾南山区…」）。
        var didTrim = true
        while didTrim, !remainder.isEmpty {
            didTrim = false
            for token in regionParts where remainder.hasPrefix(token) {
                remainder = trimAddressSeparators(String(remainder.dropFirst(token.count)))
                didTrim = true
            }
        }
        guard !remainder.isEmpty else {
            return regionParts.joined(separator: " · ")
        }
        return (regionParts + [remainder]).joined(separator: " · ")
    }

    private static func groupLocalPhone(_ digits: String) -> String? {
        let chars = Array(digits)
        switch chars.count {
        case 10 where digits.hasPrefix("09"):
            return "\(String(chars[0..<4])) \(String(chars[4..<7])) \(String(chars[7..<10]))"
        case 10 where digits.hasPrefix("0"):
            return "\(String(chars[0..<2])) \(String(chars[2..<6])) \(String(chars[6..<10]))"
        case 9:
            return "\(String(chars[0..<3])) \(String(chars[3..<6])) \(String(chars[6..<9]))"
        default:
            return nil
        }
    }

    private static func groupTaiwanMobile(_ localDigits: String) -> String? {
        let chars = Array(localDigits)
        guard chars.count == 9, localDigits.hasPrefix("9") else {
            return nil
        }
        return "\(String(chars[0..<3])) \(String(chars[3..<6])) \(String(chars[6..<9]))"
    }

    private static func trimAddressSeparators(_ value: String) -> String {
        value.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n\r,，·-/"))
    }
}
