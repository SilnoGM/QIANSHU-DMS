import DesignSystem
import SwiftUI

/// 页面卡片入口：委托 DesignSystem 的 26pt 内容卡外观（surface、rim 轮廓光与单层阴影）。
///
/// 页面已有自定义 padding 时使用 `.cardSurface()`；需要直接把内边距包进卡片时使用 `QsContentCard`。
struct CardSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.qsContentCard()
    }
}

extension View {
    /// 应用统一内容卡片外观。
    func cardSurface() -> some View {
        modifier(CardSurfaceModifier())
    }
}
