import DesignSystem
import SwiftUI

/// 紧凑型自适应高度底部抽屉骨架：顶部指示条 + 可滚动内容 + 吸底操作栏。
///
/// 高度按内容测量并限制内容区上限；键盘弹出时内容区可滚动、操作栏保持可见；
/// 统一隐藏系统 grabber，使用 `QsSheetGrabber` 与 `QsSheetFooterBackdrop`。
struct MachineViewingAdaptiveSheet<Content: View, Footer: View>: View {
    private let maxContentHeight: CGFloat
    private let maxSheetHeight: CGFloat
    private let content: Content
    private let footer: Footer

    @State private var contentHeight: CGFloat = 320
    @State private var footerHeight: CGFloat = 76

    init(
        maxContentHeight: CGFloat = 520,
        maxSheetHeight: CGFloat = 720,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.maxContentHeight = maxContentHeight
        self.maxSheetHeight = maxSheetHeight
        self.content = content()
        self.footer = footer()
    }

    private var visibleContentHeight: CGFloat {
        min(max(contentHeight, 1), maxContentHeight)
    }

    private var sheetHeight: CGFloat {
        min(visibleContentHeight + footerHeight + QsSheetGrabber.occupiedHeight, maxSheetHeight)
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                QsSheetGrabber()

                ScrollView {
                    content
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newValue in
                            if abs(newValue - contentHeight) > 0.5 {
                                contentHeight = newValue
                            }
                        }
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .frame(height: visibleContentHeight)

                footer
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newValue in
                        if abs(newValue - footerHeight) > 0.5 {
                            footerHeight = newValue
                        }
                    }
            }
        }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.hidden)
    }
}

/// 紧凑抽屉固定头部：居中/左对齐标题 + 副标题 + 右侧关闭玻璃圆。
struct MachineViewingSheetHeader: View {
    let title: String
    let subtitle: String?
    let isCloseDisabled: Bool
    let onClose: () -> Void

    init(
        title: String,
        subtitle: String? = nil,
        isCloseDisabled: Bool = false,
        onClose: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isCloseDisabled = isCloseDisabled
        self.onClose = onClose
    }

    var body: some View {
        HStack(alignment: .center, spacing: AppSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTypography.pageTitle)
                    .foregroundStyle(AppColor.ink)
                    .accessibilityAddTraits(.isHeader)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }

            Spacer(minLength: 0)

            QsGlassIconButton(
                systemImage: "xmark",
                accessibilityLabel: "关闭",
                isDisabled: isCloseDisabled,
                action: onClose
            )
        }
    }
}

/// 紧凑抽屉底部操作栏：35% 取消/重置 + 65% 主操作。
struct MachineViewingCompactFooter<Leading: View, Trailing: View>: View {
    private let leading: Leading
    private let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(AppColor.hair)

            GeometryReader { proxy in
                let leadingWidth = max((proxy.size.width - AppSpacing.sm) * 0.35, 0)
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
        .background { QsSheetFooterBackdrop() }
    }
}
