import Foundation

/// 销售订单金额值对象：以十进制字符串输入、按「分」做无丢失的整数加减与乘法。
///
/// 服务端金额上限为 26 位整数 + 2 位小数，超出 `UInt64`/`Decimal` 的可靠精度范围；
/// 这里使用 base 1e9 的 limbs 表达带符号分值，保证行小计、合计差额与定金比较精确。
public struct SalesOrderAmount: Equatable, Comparable, Sendable {
    /// 小端 base 1e9 limbs；无符号幅度（单位：分）。
    private var limbs: [UInt32]
    /// 是否为负值；零固定为非负。
    public private(set) var isNegative: Bool

    /// 零值。
    public static let zero = SalesOrderAmount(limbs: [], isNegative: false)

    private init(limbs: [UInt32], isNegative: Bool) {
        self.limbs = limbs
        self.isNegative = isNegative && !limbs.isEmpty
    }

    /// 解析非负/带符号十进制金额字符串。
    ///
    /// - Parameters:
    ///   - raw: 十进制字符串，最多两位小数；允许前后空白。
    ///   - allowNegative: 是否接受前导负号（仅用于内部差额计算）。
    public init?(_ raw: String, allowNegative: Bool = false) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var negative = false
        if text.hasPrefix("-") {
            guard allowNegative else { return nil }
            negative = true
            text.removeFirst()
        }
        guard !text.isEmpty else { return nil }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let integerPart = String(parts[0])
        let fractionPart = parts.count == 2 ? String(parts[1]) : ""
        guard !integerPart.isEmpty, integerPart.allSatisfy(\.isNumber) else { return nil }
        guard fractionPart.count <= 2, fractionPart.allSatisfy(\.isNumber) else { return nil }
        let paddedFraction = fractionPart.padding(toLength: 2, withPad: "0", startingAt: 0)
        let centsDigits = integerPart + paddedFraction
        guard let parsed = Self.limbs(fromDecimalDigits: centsDigits) else { return nil }
        self.init(limbs: parsed, isNegative: negative)
    }

    /// 规范化的两位小数字符串（无千分位；负数保留前导 `-`）。
    public var canonicalString: String {
        let digits = Self.decimalDigits(fromLimbs: limbs)
        let padded = digits.count <= 2 ? String(repeating: "0", count: 3 - digits.count) + digits : digits
        let splitIndex = padded.index(padded.endIndex, offsetBy: -2)
        let integerPart = String(padded[..<splitIndex])
        let fractionPart = String(padded[splitIndex...])
        let prefix = (isNegative && !limbs.isEmpty) ? "-" : ""
        return "\(prefix)\(integerPart).\(fractionPart)"
    }

    /// 绝对值。
    public var magnitude: SalesOrderAmount {
        SalesOrderAmount(limbs: limbs, isNegative: false)
    }

    /// 取负值。
    public func negated() -> SalesOrderAmount {
        SalesOrderAmount(limbs: limbs, isNegative: !isNegative)
    }

    /// 乘以正整数数量；数量为负时按带符号乘法处理。
    public func multiplied(by quantity: Int) -> SalesOrderAmount {
        guard quantity != 0, !limbs.isEmpty else { return .zero }
        var result: [UInt32] = []
        result.reserveCapacity(limbs.count + 2)
        var carry: UInt64 = 0
        let multiplier = UInt64(abs(quantity))
        for limb in limbs {
            let product = UInt64(limb) * multiplier + carry
            result.append(UInt32(product % 1_000_000_000))
            carry = product / 1_000_000_000
        }
        while carry > 0 {
            result.append(UInt32(carry % 1_000_000_000))
            carry /= 1_000_000_000
        }
        while result.last == 0 {
            result.removeLast()
        }
        let negative = isNegative != (quantity < 0)
        return SalesOrderAmount(limbs: result, isNegative: negative)
    }

    public static func + (lhs: SalesOrderAmount, rhs: SalesOrderAmount) -> SalesOrderAmount {
        if lhs.isNegative == rhs.isNegative {
            return SalesOrderAmount(limbs: addMagnitude(lhs.limbs, rhs.limbs), isNegative: lhs.isNegative)
        }
        let comparison = compareMagnitude(lhs.limbs, rhs.limbs)
        if comparison == 0 {
            return .zero
        }
        if comparison > 0 {
            return SalesOrderAmount(
                limbs: subtractMagnitude(lhs.limbs, rhs.limbs),
                isNegative: lhs.isNegative
            )
        }
        return SalesOrderAmount(
            limbs: subtractMagnitude(rhs.limbs, lhs.limbs),
            isNegative: rhs.isNegative
        )
    }

    public static func - (lhs: SalesOrderAmount, rhs: SalesOrderAmount) -> SalesOrderAmount {
        lhs + rhs.negated()
    }

    public static func * (lhs: SalesOrderAmount, rhs: Int) -> SalesOrderAmount {
        lhs.multiplied(by: rhs)
    }

    public static func < (lhs: SalesOrderAmount, rhs: SalesOrderAmount) -> Bool {
        if lhs.isNegative != rhs.isNegative {
            return lhs.isNegative
        }
        let comparison = compareMagnitude(lhs.limbs, rhs.limbs)
        return lhs.isNegative ? comparison > 0 : comparison < 0
    }

    /// 将值对象转为两位小数文本；不合法返回 nil。
    public static func canonical(_ raw: String) -> String? {
        SalesOrderAmount(raw)?.canonicalString
    }

    // MARK: - 幅度运算

    private static func addMagnitude(_ lhs: [UInt32], _ rhs: [UInt32]) -> [UInt32] {
        let count = max(lhs.count, rhs.count)
        var result: [UInt32] = []
        result.reserveCapacity(count + 1)
        var carry: UInt64 = 0
        for index in 0..<count {
            let left = index < lhs.count ? UInt64(lhs[index]) : 0
            let right = index < rhs.count ? UInt64(rhs[index]) : 0
            let sum = left + right + carry
            result.append(UInt32(sum % 1_000_000_000))
            carry = sum / 1_000_000_000
        }
        if carry > 0 {
            result.append(UInt32(carry))
        }
        while result.last == 0 {
            result.removeLast()
        }
        return result
    }

    /// 计算 `lhs - rhs`；调用方保证 `lhs >= rhs`。
    private static func subtractMagnitude(_ lhs: [UInt32], _ rhs: [UInt32]) -> [UInt32] {
        var result: [UInt32] = []
        result.reserveCapacity(lhs.count)
        var borrow: Int64 = 0
        for index in 0..<lhs.count {
            let left = Int64(lhs[index])
            let right = index < rhs.count ? Int64(rhs[index]) : 0
            var diff = left - right - borrow
            if diff < 0 {
                diff += 1_000_000_000
                borrow = 1
            }
            else {
                borrow = 0
            }
            result.append(UInt32(diff))
        }
        while result.last == 0 {
            result.removeLast()
        }
        return result
    }

    private static func compareMagnitude(_ lhs: [UInt32], _ rhs: [UInt32]) -> Int {
        if lhs.count != rhs.count {
            return lhs.count < rhs.count ? -1 : 1
        }
        for index in stride(from: lhs.count - 1, through: 0, by: -1) where lhs[index] != rhs[index] {
            return lhs[index] < rhs[index] ? -1 : 1
        }
        return 0
    }

    private static func limbs(fromDecimalDigits digits: String) -> [UInt32]? {
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return nil }
        var result: [UInt32] = []
        var end = digits.endIndex
        while end > digits.startIndex {
            let start = digits.index(end, offsetBy: -9, limitedBy: digits.startIndex) ?? digits.startIndex
            guard let value = UInt32(digits[start..<end]) else { return nil }
            result.append(value)
            end = start
        }
        while result.last == 0 {
            result.removeLast()
        }
        return result
    }

    private static func decimalDigits(fromLimbs limbs: [UInt32]) -> String {
        guard let top = limbs.last else { return "0" }
        var result = String(top)
        if limbs.count > 1 {
            for index in stride(from: limbs.count - 2, through: 0, by: -1) {
                result += String(format: "%09u", limbs[index])
            }
        }
        return result
    }
}
