import Foundation

/// 开票申请纯逻辑：状态/文案、查询构造、金额与营业税计算、表单校验、重复项解析与展示格式化。
///
/// 金额计算与 Web `invoice-form.logic.ts` / 服务端 `invoice-request.logic.ts` 同口径：
/// 台币整数金额、营业税 5% 四舍五入、票面总计允许 ±0.5 元舍入差；领域层使用 `Decimal`
/// 避免大额整数在浮点上失真，最终落库一律以服务端复算为准。
public enum InvoiceRequestLogic {
    /// 列表固定每页条数。
    public static let pageSize = 20
    /// 搜索关键词最大 Unicode 码点数。
    public static let searchMaxLength = 128
    /// 明细行上限。
    public static let lineLimit = 5
    /// 单行数量上限。
    public static let quantityMax = 1_000_000
    /// 购买方抬头名称最大长度（服务端 DTO 上限）。
    public static let buyerNameMaxLength = 200
    /// 品名最大长度（服务端 DTO 上限）。
    public static let productNameMaxLength = 200
    /// 备注最大长度（服务端 DTO 上限）。
    public static let remarkMaxLength = 500
    /// 营业税税率（百分比）。
    public static let taxRatePercent = 5
    /// 票面总计相对 5% 的容差（分）。
    public static let totalToleranceCents = 50
    /// 入账成本服务费率（百分比，与金流费率无关）。
    public static let serviceFeeRatePercent = 6
    /// 挂号信邮寄费（人民币固定项）。
    public static let mailingFeeCNY = 30
    /// 可结算等待期（小时）。
    public static let settleWaitHours = 120
    /// 列表空态说明。
    public static let emptyDescription = "提交开票申请后可以在这里查看进度。"
    /// 状态页签顺序（全部在首位）。
    public static let statusTabs: [InvoiceRequestStatusTab] = [
        .all, .pendingReview, .returned, .notified, .issued, .settled, .cancelled,
    ]
    /// 台湾工商登记查询固定 origin。
    public static let companyLookupOrigin = "https://company.g0v.ronny.tw"
    /// 个人抬头统一编号（无需工商核验）。
    public static let personalBuyerTaxID = "00000000"
    /// 默认状态页签。
    public static let defaultTab: InvoiceRequestStatusTab = .all

    private static let posixLocale = Locale(identifier: "en_US_POSIX")
    private static let shanghaiTimeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
    private static let positiveIntegerPattern = try! NSRegularExpression(
        pattern: #"^[1-9]\d{0,15}$"#
    )
    private static let taxIDPattern = try! NSRegularExpression(pattern: #"^\d{8}$"#)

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

    // MARK: - 查询与状态

    /// 关键词归一化：去首尾空白，空串返回 nil，超长按 128 个 Unicode 码点截断。
    public static func normalizedKeyword(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let scalars = trimmed.unicodeScalars
        guard scalars.count > searchMaxLength else { return trimmed }
        return String(scalars.prefix(searchMaxLength))
    }

    /// 构造列表查询条件：ALL 页签不传状态。
    public static func makeQuery(
        page: Int,
        keyword: String?,
        tab: InvoiceRequestStatusTab
    ) -> InvoiceRequestQuery {
        InvoiceRequestQuery(
            page: max(page, 1),
            pageSize: pageSize,
            keyword: normalizedKeyword(keyword),
            status: tab.status
        )
    }

    /// 构造状态计数查询条件（仅关键词）。
    public static func makeStatusQuery(keyword: String?) -> InvoiceRequestStatusQuery {
        InvoiceRequestStatusQuery(keyword: normalizedKeyword(keyword))
    }

    /// 流程动作中文标题。
    public static func historyActionTitle(_ action: String) -> String {
        switch action {
        case "SUBMIT": "提交申请"
        case "RESUBMIT": "修改后重新提交"
        case "RETURN": "退回重填"
        case "NOTIFY": "审核并通知"
        case "UPLOAD_DOCUMENT": "上传发票照片"
        case "SETTLE": "结算入账"
        case "CANCEL": "取消开票"
        default: action
        }
    }

    /// 关联销售单状态中文标题；未知值回退原文。
    public static func salesOrderStatusTitle(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        switch raw {
        case "DRAFT": return "草稿"
        case "CONFIRMED": return "已确认"
        case "PENDING_RECONCILIATION": return "待对账"
        case "COMPLETED": return "已完成"
        case "CANCELLED": return "已取消"
        case "TERMINATED": return "已终止"
        default: return raw
        }
    }

    // MARK: - 展示格式化

    /// 可选文本展示：空白返回「—」。
    public static func displayText(_ raw: String?) -> String {
        guard let raw else { return "—" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "—" : raw
    }

    /// ISO 时间格式化为上海时区 `yyyy-MM-dd HH:mm`；空值返回「—」，非法值回退原文。
    public static func formatDateTime(_ raw: String?) -> String {
        guard let raw else { return "—" }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        guard let date = isoWithFractionFormatter.date(from: trimmed) ?? isoFormatter.date(from: trimmed) else {
            return trimmed
        }
        return dateTimeFormatter.string(from: date)
    }

    /// 解析 POSIX 十进制字符串。
    public static func parseDecimal(_ raw: String?) -> Decimal? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Decimal(string: trimmed, locale: posixLocale), !value.isNaN else {
            return nil
        }
        return value
    }

    /// 格式化整数台币金额：`TWD 1,234`；空值返回「—」。
    public static func formatTWD(_ raw: String?) -> String {
        formatAmount(raw, currency: "TWD", fractionDigits: 0)
    }

    /// 格式化人民币金额：`CNY 1,234.00`；空值返回「—」。
    public static func formatCNY(_ raw: String?) -> String {
        formatAmount(raw, currency: "CNY", fractionDigits: 2)
    }

    /// 汇率展示：两位小数四舍五入；空值或非法值返回 nil。
    public static func formatExchangeRate(_ raw: String?) -> String? {
        guard let value = parseDecimal(raw) else { return nil }
        return formatDecimal(value, fractionDigits: 2, roundingMode: .halfUp)
    }

    private static func formatAmount(_ raw: String?, currency: String, fractionDigits: Int) -> String {
        guard let raw, let value = parseDecimal(raw) else {
            return "—"
        }
        return "\(currency) \(formatDecimal(value, fractionDigits: fractionDigits, roundingMode: .halfUp))"
    }

    private static func formatDecimal(
        _ value: Decimal,
        fractionDigits: Int,
        roundingMode: NumberFormatter.RoundingMode
    ) -> String {
        let formatter = NumberFormatter()
        formatter.locale = posixLocale
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        formatter.minimumFractionDigits = fractionDigits
        formatter.maximumFractionDigits = fractionDigits
        formatter.roundingMode = roundingMode
        return formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
    }

    // MARK: - 工商查询外链

    /// 是否为可查询工商登记的 8 位统编（个人抬头 00000000 除外）。
    public static func isCompanyLookupTaxID(_ taxID: String) -> Bool {
        let trimmed = taxID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != personalBuyerTaxID else { return false }
        return matches(taxIDPattern, trimmed)
    }

    /// 是否需要开票主体核验（可查询工商登记的真实统编）。
    public static func isBuyerVerificationRequired(_ taxID: String) -> Bool {
        isCompanyLookupTaxID(taxID)
    }

    /// 构造工商登记查询固定 URL；仅允许已校验的 8 位统编。
    public static func companyLookupURL(taxID: String) -> URL? {
        let trimmed = taxID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isCompanyLookupTaxID(trimmed) else { return nil }
        return URL(string: "\(companyLookupOrigin)/id/\(trimmed)")
    }

    // MARK: - 表单金额与校验

    /// 解析正整数（与 Web `parsePositiveInteger` 一致：1–16 位且不允许前导零）。
    public static func parsePositiveInteger(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard matches(positiveIntegerPattern, trimmed) else { return nil }
        return Int(trimmed)
    }

    /// 解析正整数为 Decimal（用于 16 位单价与总计，避免整数溢出）。
    public static func parsePositiveDecimal(_ raw: String) -> Decimal? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard matches(positiveIntegerPattern, trimmed) else { return nil }
        guard let value = Decimal(string: trimmed, locale: posixLocale), !value.isNaN else {
            return nil
        }
        return value
    }

    /// 营业税应税 = 四舍五入(销售额 × 5%)（整数台币）。
    public static func calculateTaxAmount(salesAmount: Decimal) -> Decimal {
        let raw = (salesAmount * Decimal(taxRatePercent) + Decimal(50)) / Decimal(100)
        var value = raw
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .down)
        return rounded
    }

    /// 计算表单各行金额与汇总。
    public static func calculateTotals(
        lines: [InvoiceRequestFormLineDraft],
        totalOverride: String = ""
    ) -> InvoiceRequestFormTotals {
        let lineAmounts: [String?] = lines.map { line in
            guard
                let quantity = parsePositiveInteger(line.quantity),
                quantity >= 1,
                quantity <= quantityMax,
                let unitPrice = parsePositiveDecimal(line.unitPrice)
            else {
                return nil
            }
            return plainIntegerString(unitPrice * Decimal(quantity))
        }
        if lineAmounts.isEmpty || lineAmounts.contains(where: { $0 == nil }) {
            return InvoiceRequestFormTotals(
                salesAmount: nil,
                taxAmount: nil,
                totalAmount: nil,
                lineAmounts: lineAmounts,
                computedTotalAmount: nil,
                taxAdjusted: false,
                totalInvalid: false
            )
        }
        let salesAmount = lines.reduce(Decimal(0)) { partial, line in
            let quantity = Decimal(parsePositiveInteger(line.quantity) ?? 0)
            let unitPrice = parsePositiveDecimal(line.unitPrice) ?? 0
            return partial + quantity * unitPrice
        }
        let autoTaxAmount = calculateTaxAmount(salesAmount: salesAmount)
        let computedTotalAmount = salesAmount + autoTaxAmount
        let auto = InvoiceRequestFormTotals(
            salesAmount: plainIntegerString(salesAmount),
            taxAmount: plainIntegerString(autoTaxAmount),
            totalAmount: plainIntegerString(computedTotalAmount),
            lineAmounts: lineAmounts,
            computedTotalAmount: plainIntegerString(computedTotalAmount),
            taxAdjusted: false,
            totalInvalid: false
        )
        let trimmed = totalOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return auto
        }
        guard let totalAmount = parsePositiveDecimal(trimmed) else {
            return invalidTotal(from: auto)
        }
        let appliedTaxAmount = totalAmount - salesAmount
        let deviationCents = abs(totalAmount * Decimal(100) - salesAmount * Decimal(105))
        if appliedTaxAmount < 0 || deviationCents > Decimal(totalToleranceCents) {
            return invalidTotal(from: auto)
        }
        return InvoiceRequestFormTotals(
            salesAmount: plainIntegerString(salesAmount),
            taxAmount: plainIntegerString(appliedTaxAmount),
            totalAmount: plainIntegerString(totalAmount),
            lineAmounts: lineAmounts,
            computedTotalAmount: plainIntegerString(computedTotalAmount),
            taxAdjusted: appliedTaxAmount != autoTaxAmount,
            totalInvalid: false
        )
    }

    private static func invalidTotal(from auto: InvoiceRequestFormTotals) -> InvoiceRequestFormTotals {
        InvoiceRequestFormTotals(
            salesAmount: auto.salesAmount,
            taxAmount: auto.taxAmount,
            totalAmount: auto.totalAmount,
            lineAmounts: auto.lineAmounts,
            computedTotalAmount: auto.computedTotalAmount,
            taxAdjusted: auto.taxAdjusted,
            totalInvalid: true
        )
    }

    /// 数量步进：非法/空值从 0 或 1 起步，结果夹在 1...1,000,000。
    public static func stepQuantity(_ raw: String, delta: Int) -> String {
        let parsed = parsePositiveInteger(raw).map { min($0, quantityMax) }
        let current = parsed ?? (delta > 0 ? 0 : 1)
        let next = min(quantityMax, max(1, current + delta))
        return String(next)
    }

    /// 是否还能新增明细行。
    public static func canAddLine(count: Int) -> Bool {
        count < lineLimit
    }

    /// 是否还能删除明细行。
    public static func canRemoveLine(count: Int) -> Bool {
        count > 1
    }

    /// 表单构建：按页面从上到下顺序返回第一处校验失败，全部通过返回可提交载荷。
    public static func buildSubmission(
        state: InvoiceRequestFormState,
        duplicateAcknowledged: Bool = false
    ) -> InvoiceRequestFormBuildResult {
        let buyerName = state.buyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if buyerName.isEmpty || buyerName.unicodeScalars.count > buyerNameMaxLength {
            return .invalid(.buyerName)
        }
        let buyerTaxID = state.buyerTaxID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard matches(taxIDPattern, buyerTaxID) else {
            return .invalid(.buyerTaxID)
        }
        if isBuyerVerificationRequired(buyerTaxID) && !state.buyerVerified {
            return .invalid(.buyerVerified)
        }
        let recipientName = state.recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recipientName.isEmpty else {
            return .invalid(.recipientName)
        }
        let recipientPhone = state.recipientPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recipientPhone.isEmpty else {
            return .invalid(.recipientPhone)
        }
        let recipientAddress = state.recipientAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recipientAddress.isEmpty else {
            return .invalid(.recipientAddress)
        }
        guard !state.lines.isEmpty, state.lines.count <= lineLimit else {
            return .invalid(.lines)
        }
        var lines: [InvoiceRequestLineSubmission] = []
        var salesAmount = Decimal(0)
        for (index, line) in state.lines.enumerated() {
            let productName = line.productName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !productName.isEmpty, productName.unicodeScalars.count <= productNameMaxLength else {
                return .invalid(.lineProductName(index))
            }
            guard let quantity = parsePositiveInteger(line.quantity), quantity <= quantityMax, quantity >= 1 else {
                return .invalid(.lineQuantity(index))
            }
            guard let unitPrice = parsePositiveDecimal(line.unitPrice) else {
                return .invalid(.lineUnitPrice(index))
            }
            let unitPriceText = line.unitPrice.trimmingCharacters(in: .whitespacesAndNewlines)
            salesAmount += unitPrice * Decimal(quantity)
            lines.append(InvoiceRequestLineSubmission(
                productName: productName,
                quantity: quantity,
                unitPrice: unitPriceText
            ))
        }
        let totalTrimmed = state.totalAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        var totalAmount: String?
        if !totalTrimmed.isEmpty {
            guard let total = parsePositiveDecimal(totalTrimmed) else {
                return .invalid(.totalAmount)
            }
            let deviationCents = abs(total * Decimal(100) - salesAmount * Decimal(105))
            if total - salesAmount < 0 || deviationCents > Decimal(totalToleranceCents) {
                return .invalid(.totalAmount)
            }
            totalAmount = totalTrimmed
        }
        let invoiceRemark = optionalText(state.invoiceRemark)
        let internalRemark = optionalText(state.internalRemark)
        let salesOrderID = optionalText(state.salesOrderID)
        return .success(InvoiceRequestSubmission(
            buyerName: buyerName,
            buyerTaxID: buyerTaxID,
            invoiceRemark: invoiceRemark,
            internalRemark: internalRemark,
            salesOrderID: salesOrderID,
            recipientName: recipientName,
            recipientPhone: recipientPhone,
            recipientAddress: recipientAddress,
            lines: lines,
            totalAmount: totalAmount,
            duplicateAcknowledged: duplicateAcknowledged
        ))
    }

    /// 预估开票成本（人民币整数）：向上取整(总计 ÷ 汇率 × 0.06 + 30)；无法计算返回 nil。
    public static func estimatedCostCNY(totalAmount: String?, exchangeRate: String?) -> String? {
        guard
            let total = parseDecimal(totalAmount),
            total >= 0,
            let rate = parseDecimal(exchangeRate),
            rate > 0
        else {
            return nil
        }
        let feeRate = Decimal(string: "0.06", locale: posixLocale) ?? Decimal(6) / Decimal(100)
        let raw = (total / rate) * feeRate + Decimal(mailingFeeCNY)
        var value = raw
        var rounded = Decimal()
        NSDecimalRound(&rounded, &value, 0, .up)
        return plainIntegerString(rounded)
    }

    /// 退回补开表单回填（与 Web `loadForRefill` 同口径：总计划线不回算、核验开关需重新确认）。
    public static func formState(from detail: InvoiceRequestDetail) -> InvoiceRequestFormState {
        let lines = detail.lines.isEmpty
            ? [InvoiceRequestFormLineDraft()]
            : detail.lines.map {
                InvoiceRequestFormLineDraft(
                    productName: $0.productName,
                    quantity: String($0.quantity),
                    unitPrice: $0.unitPrice
                )
            }
        return InvoiceRequestFormState(
            buyerName: detail.record.buyerName,
            buyerTaxID: detail.record.buyerTaxID,
            buyerVerified: false,
            invoiceRemark: detail.record.invoiceRemark ?? "",
            internalRemark: detail.record.internalRemark ?? "",
            salesOrderID: detail.record.salesOrderID,
            recipientName: detail.record.recipientName,
            recipientPhone: detail.record.recipientPhone,
            recipientAddress: detail.record.recipientAddress,
            lines: lines,
            totalAmount: detail.record.totalAmount
        )
    }

    /// 最近一次退回原因：优先取完整历史，其次回退列表摘要字段。
    public static func latestReturnReason(for detail: InvoiceRequestDetail) -> String? {
        detail.history.last(where: { $0.action == "RETURN" })?.reason ?? detail.record.latestReturnReason
    }

    /// 解析 409 `fieldErrors.duplicateSuspects`（`单号 ｜ 状态 ｜ 日期`）为结构化列表。
    public static func parseDuplicateSuspects(
        fieldErrors: [String: [String]]
    ) -> [InvoiceRequestDuplicateSuspectItem] {
        let rawList = fieldErrors["duplicateSuspects"] ?? []
        return rawList.compactMap { raw in
            let parts = raw.components(separatedBy: " ｜ ")
            guard parts.count >= 3 else { return nil }
            return InvoiceRequestDuplicateSuspectItem(
                invoiceNo: parts[0],
                statusRaw: parts[1],
                date: parts[2]
            )
        }
    }

    /// 整数 Decimal 转为无小数位字符串。
    public static func plainIntegerString(_ value: Decimal) -> String {
        let number = NSDecimalNumber(decimal: value)
        if number == NSDecimalNumber.zero {
            return "0"
        }
        return number.stringValue
    }

    private static func optionalText(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func matches(_ regex: NSRegularExpression, _ value: String) -> Bool {
        let ns = value as NSString
        return regex.firstMatch(in: value, range: NSRange(location: 0, length: ns.length)) != nil
    }
}
