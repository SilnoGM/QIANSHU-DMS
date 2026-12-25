import DesignSystem
import Home
import SwiftUI

/// 首页业绩目标卡：顶部图标标题 + 本月/年度两行进度（完成率、进度条、已完成/目标、差额胶囊）。
///
/// 版面参考移动端设计稿：本月用品牌绿、年度用墨色，差额不再单独成块而是行内胶囊；
/// 团队标签、设置目标入口、无权限/仅参与人/加载与错误状态保持原有业务语义不变。
struct SalesTargetCard: View {
    let gate: SalesTargetGateModel
    let canRead: Bool
    let canViewTeam: Bool

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingHero) {
            if !canRead {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    cardHeader { EmptyView() }
                    HomeCardStateView(
                        systemImage: "shield.slash",
                        title: "当前账号没有查看业绩目标的权限"
                    )
                }
            }
            else {
                permittedContent
            }
        }
        .task {
            await gate.loadInitialIfNeeded()
        }
    }

    @ViewBuilder
    private var permittedContent: some View {
        if let targets = gate.targets {
            loadedContent(targets)
        }
        else if let error = gate.errorMessage {
            VStack(alignment: .leading, spacing: AppSpacing.xs) {
                cardHeader { EmptyView() }
                HomeCardStateView(
                    systemImage: "exclamationmark.triangle",
                    title: error,
                    tone: .destructive,
                    retryTitle: "重试"
                ) {
                    Task {
                        await gate.refreshTargets(showLoading: true, presentGate: true)
                    }
                }
            }
        }
        else {
            VStack(alignment: .leading, spacing: AppSpacing.lg) {
                cardHeader { EmptyView() }
                skeleton
            }
        }
    }

    @ViewBuilder
    private func loadedContent(_ targets: SalesTargetsSnapshot) -> some View {
        let isTeamView = HomeTargetLogic.isTeamView(
            isParticipant: targets.isParticipant,
            canViewTeam: canViewTeam
        )
        let isParticipantOnly = !targets.isParticipant && !isTeamView

        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            cardHeader {
                if isTeamView {
                    QsStatusTag("运营团队", tone: .success)
                }
                else if gate.canEditTarget {
                    Button {
                        gate.openSelfEditor()
                    } label: {
                        Text("设置目标")
                            .font(AppTypography.secondary.weight(.semibold))
                            .foregroundStyle(AppColor.brand)
                            .padding(.horizontal, AppSpacing.md)
                            .frame(minHeight: AppControlSize.minimumTouchTarget)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("设置目标")
                }
            }

            if let error = gate.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task {
                        await gate.refreshTargets(showLoading: false, presentGate: false)
                    }
                })
            }

            if isParticipantOnly {
                HomeCardStateView(
                    systemImage: "shield.checkered",
                    title: "仅运营人员设置业绩目标"
                )
            }
            else {
                VStack(alignment: .leading, spacing: AppSpacing.lg) {
                    targetRow(
                        period: .month,
                        title: "本月目标",
                        accent: AppColor.brand,
                        targets: targets,
                        isTeamView: isTeamView
                    )
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(height: 0.5)
                        .accessibilityHidden(true)
                    targetRow(
                        period: .year,
                        title: "年度目标",
                        accent: AppColor.ink,
                        targets: targets,
                        isTeamView: isTeamView
                    )
                }
            }
        }
    }

    private func cardHeader<Trailing: View>(
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            Image(systemName: "target")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppColor.brand)
                .frame(width: 30, height: 30)
                .background(
                    AppColor.brandWash,
                    in: RoundedRectangle(cornerRadius: AppRadius.iconWell, style: .continuous)
                )
                .accessibilityHidden(true)

            Text("业绩目标")
                .font(AppTypography.sectionTitle)
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: AppSpacing.xs)

            trailing()
        }
    }

    private func targetRow(
        period: SalesPerformancePeriod,
        title: String,
        accent: Color,
        targets: SalesTargetsSnapshot,
        isTeamView: Bool
    ) -> some View {
        let rawPercent = targets.progressPercent(for: period)
        let hasPercent = rawPercent != nil
        let fraction = HomeFormatting.clampProgressPercent(rawPercent) / 100
        let achieved = targets.achievedAmount(for: period)
        let target = targets.targetAmount(for: period)
        let remaining = targets.remainingAmount(for: period)
        let overachieved = targets.isOverachieved(for: period)
        let timeProgress = HomeCalendarLogic.timeProgressFraction(
            for: period,
            monthStart: targets.monthStart,
            yearStart: targets.yearStart
        )

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .center, spacing: AppSpacing.sm) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(accent)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                }

                Spacer(minLength: AppSpacing.xs)

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(hasPercent ? HomeFormatting.formatPercentValue(rawPercent) : "—")
                        .font(.title2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(hasPercent ? accent : AppColor.titanium2Text)
                    if hasPercent {
                        Text("%")
                            .font(AppTypography.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppColor.hair)
                        .frame(height: 8)
                    if fraction > 0 {
                        Capsule()
                            .fill(accent)
                            .frame(width: max(proxy.size.width * fraction, 0), height: 8)
                    }
                    // 时间进度刻度线：极细竖线（亮色浅灰、暗色浅白），仅作时间参照，不加说明文字。
                    if let timeProgress {
                        Capsule()
                            .fill(AppColor.ink.opacity(0.22))
                            .frame(width: 1.5, height: 12)
                            .offset(x: timeTickOffset(width: proxy.size.width, fraction: timeProgress))
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: proxy.size.width, height: 8, alignment: .leading)
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack(alignment: .center, spacing: AppSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(HomeFormatting.formatTwdAmount(achieved))
                        .font(AppTypography.accountName.monospacedDigit())
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(" / ")
                        .font(AppTypography.secondary)
                        .foregroundStyle(AppColor.titanium2Text)
                    Text(targetDisplayText(target))
                        .font(AppTypography.secondary)
                        .foregroundStyle(target == nil ? AppColor.titanium2Text : AppColor.titanium)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Spacer(minLength: AppSpacing.xs)

                deltaChip(
                    target: target,
                    remaining: remaining,
                    overachieved: overachieved
                )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(
            title: title,
            rawPercent: rawPercent,
            achieved: achieved,
            target: target,
            remaining: remaining,
            overachieved: overachieved,
            isTeamView: isTeamView
        ))
    }

    /// 目标金额去掉币种前缀（已完成保留 NT$，目标只显示「1,700万」风格）。
    private func targetDisplayText(_ target: Decimal?) -> String {
        guard let target else {
            return "未设置"
        }
        let full = HomeFormatting.formatTwdAmount(target)
        return full.hasPrefix("NT$") ? String(full.dropFirst(3)) : full
    }

    /// 时间进度刻度线的横向偏移：按进度条宽度映射并限制在轨道内，避免 0%/100% 时越界。
    private func timeTickOffset(width: CGFloat, fraction: Double) -> CGFloat {
        let tickWidth: CGFloat = 1.5
        let clamped = min(max(fraction, 0), 1)
        return max(0, min(width - tickWidth, width * CGFloat(clamped) - tickWidth / 2))
    }

    @ViewBuilder
    private func deltaChip(
        target: Decimal?,
        remaining: Decimal?,
        overachieved: Bool
    ) -> some View {
        if target == nil {
            Text("未设目标")
                .font(AppTypography.caption.weight(.semibold))
                .foregroundStyle(AppColor.titanium)
                .padding(.horizontal, AppSpacing.sm)
                .padding(.vertical, 5)
                .background(AppColor.tile, in: Capsule())
                .fixedSize()
        }
        else if overachieved {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
                Text("超额完成")
            }
            .font(AppTypography.caption.weight(.semibold))
            .foregroundStyle(AppColor.brand)
            .padding(.horizontal, AppSpacing.sm)
            .padding(.vertical, 5)
            .background(AppColor.brandWash, in: Capsule())
            .fixedSize()
        }
        else {
            Text("差 \(HomeFormatting.formatTwdAmount(remaining))")
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.warning)
                .padding(.horizontal, AppSpacing.sm)
                .padding(.vertical, 5)
                .background(AppColor.warningWash, in: Capsule())
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(1)
        }
    }

    private func accessibilityLabel(
        title: String,
        rawPercent: String?,
        achieved: Decimal,
        target: Decimal?,
        remaining: Decimal?,
        overachieved: Bool,
        isTeamView: Bool
    ) -> String {
        guard let target else {
            let scope = isTeamView ? "运营团队" : ""
            return "\(title)，\(scope)尚未设置目标，已完成 \(HomeFormatting.formatTwdAmount(achieved))"
        }
        let percentText = HomeFormatting.formatPercent(rawPercent)
        if overachieved {
            return "\(title)，完成率 \(percentText)，已完成 \(HomeFormatting.formatTwdAmount(achieved))，目标 \(targetDisplayText(target))，已超额完成"
        }
        return "\(title)，完成率 \(percentText)，已完成 \(HomeFormatting.formatTwdAmount(achieved))，目标 \(targetDisplayText(target))，还差 \(HomeFormatting.formatTwdAmount(remaining))"
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack {
                        HomeSkeletonBlock(width: 76, height: 14)
                        Spacer(minLength: 0)
                        HomeSkeletonBlock(width: 72, height: 22)
                    }
                    HomeSkeletonBlock(height: 8, cornerRadius: 4)
                    HStack {
                        HomeSkeletonBlock(width: 170, height: 16)
                        Spacer(minLength: 0)
                        HomeSkeletonBlock(width: 96, height: 24, cornerRadius: AppRadius.small)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
