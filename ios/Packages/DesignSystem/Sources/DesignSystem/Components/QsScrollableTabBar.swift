import SwiftUI

/// 横向滚动 Tabs 的单个选项。
public struct QsScrollableTabOption<Value: Hashable>: Identifiable {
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

/// 横向滚动 Liquid Glass Tabs：regular glass 轨道 + 实心品牌绿选中胶囊。
///
/// 用于 4 项及以上的横向切换（如业务页工作台）；2–3 项由调用方使用 `QsSegmentedCapsule`
/// 保持等分布局。轨道高 40pt、命中区高 44pt；选中胶囊使用 `matchedGeometryEffect` 在选项间
/// 弹簧滑动（与底部导航壳一致），同时自动滚动到轨道中心；开启 Reduce Motion 时直接切换/定位。
public struct QsScrollableTabBar<Value: Hashable>: View {
    private let options: [QsScrollableTabOption<Value>]
    @Binding private var selection: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    public init(
        options: [QsScrollableTabOption<Value>],
        selection: Binding<Value>
    ) {
        self.options = options
        self._selection = selection
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ZStack {
                // 用透明内容承载玻璃轨道；空 Capsule() 形状会按黑色前景渲染并把轨道染深。
                Color.clear
                    .frame(height: AppControlSize.segmentHeight)
                    .modifier(QsGlassShapeModifier(
                        shape: Capsule(),
                        fallbackFill: AppColor.tile,
                        tint: nil,
                        interactive: false
                    ))

                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(options) { option in
                            tabButton(option)
                        }
                    }
                    // 内边距需大于轨道胶囊端部圆弧带来的裁切，避免首尾选中胶囊被削角。
                    .padding(.horizontal, AppSpacing.sm)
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

    private func tabButton(_ option: QsScrollableTabOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            select(option.value)
        } label: {
            Text(option.title)
                .font(AppTypography.secondary.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AppColor.onBrand : AppColor.titanium)
                .lineLimit(1)
                .padding(.horizontal, AppSpacing.lg)
                .frame(height: AppControlSize.segmentHeight - 8)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(AppColor.brand)
                            .matchedGeometryEffect(id: "scrollableTabSelection", in: selectionNamespace)
                    }
                }
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// 与底部导航一致的弹簧切换；Reduce Motion 时直接切换避免滑动动画。
    private func select(_ value: Value) {
        guard !reduceMotion else {
            selection = value
            return
        }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            selection = value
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
