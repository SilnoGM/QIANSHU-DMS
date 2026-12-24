import CoreKit
import DesignSystem
import SwiftUI

/// 环境标识胶囊：对齐 Web 状态标签色调——开发=琥珀、测试=天蓝、生产=品牌绿。
///
/// `.subtle` 用于个人中心与首页资料区（Web 同款 10% wash + 35% 描边标签）；
/// `.solid` 用于登录页底部（实心语义色 + 高对比前景），提高环境辨识度。
struct EnvironmentBadge: View {
    enum Style {
        case subtle
        case solid
    }

    let environment: AppEnvironment
    var style: Style = .subtle

    var body: some View {
        switch style {
        case .subtle:
            QsStatusTag(title, tone: tone)
        case .solid:
            solidBadge
        }
    }

    private var title: String {
        "\(environment.displayName)环境"
    }

    private var tone: QsStatusTagTone {
        switch environment {
        case .debug:
            .warning
        case .staging:
            .info
        case .release:
            .success
        }
    }

    private var solidBadge: some View {
        Text(title)
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(solidForeground)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(solidBackground, in: Capsule())
            .fixedSize()
            .accessibilityLabel("当前环境：\(title)")
    }

    /// 实心环境胶囊背景对齐 Web 语义色：琥珀/天蓝/品牌绿。
    private var solidBackground: Color {
        switch environment {
        case .debug:
            AppColor.warningFill
        case .staging:
            AppColor.infoFill
        case .release:
            AppColor.brand
        }
    }

    /// 实心环境胶囊前景：品牌绿用 onBrand，琥珀与天蓝填充使用深色前景。
    private var solidForeground: Color {
        switch environment {
        case .debug:
            AppColor.onWarningFill
        case .staging:
            AppColor.onInfoFill
        case .release:
            AppColor.onBrand
        }
    }
}
