import DesignSystem
import Home
import SwiftUI

/// 首页业绩目标卡：本月/年度双进度条、已完成/目标与距离差额，支持自助设置目标入口。
///
/// 视觉上以双线性进度条替代 Web 的绿/蓝双环，避免使用被规范禁止的蓝色图表主色，
/// 并让大字号与窄屏布局保持可读；团队视角、仅参与人、无权限等状态与 Web 保持一致。
struct SalesTargetCard: View {
    let gate: SalesTargetGateModel
    let canRead: Bool
    let canViewTeam: Bool

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            if !canRead {
                VStack(alignment: .leading, spacing: AppSpacing.xs) {
                    HomeCardHeader(title: "业绩目标")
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
                HomeCardHeader(title: "业绩目标")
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
            VStack(alignment: .leading, spacing: AppSpacing.md) {
                HomeCardHeader(title: "业绩目标")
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

        VStack(alignment: .leading, spacing: AppSpacing.md) {
            header(targets: targets, isTeamView: isTeamView)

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
                progressSection(targets: targets, isTeamView: isTeamView)
                deltaSection(targets: targets, isTeamView: isTeamView)
            }
        }
    }

    private func header(targets: SalesTargetsSnapshot, isTeamView: Bool) -> some View {
        HomeCardHeader(title: "业绩目标") {
            HStack(spacing: AppSpacing.sm) {
                if isTeamView {
                    QsStatusTag("运营团队", tone: .success)
                }
                if gate.canEditTarget {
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
        }
    }

    private func progressSection(targets: SalesTargetsSnapshot, isTeamView: Bool) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.md) {
            progressRow(
                period: .month,
                title: "本月",
                accent: AppColor.brand,
                targets: targets,
                isTeamView: isTeamView
            )
            progressRow(
                period: .year,
                title: "年度",
                accent: AppColor.ink,
                targets: targets,
                isTeamView: isTeamView
            )
        }
    }

    private func progressRow(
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

        return VStack(alignment: .leading, spacing: AppSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(AppTypography.secondary.weight(.medium))
                        .foregroundStyle(AppColor.titanium)
                }

                Spacer(minLength: AppSpacing.xs)

                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(hasPercent ? HomeFormatting.formatPercentValue(rawPercent) : "—")
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(hasPercent ? accent : AppColor.titanium2Text)
                    if hasPercent {
                        Text("%")
                            .font(AppTypography.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(title)进度 \(HomeFormatting.formatPercent(rawPercent))")
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppColor.tile)
                    if fraction > 0 {
                        Capsule()
                            .fill(accent)
                            .frame(width: max(proxy.size.width * fraction, 0))
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)

            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.xs) {
                Text("已完成 \(HomeFormatting.formatTwdAmount(achieved))")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                Spacer(minLength: AppSpacing.xs)
                if let target {
                    Text("目标 \(HomeFormatting.formatTwdAmount(target))")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium)
                }
                else {
                    Text(unsetTargetTitle(period: period, isTeamView: isTeamView))
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColor.titanium2Text)
                        .multilineTextAlignment(.trailing)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func deltaSection(targets: SalesTargetsSnapshot, isTeamView: Bool) -> some View {
        QsInnerTile(padding: AppSpacing.md, cornerRadius: AppRadius.innerTile) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                HStack(spacing: 6) {
                    Image(systemName: "flag.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppColor.warning)
                        .accessibilityHidden(true)
                    Text("距离差额")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColor.titanium)
                }
                HStack(alignment: .top, spacing: AppSpacing.md) {
                    deltaColumn(title: "本月", period: .month, targets: targets)
                    Rectangle()
                        .fill(AppColor.hair)
                        .frame(width: 0.5, height: 36)
                        .accessibilityHidden(true)
                    deltaColumn(title: "年度", period: .year, targets: targets)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isTeamView ? "运营团队距离差额" : "距离差额")
    }

    private func deltaColumn(
        title: String,
        period: SalesPerformancePeriod,
        targets: SalesTargetsSnapshot
    ) -> some View {
        VStack(alignment: .leading, spacing: AppSpacing.xs) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium)
            deltaValue(period: period, targets: targets)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func deltaValue(period: SalesPerformancePeriod, targets: SalesTargetsSnapshot) -> some View {
        if targets.targetAmount(for: period) != nil {
            if targets.isOverachieved(for: period) {
                HStack(spacing: AppSpacing.xs) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)
                    Text("超额完成")
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.brand)
                }
            }
            else {
                Text(HomeFormatting.formatTwdAmount(targets.remainingAmount(for: period)))
                    .font(AppTypography.secondary.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AppColor.warning)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        else {
            Text("—")
                .font(AppTypography.secondary.weight(.semibold))
                .foregroundStyle(AppColor.titanium2Text)
        }
    }

    private func unsetTargetTitle(period: SalesPerformancePeriod, isTeamView: Bool) -> String {
        switch period {
        case .month:
            return isTeamView ? "运营团队尚未设置本月目标" : "未设置本月目标"
        case .year:
            return isTeamView ? "运营团队尚未设置年度目标" : "未设置年度目标"
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: AppSpacing.lg) {
            ForEach(0..<2, id: \.self) { _ in
                VStack(alignment: .leading, spacing: AppSpacing.sm) {
                    HStack {
                        HomeSkeletonBlock(width: 52, height: 14)
                        Spacer(minLength: 0)
                        HomeSkeletonBlock(width: 72, height: 22)
                    }
                    HomeSkeletonBlock(height: 8, cornerRadius: 4)
                    HomeSkeletonBlock(width: 180, height: 12)
                }
            }
            HomeSkeletonBlock(height: 64, cornerRadius: AppRadius.innerTile)
        }
        .accessibilityHidden(true)
    }
}
