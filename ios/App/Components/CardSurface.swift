import DesignSystem
import SwiftUI

/// 通用卡片表面：统一表面色、轻描边与低透明度阴影。
///
/// 用于登录表单卡片、个人中心资料卡与设置分组卡，避免各页面重复维护圆角与描边参数。
struct CardSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                AppColor.groupedSurface,
                in: RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(AppColor.separator.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: AppColor.cardShadow, radius: 18, x: 0, y: 8)
    }
}

extension View {
    /// 应用统一卡片外观。
    func cardSurface() -> some View {
        modifier(CardSurfaceModifier())
    }
}
