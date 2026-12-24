import SwiftUI

/// 账号/设置页标准行：32pt tile 图标槽 + 标题/副标题 + 右侧值与箭头。
///
/// 提供 `action` 时整行可点击并保证 56pt 最小高度；无 `action` 时作为只读信息行。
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
        iconTint: Color = AppColor.brand,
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
                    // 外部规范固定 32pt 图标槽内 15pt glyph；不随 Dynamic Type 放大，避免溢出。
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(iconTint)
                    .frame(
                        width: AppControlSize.iconWell,
                        height: AppControlSize.iconWell
                    )
                    .background(
                        AppColor.tile,
                        in: RoundedRectangle(cornerRadius: AppRadius.iconWell, style: .continuous)
                    )
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: AppSpacing.sm)

            if let value, !value.isEmpty {
                Text(value)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
                    .multilineTextAlignment(.trailing)
            }

            if action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(AppColor.titanium2Text)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: AppControlSize.settingsRowHeight)
        .padding(.vertical, AppSpacing.xs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
