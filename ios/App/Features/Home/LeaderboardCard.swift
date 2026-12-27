import DesignSystem
import Home
import SwiftUI

/// 首页业绩排行榜卡：图标标题、轻量周期 Tab、Top3 领奖台、4 名以后列表、榜外当前用户行与页脚汇总。
///
/// 榜单金额口径与 Web 一致（0 弱化、≥1 万保留 1 位小数「万」）；当前用户行使用品牌洗底高亮，
/// 辅助功能通过合并标签朗读名次、姓名与金额。首次切换到未缓存周期时用已加载内容高度占位，
/// 避免卡片高度塌缩导致外层滚动位置跳回上方；已加载过的周期直接展示缓存并后台刷新。
struct LeaderboardCard: View {
    let model: LeaderboardModel
    let imageStore: CommunityImageStore

    /// 最近一次已加载内容高度，用于未缓存周期切换期间维持卡片高度，避免 ScrollView 位置跳动。
    @State private var loadedContentHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var periodSelectionNamespace

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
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
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Image(systemName: "trophy")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 30, height: 30)
                .background(
                    AppColor.brandWash,
                    in: RoundedRectangle(cornerRadius: AppRadius.iconWell, style: .continuous)
                )
                .accessibilityHidden(true)

            Text("业绩排行榜")
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: AppSpacing.xs)

            headerStatus
        }
    }

    /// 头部右侧状态：空闲显示「实时」，加载/后台更新时显示进度与「更新中」，避免缓存刷新期间无反馈。
    @ViewBuilder
    private var headerStatus: some View {
        if model.isLoading {
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                    .tint(AppColor.brand)
                Text("更新中")
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("正在更新")
        }
        else {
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
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                periodTabs
                Spacer(minLength: AppSpacing.xs)
                scopeNote
            }
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                periodTabs
                scopeNote
            }
        }
    }

    private var periodTabs: some View {
        HStack(spacing: 0) {
            ForEach(SalesPerformancePeriod.allCases, id: \.title) { period in
                periodTab(period)
            }
        }
        // 与底部导航/分段胶囊一致的选中指示器滑动效果，并覆盖异步或程序化更新周期的情况。
        .animation(
            reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82),
            value: model.period
        )
    }

    /// 轻量周期 Tab：选中态用 ink 半粗 + 底部品牌绿下划线，保留 44pt 命中区但不占用整行视觉重量。
    private func periodTab(_ period: SalesPerformancePeriod) -> some View {
        let isSelected = model.period == period
        return Button {
            model.selectPeriod(period)
        } label: {
            Text(period.title)
                .font(AppTypography.secondary.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AppColor.ink : AppColor.titanium)
                .lineLimit(1)
                .padding(.bottom, 6)
                .overlay(alignment: .bottom) {
                    if isSelected {
                        Capsule()
                            .fill(AppColor.brand)
                            .frame(height: 2)
                            .matchedGeometryEffect(id: "leaderboardPeriodSelection", in: periodSelectionNamespace)
                    }
                }
                .padding(.horizontal, AppSpacing.sm)
                .frame(minHeight: AppControlSize.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityLabel(period.title)
    }

    private var scopeNote: some View {
        Text("仅统计台币订单")
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium2Text)
            .lineLimit(1)
            .accessibilityLabel("仅统计台币订单，金额单位新台币 NT$")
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
                .frame(
                    minHeight: loadedContentHeight > 0 ? loadedContentHeight : nil,
                    alignment: .top
                )
        }
    }

    private func loaded(_ snapshot: LeaderboardSnapshot) -> some View {
        let rest = Array(snapshot.items.dropFirst(3))
        let outside = snapshot.currentUserOutsideTop
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            podium(snapshot)

            if !rest.isEmpty || outside != nil {
                hairline

                VStack(spacing: 0) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, item in
                        leaderboardRow(item)
                        if index < rest.count - 1 {
                            rowDivider
                        }
                    }
                    if let outside {
                        myRankSeparator
                        leaderboardRow(outside, emphasizedRank: true)
                    }
                }
            }

            footer(snapshot)
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newValue in
            if abs(newValue - loadedContentHeight) > 0.5 {
                loadedContentHeight = newValue
            }
        }
    }

    private var hairline: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }

    /// 列表行分割线：起点对齐头像左缘（行内边距 4 + 名次列宽 24 + 间距 8），右端与当前用户高亮块对齐。
    private var rowDivider: some View {
        Rectangle()
            .fill(AppColor.hair)
            .frame(height: 0.5)
            .padding(.leading, AppSpacing.xs + 24 + AppSpacing.sm)
            .padding(.trailing, AppSpacing.xs)
            .accessibilityHidden(true)
    }

    /// 榜外当前用户行前的「我的排名」分隔，避免紧接第 12 名时被误读成第 13 名。
    private var myRankSeparator: some View {
        HStack(spacing: AppSpacing.sm) {
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
            Text("我的排名")
                .font(AppTypography.captionSmall.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .fixedSize()
            Rectangle()
                .fill(AppColor.hair)
                .frame(height: 0.5)
        }
        .padding(.vertical, AppSpacing.sm)
        .padding(.horizontal, AppSpacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("我的排名")
    }

    // MARK: - 领奖台

    /// 领奖台名次视觉：环色、奖牌内盘底色与首字/金额前景色分离，避免金铜同属橙色系难以区分。
    private struct PodiumStyle {
        let ring: Color
        let faceBackground: Color
        let faceForeground: Color
        let amountForeground: Color
    }

    private func podiumStyle(_ rank: Int) -> PodiumStyle {
        switch rank {
        case 1:
            PodiumStyle(
                ring: AppColor.podiumGold,
                faceBackground: AppColor.podiumGoldWash,
                faceForeground: AppColor.podiumGoldForeground,
                amountForeground: AppColor.podiumGoldForeground
            )
        case 2:
            PodiumStyle(
                ring: AppColor.podiumSilver,
                faceBackground: AppColor.podiumSilverWash,
                faceForeground: AppColor.podiumSilverForeground,
                amountForeground: AppColor.ink
            )
        default:
            PodiumStyle(
                ring: AppColor.podiumBronze,
                faceBackground: AppColor.podiumBronzeWash,
                faceForeground: AppColor.podiumBronzeForeground,
                amountForeground: AppColor.ink
            )
        }
    }

    private func podium(_ snapshot: LeaderboardSnapshot) -> some View {
        let first = snapshot.items.first
        let second = snapshot.items.count > 1 ? snapshot.items[1] : nil
        let third = snapshot.items.count > 2 ? snapshot.items[2] : nil
        return HStack(alignment: .bottom, spacing: AppSpacing.sm) {
            podiumSlot(item: second, rank: 2, avatarSize: 54)
            podiumSlot(item: first, rank: 1, avatarSize: 72)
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
        let style = podiumStyle(rank)
        return VStack(spacing: AppSpacing.xs) {
            if let item {
                medal(item: item, rank: rank, style: style, avatarSize: avatarSize)
                    .padding(.top, rank == 1 ? 25 : 11)

                HStack(spacing: 4) {
                    Text(item.displayName)
                        .font(
                            rank == 1
                                ? AppTypography.caption.weight(.semibold)
                                : AppTypography.captionSmall.weight(.medium)
                        )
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
                .frame(maxWidth: .infinity)

                Text(HomeFormatting.formatLeaderboardAmount(item.amount))
                    .font(AppTypography.captionSmall.weight(.semibold).monospacedDigit())
                    .foregroundStyle(item.amount == 0 ? AppColor.titanium2Text : style.amountForeground)
                    .lineLimit(1)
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
        style: PodiumStyle,
        avatarSize: CGFloat
    ) -> some View {
        ZStack {
            Circle()
                .fill(AppColor.tile)
            HomeRemoteAvatarView(
                displayName: item.displayName,
                avatarUrl: item.avatarUrl,
                imageStore: imageStore,
                size: avatarSize - 10,
                fallbackBackground: style.faceBackground,
                fallbackForeground: style.faceForeground
            )
        }
        .frame(width: avatarSize, height: avatarSize)
        .background {
            if rank == 1 {
                // 第一名背后极浅金色柔光，强化冠军层级但不遮挡卡片内容。
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                AppColor.podiumGoldWash,
                                AppColor.podiumGoldWash.opacity(0),
                            ],
                            center: .center,
                            startRadius: 18,
                            endRadius: 66
                        )
                    )
                    .frame(width: 132, height: 132)
                    .accessibilityHidden(true)
            }
        }
        .overlay {
            Circle()
                .strokeBorder(style.ring, lineWidth: rank == 1 ? 3 : 2.5)
        }
        .overlay(alignment: .top) {
            Text("\(rank)")
                .font(AppTypography.captionSmall.weight(.bold))
                .foregroundStyle(AppColor.ink)
                .frame(width: 22, height: 22)
                .background(AppColor.surface, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(style.ring, lineWidth: 1.5)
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
                .layoutPriority(1)
        }
        .padding(.vertical, AppSpacing.xs)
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
        QsInnerTile(padding: AppSpacing.sm, cornerRadius: AppRadius.innerTile) {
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
    }

    private func footerMemberCount(_ snapshot: LeaderboardSnapshot) -> some View {
        Text(participantSummary(snapshot))
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium)
    }

    /// 参与人数超过榜单返回条数时明确标注仅展示前 N 名，避免「共 N 位成员上榜」与列表行数不一致。
    private func participantSummary(_ snapshot: LeaderboardSnapshot) -> String {
        if snapshot.participantCount > snapshot.items.count {
            return "共 \(snapshot.participantCount) 位成员 · 展示前 \(snapshot.items.count) 名"
        }
        return "共 \(snapshot.participantCount) 位成员上榜"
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
        }
        .accessibilityElement(children: .combine)
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(alignment: .bottom, spacing: AppSpacing.sm) {
                ForEach(Array([54.0, 72.0, 54.0].enumerated()), id: \.offset) { _, size in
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
            ForEach(0..<(loadedContentHeight > 0 ? 9 : 5), id: \.self) { _ in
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
