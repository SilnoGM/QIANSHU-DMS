import DesignSystem
import SwiftUI

/// 看机预约紧凑型自适应高度底部抽屉骨架：固定指示条 + 固定头部（含底部分割线）+ 可滚动内容 + 吸底操作栏。
///
/// 高度 = 固定头部（含 grabber/标题/分割线）+ 可见内容（上限）+ 底部操作栏；键盘弹出时内容区可滚动、
/// 头部与操作栏保持可见；统一使用 `QsSheetGrabber`、`QsSheetHeader` 与 `QsSheetFooter`。
struct MachineViewingAdaptiveSheet<Content: View, Footer: View>: View {
    private let title: String
    private let subtitle: String?
    private let isCloseDisabled: Bool
    private let maxContentHeight: CGFloat
    private let maxSheetHeight: CGFloat
    private let onClose: () -> Void
    private let content: Content
    private let footer: Footer

    @State private var headerHeight: CGFloat = 110
    @State private var contentHeight: CGFloat = 320
    @State private var footerHeight: CGFloat = 76

    init(
        title: String,
        subtitle: String? = nil,
        isCloseDisabled: Bool = false,
        maxContentHeight: CGFloat = 520,
        maxSheetHeight: CGFloat = 760,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isCloseDisabled = isCloseDisabled
        self.maxContentHeight = maxContentHeight
        self.maxSheetHeight = maxSheetHeight
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    private var visibleContentHeight: CGFloat {
        min(max(contentHeight, 1), maxContentHeight)
    }

    private var sheetHeight: CGFloat {
        min(headerHeight + visibleContentHeight + footerHeight, maxSheetHeight)
    }

    var body: some View {
        ZStack {
            AirBackground()

            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    QsSheetGrabber()
                    QsSheetHeader(
                        title: title,
                        subtitle: subtitle,
                        isCloseDisabled: isCloseDisabled,
                        onClose: onClose
                    )
                }
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { newValue in
                    if abs(newValue - headerHeight) > 0.5 {
                        headerHeight = newValue
                    }
                }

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
