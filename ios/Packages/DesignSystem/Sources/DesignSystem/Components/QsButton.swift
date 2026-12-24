import SwiftUI

/// 按钮视觉语义类型；映射到 `QsGlassCapsuleButton` 的玻璃胶囊风格。
public enum QsButtonKind: Sendable {
    case primary
    case secondary
    case destructive
}

/// 千树 DMS 通用操作按钮封装，保持既有调用方式并内部使用玻璃胶囊实现。
///
/// 业务页面应优先使用 `QsPrimaryButton` / `QsSecondaryButton` / `QsDestructiveButton`；
/// 本类型保留给需要按 `QsButtonKind` 动态选择语义的内部场景。
public struct QsButton: View {
    private let title: String
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let kind: QsButtonKind
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        kind: QsButtonKind = .primary,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.kind = kind
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsGlassCapsuleButton(
            title,
            systemImage: systemImage,
            trailingSystemImage: trailingSystemImage,
            style: style,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }

    /// 将旧按钮语义映射到玻璃胶囊风格。
    private var style: QsGlassCapsuleStyle {
        switch kind {
        case .primary:
            .primary
        case .secondary:
            .secondary
        case .destructive:
            .destructive
        }
    }
}

/// ink 玻璃主操作胶囊；每屏只保留一个视觉主按钮。
public struct QsPrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsGlassCapsuleButton(
            title,
            systemImage: systemImage,
            trailingSystemImage: trailingSystemImage,
            style: .primary,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}

/// regular glass 次级操作胶囊。
public struct QsSecondaryButton: View {
    private let title: String
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsGlassCapsuleButton(
            title,
            systemImage: systemImage,
            trailingSystemImage: trailingSystemImage,
            style: .secondary,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}

/// ember 语义危险操作胶囊，用于退出全部登录等需要确认的动作。
public struct QsDestructiveButton: View {
    private let title: String
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsGlassCapsuleButton(
            title,
            systemImage: systemImage,
            trailingSystemImage: trailingSystemImage,
            style: .destructive,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}
