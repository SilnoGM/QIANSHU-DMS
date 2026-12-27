import SwiftUI

/// 常用区方形入口块：1:1 tile 圆角方块，图标与标题居中内置，供四列宫格使用。
///
/// 代替旧「图标槽 + 外部标题」形式：每个常用项本身是一个独立方形小区块（tile 填充、
/// 16pt 连续圆角），品牌绿 SF Symbol 在上、13pt 标题在下（最多 2 行且允许轻微缩放）；
/// 图标槽为装饰性元素，可访问名称只读标题文本；整块命中区随方块尺寸 ≥ 44pt。
public struct QsGridMenuItem: View {
    private let title: String
    private let systemImage: String
    private let action: () -> Void

    public init(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                    .fill(AppColor.tile)

                VStack(spacing: AppSpacing.xs) {
                    Image(systemName: systemImage)
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)

                    Text(title)
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, AppSpacing.xs)
                .padding(.vertical, AppSpacing.xs)
            }
            .aspectRatio(1, contentMode: .fit)
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
