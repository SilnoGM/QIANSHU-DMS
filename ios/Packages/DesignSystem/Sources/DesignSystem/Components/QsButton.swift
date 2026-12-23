import SwiftUI

/// 按钮视觉语义类型。
public enum QsButtonKind: Sendable {
    case primary
    case secondary
    case destructive
}

/// 千树 DMS 通用操作按钮，支持加载态、禁用态与统一触控高度。
///
/// 加载中会同时禁用按钮与阻止重复提交；业务页面应优先使用 `QsPrimaryButton` 等语义封装。
public struct QsButton: View {
    private let title: String
    private let systemImage: String?
    private let kind: QsButtonKind
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        kind: QsButtonKind = .primary,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.kind = kind
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: AppSpacing.sm) {
                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .tint(foregroundColor)
                        .accessibilityHidden(true)
                }
                else if let systemImage {
                    Image(systemName: systemImage)
                        .font(AppTypography.button)
                        .accessibilityHidden(true)
                }

                Text(title)
                    .font(font)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.primaryButtonHeight)
            .padding(.horizontal, AppSpacing.lg)
            .background(
                backgroundColor,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                if let borderColor {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(borderColor, lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isLoading)
        .opacity(isDisabled ? 0.55 : 1)
        .accessibilityLabel(isLoading ? "\(title)，正在处理" : title)
    }

    private var font: Font {
        switch kind {
        case .primary:
            AppTypography.button
        case .secondary, .destructive:
            AppTypography.secondaryButton
        }
    }

    private var foregroundColor: Color {
        switch kind {
        case .primary:
            AppColor.onBrand
        case .secondary:
            AppColor.textPrimary
        case .destructive:
            AppColor.error
        }
    }

    private var backgroundColor: Color {
        switch kind {
        case .primary:
            AppColor.brand
        case .secondary:
            AppColor.surface
        case .destructive:
            AppColor.error.opacity(0.12)
        }
    }

    private var borderColor: Color? {
        switch kind {
        case .primary:
            nil
        case .secondary:
            AppColor.separator
        case .destructive:
            AppColor.error.opacity(0.35)
        }
    }
}

/// 全宽主操作按钮；每屏只保留一个视觉主按钮。
public struct QsPrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsButton(
            title,
            systemImage: systemImage,
            kind: .primary,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}

/// 次级操作按钮。
public struct QsSecondaryButton: View {
    private let title: String
    private let systemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsButton(
            title,
            systemImage: systemImage,
            kind: .secondary,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}

/// 危险操作按钮，用于退出全部登录等需要确认的动作。
public struct QsDestructiveButton: View {
    private let title: String
    private let systemImage: String?
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        QsButton(
            title,
            systemImage: systemImage,
            kind: .destructive,
            isLoading: isLoading,
            isDisabled: isDisabled,
            action: action
        )
    }
}
