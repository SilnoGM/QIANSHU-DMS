import Foundation

/// 复制出货信息使用的销售订单资料快照。
///
/// 领域包不直接依赖 SalesOrders 包，由 App 层从销售订单详情映射为纯值。
public struct ShipmentSalesOrderSnapshot: Equatable, Sendable {
    public let customerName: String?
    public let customerPhone: String?
    public let customerFullAddress: String?
    public let balanceDueAmount: String?
    public let currencyCode: String

    public init(
        customerName: String?,
        customerPhone: String?,
        customerFullAddress: String?,
        balanceDueAmount: String?,
        currencyCode: String
    ) {
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.customerFullAddress = customerFullAddress
        self.balanceDueAmount = balanceDueAmount
        self.currencyCode = currencyCode
    }
}

/// 出货信息固定字段模型：货物 / 收货人 / 收款与费用 / 备注。
public struct ShipmentShippingInfo: Equatable, Sendable {
    public let shippingMark: String?
    public let productNames: String?
    public let customerName: String?
    public let customerPhone: String?
    public let customerAddress: String?
    /// 约定尾款（不是未付尾款），含币种，例如 `90000.00 TWD`。
    public let balanceText: String?
    public let freightBearer: String
    public let remark: String?

    public init(
        shippingMark: String?,
        productNames: String?,
        customerName: String?,
        customerPhone: String?,
        customerAddress: String?,
        balanceText: String?,
        freightBearer: String,
        remark: String?
    ) {
        self.shippingMark = shippingMark
        self.productNames = productNames
        self.customerName = customerName
        self.customerPhone = customerPhone
        self.customerAddress = customerAddress
        self.balanceText = balanceText
        self.freightBearer = freightBearer
        self.remark = remark
    }
}

/// 出货信息字段展示项（分组顺序与 Web 一致）。
public struct ShipmentShippingInfoField: Equatable, Sendable, Identifiable {
    public enum Key: String, Sendable, CaseIterable {
        case shippingMark
        case productNames
        case customerName
        case customerPhone
        case customerAddress
        case balanceText
        case freightBearer
        case remark

        public var title: String {
            switch self {
            case .shippingMark: "货件唛头"
            case .productNames: "产品名称"
            case .customerName: "客户姓名"
            case .customerPhone: "客户电话"
            case .customerAddress: "收货地址"
            case .balanceText: "代收尾款"
            case .freightBearer: "运费承担"
            case .remark: "备注"
            }
        }
    }

    public let key: Key
    public let value: String?
    public let groupStart: Bool

    public var id: String { key.rawValue }
    public var title: String { key.title }
}

/// 出货信息纯逻辑：字段构建、地址前缀剥离、尾款格式化、复制文本与可复制判定。
public enum ShipmentShippingInfoLogic {
    public static let defaultFreightBearer = "我方承担"

    private static let fieldLayout: [(key: ShipmentShippingInfoField.Key, groupStart: Bool)] = [
        (.shippingMark, false),
        (.productNames, false),
        (.customerName, true),
        (.customerPhone, false),
        (.customerAddress, false),
        (.balanceText, true),
        (.freightBearer, false),
        (.remark, true),
    ]

    /// 货件品名按出货口径连成一行：`产品名+产品名`，不留空格。
    public static func joinProductNames(_ names: [String]) -> String? {
        let values = names
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return values.isEmpty ? nil : values.joined(separator: "+")
    }

    /// 约定尾款按两位小数展示并附币种；非法值返回 nil。
    public static func formatBalance(_ value: String?, currencyCode: String) -> String? {
        guard let normalized = normalizedMoney2(value) else { return nil }
        let currency = currencyCode.trimmingCharacters(in: .whitespacesAndNewlines)
        return currency.isEmpty ? normalized : "\(normalized) \(currency)"
    }

    /// 收货地址复制口径：去掉开头国家/地区「中国台湾/中國台灣」与「台湾/臺灣」各一次。
    public static func formatAddress(_ address: String?) -> String? {
        guard var value = address?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        for country in ["中国台湾", "中國台灣"] where value.hasPrefix(country) {
            value.removeFirst(country.count)
            value = String(value.drop(while: { $0.isWhitespace }))
            break
        }
        for region in ["台湾", "臺灣"] where value.hasPrefix(region) {
            value.removeFirst(region.count)
            value = String(value.drop(while: { $0.isWhitespace }))
            break
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 构建出货信息；`salesOrder == nil` 时客户与代收资料为空（不伪造货件行客户名）。
    public static func build(
        shippingMarkText: String?,
        lineSummary: ShipmentLineSummary,
        salesOrder: ShipmentSalesOrderSnapshot?,
        freightBearer: String = defaultFreightBearer
    ) -> ShipmentShippingInfo {
        ShipmentShippingInfo(
            shippingMark: trimmedOrNil(shippingMarkText),
            productNames: joinProductNames(lineSummary.previews.map(\.productName)),
            customerName: trimmedOrNil(salesOrder?.customerName),
            customerPhone: trimmedOrNil(salesOrder?.customerPhone),
            customerAddress: formatAddress(salesOrder?.customerFullAddress),
            balanceText: salesOrder.flatMap {
                formatBalance($0.balanceDueAmount, currencyCode: $0.currencyCode)
            },
            freightBearer: freightBearer,
            remark: nil
        )
    }

    /// 字段展示顺序与分组。
    public static func fields(_ info: ShipmentShippingInfo) -> [ShipmentShippingInfoField] {
        fieldLayout.map { entry in
            let value: String?
            switch entry.key {
            case .shippingMark: value = info.shippingMark
            case .productNames: value = info.productNames
            case .customerName: value = info.customerName
            case .customerPhone: value = info.customerPhone
            case .customerAddress: value = info.customerAddress
            case .balanceText: value = info.balanceText
            case .freightBearer: value = info.freightBearer
            case .remark: value = info.remark
            }
            return ShipmentShippingInfoField(
                key: entry.key,
                value: value,
                groupStart: entry.groupStart
            )
        }
    }

    /// 复制文本：缺值留空，不输出界面占位符。
    public static func buildCopyText(_ info: ShipmentShippingInfo) -> String {
        let value: (String?) -> String = { $0?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        return [
            "【出货信息】",
            "货件唛头：\(value(info.shippingMark))",
            "产品名称：\(value(info.productNames))",
            "",
            "客户姓名：\(value(info.customerName))",
            "客户电话：\(value(info.customerPhone))",
            "收货地址：\(value(info.customerAddress))",
            "",
            "代收尾款：\(value(info.balanceText))",
            "运费承担：\(value(info.freightBearer))",
            "",
            "备注：\(value(info.remark))",
        ].joined(separator: "\n")
    }

    /// 资料已构建且不在加载/错误态时才允许复制。
    public static func canCopy(
        info: ShipmentShippingInfo?,
        isLoading: Bool,
        errorMessage: String?
    ) -> Bool {
        info != nil && !isLoading && errorMessage == nil
    }

    private static func trimmedOrNil(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 严格两位小数金额规范化（与 Web validateMoneyString precision=2 等价）。
    private static func normalizedMoney2(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("-") else { return nil }
        let parts = trimmed.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        let integerPart = String(parts[0])
        let fractionPart = parts.count == 2 ? String(parts[1]) : ""
        guard !integerPart.isEmpty, integerPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        guard integerPart.count <= 25 else { return nil }
        if integerPart.count > 1, integerPart.hasPrefix("0") { return nil }
        if parts.count == 2, fractionPart.isEmpty { return nil }
        guard fractionPart.count <= 2, fractionPart.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let normalized = fractionPart.isEmpty ? integerPart : "\(integerPart).\(fractionPart)"
        guard let decimal = Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX")), !decimal.isNaN else {
            return nil
        }
        var source = decimal
        var rounded = Decimal()
        NSDecimalRound(&rounded, &source, 2, .plain)
        var text = NSDecimalNumber(decimal: rounded).stringValue
        if text == "-0" { text = "0" }
        let outputParts = text.split(separator: ".", omittingEmptySubsequences: false)
        let intText = String(outputParts[0])
        let frac = outputParts.count > 1 ? String(outputParts[1]) : ""
        let padded = frac.count >= 2 ? String(frac.prefix(2)) : frac.padding(toLength: 2, withPad: "0", startingAt: 0)
        return "\(intText).\(padded)"
    }
}
