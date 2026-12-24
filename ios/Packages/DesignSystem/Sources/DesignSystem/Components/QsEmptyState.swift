import SwiftUI

/// 空状态视图：64pt 玻璃圆图标 + 标题 + 说明 + 可选 ink 玻璃主操作。
///
/// 仅用于没有数据时，不替代加载失败等错误态；应直接置于 air mesh 背景上，
/// 不包在内容卡片内（玻璃不进入内容卡片）。
public struct QsEmptyState: View {
    private let title: String
    private let message: String?
    private let systemImage: String
    private let actionTitle: String?
    private let action: (() -> Void)?

    public init(
        title: String,
        message: String? = nil,
        systemImage: String = "tray",
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) {
        self.title = title
        self.message = message
        self.systemImage = systemImage
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: AppSpacing.lg) {
            QsGlassOrb {
                Image(systemName: systemImage)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(AppColor.brand)
            }
            .accessibilityHidden(true)

            Text(title)
                .font(AppTypography.pageTitle)
                .foregroundStyle(AppColor.ink)
                .multilineTextAlignment(.center)

            if let message, !message.isEmpty {
                Text(message)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.titanium)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let actionTitle, let action {
                QsPrimaryButton(actionTitle, action: action)
                    .frame(maxWidth: 240)
                    .padding(.top, AppSpacing.xs)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(AppSpacing.xl)
        .accessibilityElement(children: .contain)
    }
}
