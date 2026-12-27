import SwiftUI

/// 分段胶囊的单个选项。
public struct QsSegmentedOption<Value: Hashable>: Identifiable {
    public let title: String
    public let value: Value

    public var id: Value { value }

    public init(title: String, value: Value) {
        self.title = title
        self.value = value
    }
}

/// 40pt Liquid Glass 分段胶囊：regular glass 轨道 + 实心品牌绿选中胶囊。
///
/// 选中项不嵌套第二层玻璃；未选中文字使用 titanium，选中项使用品牌绿底 + onBrand 文字。
/// 选中胶囊使用 `matchedGeometryEffect` 在选项间弹簧滑动（与底部导航壳一致），
/// 开启 Reduce Motion 时直接切换不做动画。视觉轨道保持 40pt，但按钮命中区扩展到
/// 44pt 最小触控高度（上下各 2pt 透明扩展）。
/// 选项过多时请由调用方评估可读性，避免在 40pt 轨道内塞入过长文本。
public struct QsSegmentedCapsule<Value: Hashable>: View {
    private let options: [QsSegmentedOption<Value>]
    @Binding private var selection: Value
    private let isDisabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selectionNamespace

    public init(
        options: [QsSegmentedOption<Value>],
        selection: Binding<Value>,
        isDisabled: Bool = false
    ) {
        self.options = options
        self._selection = selection
        self.isDisabled = isDisabled
    }

    public var body: some View {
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

            HStack(spacing: 0) {
                ForEach(options) { option in
                    segmentButton(option)
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.55 : 1)
    }

    private func segmentButton(_ option: QsSegmentedOption<Value>) -> some View {
        let isSelected = option.value == selection
        return Button {
            select(option.value)
        } label: {
            Text(option.title)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(isSelected ? AppColor.onBrand : AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: AppControlSize.segmentHeight - 8)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(AppColor.brand)
                            .matchedGeometryEffect(id: "segmentedCapsuleSelection", in: selectionNamespace)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: AppControlSize.minimumTouchTarget)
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
}
