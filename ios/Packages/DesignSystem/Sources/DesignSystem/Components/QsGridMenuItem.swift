import SwiftUI

/// 宫格菜单项：48pt 图标槽 + 多行标题，供业务目录、常用业务等四列宫格使用。
///
/// 内容层组件：图标槽使用 `tile` 填充与品牌绿 SF Symbol，标题使用 ink；
/// 图标槽为装饰性元素，可访问名称只读标题文本；整项最小命中区由内容高度与列宽保证 ≥ 44pt。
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
            VStack(spacing: AppSpacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .fill(AppColor.tile)

                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                }
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)

                Text(title)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, AppSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
