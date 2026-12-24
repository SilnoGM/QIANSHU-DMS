#if DEBUG
import DesignSystem
import SwiftUI

/// 社群 Tab 原型：帖子信息流，展示作者、分类、正文摘要与点赞/评论数，点击进入帖子占位详情。
struct TabPrototypeCommunityView: View {
    private let posts = PrototypeFixtures.communityPosts

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: AppSpacing.md) {
                    ForEach(posts) { post in
                        NavigationLink {
                            PrototypeContentPlaceholderView(
                                title: "帖子详情",
                                systemImage: "bubble.left.and.bubble.right",
                                message: "\(post.authorName)：\(post.content)"
                            )
                        } label: {
                            PrototypeCommunityPostCard(post: post)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .background(AppColor.groupedBackground)
            .navigationTitle("社群")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        PrototypeContentPlaceholderView(
                            title: "新建帖子",
                            systemImage: "square.and.pencil",
                            message: "帖子编辑页将在后续版本接入。"
                        )
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                    }
                    .accessibilityLabel("发布帖子")
                }
            }
        }
    }
}

/// 社群帖子卡片：作者行、分类标签、标题、正文摘要与互动数据。
private struct PrototypeCommunityPostCard: View {
    let post: PrototypeCommunityPost

    private var authorInitial: String {
        guard let first = post.authorName.first else {
            return "?"
        }
        return String(first).uppercased()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                Text(authorInitial)
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(AppColor.brand)
                    .frame(width: 36, height: 36)
                    .background(AppColor.brand.opacity(0.12), in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(post.authorName)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)

                    Text(post.timeText)
                        .font(AppTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.textTertiary)
                }

                Spacer(minLength: AppSpacing.sm)

                Text(post.category.title)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(post.category.tint)
                    .padding(.horizontal, AppSpacing.sm)
                    .padding(.vertical, 3)
                    .background(post.category.tint.opacity(0.12), in: Capsule())
                    .fixedSize()
            }

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text(post.title)
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Text(post.content)
                    .font(AppTypography.secondary)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Divider()
                .overlay(AppColor.separator.opacity(0.6))

            HStack(spacing: AppSpacing.lg) {
                interactionMetric(systemImage: "heart", count: post.likeCount, label: "赞")
                interactionMetric(systemImage: "bubble.right", count: post.commentCount, label: "评论")

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(AppColor.textSecondary)
        }
        .padding(AppSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
        .contentShape(RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(post.category.title)，\(post.title)，\(post.authorName)，\(post.timeText)，\(post.likeCount) 赞，\(post.commentCount) 条评论")
    }

    private func interactionMetric(systemImage: String, count: Int, label: String) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Image(systemName: systemImage)
                .font(AppTypography.caption)
                .accessibilityHidden(true)

            Text("\(count)")
                .font(AppTypography.caption)
                .monospacedDigit()
        }
        .accessibilityLabel("\(count) \(label)")
    }
}

/// 社群分类语义色；标签始终带文字，不依赖颜色单独表达分类。
extension PrototypeCommunityCategory {
    var tint: Color {
        switch self {
        case .business:
            AppColor.info
        case .announcement:
            AppColor.warning
        case .activity:
            AppColor.brand
        case .life:
            AppColor.textSecondary
        }
    }
}

#Preview("社群") {
    TabPrototypeCommunityView()
}
#endif
