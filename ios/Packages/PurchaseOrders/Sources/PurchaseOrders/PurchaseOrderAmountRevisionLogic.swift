import Foundation

/// 采购金额修订纯逻辑：金额规范化、实时预览、提交载荷与付款阻塞口径（与 Web 一致）。
///
/// 行小计、采购总价、尾款全部由新单价与定金精确计算；已存在有效非定金付款时禁止改价，
/// 已付定金时锁定定金仅允许调整单价（总价不得低于已付定金）。
public enum PurchaseOrderAmountRevisionLogic {
    public static let priceRevisionPermission = "purchase-orders:price-revision"
    public static let maxReasonLength = 500

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - 资格与付款阻塞

    /// 是否展示「修改金额」入口：需权限且订单已确认或已完成（与 Web 抽屉口径一致）。
    public static func canReviseAmount(
        detail: PurchaseOrderDetail?,
        permissions: [String]
    ) -> Bool {
        guard let detail, permissions.contains(priceRevisionPermission) else { return false }
        return detail.orderStatus == .confirmed || detail.orderStatus == .completed
    }

    /// 有效付款（未作废）。
    public static func activePayments(_ detail: PurchaseOrderDetail) -> [PurchaseOrderPayment] {
        detail.payments.filter { !$0.isVoided }
    }

    /// 阻塞改价的有效非定金付款（尾款/其他）。
    public static func blockingPayments(_ detail: PurchaseOrderDetail) -> [PurchaseOrderPayment] {
        activePayments(detail).filter { $0.paymentType != .deposit }
    }

    /// 是否存在已付定金，存在时定金金额锁定为当前约定定金。
    public static func isDepositLocked(_ detail: PurchaseOrderDetail) -> Bool {
        activePayments(detail).contains { $0.paymentType == .deposit }
    }

    /// 已付定金合计（用于锁定提示与表单初始展示）。
    public static func paidDepositAmount(_ detail: PurchaseOrderDetail) -> String {
        let total = activePayments(detail)
            .filter { $0.paymentType == .deposit }
            .reduce(Decimal.zero) { sum, payment in
                sum + (parseMoney(payment.amount, maxFractionDigits: 2)?.decimal ?? .zero)
            }
        return formatPlainMoney(total)
    }

    // MARK: - 金额解析与格式化

    private struct ParsedMoney {
        let decimal: Decimal
        let fractionDigits: Int
        let integerDigits: Int
        let isNegative: Bool
    }

    /// 按严格金额语法解析（允许前缀负号用于识别负数，最多 25 位整数）。
    private static func parseMoney(
        _ raw: String?,
        maxFractionDigits: Int
    ) -> ParsedMoney? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var body = trimmed
        let isNegative = body.hasPrefix("-")
        if isNegative {
            body.removeFirst()
        }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2 else { return nil }
        let integerPart = String(parts[0])
        let fractionPart = parts.count == 2 ? String(parts[1]) : ""
        guard !integerPart.isEmpty, integerPart.allSatisfy(isASCIIDigit) else { return nil }
        guard integerPart.count <= 25 else { return nil }
        if integerPart.count > 1, integerPart.hasPrefix("0") {
            return nil
        }
        if parts.count == 2, fractionPart.isEmpty {
            return nil
        }
        guard fractionPart.allSatisfy(isASCIIDigit), fractionPart.count <= maxFractionDigits else {
            return nil
        }
        let normalized = (isNegative ? "-" : "") + integerPart + (fractionPart.isEmpty ? "" : ".\(fractionPart)")
        guard let decimal = Decimal(string: normalized, locale: posixLocale), !decimal.isNaN else {
            return nil
        }
        return ParsedMoney(
            decimal: decimal,
            fractionDigits: fractionPart.count,
            integerDigits: integerPart.count,
            isNegative: isNegative
        )
    }

    private static func isASCIIDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func formatPlainMoney(_ value: Decimal) -> String {
        var source = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &source, 2, .plain)
        var text = NSDecimalNumber(decimal: rounded).stringValue
        if text == "-0" { text = "0" }
        if text.hasPrefix("-0.00") { text = String(text.dropFirst()) }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let integerPart = String(parts[0])
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        let padded = fraction.count >= 2 ? String(fraction.prefix(2)) : fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        return "\(integerPart).\(padded)"
    }

    /// 规范化两位小数金额输入；非法时抛出可直接展示的校验错误。
    public static func normalizeMoneyInput(_ raw: String?) throws -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let parsed = parseMoney(trimmed, maxFractionDigits: 4) else {
            throw PurchaseOrderValidationError(message: "请输入正确的金额，例如 1234.50")
        }
        if parsed.isNegative {
            throw PurchaseOrderValidationError(message: "金额不能为负数")
        }
        if parsed.fractionDigits > 2 {
            throw PurchaseOrderValidationError(message: "金额最多支持 2 位小数")
        }
        return formatPlainMoney(parsed.decimal)
    }

    /// 校验两位小数金额输入是否合法（UI 实时校验用）。
    public static func isValidMoneyInput(_ raw: String?) -> Bool {
        (try? normalizeMoneyInput(raw)) != nil
    }

    /// 将持久化金额（允许历史四位小数）按四舍五入两位展示；非法返回 nil。
    public static func formatPlainMoneyString(_ raw: String?) -> String? {
        guard let parsed = parseMoney(raw, maxFractionDigits: 4), !parsed.isNegative else {
            return nil
        }
        return formatPlainMoney(parsed.decimal)
    }

    /// 持久化金额按两位小数展示；非法返回 nil。
    public static func existingMoney2(_ raw: String?) -> String? {
        formatPlainMoneyString(raw)
    }

    // MARK: - 预览与提交

    /// 计算实时预览；所有校验失败抛出 `PurchaseOrderValidationError`（直接展示中文原因）。
    public static func preview(
        detail: PurchaseOrderDetail,
        linePrices: [String: String?],
        deposit: String?,
        depositLocked: Bool? = nil
    ) throws -> PurchaseOrderAmountRevisionPreview {
        let locked = depositLocked ?? isDepositLocked(detail)
        var lineTotals: [String: String] = [:]
        var changedLineCount = 0
        var subtotal = Decimal.zero
        for line in detail.lines {
            let rawPrice = linePrices[line.id] ?? nil
            guard let priceString = try? normalizeMoneyInput(rawPrice),
                  let priceValue = parseMoney(priceString, maxFractionDigits: 2)?.decimal
            else {
                throw PurchaseOrderValidationError(message: "请填写「\(line.productName)」的实际采购单价")
            }
            let total = formatPlainMoney(priceValue * Decimal(line.quantity))
            lineTotals[line.id] = total
            subtotal += Decimal(string: total, locale: posixLocale) ?? .zero
            let current = existingMoney2(line.actualPurchaseUnitPriceAmount) ?? line.actualPurchaseUnitPriceAmount
            if priceString != current {
                changedLineCount += 1
            }
        }
        let totalString = formatPlainMoney(subtotal)
        let totalDecimal = Decimal(string: totalString, locale: posixLocale) ?? .zero

        let effectiveDepositRaw: String?
        if locked {
            effectiveDepositRaw = detail.amounts.depositDueAmount
        }
        else {
            effectiveDepositRaw = deposit
        }
        let depositString: String
        do {
            depositString = try normalizeMoneyInput(effectiveDepositRaw)
        }
        catch {
            throw PurchaseOrderValidationError(
                message: locked ? "已付定金无效，请刷新后重试" : "请填写有效的定金"
            )
        }
        let depositDecimal = Decimal(string: depositString, locale: posixLocale) ?? .zero
        if depositDecimal > totalDecimal {
            throw PurchaseOrderValidationError(
                message: locked
                    ? "新采购总价不能低于已付定金；请调整单价，或先作废定金付款后再改价"
                    : "定金不能超过采购总价"
            )
        }
        let balance = formatPlainMoney(totalDecimal - depositDecimal)
        let currentDeposit = existingMoney2(detail.amounts.depositDueAmount) ?? detail.amounts.depositDueAmount
        let changed = changedLineCount > 0 || depositString != currentDeposit
        return PurchaseOrderAmountRevisionPreview(
            lineTotals: lineTotals,
            lineSubtotalAmount: totalString,
            purchaseTotalAmount: totalString,
            depositDueAmount: depositString,
            balanceDueAmount: balance,
            changedLineCount: changedLineCount,
            changed: changed
        )
    }

    /// 规范化修订原因（trim，1–500 字符）。
    public static func normalizeReason(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 校验修订原因；非法返回可直接展示的错误文案。
    public static func validateReason(_ raw: String) -> String? {
        let normalized = normalizeReason(raw)
        if normalized.isEmpty {
            return "请填写金额修订原因"
        }
        if normalized.count > maxReasonLength {
            return "金额修订原因最多 \(maxReasonLength) 个字符"
        }
        return nil
    }

    /// 构造金额修订提交载荷；覆盖全部采购行并使用规范化后的两位小数金额。
    public static func buildSubmission(
        detail: PurchaseOrderDetail,
        linePrices: [String: String?],
        deposit: String?,
        reason: String
    ) throws -> PurchaseOrderAmountRevisionSubmission {
        let normalizedReason = normalizeReason(reason)
        if let reasonError = validateReason(reason) {
            throw PurchaseOrderValidationError(message: reasonError)
        }
        let locked = isDepositLocked(detail)
        let result = try preview(
            detail: detail,
            linePrices: linePrices,
            deposit: deposit,
            depositLocked: locked
        )
        if !result.changed {
            throw PurchaseOrderValidationError(message: "采购金额没有变化，无需提交")
        }
        let lines = try detail.lines.map { line in
            let normalizedPrice = try normalizeMoneyInput(linePrices[line.id] ?? nil)
            return PurchaseOrderAmountRevisionLineSubmission(
                lineID: line.id,
                actualUnitPriceAmount: normalizedPrice
            )
        }
        return PurchaseOrderAmountRevisionSubmission(
            expectedVersion: detail.version,
            reason: normalizedReason,
            depositDueAmount: result.depositDueAmount,
            lines: lines
        )
    }

    /// 禁用提交时的唯一原因提示；nil 表示可提交。
    public static func submitHint(
        detail: PurchaseOrderDetail?,
        linePrices: [String: String?],
        deposit: String?,
        reason: String,
        previewError: String?
    ) -> String? {
        guard let detail else { return nil }
        if !blockingPayments(detail).isEmpty {
            return "请先作废已支付的尾款或其他付款"
        }
        if let previewError, !previewError.isEmpty {
            return "请先修正金额"
        }
        guard let preview = try? preview(detail: detail, linePrices: linePrices, deposit: deposit) else {
            return "请先修正金额"
        }
        if !preview.changed {
            return "金额没有变化，无需提交"
        }
        if normalizeReason(reason).isEmpty {
            return "填写修订原因后可提交"
        }
        return nil
    }
}
