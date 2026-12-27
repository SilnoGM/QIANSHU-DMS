import SwiftUI

/// 统一抽屉固定头部：标题 + 可选副标题 + 右侧关闭玻璃圆，不绘制分割线。
///
/// 所有带标题的 `.sheet` 抽屉应放在 `QsSheetGrabber` 下方并位于滚动内容之外，确保头部固定、
/// 间距一致（水平 16pt、上下 12pt）；与内容区通过留白区分，关闭按钮可按提交中状态禁用。
public struct QsSheetHeader: View {
    private let title: String
    private let subtitle: String?
    private let isCloseDisabled: Bool
    private let onClose: () -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        isCloseDisabled: Bool = false,
        onClose: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isCloseDisabled = isCloseDisabled
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AppTypography.pageTitle)
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)

                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }

                Spacer(minLength: 0)

                QsGlassIconButton(
                    systemImage: "xmark",
                    accessibilityLabel: "关闭",
                    isDisabled: isCloseDisabled,
                    action: onClose
                )
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.top, AppSpacing.md)
            .padding(.bottom, AppSpacing.md)
        }
    }
}
