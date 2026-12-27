import DesignSystem
import SwiftUI

/// 多行文本输入框：tile 表面、聚焦品牌绿描边、超限危险红描边与占位文案。
struct MachineViewingTextArea: View {
    let placeholder: String
    @Binding var text: String
    let maxLength: Int
    var minHeight: CGFloat = 96
    var isDisabled: Bool = false

    @FocusState private var isFocused: Bool

    private var exceedsLimit: Bool {
        text.unicodeScalars.count > maxLength
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.titanium2Text)
                    .padding(.horizontal, AppSpacing.md)
                    .padding(.vertical, AppSpacing.md)
                    .allowsHitTesting(false)
            }

            TextEditor(text: $text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .focused($isFocused)
                .disabled(isDisabled)
                .padding(.horizontal, AppSpacing.xs)
                .padding(.vertical, AppSpacing.xs)
                .frame(minHeight: minHeight)
        }
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                .strokeBorder(
                    exceedsLimit ? AppColor.destructive : (isFocused ? AppColor.brand : AppColor.hair),
                    lineWidth: (isFocused || exceedsLimit) ? 1.5 : 1
                )
        }
        .opacity(isDisabled ? 0.55 : 1)
        .accessibilityLabel(placeholder)
    }
}

/// 字段标签 + 右侧字数统计（超限转危险红）。
struct MachineViewingFieldHeader: View {
    let title: String
    let count: Int?
    let maxLength: Int?
    var isRequired: Bool = false

    private var countColor: Color {
        guard let count, let maxLength else {
            return AppColor.titanium2Text
        }
        return count > maxLength ? AppColor.destructive : AppColor.titanium2Text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            HStack(spacing: AppSpacing.xs) {
                Text(title)
                    .font(AppTypography.fieldLabel)
                    .foregroundStyle(AppColor.ink)
                if isRequired {
                    Text("*")
                        .font(AppTypography.fieldLabel)
                        .foregroundStyle(AppColor.destructive)
                        .accessibilityHidden(true)
                }
            }

            Spacer(minLength: 0)

            if let count, let maxLength {
                Text("\(count)/\(maxLength)")
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(countColor)
                    .accessibilityLabel("已输入 \(count) 个字符，最多 \(maxLength) 个")
            }
        }
    }
}
