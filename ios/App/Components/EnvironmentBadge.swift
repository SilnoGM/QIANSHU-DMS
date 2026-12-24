import CoreKit
import DesignSystem
import SwiftUI

/// 环境标识胶囊：始终同时展示文字与语义色。
///
/// 开发/测试环境使用系统提示色提醒当前连接的并非生产环境，
/// 生产环境保持中性次级文字色，避免把品牌色或状态色误读为业务状态。
struct EnvironmentBadge: View {
    let environment: AppEnvironment

    var body: some View {
        Text("\(environment.displayName)环境")
            .font(AppTypography.caption.weight(.medium))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.xs)
            .background(tintColor.opacity(0.12), in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(tintColor.opacity(0.25), lineWidth: 1)
            }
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

    private var foregroundColor: Color {
        switch environment {
        case .debug:
            AppColor.warning
        case .staging:
            AppColor.info
        case .release:
            AppColor.textSecondary
        }
    }
}
