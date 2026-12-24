import SwiftUI

/// 玻璃胶囊按钮的视觉语义类型。
public enum QsGlassCapsuleStyle: Sendable {
    /// ink 玻璃主操作：深烟墨胶囊 + 白色文字，每屏最多一个。
    case primary
    /// regular glass 次操作：透明玻璃胶囊 + ink 文字。
    case secondary
    /// 危险操作：regular glass 胶囊 + ember 文字/图标。
    case destructive
}

/// 可复用的 Liquid Glass 胶囊按钮，支持加载态、禁用态与 Reduce Transparency 回退。
///
/// 主操作使用外部规范指定的 54pt ink 玻璃胶囊；次操作与危险操作使用 52pt regular glass。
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
        .disabled(isDisabled || isLoading)
        .opacity(isDisabled ? 0.55 : 1)
        .modifier(QsGlassShapeModifier(
            shape: Capsule(),
            fallbackFill: fallbackFill,
            tint: tint,
            interactive: true
        ))
        .accessibilityLabel(isLoading ? "\(title)，正在处理" : title)
    }

    /// 主操作 54pt，其余 52pt。
    private var height: CGFloat {
        style == .primary ? AppControlSize.primaryButtonHeight : AppControlSize.secondaryButtonHeight
    }

    /// 按钮文字与图标的语义字重。
    private var font: Font {
        style == .primary ? AppTypography.button : AppTypography.secondaryButton
    }

    /// 前景色按玻璃语义区分：ink 玻璃固定白字，次操作 ink，危险操作 emberText。
    private var foregroundColor: Color {
        switch style {
        case .primary:
            AppColor.onGlassInk
        case .secondary:
            AppColor.ink
        case .destructive:
            AppColor.emberText
        }
    }

    /// Reduce Transparency 下的不透明回退填充。
    private var fallbackFill: Color {
        switch style {
        case .primary:
            AppColor.glassInkSolid
        case .secondary, .destructive:
            AppColor.tile
        }
    }

    /// 玻璃 tint：主操作烟墨，危险操作带低透明度 ember 提示，次操作保持 clear regular。
    private var tint: Color? {
        switch style {
        case .primary:
            AppColor.glassInk
        case .secondary:
            nil
        case .destructive:
            AppColor.ember.opacity(0.14)
        }
    }
}
