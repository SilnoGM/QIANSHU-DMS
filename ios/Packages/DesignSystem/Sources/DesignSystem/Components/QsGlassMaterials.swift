import SwiftUI

/// 全局玻璃材质修饰器：统一处理 Liquid Glass 与 Reduce Transparency 回退。
///
/// 正常外观使用系统 `.glassEffect`（不叠加自定义阴影/边框）；开启 Reduce Transparency 时
/// 退回不透明填充与 hair 描边，保证玻璃控件在无障碍设置下仍清晰可辨。
///
/// 调用方必须把修饰器套在真实内容视图或 `Color.clear` 上，不要把未填充的空 Shape
/// （如 `Capsule()`）直接交给玻璃：空 Shape 会按默认前景色（亮色为黑）渲染，把玻璃整体染深。
struct QsGlassShapeModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let fallbackFill: Color
    let tint: Color?
    let interactive: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(fallbackFill, in: shape)
                .overlay {
                    shape.strokeBorder(AppColor.hair, lineWidth: 0.5)
                }
        }
        else {
            content.glassEffect(glass, in: shape)
        }
    }

    /// 按需组合系统 Glass 的 tint 与 interactive 交互反馈。
    private var glass: Glass {
        var glass = Glass.regular
        if let tint {
            glass = glass.tint(tint)
        }
        if interactive {
            glass = glass.interactive()
        }
        return glass
    }
}

extension View {
    /// 将内容包裹为 regular glass 胶囊控制层，自动处理 Reduce Transparency 回退。
    public func qsGlassCapsule(interactive: Bool = false) -> some View {
        modifier(QsGlassShapeModifier(
            shape: Capsule(),
            fallbackFill: AppColor.tile,
            tint: nil,
            interactive: interactive
        ))
    }

    /// 将内容包裹为 regular glass 圆形控制层，自动处理 Reduce Transparency 回退。
    public func qsGlassCircle(interactive: Bool = true) -> some View {
        modifier(QsGlassShapeModifier(
            shape: Circle(),
            fallbackFill: AppColor.tile,
            tint: nil,
            interactive: interactive
        ))
    }
}
