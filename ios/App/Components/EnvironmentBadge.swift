import CoreKit
import DesignSystem
import SwiftUI

/// 环境标识胶囊：始终同时展示文字与语义色。
///
/// `.subtle` 用于个人中心资料卡（浅色底 + 语义色文字）；
/// `.solid` 用于登录页底部（实心语义色 + 填充上的前景色），提高环境辨识度。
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
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(backgroundColor, in: Capsule())
            .fixedSize()
            .accessibilityLabel("当前环境：\(environment.displayName)环境")
    }

    private var tintColor: Color {
        switch environment {
        case .debug:
            AppColor.warning
        case .staging:
            AppColor.info
        case .release:
            AppColor.textSecondary
        }
    }

    private var backgroundColor: Color {
        switch style {
        case .subtle:
            tintColor.opacity(0.14)
        case .solid:
            tintColor
        }
    }

    private var foregroundColor: Color {
        switch style {
        case .subtle:
            tintColor
        case .solid:
            // 实心胶囊使用与品牌填充一致的前景色，亮暗模式都与系统语义色保持对比。
            AppColor.onBrand
        }
    }
}
