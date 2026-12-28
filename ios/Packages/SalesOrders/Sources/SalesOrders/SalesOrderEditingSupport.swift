import Foundation
import Networking

/// 销售订单开单/改单共享的文本、金额、日期、权限与字段构造辅助。
public enum SalesOrderEditingSupport {
    public static let maxCustomerNameLength = 24
    public static let maxCustomerPhoneLength = 64
    public static let maxSocialNameLength = 128
    public static let maxAddressLength = 1000
    public static let maxRemarkLength = 1000
    public static let maxReasonLength = 500
    public static let maxLineNameLength = 128
    public static let maxLineDescriptionLength = 1000
    public static let maxLineCount = 100
    public static let maxQuantity = 2_147_483_647
    public static let maxDocumentTitleLength = 128

    private static let amountPattern = try! NSRegularExpression(
        pattern: #"^(?:0|[1-9]\d{0,25})(?:\.\d{1,2})?$"#
    )
    private static let positiveIntegerPattern = try! NSRegularExpression(pattern: #"^[1-9]\d*$"#)
    private static let nonNegativeIntegerPattern = try! NSRegularExpression(pattern: #"^(?:0|[1-9]\d*)$"#)
    private static let uuidV4Pattern = try! NSRegularExpression(
        pattern: #"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"#
    )
    private static let regionUUIDPattern = try! NSRegularExpression(
        pattern: #"^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$"#
    )
    private static let datePattern = try! NSRegularExpression(pattern: #"^\d{4}-\d{2}-\d{2}$"#)

    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current

    /// 统一文本规范化：去首尾空白并做 NFKC 兼容归一化。
    public static func normalizeText(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping
    }

    /// 选填文本规范化：空白返回 nil。
    public static func normalizeOptionalText(_ raw: String) -> String? {
        let normalized = normalizeText(raw)
        return normalized.isEmpty ? nil : normalized
    }

    /// 按 Unicode code point 计算字符长度（与服务端校验口径一致）。
    public static func codePointCount(_ value: String) -> Int {
        value.unicodeScalars.count
    }

    /// 截断到指定 code point 数量。
    public static func prefixCodePoints(_ value: String, max: Int) -> String {
        guard max > 0 else { return "" }
        return String(value.unicodeScalars.prefix(max).map(Character.init))
    }

    /// 校验金额输入是否符合契约（非负、最多 26 位整数与 2 位小数、禁止多余前导零）。
    public static func isValidAmountString(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return false }
        let ns = value as NSString
        return amountPattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// 将合法金额规范化为两位小数文本（无千分位）。
    public static func canonicalAmount(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidAmountString(value), let amount = SalesOrderAmount(value) else {
            return nil
        }
        return amount.canonicalString
    }

    /// 解析正整数数量（1...2,147,483,647）。
    public static func positiveQuantity(_ raw: String) -> Int? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = value as NSString
        guard positiveIntegerPattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil,
              let parsed = Int(value),
              parsed >= 1,
              parsed <= maxQuantity
        else {
            return nil
        }
        return parsed
    }

    /// 解析非负整数数量（0...2,147,483,647）。
    public static func nonNegativeQuantity(_ raw: String) -> Int? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = value as NSString
        guard nonNegativeIntegerPattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil,
              let parsed = Int(value),
              parsed >= 0,
              parsed <= maxQuantity
        else {
            return nil
        }
        return parsed
    }

    /// 是否为规范小写 UUID v4（幂等键、媒体与产品 ID 要求）。
    public static func isLowercaseUUIDv4(_ value: String) -> Bool {
        let ns = value as NSString
        return uuidV4Pattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// 是否为地区 UUID（1–8 版本，种子常用 v5）。
    public static func isRegionUUID(_ value: String) -> Bool {
        let ns = value as NSString
        return regionUUIDPattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil
    }

    /// 业务时区（Asia/Shanghai）今天日期 `YYYY-MM-DD`。
    public static func businessToday(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: now)
    }

    /// 校验出单日期：真实公历日期且不晚于业务今天。
    public static func isValidOrderDate(_ raw: String, today: String? = nil) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ns = value as NSString
        guard datePattern.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil else {
            return false
        }
        let parts = value.split(separator: "-")
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2])
        else {
            return false
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = calendar.date(from: components) else { return false }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return false }
        let limit = today ?? businessToday()
        return value <= limit
    }

    /// 开单默认地区名称（按币种精确匹配，城市不预填）。
    public static func defaultRegionNames(
        for currency: SalesOrderCurrency
    ) -> (country: String, province: String?) {
        switch currency {
        case .twd: ("中国台湾", "台湾")
        case .myr: ("马来西亚", nil)
        }
    }

    /// 单据预览标题时间戳 `YYYYMMDDHHmmssSSS`（Asia/Shanghai）。
    public static func documentTitleTimestamp(_ now: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = shanghaiTimeZone
        formatter.dateFormat = "yyyyMMddHHmmssSSS"
        return formatter.string(from: now)
    }

    /// 出单凭证客户端预览标题：`<客户名>-出单凭证-<时间戳>`，总长不超过 128 code point。
    public static func documentTitle(customerName: String, timestamp: String) -> String {
        let normalizedName = normalizeText(customerName)
        let displayName = normalizedName.isEmpty ? "未填写客户" : normalizedName
        let suffix = "-出单凭证-\(timestamp)"
        let available = max(0, maxDocumentTitleLength - codePointCount(suffix))
        return prefixCodePoints(displayName, max: available) + suffix
    }

    /// 去掉金额结尾无意义的小数零，用于改单输入框展示（`100.00 -> 100`）。
    public static func trimTrailingDecimalZeros(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.contains(".") else { return value }
        var result = value
        while result.hasSuffix("0") {
            result.removeLast()
        }
        if result.hasSuffix(".") {
            result.removeLast()
        }
        return result.isEmpty ? "0" : result
    }

    /// 服务端字段错误压平为每个路径的首条消息。
    public static func firstFieldErrors(_ fieldErrors: [String: [String]]) -> [String: String] {
        var result: [String: String] = [:]
        for (path, messages) in fieldErrors {
            if let first = messages.first, !first.isEmpty {
                result[path] = first
            }
        }
        return result
    }

    /// 开单入口权限：需要创建与单据管理权限。
    public static func canCreateOrder(permissions: [String]) -> Bool {
        permissions.contains("sales-orders:create")
            && permissions.contains("sales-orders:document")
    }

    /// 改单入口权限：订单信息与产品修改共用更新权限。
    public static func canEditOrder(permissions: [String]) -> Bool {
        permissions.contains("sales-orders:update")
    }

    /// 产品改单资格：仅已确认且海运前四状态允许修改产品。
    public static func productEditUnavailableReason(
        orderStatus: SalesOrderStatus,
        fulfillmentStatus: SalesOrderFulfillmentStatus
    ) -> String? {
        guard orderStatus == .confirmed else {
            return "只有已确认订单可以修改产品"
        }
        switch fulfillmentStatus {
        case .pending, .preparing, .landTransit, .warehouseArrived:
            return nil
        case .seaTransit, .signed:
            return "订单已进入海运或已签收，不能修改产品"
        }
    }

    /// 校验并构造单行新明细载荷（创建订单与改单新增行共用）。
    public static func buildNewLinePayload(
        _ line: SalesOrderLineDraft
    ) -> (payload: SalesOrderLinePayload?, errors: [SalesOrderLineField: String]) {
        var errors: [SalesOrderLineField: String] = [:]

        let description: String?
        let normalizedDescription = normalizeText(line.description)
        if codePointCount(normalizedDescription) > maxLineDescriptionLength {
            errors[.description] = "明细备注不能超过 1000 个字符"
            description = nil
        }
        else {
            description = normalizedDescription.isEmpty ? nil : normalizedDescription
        }

        let price = canonicalAmount(line.actualUnitPriceAmount)
        if line.actualUnitPriceAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors[.actualUnitPriceAmount] = "请填写本单售价"
        }
        else if price == nil {
            errors[.actualUnitPriceAmount] = "本单售价必须是非负金额且最多 2 位小数"
        }

        let quantity = positiveQuantity(line.quantity)
        if line.quantity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            errors[.quantity] = "请填写数量"
        }
        else if quantity == nil {
            errors[.quantity] = "数量必须是 1 至 2147483647 的整数"
        }

        switch line.lineType {
        case .catalog:
            let productID = line.productID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !isLowercaseUUIDv4(productID) {
                errors[.productID] = "请选择有效的目录产品"
            }
            guard let price, let quantity, errors.isEmpty else {
                return (nil, errors)
            }
            return (
                SalesOrderLinePayload(
                    lineType: .catalog,
                    productID: productID,
                    name: nil,
                    description: description,
                    actualUnitPriceAmount: price,
                    quantity: quantity
                ),
                errors
            )

        case .custom:
            let name = normalizeText(line.name)
            if name.isEmpty || codePointCount(name) > maxLineNameLength {
                errors[.name] = "产品名称不能为空且最多 128 个字符"
            }
            guard let price, let quantity, errors.isEmpty else {
                return (nil, errors)
            }
            return (
                SalesOrderLinePayload(
                    lineType: .custom,
                    productID: nil,
                    name: name,
                    description: description,
                    actualUnitPriceAmount: price,
                    quantity: quantity
                ),
                errors
            )
        }
    }
}
