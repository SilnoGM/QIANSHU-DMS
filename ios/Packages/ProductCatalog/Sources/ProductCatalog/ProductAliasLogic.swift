import Foundation

/// 个人别名来源。
public enum ProductAliasSource: String, Sendable, Equatable {
    case personal = "PERSONAL"
    case defaultValue = "DEFAULT"
    case product = "PRODUCT"
}

/// 产品别名展示模型：卡片/详情统一使用「个人别名 > 默认别名 > 产品名」优先级。
public struct ProductAliasDisplay: Sendable, Equatable {
    /// 列表卡片/详情展示的一行文案。
    public let label: String
    /// 实际用于唛头的名称。
    public let name: String
    /// 来源枚举。
    public let source: ProductAliasSource
    /// 来源说明。
    public let sourceLabel: String
    /// 完整标题（可访问性/提示）。
    public let title: String

    public init(
        label: String,
        name: String,
        source: ProductAliasSource,
        sourceLabel: String,
        title: String
    ) {
        self.label = label
        self.name = name
        self.source = source
        self.sourceLabel = sourceLabel
        self.title = title
    }

    /// 列表卡片别名行的小标签文案：区分个人自定义、管理员默认别名与回退产品名。
    public var badgeLabel: String {
        switch source {
        case .personal:
            return "自定义别名"
        case .defaultValue:
            return "默认别名"
        case .product:
            return "未设置"
        }
    }
}

/// 别名编辑草稿的唛头实时预览结果。
public struct ProductAliasDraftPreview: Sendable, Equatable {
    /// 预览来源标签：「自定义」「默认」或「产品名」。
    public let badgeLabel: String
    /// 实际唛头名称（已归一化）。
    public let name: String
    /// 来源枚举：自定义输入 / 管理员默认别名 / 回退产品名。
    public let source: ProductAliasSource

    public init(badgeLabel: String, name: String, source: ProductAliasSource) {
        self.badgeLabel = badgeLabel
        self.name = name
        self.source = source
    }
}

/// 个人产品别名的展示、归一化与校验规则（与 Web 产品库口径一致）。
public enum ProductAliasLogic {
    /// 别名最大长度（Unicode 码点数）。
    public static let maxLength = 36

    /// 计算别名展示：个人别名优先于默认别名，都没有时回退「使用产品名」。
    public static func display(
        personalAlias: String?,
        defaultAlias: String?
    ) -> ProductAliasDisplay {
        let personal = normalizedNonEmpty(personalAlias)
        if let personal {
            return ProductAliasDisplay(
                label: "自定义别名：\(personal)",
                name: personal,
                source: .personal,
                sourceLabel: "个人别名",
                title: "自定义别名：\(personal)"
            )
        }
        let fallback = normalizedNonEmpty(defaultAlias)
        if let fallback {
            return ProductAliasDisplay(
                label: "默认别名：\(fallback)",
                name: fallback,
                source: .defaultValue,
                sourceLabel: "默认别名（管理员维护）",
                title: "默认别名：\(fallback)"
            )
        }
        return ProductAliasDisplay(
            label: "自定义别名：使用产品名",
            name: "使用产品名",
            source: .product,
            sourceLabel: "产品名",
            title: "自定义别名：使用产品名"
        )
    }

    /// 计算编辑草稿的唛头实时预览：非空草稿显示自定义别名，否则回退默认别名或产品名。
    public static func draftPreview(
        draft: String,
        defaultAlias: String?,
        productName: String
    ) -> ProductAliasDraftPreview {
        let normalizedDraft = normalize(draft)
        if !normalizedDraft.isEmpty {
            return ProductAliasDraftPreview(
                badgeLabel: "自定义",
                name: normalizedDraft,
                source: .personal
            )
        }
        if let fallback = normalizedNonEmpty(defaultAlias) {
            return ProductAliasDraftPreview(
                badgeLabel: "默认",
                name: fallback,
                source: .defaultValue
            )
        }
        return ProductAliasDraftPreview(
            badgeLabel: "产品名",
            name: productName,
            source: .product
        )
    }

    /// 归一化别名：去首尾空白并把连续空白折叠为单个空格。
    public static func normalize(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        return trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// 校验别名；返回可展示错误文案，nil 表示合法。
    ///
    /// 控制字符和 `×` 必须在归一化前拒绝，否则换行会被折叠为空格而静默通过；
    /// 长度按 Unicode 码点数计算，与 Web `Array.from` 口径一致。
    public static func validationMessage(for value: String) -> String? {
        if value.unicodeScalars.contains(where: { scalar in
            CharacterSet.controlCharacters.contains(scalar) || scalar == "×"
        }) {
            return "别名不能包含换行、控制字符或 ×"
        }
        let normalized = normalize(value)
        if normalized.isEmpty {
            return "请输入别名，或使用“清除个人别名”回退产品名"
        }
        if normalized.unicodeScalars.count > maxLength {
            return "别名最多 \(maxLength) 个字符"
        }
        return nil
    }

    /// 是否允许保存：合法、非空且与当前个人别名（归一化后）不同。
    public static func canSave(draft: String, currentAlias: String?) -> Bool {
        guard validationMessage(for: draft) == nil else {
            return false
        }
        return normalize(draft) != normalize(currentAlias ?? "")
    }

    /// 去除首尾空白后仍有内容的文本。
    public static func normalizedNonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
