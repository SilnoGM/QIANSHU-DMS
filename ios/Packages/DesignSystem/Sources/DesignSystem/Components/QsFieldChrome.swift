import SwiftUI

/// 表单字段共用外壳：标签、输入区域、错误或辅助说明的纵向排列。
struct QsFieldChrome<Content: View>: View {
    let label: String
    let labelSystemImage: String?
    let helperText: String?
    let errorMessage: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                if let labelSystemImage {
                    Image(systemName: labelSystemImage)
                        // 字段图标固定 15pt，与外部规范图标槽一致；避免最大辅助字号下挤压标签文字。
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(AppColor.titanium)
                        .accessibilityHidden(true)
                }

                Text(label)
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.titanium)
            }

            content()

            if let errorMessage, !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                QsInlineError(errorMessage)
            }
            else if let helperText, !helperText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(helperText)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// 输入容器统一 12pt 内嵌 tile 表面与聚焦/错误反馈；组件内部复用，避免每个字段重复写样式。
struct QsFieldSurfaceModifier: ViewModifier {
    let isFocused: Bool
    let hasError: Bool
    let isDisabled: Bool

    func body(content: Content) -> some View {
        let borderColor: Color = hasError
            ? AppColor.destructive
            : (isFocused ? AppColor.brand : AppColor.hair)

        content
            .padding(.horizontal, AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
            .background(
                AppColor.tile,
                in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isFocused || hasError ? 1.5 : 1)
            }
            .opacity(isDisabled ? 0.55 : 1)
    }
}

extension View {
    func qsFieldSurface(isFocused: Bool, hasError: Bool, isDisabled: Bool) -> some View {
        modifier(QsFieldSurfaceModifier(
            isFocused: isFocused,
            hasError: hasError,
            isDisabled: isDisabled
        ))
    }
}
