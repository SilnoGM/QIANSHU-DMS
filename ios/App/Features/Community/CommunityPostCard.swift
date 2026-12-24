import Community
import DesignSystem
import SwiftUI

/// 社群信息流帖子卡片：作者、精选/分类标签、标题、摘要与点赞/评论入口。
///
/// 卡片内的标题/摘要、点赞和更多菜单均为独立可点击区域，避免嵌套手势冲突；
/// 整卡主内容点击进入详情，菜单只对本人帖子展示编辑/删除。
struct CommunityPostCard: View {
    let post: CommunityPost
    let imageStore: CommunityImageStore
    let onOpen: () -> Void
    let onToggleLike: () -> Void
    let onEdit: (() -> Void)?
    let onRequestDelete: (() -> Void)?

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                header
                articleButton
                footer
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Button(action: onOpen) {
                HStack(spacing: AppSpacing.sm) {
                    CommunityAvatarView(
                        author: post.author,
                        imageStore: imageStore,
                        size: 32
                    )

                    Text(post.author.displayName)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)

                    Text(CommunityFormat.relativeTime(post.publishedAt))
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                        .lineLimit(1)

                    if post.isOwn {
                        QsStatusTag("我的", tone: .success)
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看帖子：\(post.title)")

            if post.isOwn, onEdit != nil || onRequestDelete != nil {
                Menu {
                    if let onEdit {
                        Button {
                            onEdit()
                        } label: {
                            Label("编辑帖子", systemImage: "pencil")
                        }
                    }
                    if let onRequestDelete {
                        Button(role: .destructive) {
                            onRequestDelete()
                        } label: {
                            Label("删除帖子", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                        .frame(
                            width: AppControlSize.minimumTouchTarget,
                            height: AppControlSize.minimumTouchTarget
                        )
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("帖子更多操作")
            }
        }
    }

    private var articleButton: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                if post.isFeatured {
                    HStack(spacing: AppSpacing.xs) {
                        Image(systemName: "star.fill")
                            .font(AppTypography.captionSmall)
                            .foregroundStyle(AppColor.warning)
                            .accessibilityHidden(true)
                        QsStatusTag("精选", tone: .warning)
                    }
                }

                Text(post.title)
                    .font(AppTypography.accountName)
                    .foregroundStyle(AppColor.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)

                if !post.content.isEmpty {
                    Text(post.content)
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    private var footer: some View {
        HStack(spacing: AppSpacing.sm) {
            QsStatusTag(post.category.title, tone: CommunityFormat.categoryTone(post.category))

            Spacer(minLength: AppSpacing.sm)

            Button(action: onToggleLike) {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: post.likedByMe ? "heart.fill" : "heart")
                        .font(AppTypography.caption.weight(.semibold))
                    Text("\(post.likeCount)")
                        .font(AppTypography.caption.weight(.medium).monospacedDigit())
                        .contentTransition(.numericText())
                }
                .foregroundStyle(post.likedByMe ? AppColor.brand : AppColor.titanium)
                .padding(.horizontal, AppSpacing.sm)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .background(
                    post.likedByMe ? AppColor.brandWash : Color.clear,
                    in: Capsule()
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(post.likedByMe ? "取消点赞" : "点赞")
            .accessibilityValue("\(post.likeCount) 个赞")
            .accessibilityAddTraits(post.likedByMe ? .isSelected : [])

            Button(action: onOpen) {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: "bubble.left")
                        .font(AppTypography.caption.weight(.semibold))
                    Text("\(post.commentCount)")
                        .font(AppTypography.caption.weight(.medium).monospacedDigit())
                }
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, AppSpacing.sm)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看评论")
            .accessibilityValue("\(post.commentCount) 条评论")
        }
    }

    private var accessibilitySummary: String {
        var parts: [String] = []
        if post.isFeatured {
            parts.append("精选")
        }
        parts.append(post.category.title)
        parts.append(post.title)
        if !post.content.isEmpty {
            parts.append(post.content)
        }
        return parts.joined(separator: "，")
    }
}

/// 信息流骨架占位卡片，加载中避免空白闪烁。
struct CommunityPostCardSkeleton: View {
    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(spacing: AppSpacing.sm) {
                    Circle()
                        .fill(AppColor.tile)
                        .frame(width: 32, height: 32)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(AppColor.tile)
                        .frame(width: 110, height: 14)
                    Spacer(minLength: 0)
                }
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(AppColor.tile)
                    .frame(height: 18)
                    .frame(maxWidth: 260, alignment: .leading)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(AppColor.tile)
                    .frame(height: 14)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(AppColor.tile)
                    .frame(height: 14)
                    .frame(maxWidth: 200, alignment: .leading)
            }
            .redacted(reason: .placeholder)
        }
        .accessibilityHidden(true)
    }
}

/// 社群筛选项横向滚动条：全部、精选帖子与四个分类。
struct CommunityFilterBar: View {
    let selected: CommunityPostFilter
    let onSelect: (CommunityPostFilter) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppSpacing.sm) {
                ForEach(CommunityPostFilter.allCases, id: \.self) { filter in
                    filterChip(filter)
                }
            }
            .padding(.horizontal, AppSpacing.pageHorizontal)
            .padding(.vertical, AppSpacing.sm)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
        }
    }

    private func filterChip(_ filter: CommunityPostFilter) -> some View {
        let isSelected = selected == filter
        let isFeatured = filter == .featured
        return Button {
            onSelect(filter)
        } label: {
            HStack(spacing: AppSpacing.xs) {
                if isFeatured {
                    Image(systemName: "star.fill")
                        .font(AppTypography.captionSmall.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Text(filter.title)
                    .font(AppTypography.caption.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground(filter: filter, isSelected: isSelected, isFeatured: isFeatured))
            .padding(.horizontal, AppSpacing.md)
            .padding(.vertical, AppSpacing.sm)
            .background(
                background(filter: filter, isSelected: isSelected, isFeatured: isFeatured),
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .strokeBorder(
                        border(filter: filter, isSelected: isSelected, isFeatured: isFeatured),
                        lineWidth: 1
                    )
            }
            .frame(minHeight: AppControlSize.minimumTouchTarget)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func foreground(
        filter: CommunityPostFilter,
        isSelected: Bool,
        isFeatured: Bool
    ) -> Color {
        guard isSelected else {
            return isFeatured ? AppColor.warning : AppColor.titanium
        }
        return isFeatured ? AppColor.warning : AppColor.brand
    }

    private func background(
        filter: CommunityPostFilter,
        isSelected: Bool,
        isFeatured: Bool
    ) -> Color {
        guard isSelected else {
            return Color.clear
        }
        return isFeatured ? AppColor.warningWash : AppColor.brandWash
    }

    private func border(
        filter: CommunityPostFilter,
        isSelected: Bool,
        isFeatured: Bool
    ) -> Color {
        guard isSelected else {
            return Color.clear
        }
        return isFeatured ? AppColor.warningBorder : AppColor.brandBorder
    }
}
