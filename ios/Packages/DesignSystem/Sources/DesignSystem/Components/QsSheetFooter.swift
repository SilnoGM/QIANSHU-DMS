import SwiftUI

/// 抽屉固定底部容器：操作内容 + `QsSheetFooterBackdrop` 柔和渐隐背景，不绘制分割线。
///
/// 所有带吸底操作栏的 `.sheet` 抽屉统一使用，靠渐隐背景与留白区分内容区。
public struct QsSheetFooterBar<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background { QsSheetFooterBackdrop() }
    }
}

/// 抽屉底部双操作栏：左侧占 `leadingFraction`（默认 35%），右侧占余量，统一吸底与间距。
public struct QsSheetFooter<Leading: View, Trailing: View>: View {
    private let leadingFraction: CGFloat
    private let leading: Leading
    private let trailing: Trailing

    public init(
        leadingFraction: CGFloat = 0.35,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leadingFraction = leadingFraction
        self.leading = leading()
        self.trailing = trailing()
    }

    public var body: some View {
        QsSheetFooterBar {
            GeometryReader { proxy in
                let leadingWidth = max((proxy.size.width - AppSpacing.sm) * leadingFraction, 0)
                HStack(spacing: AppSpacing.sm) {
                    leading
                        .frame(width: leadingWidth)

                    trailing
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: AppControlSize.primaryButtonHeight)
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.sm)
        }
    }
}
