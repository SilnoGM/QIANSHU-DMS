import SwiftUI

/// 常用区方形入口块：1:1 白色圆角卡片，图标与标题居中内置，供横向滚动常用行使用。
///
/// 每个常用项是一个独立方形小区块（surface 表面、rim 轮廓光与紧凑轻阴影 radius 8 / y 3，
/// 16pt 连续圆角），品牌绿 SF Symbol（20pt regular）在上、13pt 标题在下（间距 8pt，最多 2 行
/// 且允许轻微缩放）；标题建议使用 ≤5 字短名保持单行，`accessibilityTitle` 可传完整名称；
/// 图标为装饰性元素，整块命中区 ≥ 44pt。
public struct QsGridMenuItem: View {
    private let title: String
    private let accessibilityTitle: String
    private let systemImage: String
    private let action: () -> Void

    public init(
        title: String,
        accessibilityTitle: String? = nil,
        systemImage: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.accessibilityTitle = accessibilityTitle ?? title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                Color.clear

                VStack(spacing: AppSpacing.sm) {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(AppColor.brand)
                        .frame(height: 22)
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
            .background(
                AppColor.surface,
                in: RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [AppColor.rimStart, AppColor.rimEnd],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            }
            // 80pt 小方块使用比大卡片更轻的紧凑阴影，避免相邻方块阴影在 8pt 间距里叠加发灰。
            .shadow(color: AppColor.cardShadow, radius: 8, x: 0, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityTitle)
    }
}
