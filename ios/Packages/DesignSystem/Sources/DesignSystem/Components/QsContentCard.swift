import SwiftUI

/// 26pt/28pt 连续圆角内容卡片容器：近不透明表面、rim 轮廓光与单层轻阴影。
///
/// 卡片属于内容层，永远不做玻璃；内部 padding 14/20 与内嵌 tile 的 12/16pt 圆角
/// 共同满足 `inner = outer − inset` 的同心几何。
public struct QsContentCard<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let content: Content

    public init(
        padding: CGFloat = AppSpacing.cardPaddingCompact,
        cornerRadius: CGFloat = AppRadius.card,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .qsContentCard(cornerRadius: cornerRadius)
    }
}

/// 内容卡片外观修饰器：surface 填充、rim 渐变描边与 5% 单层阴影。
public struct QsContentCardModifier: ViewModifier {
    private let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = AppRadius.card) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(AppColor.surface, in: shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [AppColor.rimStart, AppColor.rimEnd],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            }
            .shadow(color: AppColor.cardShadow, radius: 18, x: 0, y: 8)
    }
}

extension View {
    /// 应用统一内容卡片外观（不包含内边距，适合页面已有 padding 的场景）。
    public func qsContentCard(cornerRadius: CGFloat = AppRadius.card) -> some View {
        modifier(QsContentCardModifier(cornerRadius: cornerRadius))
    }

    /// 应用卡片内嵌 tile 外观：tile 填充与同心连续圆角。
    public func qsInnerTile(cornerRadius: CGFloat = AppRadius.innerTile) -> some View {
        background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        )
    }
}

/// 卡片内嵌 tile 容器：tile 填充 + 同心圆角，用于统计块、图标槽与分组内容。
public struct QsInnerTile<Content: View>: View {
    private let padding: CGFloat
    private let cornerRadius: CGFloat
    private let content: Content

    public init(
        padding: CGFloat = AppSpacing.md,
        cornerRadius: CGFloat = AppRadius.innerTile,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .qsInnerTile(cornerRadius: cornerRadius)
    }
}
