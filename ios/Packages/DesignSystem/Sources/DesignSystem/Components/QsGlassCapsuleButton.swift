import SwiftUI

/// 胶囊按钮的视觉语义类型。
public enum QsGlassCapsuleStyle: Sendable {
    /// 品牌绿主操作：54pt 品牌绿实心胶囊 + onBrand 文字，每屏最多一个。
    case primary
    /// regular glass 次操作：透明玻璃胶囊 + ink 文字。
    case secondary
    /// Web 危险红操作：52pt 实心胶囊 + 白色文字，对齐 Web `bg-destructive`。
    case destructive
}

/// 可复用的胶囊按钮，支持加载态、禁用态与 Reduce Transparency 回退。
///
/// 主操作使用品牌绿实心胶囊（亮色 `#008236` 白字 / 暗色 `#30D158` 黑字），
/// 次操作使用 regular glass 胶囊，危险操作使用 Web 危险红（暗色对齐 `bg-destructive/60`）。
/// 加载时同时禁用按钮并阻止重复提交，业务页面应优先使用 `QsPrimaryButton` 等语义封装。
public struct QsGlassCapsuleButton: View {
    private let title: String
    private let systemImage: String?
    private let trailingSystemImage: String?
    private let style: QsGlassCapsuleStyle
    private let isLoading: Bool
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        _ title: String,
        systemImage: String? = nil,
        trailingSystemImage: String? = nil,
        style: QsGlassCapsuleStyle = .primary,
        isLoading: Bool = false,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.trailingSystemImage = trailingSystemImage
        self.style = style
        self.isLoading = isLoading
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        styledButton
            .disabled(isDisabled || isLoading)
            .opacity(isDisabled && !usesNeutralDisabledStyle ? 0.55 : 1)
            .accessibilityLabel(isLoading ? "\(title)，正在处理" : title)
    }

    /// 主按钮未在加载的禁用态改为中性浅灰，避免半透明绿色对比度不足。
    private var usesNeutralDisabledStyle: Bool {
        style == .primary && isDisabled && !isLoading
    }

    /// 主操作与危险操作为实心语义填充，次操作保持 regular glass。
    @ViewBuilder
    private var styledButton: some View {
        if style == .secondary {
            buttonContent
                .modifier(QsGlassShapeModifier(
                    shape: Capsule(),
                    fallbackFill: AppColor.tile,
                    tint: nil,
                    interactive: true
                ))
        }
        else {
            buttonContent
                .background(fillColor, in: Capsule())
        }
    }

    private var buttonContent: some View {
        Button(action: action) {
            ZStack {
                HStack(spacing: AppSpacing.sm) {
                    if isLoading {
                        ProgressView()
                            .controlSize(.small)
                            .tint(foregroundColor)
                            .accessibilityHidden(true)
                    }
                    else if let systemImage {
                        Image(systemName: systemImage)
                            .font(font)
                            .accessibilityHidden(true)
                    }

                    Text(title)
                        .font(font)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                if let trailingSystemImage, !isLoading {
                    HStack {
                        Spacer(minLength: 0)

                        Image(systemName: trailingSystemImage)
                            .font(font)
                            .accessibilityHidden(true)
                    }
                }
            }
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, AppSpacing.lg)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    /// 主操作 54pt，其余 52pt。
    private var height: CGFloat {
        style == .primary ? AppControlSize.primaryButtonHeight : AppControlSize.secondaryButtonHeight
    }

    /// 按钮文字与图标的语义字重。
    private var font: Font {
        style == .primary ? AppTypography.button : AppTypography.secondaryButton
    }

    /// 前景色按语义区分：品牌绿主操作 onBrand，次操作 ink，危险操作白色；主按钮禁用转中性灰。
    private var foregroundColor: Color {
        if usesNeutralDisabledStyle {
            return AppColor.titanium2Text
        }
        return switch style {
        case .primary:
            AppColor.onBrand
        case .secondary:
            AppColor.ink
        case .destructive:
            AppColor.onDestructive
        }
    }

    /// 实心填充色：主操作品牌绿（禁用转浅灰），危险操作 Web 危险红；次操作不使用。
    private var fillColor: Color {
        if usesNeutralDisabledStyle {
            return AppColor.titanium2.opacity(0.18)
        }
        return switch style {
        case .primary:
            AppColor.brand
        case .secondary:
            AppColor.tile
        case .destructive:
            AppColor.destructiveButtonFill
        }
    }
}
