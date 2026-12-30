import Foundation

/// 海运柜次纯逻辑：搜索归一化、数据范围/归属判定、来源权限、空态文案与展示格式化。
public enum OceanContainerLogic {
    /// 搜索输入最大 Unicode 码点数（与 Web route-query 一致）。
    public static let searchMaxLength = 128

    /// 归一化搜索关键词：去首尾空白并截断到 128 个 Unicode 码点；空返回 nil。
    public static func normalizedSearch(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let scalars = trimmed.unicodeScalars
        let limited: String
        if scalars.count > searchMaxLength {
            limited = String(String.UnicodeScalarView(scalars.prefix(searchMaxLength)))
        }
        else {
            limited = trimmed
        }
        let result = limited.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }

    /// 柜次是否可展开加载明细：SELF 看本人明细数，ALL 看整柜明细数。
    public static func hasDetails(
        container: OceanContainerOverview,
        scope: OceanContainerDataScope
    ) -> Bool {
        switch scope {
        case .selfOnly: container.myItemCount > 0
        case .all: container.itemCount > 0
        }
    }

    /// 当前范围的明细行是否归属本人（个人 SELF 全部视为本人；ALL 看 `isMine`）。
    public static func isLineMine(
        line: OceanContainerLine,
        scope: OceanContainerDataScope
    ) -> Bool {
        scope == .selfOnly || line.isMine
    }

    /// 汇总指标标签（毛重/材积）按统计范围切换。
    public static func summaryLabels(scope: OceanContainerDataScope) -> (weight: String, volume: String) {
        switch scope {
        case .selfOnly: ("我的总毛重", "我的总材积")
        case .all: ("整柜总毛重", "整柜总材积")
        }
    }

    /// 来源订单是否可点击：仅个人页、明细归属本人、订单 ID 存在且具备对应查看权限。
    ///
    /// 全部柜次页整列不展示来源；个人页 ALL 范围的他人行仅显示静态单号。
    public static func canOpenSource(
        kind: OceanContainerSourceKind,
        line: OceanContainerLine,
        scope: OceanContainerDataScope,
        mode: OceanContainerListMode,
        permissions: [String]
    ) -> Bool {
        guard mode == .personal, isLineMine(line: line, scope: scope) else {
            return false
        }
        switch kind {
        case .sales:
            return permissions.contains("sales-orders:read")
                && nonEmpty(line.salesOrderID) != nil
        case .purchase:
            return permissions.contains("purchase-orders:read")
                && nonEmpty(line.purchaseOrderID) != nil
        }
    }

    /// 详情抽屉或卡片空明细说明标题/描述。
    public static func emptyDetailsTitle(
        scope: OceanContainerDataScope,
        container: OceanContainerOverview
    ) -> String {
        if scope == .all || container.itemCount == 0 {
            return "本柜次暂无装柜明细"
        }
        return "本柜次暂无你的装柜明细"
    }

    /// 空明细说明文案。
    public static func emptyDetailsHint(
        scope: OceanContainerDataScope,
        container: OceanContainerOverview
    ) -> String {
        if scope == .all || container.itemCount == 0 {
            return "装柜明细录入后将在此展示。"
        }
        return "关联到你的销售订单后，可在此查看。"
    }

    /// 列表空态说明。
    public static func listEmptyDescription(
        mode: OceanContainerListMode,
        scope: OceanContainerDataScope
    ) -> String {
        if mode == .personal, scope == .selfOnly {
            return "当前列表只显示包含你装柜明细的柜次，可查看全部柜次。"
        }
        return "有可查看的柜次后，将在这里展示。"
    }

    // MARK: - 展示格式化

    /// 去空白文本；空返回 nil。
    public static func nonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 展示文本：空回退 `—`。
    public static func displayText(_ value: String?) -> String {
        nonEmpty(value) ?? "—"
    }

    /// 解析非负十进制字符串；非法或负数返回 nil。
    public static func parseNonNegativeDecimal(_ raw: String?) -> Decimal? {
        guard let trimmed = nonEmpty(raw),
              let value = Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")),
              value >= 0
        else {
            return nil
        }
        return value
    }

    /// 四舍五入到指定小数位（ROUND_HALF_UP，对齐 Web Decimal.ROUND_HALF_UP）。
    public static func roundDecimal(_ value: Decimal, places: Int) -> Decimal {
        var input = value
        var result = Decimal()
        NSDecimalRound(&result, &input, places, .plain)
        return result
    }

    /// 固定小数位字符串（无千分位、无科学计数法）。
    public static func fixedString(_ value: Decimal, places: Int) -> String {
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

    /// 毛重展示：两位小数后去掉尾零（180.00 → 180、180.50 → 180.5）；非法/负数返回 nil。
    public static func formatWeight(_ raw: String?) -> String? {
        guard let value = parseNonNegativeDecimal(raw) else { return nil }
        var text = fixedString(value, places: 2)
        while text.contains("."), text.hasSuffix("0") {
            text.removeLast()
        }
        if text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }

    /// 材积展示：两位小数（0.00 / 17.66）；非法/负数返回 nil。
    public static func formatVolume(_ raw: String?) -> String? {
        guard let value = parseNonNegativeDecimal(raw) else { return nil }
        return fixedString(value, places: 2)
    }

    /// 单个尺寸展示：整数（四舍五入）。
    public static func formatDimension(_ raw: String?) -> String? {
        guard let value = parseNonNegativeDecimal(raw) else { return nil }
        return fixedString(value, places: 0)
    }

    /// 每件尺寸展示：`长 × 宽 × 高`（不含单位）；任一缺失返回 nil。
    public static func formatDimensions(
        lengthCm: String?,
        widthCm: String?,
        heightCm: String?
    ) -> String? {
        guard let length = formatDimension(lengthCm),
              let width = formatDimension(widthCm),
              let height = formatDimension(heightCm)
        else {
            return nil
        }
        return "\(length) × \(width) × \(height)"
    }

    /// 包装件数展示：`N 单位`，单位空回退「件」。
    public static func packageText(count: Int, unit: String?) -> String {
        "\(count) \(nonEmpty(unit) ?? "件")"
    }

    /// 金额展示：`TWD 45.00` / `CNY 100.00`；空为 `—`，非法保留原文本。
    public static func displayAmount(_ raw: String?, currencyCode: String) -> String {
        guard let trimmed = nonEmpty(raw) else { return "—" }
        guard let value = Decimal(string: trimmed, locale: Locale(identifier: "en_US_POSIX")) else {
            return trimmed
        }
        return "\(currencyCode) \(fixedString(value, places: 2))"
    }
}
