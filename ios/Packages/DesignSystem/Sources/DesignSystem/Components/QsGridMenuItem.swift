import SwiftUI

/// 业务入口卡片：左侧 48pt 图标槽（tile 底 + 品牌绿 SF Symbol），右侧标题与可选副标题。
///
/// 内容层组件：白色 `surface` 表面与轻阴影，用于分组容器或常用区内的两列卡片网格；
/// 图标槽为装饰性元素，可访问名称同时朗读标题与副标题；整卡最小高度 ≥ 44pt。
public struct QsGridMenuItem: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String
    private let action: () -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .fill(AppColor.tile)

                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                }
                .frame(width: 48, height: 48)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(AppSpacing.md)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .modifier(QsContentCardModifier(cornerRadius: AppRadius.innerTileLarge))
            .contentShape(RoundedRectangle(cornerRadius: AppRadius.innerTileLarge, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        guard let subtitle, !subtitle.isEmpty else {
            return title
        }
        return "\(title)，\(subtitle)"
    }
}
