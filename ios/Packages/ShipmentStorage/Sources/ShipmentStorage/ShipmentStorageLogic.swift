import Foundation

/// 单条寄仓记录在卡片上展示的产品摘要。
public struct ShipmentStorageProductSummary: Equatable, Sendable {
    public let first: ShipmentStorageProductPreview?
    public let totalCount: Int
    public let extraCount: Int

    public init(first: ShipmentStorageProductPreview?, totalCount: Int, extraCount: Int) {
        self.first = first
        self.totalCount = totalCount
        self.extraCount = extraCount
    }
}

/// 装柜唛头卡片摘要：可见部分与完整复制内容。
public struct ShipmentStorageMarkSummary: Equatable, Sendable {
    public let visibleText: String
    public let fullText: String
    public let hiddenCount: Int

    public init(visibleText: String, fullText: String, hiddenCount: Int) {
        self.visibleText = visibleText
        self.fullText = fullText
        self.hiddenCount = hiddenCount
    }
}

/// 按装柜唛头分组的装柜明细组。
public struct ShipmentStorageContainerGroup: Equatable, Sendable, Identifiable {
    public let mark: String
    public let items: [ShipmentStorageContainerItem]

    public var id: String { mark }

    public init(mark: String, items: [ShipmentStorageContainerItem]) {
        self.mark = mark
        self.items = items
    }
}

/// 货物寄仓纯逻辑：查询参数构造、展示格式化、产品/唛头摘要与装柜分组。
public enum ShipmentStorageLogic {
    /// 列表固定每页条数。
    public static let pageSize = 20
    /// 搜索关键词最大 Unicode 码点数。
    public static let searchMaxLength = 128
    /// 列表空态说明。
    public static let emptyDescription = "释放货件后会在这里显示。"
    /// 默认状态页签。
    public static let defaultTab: ShipmentStorageStatusTab = .inStorage
    /// 状态页签顺序（全部在最后）。
    public static let statusTabs: [ShipmentStorageStatusTab] = [.inStorage, .claimed, .voided, .all]
    /// 位置筛选选项顺序。
    public static let scopeFilters: [ShipmentStorageScopeFilter] = [.all, .mainland, .overseas]
    /// 调货申请锁定提示。
    public static let claimLockText = "调货申请中，已锁定"
    /// 自定义产品回退文案。
    public static let customProductText = "自定义产品"
    /// 未记录装柜唛头的分组回退文案。
    public static let missingContainerMarkText = "未记录装柜唛头"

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

    // MARK: - 查询构造

    /// 关键词归一化：去首尾空白，空串返回 nil，超长按 128 个 Unicode 码点截断。
    public static func normalizedKeyword(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let scalars = trimmed.unicodeScalars
        guard scalars.count > searchMaxLength else { return trimmed }
        return String(scalars.prefix(searchMaxLength))
    }

    /// 构造列表查询条件：ALL 哨兵不进入请求。
    public static func makeQuery(
        page: Int,
        keyword: String?,
        statusTab: ShipmentStorageStatusTab,
        scopeFilter: ShipmentStorageScopeFilter,
        warehouseValue: String?
    ) -> ShipmentStorageQuery {
        ShipmentStorageQuery(
            page: max(page, 1),
            pageSize: pageSize,
            keyword: normalizedKeyword(keyword),
            status: statusTab.status,
            locationScope: scopeFilter.locationScope,
            warehouseValue: normalizedWarehouseValue(warehouseValue)
        )
    }

    /// 构造状态计数查询条件（不带状态，其余筛选与列表一致）。
    public static func makeStatusQuery(
        keyword: String?,
        scopeFilter: ShipmentStorageScopeFilter,
        warehouseValue: String?
    ) -> ShipmentStorageStatusQuery {
        ShipmentStorageStatusQuery(
            keyword: normalizedKeyword(keyword),
            locationScope: scopeFilter.locationScope,
            warehouseValue: normalizedWarehouseValue(warehouseValue)
        )
    }

    /// 仓库值归一化：空串与 ALL 均视为未筛选。
    public static func normalizedWarehouseValue(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "ALL" else { return nil }
        return trimmed
    }

    // MARK: - 位置与展示文本

    /// 位置展示：`内地 · 仓库名` / `海外 · 仓库名`，仓库名缺失回退稳定值。
    public static func locationLabel(
        scope: ShipmentStorageLocationScope,
        warehouseLabel: String?,
        warehouseValue: String
    ) -> String {
        let warehouse = nonEmpty(warehouseLabel) ?? warehouseValue
        return "\(scope.title) · \(warehouse)"
    }

    /// 列表记录位置展示。
    public static func locationLabel(_ record: ShipmentStorageRecord) -> String {
        locationLabel(
            scope: record.locationScope,
            warehouseLabel: record.warehouseLabel,
            warehouseValue: record.warehouseValue
        )
    }

    /// 位置历史来源仓库展示：标签 → 值 → `—`。
    public static func locationEventFromLabel(_ event: ShipmentStorageLocationEvent) -> String {
        if let label = nonEmpty(event.fromWarehouseLabel) {
            return label
        }
        if let value = nonEmpty(event.fromWarehouseValue) {
            return value
        }
        return "—"
    }

    /// 位置历史目标仓库展示：标签 → 值。
    public static func locationEventToLabel(_ event: ShipmentStorageLocationEvent) -> String {
        nonEmpty(event.warehouseLabel) ?? event.warehouseValue
    }

    /// 产品编号展示：空回退「自定义产品」。
    public static func productNoText(_ product: ShipmentStorageProductPreview) -> String {
        nonEmpty(product.productNo) ?? customProductText
    }

    /// 卡片产品摘要：只取第一项并给出总数/剩余数。
    public static func productSummary(
        _ summary: ShipmentStorageLineSummary
    ) -> ShipmentStorageProductSummary {
        let first = summary.previews.first
        return ShipmentStorageProductSummary(
            first: first,
            totalCount: summary.previews.count,
            extraCount: max(summary.previews.count - 1, 0)
        )
    }

    /// 卡片装柜唛头摘要：空白项过滤，按 limit 截取可见部分，复制用完整内容。
    public static func markSummary(
        _ marks: [String],
        limit: Int = 2
    ) -> ShipmentStorageMarkSummary {
        let normalized = marks.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let safeLimit = max(limit, 0)
        let visible = normalized.prefix(safeLimit)
        return ShipmentStorageMarkSummary(
            visibleText: visible.isEmpty ? "—" : visible.joined(separator: "、"),
            fullText: normalized.isEmpty ? "—" : normalized.joined(separator: "、"),
            hiddenCount: max(normalized.count - visible.count, 0)
        )
    }

    /// 详情基础信息的装柜唛头：按分组去重，排除未记录兜底分组后以顿号连接；无则 nil。
    public static func detailContainerMarkText(
        items: [ShipmentStorageContainerItem]
    ) -> String? {
        let marks = groupContainerItems(items)
            .map(\.mark)
            .filter { $0 != missingContainerMarkText }
        return marks.isEmpty ? nil : marks.joined(separator: "、")
    }

    /// 按装柜唛头分组（空值归入「未记录装柜唛头」，保持首次出现顺序）。
    public static func groupContainerItems(
        _ items: [ShipmentStorageContainerItem]
    ) -> [ShipmentStorageContainerGroup] {
        var order: [String] = []
        var grouped: [String: [ShipmentStorageContainerItem]] = [:]
        for item in items {
            let mark = nonEmpty(item.oceanShippingMarkText) ?? missingContainerMarkText
            if grouped[mark] == nil {
                order.append(mark)
                grouped[mark] = []
            }
            grouped[mark, default: []].append(item)
        }
        return order.map { mark in
            ShipmentStorageContainerGroup(mark: mark, items: grouped[mark] ?? [])
        }
    }

    /// 装柜明细数量单位：单位为空仅展示数量。
    public static func containerQuantity(count: Int, unit: String?) -> String {
        guard let unit = nonEmpty(unit) else { return "\(count)" }
        return "\(count) \(unit)"
    }

    /// 装柜明细尺寸：三项齐全才展示 `长 × 宽 × 高 cm`，否则 `—`。
    public static func containerDimensions(
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?
    ) -> String {
        guard let length = nonEmpty(lengthCm),
              let width = nonEmpty(widthCm),
              let height = nonEmpty(heightCm)
        else {
            return "—"
        }
        return "\(length) × \(width) × \(height) cm"
    }

    /// 毛重展示：两位小数后去尾零；空/非法返回 nil。
    public static func formatWeight(_ raw: String?) -> String? {
        guard let trimmed = nonEmpty(raw),
              let value = Decimal(string: trimmed, locale: posixLocale),
              value >= 0
        else {
            return nil
        }
        var text = fixedString(value, places: 2)
        while text.contains("."), text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }

    /// 装柜明细毛重文本：`N kg`，缺失为 `—`。
    public static func containerWeightText(_ raw: String?) -> String {
        guard let weight = formatWeight(raw) else { return "—" }
        return "\(weight) kg"
    }

    /// 计费材积数字展示：最多两位小数并去尾零；缺失为 `—`。
    public static func formatChargeableVolume(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "—" }
        var text = String(format: "%.2f", locale: posixLocale, value)
        while text.contains("."), text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text == "-0" ? "0" : text
    }

    /// 普通文本展示：空值回退 `—`。
    public static func displayText(_ raw: String?) -> String {
        nonEmpty(raw) ?? "—"
    }

    /// 金额展示：`CNY 1,630.00` 风格简化为 `CNY 1630.00`；空/非法回退 `—`。
    public static func displayAmount(_ raw: String?, currencyCode: String) -> String {
        guard let trimmed = nonEmpty(raw),
              let value = Decimal(string: trimmed, locale: posixLocale)
        else {
            return "—"
        }
        return "\(currencyCode) \(fixedString(value, places: 2))"
    }

    /// 金额是否为正数（包装成本为 0 时不展示金额）。
    public static func hasPositiveAmount(_ raw: String?) -> Bool {
        guard let trimmed = nonEmpty(raw),
              let value = Decimal(string: trimmed, locale: posixLocale)
        else {
            return false
        }
        return value > 0
    }

    /// 成本转移批次说明。
    public static func costTransferBatchText(_ batchNos: [String]) -> String {
        batchNos.isEmpty ? "未生成资金批次" : "资金批次 \(batchNos.joined(separator: "、"))"
    }

    /// 时间格式化：`yyyy-MM-dd HH:mm`（Asia/Shanghai，不换算）。
    public static func formatDateTime(_ date: Date) -> String {
        dateTimeFormatter.string(from: date)
    }

    // MARK: - 私有辅助

    private static func nonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func roundDecimal(_ value: Decimal, places: Int) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, places, .plain)
        return result
    }

    private static func fixedString(_ value: Decimal, places: Int) -> String {
        let rounded = roundDecimal(value, places: places)
        var text = NSDecimalNumber(decimal: rounded).stringValue
        if text == "-0" || text == "-0.0" {
            text = "0"
        }
        if places == 0 {
            if let dot = text.firstIndex(of: ".") {
                text = String(text[..<dot])
            }
            return text
        }
        if let dot = text.firstIndex(of: ".") {
            let fractionStart = text.index(after: dot)
            let fraction = text[fractionStart...]
            if fraction.count >= places {
                let end = text.index(dot, offsetBy: places + 1)
                return String(text[..<end])
            }
            return text + String(repeating: "0", count: places - fraction.count)
        }
        return "\(text).\(String(repeating: "0", count: places))"
    }
}
