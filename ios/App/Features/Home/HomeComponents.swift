import DesignSystem
import SwiftUI

/// 自动换行布局：用于日历图例、涨跌 chip 等宽度随 Dynamic Type 变化的短项集合。
struct HomeFlowLayout: Layout {
    var horizontalSpacing: CGFloat = AppSpacing.md
    var verticalSpacing: CGFloat = AppSpacing.xs

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0, currentX + size.width > maxWidth + 0.5 {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
            widestRow = max(widestRow, currentX - horizontalSpacing)
        }
        // 有限宽度时返回提议宽度而不是内容宽度：否则父级按内容宽度再次布局时，舍入差异
        // 可能让末项在 placeSubviews 中多换一行，导致上报高度只有一行、实际绘制两行并与后续视图重叠。
        let width = maxWidth.isFinite ? maxWidth : widestRow
        return CGSize(width: width, height: currentY + rowHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX, currentX + size.width > bounds.maxX + 0.5 {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// 卡片内联状态视图：无权限、仅参与人、空数据与加载失败统一样式。
///
/// 直接放在 `QsContentCard` 内容区内部，不包玻璃背景；图标槽使用 `tile`。
struct HomeCardStateView: View {
    enum Tone {
        case neutral
        case destructive
    }

    let systemImage: String
    let title: String
    var tone: Tone = .neutral
    var retryTitle: String?
    var onRetry: (() -> Void)?

    var body: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(tone == .destructive ? AppColor.destructive : AppColor.titanium)
                .frame(width: 48, height: 48)
                .background(AppColor.tile, in: Circle())
                .accessibilityHidden(true)

            Text(title)
                .font(AppTypography.secondary)
                .foregroundStyle(AppColor.titanium)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if let retryTitle, let onRetry {
                Button(action: onRetry) {
                    Text(retryTitle)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.brand)
                        .padding(.horizontal, AppSpacing.md)
                        .frame(minHeight: AppControlSize.minimumTouchTarget)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(retryTitle)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, AppSpacing.lg)
        .padding(.horizontal, AppSpacing.sm)
        .accessibilityElement(children: .contain)
    }
}

/// 骨架占位块：使用 `tile` 填充，保持加载态布局接近真实内容高度。
struct HomeSkeletonBlock: View {
    var width: CGFloat?
    var height: CGFloat
    var cornerRadius: CGFloat = AppRadius.small

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(AppColor.tile)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
            .accessibilityHidden(true)
    }
}

/// 卡片内 44pt 图标按钮：用于月份切换等内嵌控制，不使用玻璃材质。
struct HomeIconTapButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isDisabled ? AppColor.titanium2 : AppColor.ink)
                .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                .background(AppColor.tile, in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }
                .contentShape(RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// 小号胶囊标签：供「我」、公告 badgeText 与状态小标使用，文字不小于 12pt。
struct HomeMiniTag: View {
    let text: String
    let foreground: Color
    let background: Color
    let border: Color

    var body: some View {
        Text(text)
            .font(AppTypography.captionSmall.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(background, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(border, lineWidth: 0.75)
            }
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// 首页卡片内远程头像：复用会话头像内存缓存，空值或失败回退姓名首字。
struct HomeRemoteAvatarView: View {
    let displayName: String
    let avatarUrl: String?
    let imageStore: CommunityImageStore
    var size: CGFloat = 36

    var body: some View {
        AccountAvatarView(
            displayName: displayName,
            username: displayName,
            image: imageStore.avatar(for: avatarUrl),
            size: size
        )
        .task(id: avatarUrl) {
            await imageStore.loadAvatar(url: avatarUrl)
        }
    }
}

/// 卡片标题行：20pt 分区标题 + 可选右侧操作，所有卡片共用同一头部节奏。
struct HomeCardHeader<Trailing: View>: View {
    let title: String
    private let trailing: Trailing

    init(title: String, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Text(title)
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: AppSpacing.xs)

            trailing
        }
    }
}

extension HomeCardHeader where Trailing == EmptyView {
    init(title: String) {
        self.init(title: title) {
            EmptyView()
        }
    }
}

/// 卡片内品牌绿文字操作按钮（44pt 命中区），用于「设置目标」「重试」等次级操作。
struct HomeTextActionButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .padding(.horizontal, AppSpacing.md)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}
