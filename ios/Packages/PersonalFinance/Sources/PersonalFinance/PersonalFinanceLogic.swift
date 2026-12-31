import Foundation

/// 个人财务纯逻辑：金额/日期格式化、开户天数、流水展示口径、提款金额校验与查询构造。
public enum PersonalFinanceLogic {
    /// 列表固定每页条数。
    public static let pageSize = 20
    /// 搜索关键词最大 Unicode 码点数。
    public static let searchMaxLength = 128
    /// 账户余额隐藏掩码。
    public static let amountMask = "******"
    /// 空态提示。
    public static let transactionEmptyDescription = "账户产生动账后会在这里显示"
    /// 提款空态提示。
    public static let withdrawalEmptyDescription = "提交提款申请后，记录会显示在这里"
    /// 提款状态筛选顺序。
    public static let withdrawalStatusFilters = FundWithdrawalStatusFilter.allCases

    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    private static let withdrawalAmountPattern = try! NSRegularExpression(
        pattern: #"^(?:0|[1-9]\d{0,27})(?:\.\d{1,2})?$"#
    )

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "HH:mm"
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

    private static let isoWithFractionFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX"
        return formatter
    }()

    private static let isoFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = posixLocale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssXXXXX"
        return formatter
    }()

    private static let shanghaiCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = posixLocale
        calendar.timeZone = shanghaiTimeZone
        return calendar
    }()

    // MARK: - 查询构造

    /// 关键词归一化：去首尾空白，空串返回 nil，超长截断到 128 码点。
    public static func normalizedKeyword(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let scalars = trimmed.unicodeScalars
        guard scalars.count > searchMaxLength else { return trimmed }
        return String(scalars.prefix(searchMaxLength))
    }

    /// 构造本人流水查询条件。
    public static func makeTransactionQuery(page: Int, keyword: String?) -> FundTransactionQuery {
        FundTransactionQuery(
            page: max(page, 1),
            pageSize: pageSize,
            keyword: normalizedKeyword(keyword)
        )
    }

    /// 构造本人提款查询条件。
    public static func makeWithdrawalQuery(
        page: Int,
        statusFilter: FundWithdrawalStatusFilter
    ) -> FundWithdrawalQuery {
        FundWithdrawalQuery(
            page: max(page, 1),
            pageSize: pageSize,
            statusFilter: statusFilter
        )
    }

    // MARK: - 金额与日期

    /// 解析 POSIX 十进制字符串。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Decimal(string: trimmed, locale: posixLocale), !value.isNaN else {
            return nil
        }
        return value
    }

    /// 人民币金额展示：`CNY 70,604.65`；空值返回「—」。
    public static func formatCNY(_ raw: String?) -> String {
        guard let raw, let value = parseDecimal(raw) else { return "—" }
        return "CNY \(formatDecimal(value, fractionDigits: 2))"
    }

    /// 流水带符号金额展示：入账 `+CNY ...`，出账 `-CNY ...`。
    public static func formatLedgerAmount(direction: FundTransactionDirection, amount: String) -> String {
        guard let value = parseDecimal(amount) else { return "—" }
        let signed = direction == .debit ? -abs(value) : abs(value)
        let sign = direction == .debit ? "-" : "+"
        return "\(sign)CNY \(formatDecimal(signed, fractionDigits: 2, includeMinus: false))"
    }

    /// 金额隐藏态：`CNY ******`。
    public static func maskedCNY() -> String {
        "CNY \(amountMask)"
    }

    /// 是否为负余额（-0.00 不算负数；非法值按非负处理）。
    public static func isNegativeAmount(_ raw: String?) -> Bool {
        guard let value = parseDecimal(raw) else { return false }
        return value < 0
    }

    private static func formatDecimal(
        _ value: Decimal,
        fractionDigits: Int,
        includeMinus: Bool = true
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = .halfUp
        let text = formatter.string(from: NSDecimalNumber(decimal: abs(value))) ?? "\(value)"
        if !includeMinus {
            return text
        }
        return value < 0 ? "-\(text)" : text
    }

    /// 日期展示 `yyyy-MM-dd`（Asia/Shanghai）。
    public static func formatDate(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    /// 时间展示 `HH:mm`（Asia/Shanghai）。
    public static func formatTime(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }

    /// 完整日期时间 `yyyy-MM-dd HH:mm`（Asia/Shanghai）。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    /// 字符串 ISO 时间格式化；空值返回「—」，非法值回退原文。
    public static func formatDateTime(_ raw: String?) -> String {
        guard let raw else { return "—" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        guard let date = isoWithFractionFormatter.date(from: trimmed) ?? isoFormatter.date(from: trimmed) else {
            return trimmed
        }
        return dateTimeFormatter.string(from: date)
    }

    /// 开户天数：按 Asia/Shanghai 自然日计算，开户当天为第 1 天；未来时间收敛为 1。
    public static func resolveOpenedDays(createdAt: Date, now: Date = Date()) -> Int {
        let startCreated = shanghaiCalendar.startOfDay(for: createdAt)
        let startNow = shanghaiCalendar.startOfDay(for: now)
        let elapsed = shanghaiCalendar.dateComponents([.day], from: startCreated, to: startNow).day ?? 0
        return max(1, elapsed + 1)
    }

    // MARK: - 流水展示口径

    /// 流水主摘要：优先来源 headline，否则回退 summary。
    public static func transactionHeadline(_ transaction: FundTransaction) -> String {
        guard let headline = transaction.source?.headline, !headline.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return transaction.summary
        }
        return headline
    }

    /// 关联业务单号：优先来源单据号，否则回退业务编号。
    public static func transactionDocumentNo(_ transaction: FundTransaction) -> String? {
        if let documentNo = nonEmpty(transaction.source?.documentNo) {
            return documentNo
        }
        return nonEmpty(transaction.businessNo)
    }

    /// 来源明细单行摘要（`标签：值 · 标签：值`）。
    public static func sourceDetailsText(_ details: [FundTransactionSourceDetail]) -> String? {
        guard !details.isEmpty else { return nil }
        return details.map { "\($0.label)：\($0.value)" }.joined(separator: " · ")
    }

    /// 可选文本展示：空白返回「—」。
    public static func displayText(_ raw: String?) -> String {
        guard let raw else { return "—" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : raw
    }

    // MARK: - 提款金额校验

    /// 提款金额校验与规范化：必须严格大于 0、最多两位小数、不允许前导零；规范化到两位小数。
    public static func validateWithdrawalAmount(_ raw: String?) -> FundWithdrawalAmountValidation {
        guard let raw else { return .invalid(.required) }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .invalid(.required) }
        let ns = trimmed as NSString
        guard withdrawalAmountPattern.firstMatch(
            in: trimmed,
            range: NSRange(location: 0, length: ns.length)
        ) != nil else {
            return .invalid(.invalid)
        }
        let parts = trimmed.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = String(parts.first ?? "0")
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        let paddedFraction = fraction + String(repeating: "0", count: max(0, 2 - fraction.count))
        let allZero = integer.allSatisfy { $0 == "0" } && paddedFraction.allSatisfy { $0 == "0" }
        guard !allZero else { return .invalid(.invalid) }
        return .valid("\(integer).\(paddedFraction)")
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
