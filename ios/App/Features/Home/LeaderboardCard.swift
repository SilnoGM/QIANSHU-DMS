import DesignSystem
import Home
import SwiftUI

/// 首页业绩排行榜卡：周期分段胶囊、Top3 领奖台、4 名以后列表、榜外当前用户行与底部汇总。
///
/// 榜单金额口径与 Web 一致（0 弱化、≥1 万保留 1 位小数「万」）；大字号下领奖台仍可读，
/// 当前用户行使用品牌洗底高亮，辅助功能通过合并标签朗读名次、姓名与金额。
struct LeaderboardCard: View {
    let model: LeaderboardModel
    let imageStore: CommunityImageStore

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                header
                periodSwitcher
                content
            }
        }
        .task {
            await model.loadInitialIfNeeded()
        }
    }

    private var header: some View {
        HomeCardHeader(title: "业绩排行榜") {
            HStack(spacing: 5) {
                Circle()
                    .fill(AppColor.brand)
                    .frame(width: 6, height: 6)
                    .accessibilityHidden(true)
                Text("实时")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("实时更新")
        }
    }

    private var periodSwitcher: some View {
        VStack(alignment: .trailing, spacing: AppSpacing.xs) {
            QsSegmentedCapsule(
                options: SalesPerformancePeriod.allCases.map { period in
                    QsSegmentedOption(title: period.title, value: period)
                },
                selection: Binding(
                    get: { model.period },
                    set: { model.selectPeriod($0) }
                )
            )
            Text("仅统计台币订单 · NT$")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .accessibilityLabel("仅统计台币订单，单位新台币 NT$")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let snapshot = model.snapshot {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task {
                        await model.retry()
                    }
                })
            }
            if snapshot.items.isEmpty {
                HomeCardStateView(systemImage: "trophy", title: "暂无业绩数据")
            }
            else {
                loaded(snapshot)
            }
        }
        else if let error = model.errorMessage, !model.isLoading {
            HomeCardStateView(
                systemImage: "exclamationmark.triangle",
                title: error,
                tone: .destructive,
                retryTitle: "重试"
            ) {
                Task {
                    await model.retry()
                }
            }
        }
        else {
            skeleton
        }
    }

    private func loaded(_ snapshot: LeaderboardSnapshot) -> some View {
        let rest = Array(snapshot.items.dropFirst(3))
        let outside = snapshot.currentUserOutsideTop
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            podium(snapshot)

            if !rest.isEmpty || outside != nil {
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, item in
                        leaderboardRow(item)
                        if index < rest.count - 1 || outside != nil {
                            Rectangle()
                                .fill(AppColor.hair)
                                .frame(height: 0.5)
                                .padding(.leading, 32)
                                .accessibilityHidden(true)
                        }
                    }
                    if let outside {
                        leaderboardRow(outside, emphasizedRank: true)
                    }
                }
            }

            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
                .accessibilityHidden(true)

            footer(snapshot)
        }
    }

    // MARK: - 领奖台

    private func podium(_ snapshot: LeaderboardSnapshot) -> some View {
        let first = snapshot.items.first
        let second = snapshot.items.count > 1 ? snapshot.items[1] : nil
        let third = snapshot.items.count > 2 ? snapshot.items[2] : nil
        return HStack(alignment: .bottom, spacing: AppSpacing.sm) {
            podiumSlot(item: second, rank: 2, avatarSize: 54)
            podiumSlot(item: first, rank: 1, avatarSize: 66)
            podiumSlot(item: third, rank: 3, avatarSize: 54)
        }
        .padding(.top, AppSpacing.xs)
        .padding(.horizontal, AppSpacing.xs)
    }

    private func podiumSlot(
        item: LeaderboardItem?,
        rank: Int,
        avatarSize: CGFloat
    ) -> some View {
        let tone = podiumTone(rank)
        return VStack(spacing: AppSpacing.xs) {
            if let item {
                medal(item: item, rank: rank, tone: tone, avatarSize: avatarSize)
                    .padding(.top, rank == 1 ? 25 : 11)

                HStack(spacing: 4) {
                    Text(item.displayName)
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if item.isCurrentUser {
                        HomeMiniTag(
                            text: "我",
                            foreground: AppColor.brand,
                            background: AppColor.brandWash,
                            border: AppColor.brandBorder
                        )
                    }
                }
                .frame(maxWidth: .infinity)

                Text(HomeFormatting.formatLeaderboardAmount(item.amount))
                    .font(AppTypography.captionSmall.weight(.semibold).monospacedDigit())
                    .foregroundStyle(podiumAmountColor(rank: rank, amount: item.amount))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(maxWidth: .infinity)
            }
            else {
                Circle()
                    .fill(AppColor.tile)
                    .frame(width: avatarSize, height: avatarSize)
                    .overlay {
                        Circle()
                            .strokeBorder(AppColor.hair, lineWidth: 1)
                    }
                    .padding(.top, rank == 1 ? 25 : 11)
                    .accessibilityHidden(true)
                Text("—")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                Text("—")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(podiumAccessibilityLabel(item: item, rank: rank))
    }

    private func medal(
        item: LeaderboardItem,
        rank: Int,
        tone: Color,
        avatarSize: CGFloat
    ) -> some View {
        ZStack {
            Circle()
                .fill(AppColor.tile)
            HomeRemoteAvatarView(
                displayName: item.displayName,
                avatarUrl: item.avatarUrl,
                imageStore: imageStore,
                size: avatarSize - 10
            )
        }
        .frame(width: avatarSize, height: avatarSize)
        .overlay {
            Circle()
                .strokeBorder(tone, lineWidth: 2.5)
        }
        .overlay(alignment: .top) {
            Text("\(rank)")
                .font(AppTypography.captionSmall.weight(.bold))
                .foregroundStyle(AppColor.ink)
                .frame(width: 22, height: 22)
                .background(AppColor.surface, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(tone, lineWidth: 1.5)
                }
                .offset(y: -11)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .top) {
            if rank == 1 {
                Image(systemName: "crown.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppColor.podiumGold)
                    .offset(y: -25)
                    .accessibilityHidden(true)
            }
        }
    }

    private func podiumTone(_ rank: Int) -> Color {
        switch rank {
        case 1: AppColor.podiumGold
        case 2: AppColor.podiumSilver
        default: AppColor.podiumBronze
        }
    }

    private func podiumAmountColor(rank: Int, amount: Decimal) -> Color {
        if amount == 0 {
            return AppColor.titanium2Text
        }
        return rank == 1 ? AppColor.warning : AppColor.ink
    }

    private func podiumAccessibilityLabel(item: LeaderboardItem?, rank: Int) -> String {
        guard let item else {
            return "第 \(rank) 名暂无数据"
        }
        let mine = item.isCurrentUser ? "，我" : ""
        return "第 \(rank) 名，\(item.displayName)\(mine)，\(HomeFormatting.formatLeaderboardAmount(item.amount))"
    }

    // MARK: - 列表与底部

    private func leaderboardRow(
        _ item: LeaderboardItem,
        emphasizedRank: Bool = false
    ) -> some View {
        HStack(spacing: AppSpacing.sm) {
            Text(item.rank.map(String.init) ?? "—")
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(emphasizedRank ? AppColor.brand : AppColor.titanium)
                .frame(width: 24, alignment: .center)

            HomeRemoteAvatarView(
                displayName: item.displayName,
                avatarUrl: item.avatarUrl,
                imageStore: imageStore,
                size: 34
            )

            HStack(spacing: 4) {
                Text(item.displayName)
                    .font(AppTypography.secondary.weight(.medium))
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
                if item.isCurrentUser {
                    HomeMiniTag(
                        text: "我",
                        foreground: AppColor.brand,
                        background: AppColor.brandWash,
                        border: AppColor.brandBorder
                    )
                }
            }

            Spacer(minLength: AppSpacing.xs)

            Text(HomeFormatting.formatLeaderboardAmount(item.amount))
                .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                .foregroundStyle(item.amount == 0 ? AppColor.titanium2Text : AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .layoutPriority(1)
        }
        .padding(.vertical, AppSpacing.sm)
        .padding(.horizontal, AppSpacing.xs)
        .frame(minHeight: AppControlSize.minimumTouchTarget)
        .background(
            item.isCurrentUser ? AppColor.brandWash : Color.clear,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowAccessibilityLabel(item))
    }

    private func rowAccessibilityLabel(_ item: LeaderboardItem) -> String {
        let rankText = item.rank.map { "第 \($0) 名" } ?? "未上榜"
        let mine = item.isCurrentUser ? "，我" : ""
        return "\(rankText)，\(item.displayName)\(mine)，\(HomeFormatting.formatLeaderboardAmount(item.amount))"
    }

    private func footer(_ snapshot: LeaderboardSnapshot) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.md) {
                footerMemberCount(snapshot)
                Spacer(minLength: AppSpacing.sm)
                footerTeamTotal(snapshot)
            }
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                footerMemberCount(snapshot)
                footerTeamTotal(snapshot)
            }
        }
    }

    private func footerMemberCount(_ snapshot: LeaderboardSnapshot) -> some View {
        Text("共 \(snapshot.participantCount) 位成员上榜")
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium)
    }

    private func footerTeamTotal(_ snapshot: LeaderboardSnapshot) -> some View {
        HStack(spacing: AppSpacing.xs) {
            Text("团队总计：")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium)
            Text(HomeFormatting.formatLeaderboardAmount(snapshot.teamTotalAmount))
                .font(AppTypography.captionSmall.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .combine)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .bottom, spacing: AppSpacing.sm) {
                ForEach(Array([54.0, 66.0, 54.0].enumerated()), id: \.offset) { _, size in
                    VStack(spacing: AppSpacing.xs) {
                        Circle()
                            .fill(AppColor.tile)
                            .frame(width: size, height: size)
                        HomeSkeletonBlock(width: 48, height: 12)
                        HomeSkeletonBlock(width: 60, height: 12)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: AppSpacing.sm) {
                    HomeSkeletonBlock(width: 20, height: 14)
                    Circle()
                        .fill(AppColor.tile)
                        .frame(width: 34, height: 34)
                    HomeSkeletonBlock(width: 90, height: 14)
                    Spacer(minLength: 0)
                    HomeSkeletonBlock(width: 72, height: 14)
                }
                .frame(minHeight: AppControlSize.minimumTouchTarget)
            }
        }
        .accessibilityHidden(true)
    }
}
