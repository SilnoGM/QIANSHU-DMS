import SwiftUI

/// 44pt Liquid Glass 圆形图标按钮，用于顶栏个人中心、返回等玻璃控制层。
///
/// 视觉直径固定 44pt 且保持圆形命中区；必须提供可访问名称，禁用时降低透明度。
/// 相邻多个玻璃图标应放在调用方的 `GlassEffectContainer` 中共享光照。
public struct QsGlassIconButton: View {
    private let systemImage: String
    private let accessibilityLabel: String
    private let isDisabled: Bool
    private let action: () -> Void

    public init(
        systemImage: String,
        accessibilityLabel: String,
        isDisabled: Bool = false,
        action: @escaping () -> Void
    ) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
        self.isDisabled = isDisabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                // 外部规范固定 17pt medium 玻璃图标；不随 Dynamic Type 放大，避免溢出 44pt 圆。
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(AppColor.ink)
                .frame(
                    width: AppControlSize.glassCircle,
                    height: AppControlSize.glassCircle
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
        .modifier(QsGlassShapeModifier(
            shape: Circle(),
            fallbackFill: AppColor.tile,
            tint: nil,
            interactive: true
        ))
        .accessibilityLabel(accessibilityLabel)
    }
}
