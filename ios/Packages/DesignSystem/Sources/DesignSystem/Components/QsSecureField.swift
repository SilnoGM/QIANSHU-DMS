import SwiftUI
import UIKit

/// 密码安全输入字段：隐藏/显示切换、密码自动填充与错误提示。
///
/// 默认隐藏输入；切换按钮保持 44pt 命中区域并为 VoiceOver 提供明确名称。
/// 传入 `focus` 时由页面统一管理焦点，用于字段串联与报错后聚焦首个错误字段。
public struct QsSecureField: View {
    private let label: String
    @Binding private var text: String
    private let placeholder: String
    private let labelSystemImage: String?
    private let leadingSystemImage: String?
    private let helperText: String?
    private let errorMessage: String?
    private let isDisabled: Bool
    private let textContentType: UITextContentType
    private let submitLabel: SubmitLabel
    private let focus: FocusState<Bool>.Binding?
    private let onSubmit: (() -> Void)?
    @State private var isRevealed = false
    @FocusState private var internalIsFocused: Bool

    public init(
        _ label: String,
        text: Binding<String>,
        placeholder: String = "",
        labelSystemImage: String? = nil,
        leadingSystemImage: String? = nil,
        helperText: String? = nil,
        errorMessage: String? = nil,
        isDisabled: Bool = false,
        textContentType: UITextContentType = .password,
        submitLabel: SubmitLabel = .done,
        focus: FocusState<Bool>.Binding? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.label = label
        self._text = text
        self.placeholder = placeholder
        self.labelSystemImage = labelSystemImage
        self.leadingSystemImage = leadingSystemImage
        self.helperText = helperText
        self.errorMessage = errorMessage
        self.isDisabled = isDisabled
        self.textContentType = textContentType
        self.submitLabel = submitLabel
        self.focus = focus
        self.onSubmit = onSubmit
    }

    public var body: some View {
        QsFieldChrome(
            label: label,
            labelSystemImage: labelSystemImage,
            helperText: helperText,
            errorMessage: errorMessage
        ) {
            HStack(spacing: 0) {
                if let leadingSystemImage {
                    Image(systemName: leadingSystemImage)
                        // 输入框前置图标固定 17pt，避免最大辅助字号下撑开或遮挡输入文字。
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(AppColor.titanium2Text)
                        .padding(.trailing, AppSpacing.sm)
                        .accessibilityHidden(true)
                }

                Group {
                    if isRevealed {
                        TextField(placeholder, text: $text)
                    }
                    else {
                        SecureField(placeholder, text: $text)
                    }
                }
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(textContentType)
                .submitLabel(submitLabel)
                .focused(focusBinding)
                .disabled(isDisabled)
                .onSubmit {
                    onSubmit?()
                }
                .accessibilityLabel(label)
                .accessibilityValue(text)
                .accessibilityHint(accessibilityHint)

                Button {
                    isRevealed.toggle()
                    if !isDisabled {
                        focusBinding.wrappedValue = true
                    }
                }
                label: {
                    Image(systemName: isRevealed ? "eye.slash" : "eye")
                        // 显隐图标固定 17pt，保持在 44pt 触控区内不侵入输入区域。
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(AppColor.titanium)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isDisabled)
                .accessibilityLabel(isRevealed ? "隐藏密码" : "显示密码")
            }
            .qsFieldSurface(
                isFocused: isFocused,
                hasError: hasError,
                isDisabled: isDisabled
            )
        }
    }

    private var hasError: Bool {
        guard let errorMessage else { return false }
        return !errorMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isFocused: Bool {
        focus?.wrappedValue ?? internalIsFocused
    }

    private var focusBinding: FocusState<Bool>.Binding {
        focus ?? $internalIsFocused
    }

    private var accessibilityHint: String {
        if hasError, let errorMessage {
            return errorMessage
        }
        return helperText ?? ""
    }
}
