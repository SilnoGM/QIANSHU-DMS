import SwiftUI

/// 账号/设置页标准行：标题、可选副标题、右侧值与操作箭头。
///
/// 提供 `action` 时整行可点击并保证 44pt 最小高度；无 `action` 时作为只读信息行。
public struct QsSettingsRow: View {
    private let title: String
    private let subtitle: String?
    private let value: String?
    private let systemImage: String?
    private let iconTint: Color
    private let isDisabled: Bool
    private let action: (() -> Void)?

    public init(
        _ title: String,
        subtitle: String? = nil,
        value: String? = nil,
        systemImage: String? = nil,
        iconTint: Color = AppColor.textSecondary,
        isDisabled: Bool = false,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.systemImage = systemImage
        self.iconTint = iconTint
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    rowContent
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
            }
            else {
                rowContent
            }
        }
        .opacity(isDisabled ? 0.55 : 1)
    }

    private var rowContent: some View {
        HStack(spacing: AppSpacing.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(AppTypography.body)
                    .foregroundStyle(iconTint)
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.textPrimary)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            if let value, !value.isEmpty {
                Text(value)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
                    .multilineTextAlignment(.trailing)
            }

            if action != nil {
                Image(systemName: "chevron.right")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: AppControlSize.compactHeight)
        .padding(.vertical, AppSpacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
