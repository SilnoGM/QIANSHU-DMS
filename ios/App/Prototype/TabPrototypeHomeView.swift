#if DEBUG
import Auth
import DesignSystem
import SwiftUI

/// 首页 Tab 原型：公告、常用入口、业绩摘要与社群动态，纵向卡片重排桌面驾驶舱。
struct TabPrototypeHomeView: View {
    let context: AuthContext
    let onShowAllModules: () -> Void

    private var permissions: Set<String> {
        Set(context.permissions)
    }

    private var displayName: String {
        let trimmed = context.user.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? context.user.username : trimmed
    }

    private var avatarInitial: String {
        guard let first = displayName.first else {
            return "?"
        }
        return String(first).uppercased()
    }

    private var visibleQuickActions: [PrototypeQuickAction] {
        PrototypeFixtures.quickActions.filter { action in
            action.permission.isEmpty || permissions.contains(action.permission)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: AppSpacing.xl) {
                    greetingHeader
                    announcementCard
                    quickActionsSection
                    performanceSection
                    communitySection
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .background {
                BrandBackgroundView(intensity: 0.28)
            }
            .navigationTitle("首页")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var greetingHeader: some View {
        HStack(spacing: AppSpacing.md) {
            Text(avatarInitial)
                .font(.title2.weight(.semibold))
                .foregroundStyle(AppColor.onBrand)
                .frame(width: 48, height: 48)
                .background(AppColor.brand, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                Text("你好，\(displayName)")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(AppColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Text("已授权 \(context.permissions.count) 项权限")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: AppSpacing.sm)

            EnvironmentBadge(environment: .debug)
        }
    }

    private var announcementCard: some View {
        let announcement = PrototypeFixtures.announcement
        return NavigationLink {
            PrototypeContentPlaceholderView(
                title: "公告详情",
                systemImage: "megaphone",
                message: announcement.summary
            )
        } label: {
            HStack(alignment: .center, spacing: AppSpacing.md) {
                Image(systemName: "megaphone.fill")
                    .font(.headline)
                    .foregroundStyle(AppColor.brand)
                    .frame(width: 40, height: 40)
                    .background(
                        AppColor.brand.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HStack(spacing: AppSpacing.sm) {
                        Text("公告")
                            .font(AppTypography.caption.weight(.medium))
                            .foregroundStyle(AppColor.brand)
                        Text(announcement.dateText)
                            .font(AppTypography.caption)
                            .monospacedDigit()
                            .foregroundStyle(AppColor.textTertiary)
                    }

                    Text(announcement.title)
                        .font(AppTypography.body.weight(.semibold))
                        .foregroundStyle(AppColor.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(announcement.summary)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(AppSpacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
        .buttonStyle(.plain)
    }

    private var quickActionsSection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .center) {
                Text("常用功能")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.textPrimary)

                Spacer()

                Button("全部功能") {
                    onShowAllModules()
                }
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.brand)
                .frame(minWidth: AppControlSize.minimumTouchTarget, minHeight: AppControlSize.minimumTouchTarget, alignment: .trailing)
                .contentShape(Rectangle())
            }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: AppSpacing.sm), count: 4),
                spacing: AppSpacing.lg
            ) {
                ForEach(visibleQuickActions) { action in
                    quickActionItem(action)
                }
            }
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, AppSpacing.lg)
            .frame(maxWidth: .infinity)
            .cardSurface()
        }
    }

    @ViewBuilder
    private func quickActionItem(_ action: PrototypeQuickAction) -> some View {
        if let moduleID = action.moduleID, let module = PrototypeFixtures.module(id: moduleID) {
            NavigationLink {
                PrototypeModulePlaceholderView(module: module)
            } label: {
                PrototypeQuickActionLabel(action: action)
            }
            .buttonStyle(.plain)
        }
        else {
            Button {
                onShowAllModules()
            } label: {
                PrototypeQuickActionLabel(action: action)
            }
            .buttonStyle(.plain)
        }
    }

    private var performanceSection: some View {
        let performance = PrototypeFixtures.performance
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .center) {
                Text("我的业绩")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.textPrimary)

                Spacer()

                NavigationLink {
                    PrototypeModulePlaceholderView(
                        module: PrototypeModule(
                            id: "sales-report",
                            title: "销售报表",
                            systemImage: "chart.bar",
                            permission: "workbench:operations-report"
                        )
                    )
                } label: {
                    Text("查看报表")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .frame(minHeight: AppControlSize.minimumTouchTarget, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: AppSpacing.xs) {
                        Text("本月已完成")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.textSecondary)
                        Text(performance.monthAchievedText)
                            .font(.title2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AppColor.textPrimary)
                    }

                    Spacer(minLength: AppSpacing.sm)

                    Text(performance.progressText)
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(AppColor.brand)
                }

                ProgressView(value: performance.progress)
                    .progressViewStyle(.linear)
                    .tint(AppColor.brand)

                HStack {
                    Text("目标 \(performance.monthTargetText)")
                        .font(AppTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.textSecondary)

                    Spacer()

                    Text("距目标 \(performance.remainingText)")
                        .font(AppTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(AppColor.textSecondary)
                }

                Divider()
                    .overlay(AppColor.separator.opacity(0.6))

                HStack(spacing: 0) {
                    performanceMetric(title: "本月出单", value: performance.orderCountText)
                    Divider()
                        .frame(height: 28)
                    performanceMetric(title: "团队排名", value: performance.teamRankText)
                }
            }
            .padding(AppSpacing.lg)
            .cardSurface()
        }
    }

    private func performanceMetric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.caption)
                .foregroundStyle(AppColor.textSecondary)
            Text(value)
                .font(AppTypography.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(AppColor.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var communitySection: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .center) {
                Text("社群动态")
                    .font(AppTypography.sectionTitle)
                    .foregroundStyle(AppColor.textPrimary)

                Spacer()

                NavigationLink {
                    PrototypeContentPlaceholderView(
                        title: "社群动态",
                        systemImage: "bubble.left.and.bubble.right",
                        message: "社群帖子列表与详情将在后续版本接入。"
                    )
                } label: {
                    Text("查看全部")
                        .font(AppTypography.caption.weight(.medium))
                        .foregroundStyle(AppColor.brand)
                        .frame(minHeight: AppControlSize.minimumTouchTarget, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 0) {
                ForEach(Array(PrototypeFixtures.communityPosts.enumerated()), id: \.element.id) { index, post in
                    if index > 0 {
                        Divider()
                            .overlay(AppColor.separator.opacity(0.6))
                            .padding(.horizontal, AppSpacing.lg)
                    }

                    NavigationLink {
                        PrototypeContentPlaceholderView(
                            title: "社群动态",
                            systemImage: "bubble.left.and.bubble.right",
                            message: post.title
                        )
                    } label: {
                        VStack(alignment: .leading, spacing: AppSpacing.xs) {
                            Text(post.title)
                                .font(AppTypography.body.weight(.medium))
                                .foregroundStyle(AppColor.textPrimary)
                                .multilineTextAlignment(.leading)

                            Text(post.meta)
                                .font(AppTypography.caption)
                                .foregroundStyle(AppColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, AppSpacing.lg)
                        .padding(.vertical, AppSpacing.md)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .cardSurface()
        }
    }
}

/// 首页快捷入口图标 + 文案；触控区域由按钮与 44pt 图标容器保证。
private struct PrototypeQuickActionLabel: View {
    let action: PrototypeQuickAction

    var body: some View {
        VStack(spacing: AppSpacing.sm) {
            Image(systemName: action.systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 44, height: 44)
                .background(
                    AppColor.brand.opacity(0.10),
                    in: RoundedRectangle(cornerRadius: AppRadius.control, style: .continuous)
                )
                .accessibilityHidden(true)

            Text(action.title)
                .font(AppTypography.caption.weight(.medium))
                .foregroundStyle(AppColor.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(action.title)
    }
}
#endif
