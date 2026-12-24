import CoreKit
import DesignSystem
import SwiftUI

/// 环境标识胶囊：始终同时展示文字，颜色退居 ink/titanium，不再使用品牌色或蓝/橙大色块。
///
/// `.subtle` 用于个人中心与首页资料区（tile 底 + ink 文字）；
/// `.solid` 用于登录页底部（ink 底 + onInk 文字），提高环境辨识度。
struct EnvironmentBadge: View {
    enum Style {
        case subtle
        case solid
    }

    let environment: AppEnvironment
    var style: Style = .subtle

    var body: some View {
        Text("\(environment.displayName)环境")
            .font(AppTypography.caption.weight(.medium))
            .foregroundStyle(style == .solid ? AppColor.onInk : AppColor.ink)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(backgroundColor, in: Capsule())
            .fixedSize()
            .accessibilityLabel("当前环境：\(environment.displayName)环境")
    }

    private var backgroundColor: Color {
        switch style {
        case .subtle:
            AppColor.tile
        case .solid:
            AppColor.ink
        }
    }
}
