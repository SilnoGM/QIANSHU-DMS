import SwiftUI

/// 搜索输入框：放大镜前置图标 + 占位文字 + 清空按钮，白色胶囊表面与聚焦品牌绿描边。
///
/// 页面级搜索框直接放在 air mesh 背景上，因此不复用表单字段的 tile 内嵌表面
/// （tile 与 air 底色几乎相同会失去轮廓），改为 `surface` 胶囊 + hairline 描边；
/// 焦点可由调用方通过 `focus` 绑定管理，自动聚焦用于弹窗搜索。
public struct QsSearchField: View {
    @Binding private var text: String
    private let placeholder: String
    private let focus: FocusState<Bool>.Binding?
    private let onSubmit: (() -> Void)?
    @FocusState private var internalIsFocused: Bool

    public init(
        _ placeholder: String = "搜索",
        text: Binding<String>,
        focus: FocusState<Bool>.Binding? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.focus = focus
        self.onSubmit = onSubmit
    }

    public var body: some View {
        HStack(spacing: AppSpacing.sm) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityHidden(true)

            TextField(placeholder, text: $text)
                .font(AppTypography.body)
                .foregroundStyle(AppColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused(focusBinding)
                .onSubmit {
                    onSubmit?()
                }
                .accessibilityLabel(placeholder)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(AppColor.titanium2)
                        .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.horizontal, AppSpacing.md)
        .frame(maxWidth: .infinity, minHeight: AppControlSize.inputHeight, alignment: .leading)
        .background(AppColor.surface, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(isFocused ? AppColor.brand : AppColor.hair, lineWidth: isFocused ? 1.5 : 0.75)
        }
        .contentShape(Capsule())
    }

    private var isFocused: Bool {
        focus?.wrappedValue ?? internalIsFocused
    }

    private var focusBinding: FocusState<Bool>.Binding {
        focus ?? $internalIsFocused
    }
}
