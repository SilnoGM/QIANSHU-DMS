import SwiftUI

/// 64pt 玻璃圆装饰/空态/加载容器：外部规范中唯一允许的“插画”形态。
///
/// 只承载系统图标或 ProgressView，不用于内容卡片内部；开启 Reduce Transparency 时
/// 退回 tile 圆形表面。
public struct QsGlassOrb<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .frame(
                width: AppControlSize.glassOrb,
                height: AppControlSize.glassOrb
            )
            .modifier(QsGlassShapeModifier(
                shape: Circle(),
                fallbackFill: AppColor.tile,
                tint: nil,
                interactive: false
            ))
    }
}
