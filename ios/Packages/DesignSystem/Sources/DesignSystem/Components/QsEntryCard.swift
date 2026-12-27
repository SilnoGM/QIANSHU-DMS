import SwiftUI

/// 分组入口卡：左侧 40pt tile 图标槽（品牌绿 SF Symbol），右侧标题 + 单行说明副标题。
///
/// 白色 `surface` 卡片与轻阴影，直接放在页面 air mesh 背景上（不套分组外层容器）；
/// 标题单行并允许轻微缩放，保证两列布局下 7 个汉字单行显示；副标题强制单行且控制在
/// 5 个汉字以内；整卡最小高度 72pt（≥ 44pt 命中）。
public struct QsEntryCard: View {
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
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                        .fill(AppColor.tile)

                    Image(systemName: systemImage)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                }
                .frame(width: 40, height: 40)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    Text(title)
                        .font(AppTypography.accountName)
                        .foregroundStyle(AppColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.md)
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
