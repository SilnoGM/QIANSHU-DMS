import DesignSystem
import PersonalFinance
import SwiftUI

/// 资金账户概览卡：余额面板（隐藏/负余额/未开户配色）、开户天数与时间指标、提款操作。
struct FundAccountCard: View {
    let account: FundAccount?
    let isLoading: Bool
    let error: String?
    let canApplyWithdrawal: Bool
    let onRetry: () -> Void
    let onApplyWithdrawal: () -> Void
    let onViewWithdrawals: () -> Void

    @State private var amountVisible = true

    private var hasError: Bool {
        guard let error else { return false }
        return !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        if isLoading {
            QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                QsLoadingView("正在加载个人资金账户…")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, AppSpacing.lg)
            }
        }
        else if hasError {
            QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                QsEmptyState(
                    title: "个人资金账户加载失败",
                    message: error ?? "",
                    systemImage: "exclamationmark.triangle",
                    actionTitle: "重试",
                    action: onRetry
                )
                .frame(maxWidth: .infinity)
            }
        }
        else {
            QsContentCard(padding: AppSpacing.cardPaddingCompact) {
                VStack(alignment: .leading, spacing: AppSpacing.md) {
                    balancePanel
                    if let account {
                        metrics(account)
                        if canApplyWithdrawal {
                            actionRow
                        }
                    }
                    else {
                        Text("账户开通后可查看开户天数、账务更新与提款")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium2Text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - 余额面板

    private var foreground: Color {
        if account == nil {
            return AppColor.onDestructive
        }
        if amountVisible && PersonalFinanceLogic.isNegativeAmount(account?.balance) {
            return AppColor.onWarningFill
        }
        return AppColor.onBrand
    }

    private var panelColor: Color {
        if account == nil {
            return AppColor.destructive
        }
        if amountVisible && PersonalFinanceLogic.isNegativeAmount(account?.balance) {
            return AppColor.warningFill
        }
        return AppColor.brand
    }

    private var balancePanel: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: AppSpacing.md) {
            HStack(spacing: AppSpacing.sm) {
                Image(systemName: "wallet.bifold")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(foreground)
                    .frame(width: 34, height: 34)
                    .background(foreground.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityHidden(true)
                Text("个人资金账户")
                    .font(AppTypography.secondary.weight(.semibold))
                    .foregroundStyle(foreground)
                Spacer(minLength: 0)
            }

            if let account {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 2) {
                        Text("可用余额 (\(account.currency))")
                            .font(AppTypography.captionSmall.weight(.medium))
                            .foregroundStyle(foreground.opacity(0.86))
                        Button {
                            amountVisible.toggle()
                        } label: {
                            Image(systemName: amountVisible ? "eye" : "eye.slash")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(foreground.opacity(0.9))
                                .frame(width: AppControlSize.minimumTouchTarget, height: AppControlSize.minimumTouchTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(amountVisible ? "隐藏金额" : "显示金额")
                    }
                    .padding(.leading, -AppSpacing.xs)

                    if amountVisible {
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(PersonalFinanceLogic.formatCNY(account.balance))
                                .font(.system(size: 30, weight: .bold).monospacedDigit())
                                .foregroundStyle(foreground)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("可用余额 \(account.currency) \(PersonalFinanceLogic.formatCNY(account.balance))")
                    }
                    else {
                        Text(PersonalFinanceLogic.maskedCNY())
                            .font(.system(size: 30, weight: .bold).monospacedDigit())
                            .foregroundStyle(foreground)
                            .lineLimit(1)
                            .accessibilityLabel("金额已隐藏")
                    }
                }
            }
            else {
                Text("未开户或异常，请联系财务")
                    .font(AppTypography.sectionTitle.weight(.semibold))
                    .foregroundStyle(foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(AppSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(panelColor, in: shape)
    }

    // MARK: - 指标

    private func metrics(_ account: FundAccount) -> some View {
        let openedDays = PersonalFinanceLogic.resolveOpenedDays(createdAt: account.createdAt)
        return LazyVGrid(
            columns: [
                GridItem(.flexible(), alignment: .topLeading),
                GridItem(.flexible(), alignment: .topLeading),
                GridItem(.flexible(), alignment: .topLeading),
            ],
            alignment: .leading,
            spacing: AppSpacing.sm
        ) {
            metric(
                systemImage: "calendar",
                title: "开户天数",
                value: "第 \(openedDays) 天",
                hint: "自开户日起按自然日计算"
            )
            metric(
                systemImage: "clock",
                title: "最近账务更新",
                value: PersonalFinanceLogic.formatDate(account.updatedAt),
                secondaryValue: PersonalFinanceLogic.formatTime(account.updatedAt),
                hint: "系统自动同步"
            )
            metric(
                systemImage: "calendar.badge.clock",
                title: "账户开通时间",
                value: PersonalFinanceLogic.formatDate(account.createdAt),
                secondaryValue: PersonalFinanceLogic.formatTime(account.createdAt),
                hint: "首次激活日期"
            )
        }
    }

    private func metric(
        systemImage: String,
        title: String,
        value: String,
        secondaryValue: String? = nil,
        hint: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppColor.brand)
                .frame(width: 28, height: 28)
                .background(AppColor.brandWash, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(2)
            Text(value)
                .font(AppTypography.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(AppColor.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            if let secondaryValue {
                Text(secondaryValue)
                    .font(AppTypography.caption.monospacedDigit())
                    .foregroundStyle(AppColor.ink)
                    .lineLimit(1)
            }
            Text(hint)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 操作

    private var actionRow: some View {
        HStack(spacing: AppSpacing.sm) {
            QsPrimaryButton("申请提款", systemImage: "banknote") {
                onApplyWithdrawal()
            }
            .frame(maxWidth: .infinity)
            QsSecondaryButton("提款记录", systemImage: "clock.arrow.circlepath") {
                onViewWithdrawals()
            }
            .frame(maxWidth: .infinity)
        }
    }
}
