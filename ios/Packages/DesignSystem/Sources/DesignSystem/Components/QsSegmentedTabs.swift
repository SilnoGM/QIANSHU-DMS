import SwiftUI

/// 分段/标签切换的布局模式。
public enum QsSegmentedTabsLayout: Sendable {
    /// 等分铺满轨道：适合 2–3 个短选项（如评论排序、2–3 个工作台）。
    case equalWidth
    /// 内容宽度横向滚动且选中项自动居中：适合 4 个及以上选项（如工作台 Tabs）。
    case scrollable
}

/// 分段/标签选中态视觉风格。
public enum QsSegmentedTabsStyle: Sendable {
    /// 既有风格：surface 轨道 + 品牌绿实心选中胶囊（白字），用于工作台 Tabs、评论排序等。
    case brand
    /// 轻量风格：浅灰轨道 + 白色浮起选中胶囊 + 品牌绿文字，贴近 iOS 原生分段控件。
    case light
}

/// 分段 Tabs 的单个选项。
public struct QsSegmentedTabOption<Value: Hashable>: Identifiable {
    public let title: String
    public let value: Value

    public var id: Value {
        value
    }

    public init(title: String, value: Value) {
        self.title = title
        self.value = value
    }
}

/// 统一的 40pt 分段/标签切换组件。
///
/// 使用 surface 胶囊轨道 + hairline 描边，不加玻璃材质与阴影（避免系统玻璃阴影比内容卡更重）；
/// 同一套实心品牌绿选中胶囊、44pt 命中区与 `matchedGeometryEffect` 滑动动画；选中动画由
/// `.animation(_:value: selection)` 隐式驱动（同步/异步更新绑定值都会滑动，与底部导航弹簧参数
/// 一致），Reduce Motion 时直接切换且不滚动。通过 `layout` 显式选择等分铺满（2–3 项）或
/// 内容宽度横向滚动（4 项及以上），不自动猜测布局；旧组件 `QsSegmentedCapsule` /
/// `QsScrollableTabBar` 仅为薄封装。
public struct QsSegmentedTabs<Value: Hashable>: View {
    private let options: [QsSegmentedTabOption<Value>]
    @Binding private var selection: Value
    private let layout: QsSegmentedTabsLayout
    private let style: QsSegmentedTabsStyle
    private let isDisabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    public init(
        options: [QsSegmentedTabOption<Value>],
        selection: Binding<Value>,
        layout: QsSegmentedTabsLayout,
        style: QsSegmentedTabsStyle = .brand,
        isDisabled: Bool = false
    ) {
        self.options = options
        self._selection = selection
        self.layout = layout
        self.style = style
        self.isDisabled = isDisabled
    }

    public var body: some View {
        Group {
            switch layout {
            case .equalWidth:
                equalWidthLayout
            case .scrollable:
                scrollableLayout
            }
        }
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.55 : 1)
    }

    /// 非玻璃轨道：不产生系统玻璃阴影；轻量风格使用浅灰轨道衬托白色滑块。
    private var trackBackground: some View {
        Capsule()
            .fill(style == .brand ? AppColor.surface : AppColor.titanium2.opacity(0.18))
            .frame(maxWidth: .infinity)
            .frame(height: AppControlSize.segmentHeight)
            .overlay {
                Capsule()
                    .strokeBorder(AppColor.hair, lineWidth: 0.5)
            }
    }

    /// 等分铺满模式：无滚动，每个选项均分轨道宽度。
    private var equalWidthLayout: some View {
        ZStack {
            trackBackground

            HStack(spacing: 0) {
                ForEach(options) { option in
                    tabButton(option)
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
        // 隐式动画跟随绑定值变化，确保异步 Model 更新（如评论区排序）也能滑动。
        .animation(reduceMotion ? nil : selectionSpring, value: selection)
    }

    /// 横向滚动模式：选项按内容宽度排列，选中项自动滚到轨道中心。
    private var scrollableLayout: some View {
        ScrollViewReader { proxy in
            ZStack {
                trackBackground

                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(options) { option in
                            tabButton(option)
                        }
                    }
                    // 内边距需大于轨道胶囊端部圆弧带来的裁切，避免首尾选中胶囊被削角。
                    .padding(.horizontal, AppSpacing.sm)
                    .animation(reduceMotion ? nil : selectionSpring, value: selection)
                }
                .scrollIndicators(.hidden)
                .frame(height: AppControlSize.minimumTouchTarget)
                .clipShape(Capsule())
            }
            .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
            .onAppear {
                scrollToSelection(proxy: proxy, animated: false)
            }
            .onChange(of: selection) { _, _ in
                scrollToSelection(proxy: proxy, animated: !reduceMotion)
            }
        }
    }

    /// 与底部导航一致的弹簧参数。
    private var selectionSpring: Animation {
        .spring(response: 0.32, dampingFraction: 0.82)
    }

    private func tabButton(_ option: QsSegmentedTabOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            selection = option.value
        } label: {
            tabLabel(option, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func tabLabel(_ option: QsSegmentedTabOption<Value>, isSelected: Bool) -> some View {
        switch layout {
        case .equalWidth:
            tabTitle(option, isSelected: isSelected)
                .font(AppTypography.secondary.weight(equalWidthWeight(isSelected: isSelected)))
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.segmentHeight - 8)
                .background { selectionCapsule(isSelected: isSelected) }
                .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
        case .scrollable:
            tabTitle(option, isSelected: isSelected)
                .font(AppTypography.secondary.weight(isSelected ? .semibold : .medium))
                .padding(.horizontal, AppSpacing.lg)
                .frame(height: AppControlSize.segmentHeight - 8)
                .background { selectionCapsule(isSelected: isSelected) }
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
        }
    }

    /// 等分模式下品牌风格保持统一 semibold；轻量风格让未选中项更轻，接近原生分段控件。
    private func equalWidthWeight(isSelected: Bool) -> Font.Weight {
        switch style {
        case .brand:
            .semibold
        case .light:
            isSelected ? .semibold : .medium
        }
    }

    private func tabTitle(_ option: QsSegmentedTabOption<Value>, isSelected: Bool) -> some View {
        Text(option.title)
            .foregroundStyle(tabTitleColor(isSelected: isSelected))
            .lineLimit(1)
    }

    private func tabTitleColor(isSelected: Bool) -> Color {
        if isSelected {
            return style == .brand ? AppColor.onBrand : AppColor.brand
        }
        return AppColor.titanium
    }

    @ViewBuilder
    private func selectionCapsule(isSelected: Bool) -> some View {
        if isSelected {
            switch style {
            case .brand:
                Capsule()
                    .fill(AppColor.brand)
                    .matchedGeometryEffect(id: "qsSegmentedTabsSelection", in: selectionNamespace)
            case .light:
                Capsule()
                    .fill(AppColor.surface)
                    .overlay {
                        Capsule()
                            .strokeBorder(AppColor.hair, lineWidth: 0.5)
                    }
                    .shadow(color: AppColor.cardShadow, radius: 3, x: 0, y: 1)
                    .matchedGeometryEffect(id: "qsSegmentedTabsSelection", in: selectionNamespace)
            }
        }
    }

    private func scrollToSelection(proxy: ScrollViewProxy, animated: Bool) {
        let scroll = {
            proxy.scrollTo(selection, anchor: .center)
        }
        if animated {
            withAnimation(.easeInOut(duration: 0.2), scroll)
        }
        else {
            scroll()
        }
    }
}
