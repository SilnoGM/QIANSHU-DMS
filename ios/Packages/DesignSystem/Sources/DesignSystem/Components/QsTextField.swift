import SwiftUI
import UIKit

/// 标准文本输入字段：标签、输入框、辅助说明与字段级错误。
///
/// 只负责输入外观与基础无障碍；校验规则、错误文案与提交逻辑由调用方注入。
/// 传入 `focus` 时由页面统一管理焦点，用于「下一步」串联与报错后聚焦首个错误字段。
public struct QsTextField: View {
    private let label: String
    @Binding private var text: String
    private let placeholder: String
    private let labelSystemImage: String?
    private let leadingSystemImage: String?
    private let helperText: String?
    private let errorMessage: String?
    private let isDisabled: Bool
    private let textContentType: UITextContentType?
    private let keyboardType: UIKeyboardType
    private let submitLabel: SubmitLabel
    private let textInputAutocapitalization: TextInputAutocapitalization
    private let focus: FocusState<Bool>.Binding?
    private let onSubmit: (() -> Void)?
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
        textContentType: UITextContentType? = nil,
        keyboardType: UIKeyboardType = .default,
        submitLabel: SubmitLabel = .next,
        textInputAutocapitalization: TextInputAutocapitalization = .never,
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
        self.keyboardType = keyboardType
        self.submitLabel = submitLabel
        self.textInputAutocapitalization = textInputAutocapitalization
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
            HStack(spacing: AppSpacing.sm) {
                if let leadingSystemImage {
                    Image(systemName: leadingSystemImage)
                        // 输入框前置图标固定 17pt，避免最大辅助字号下撑开或遮挡输入文字。
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(AppColor.titanium2Text)
                        .accessibilityHidden(true)
                }

                TextField(placeholder, text: $text)
                    .font(AppTypography.body)
                    .foregroundStyle(AppColor.ink)
                    .textInputAutocapitalization(textInputAutocapitalization)
                    .autocorrectionDisabled()
                    .keyboardType(keyboardType)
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
