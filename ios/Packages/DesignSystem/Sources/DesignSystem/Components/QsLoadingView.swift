import SwiftUI

/// 页面级加载状态：64pt 玻璃圆进度 + 明确文案，避免出现空白页。
public struct QsLoadingView: View {
    private let message: String

    public init(_ message: String = "正在加载…") {
        self.message = message
    }

    public var body: some View {
        VStack(spacing: AppSpacing.lg) {
            QsGlassOrb {
                ProgressView()
                    .controlSize(.regular)
                    .tint(AppColor.brand)
                    .accessibilityHidden(true)
            }

            Text(message)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(AppSpacing.xl)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
    }
}
