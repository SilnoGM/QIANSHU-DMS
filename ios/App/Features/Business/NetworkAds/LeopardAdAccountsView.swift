import Auth
import DesignSystem
import NetworkAds
import SwiftUI

/// 运营工作台「网络与广告 > 猎豹广告户」页：本人绑定账户、风险筛选与充值入口。
struct LeopardAdAccountsView: View {
    let session: AppSession
    let context: AuthContext
    let onOpenRecharge: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: LeopardAdAccountsModel

    init(session: AppSession, context: AuthContext, onOpenRecharge: @escaping (String) -> Void) {
        self.session = session
        self.context = context
        self.onOpenRecharge = onOpenRecharge
        _model = State(initialValue: LeopardAdAccountsModel(
            service: session.networkAds,
            permissions: context.permissions,
            onUnauthorized: { @MainActor in
                session.handleSessionExpiry()
            }
        ))
    }

    var body: some View {
        ZStack {
            AirBackground()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                    titleSection
                    if let notice = model.noticeMessage {
                        SalesOrderFormNotice(style: .success, message: notice)
                    }
                    contentSection
                }
                .padding(.horizontal, AppSpacing.pageHorizontal)
                .padding(.top, AppSpacing.sm)
                .padding(.bottom, AppSpacing.xxl)
            }
            .scrollIndicators(.hidden)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable {
                await model.refresh()
            }
        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .qsEnablesInteractivePopGesture()
        .task {
            await model.loadInitialIfNeeded()
        }
        .onDisappear {
            model.cancelNoticeTimer()
        }
    }

    private var topBar: some View {
        HStack(spacing: AppSpacing.sm) {
            QsGlassIconButton(systemImage: "chevron.left", accessibilityLabel: "返回") {
                dismiss()
            }
            Spacer(minLength: 0)
            QsGlassIconButton(
                systemImage: "arrow.clockwise",
                accessibilityLabel: "刷新猎豹广告户",
                isDisabled: model.isLoading || model.isRefreshing
            ) {
                Task { await model.refresh() }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private var titleSection: some View {
        HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
            Text("猎豹广告户")
                .font(AppTypography.largeTitle)
                .foregroundStyle(AppColor.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if model.hasLoaded {
                Text("共 \(model.accounts.count) 条")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColor.titanium)
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        if !model.hasLoaded || (model.isLoading && model.accounts.isEmpty) {
            QsLoadingView("正在加载猎豹广告户…")
                .frame(maxWidth: .infinity)
                .padding(.top, AppSpacing.xxl)
        }
        else if let error = model.errorMessage, model.accounts.isEmpty {
            QsEmptyState(
                title: "加载猎豹广告户失败",
                message: error,
                systemImage: "exclamationmark.triangle",
                actionTitle: "重试",
                action: {
                    Task { await model.retry() }
                }
            )
            .padding(.top, AppSpacing.xl)
        }
        else if model.accounts.isEmpty {
            QsEmptyState(
                title: "暂无绑定的广告账户",
                message: "请联系采运在「猎豹广告户管理」中分配。",
                systemImage: "megaphone"
            )
            .padding(.top, AppSpacing.xl)
        }
        else {
            if let error = model.errorMessage {
                QsErrorBanner(error, onRetry: {
                    Task { await model.retry() }
                })
            }
            filterTabs
            let visible = model.visibleAccounts
            if visible.isEmpty {
                QsEmptyState(
                    title: "当前筛选条件下没有广告账户",
                    message: "切换上方筛选项查看其他账户。",
                    systemImage: "line.3.horizontal.decrease.circle"
                )
                .padding(.top, AppSpacing.lg)
            }
            else {
                LazyVStack(spacing: AppSpacing.sm) {
                    ForEach(visible) { account in
                        LeopardAdAccountCard(
                            account: account,
                            canCreateRecharge: model.canCreateRecharge,
                            onCopy: { _ = model.copyAccountInfo(account) },
                            onRecharge: {
                                let text = model.prepareRechargePasteText(account)
                                onOpenRecharge(text)
                            }
                        )
                    }
                }
            }
        }
    }

    private var filterTabs: some View {
        QsSegmentedTabs(
            options: AdAccountFilter.allCases.map { filter in
                QsSegmentedTabOption(title: "\(filter.title) \(model.counts(for: filter))", value: filter)
            },
            selection: Binding(
                get: { model.selectedFilter },
                set: { model.selectedFilter = $0 }
            ),
            layout: .scrollable,
            style: .brand
        )
    }
}

/// 猎豹广告账户卡片：账户标签/复制、余额与风险指标、花费进度、更新时间与充值入口。
private struct LeopardAdAccountCard: View {
    let account: AdAccount
    let canCreateRecharge: Bool
    let onCopy: () -> Void
    let onRecharge: () -> Void

    private var tier: AdAccountBalanceTier {
        NetworkAdsLogic.adAccountBalanceTier(account)
    }

    private var exhausted: Bool {
        NetworkAdsLogic.isAdAccountExhausted(account)
    }

    private var alertLabel: String? {
        NetworkAdsLogic.adAccountAlertLabel(account)
    }

    private var percent: Int {
        NetworkAdsLogic.adAccountSpendPercent(account)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                identityLine
                metrics
                spendProgress
                footer
            }
        }
        .overlay {
            if exhausted {
                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                    .strokeBorder(AppColor.destructive.opacity(0.4), lineWidth: 1)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: AppSpacing.xs) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: AppSpacing.xs) {
                    Text(account.accountName)
                        .font(AppTypography.secondary.weight(.semibold))
                        .foregroundStyle(AppColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onCopy) {
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppColor.brand)
                            .frame(width: 32, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("复制账户信息")
                }
                HStack(spacing: AppSpacing.xs) {
                    if account.accountSource.isAuthorized {
                        SalesOrderFormBadge(title: "授权户", style: infoBadgeStyle)
                    }
                    if let alertLabel {
                        SalesOrderFormBadge(title: alertLabel, style: dangerBadgeStyle)
                    }
                    if account.freeze == 1 {
                        SalesOrderFormBadge(title: "冻结", style: neutralBadgeStyle)
                    }
                    if account.vendorMissing {
                        SalesOrderFormBadge(title: "未同步", style: neutralBadgeStyle)
                    }
                }
            }
            Spacer(minLength: 0)
            if canCreateRecharge {
                Button(action: onRecharge) {
                    HStack(spacing: 4) {
                        Image(systemName: "wallet.bifold")
                            .font(.system(size: 11, weight: .semibold))
                        Text("充值")
                            .font(AppTypography.caption.weight(.semibold))
                    }
                    .foregroundStyle(AppColor.brand)
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .background(AppColor.surface, in: Capsule())
                    .overlay {
                        Capsule().strokeBorder(AppColor.hair, lineWidth: 0.75)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(account.accountName) 充值")
            }
        }
    }

    private var identityLine: some View {
        HStack(spacing: 4) {
            Text("账户 ID")
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
            Text(account.accountID)
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .truncationMode(.middle)
            WarehouseArrivalCopyButton(text: account.accountID, accessibilityLabel: "广告账户 ID")
            Text("·")
                .foregroundStyle(AppColor.titanium2Text)
            Text(NetworkAdsLogic.displayText(account.companyCN))
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }

    private var metrics: some View {
        HStack(alignment: .top, spacing: AppSpacing.sm) {
            metric(
                title: "可用余额",
                value: NetworkAdsLogic.adAccountUSDText(account.availableBalance),
                tone: tier.foreground,
                emphasized: true
            )
            metric(
                title: "预计可用",
                value: NetworkAdsLogic.adAccountDaysText(account.sustainableDays),
                tone: NetworkAdsLogic.adAccountDaysTone(account.sustainableDays).foreground,
                emphasized: false
            )
            metric(
                title: "7 天日均",
                value: NetworkAdsLogic.adAccountUSDText(account.sevenDayAverage),
                tone: AppColor.ink,
                emphasized: false
            )
            metric(
                title: "DSL 日限额",
                value: NetworkAdsLogic.adAccountDailyLimitText(account.dailySpendLimit),
                tone: AppColor.ink,
                emphasized: false
            )
        }
        .padding(.horizontal, AppSpacing.sm)
        .padding(.vertical, AppSpacing.sm)
        .background(
            AppColor.tile,
            in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
        )
    }

    private func metric(title: String, value: String, tone: Color, emphasized: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium2Text)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(value)
                .font((emphasized ? AppTypography.sectionTitle : AppTypography.secondary).weight(.semibold).monospacedDigit())
                .foregroundStyle(tone)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var spendProgress: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                Text("已花费 \(NetworkAdsLogic.adAccountUSDText(account.amountSpent)) / 限额 \(NetworkAdsLogic.adAccountUSDText(account.spendCap))")
                    .font(AppTypography.captionSmall.monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Text("\(percent)%")
                    .font(AppTypography.captionSmall.weight(.medium).monospacedDigit())
                    .foregroundStyle(AppColor.titanium)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AppColor.tile)
                    Capsule()
                        .fill(tier.foreground)
                        .frame(width: max(0, proxy.size.width * CGFloat(percent) / 100))
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("已花费 \(NetworkAdsLogic.adAccountUSDText(account.amountSpent))，限额 \(NetworkAdsLogic.adAccountUSDText(account.spendCap))，\(percent)%")
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("创建 \(NetworkAdsLogic.formatShortDateTime(account.createdTime))")
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
            Text("数据更新 \(account.vendorUpdatedAt.map(NetworkAdsLogic.formatShortDateTime) ?? "—") · 同步 \(NetworkAdsLogic.formatShortDateTime(account.lastSyncedAt))")
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var infoBadgeStyle: SalesOrderTagStyle {
        SalesOrderTagStyle(foreground: AppColor.info, background: AppColor.infoWash, border: AppColor.infoBorder)
    }

    private var dangerBadgeStyle: SalesOrderTagStyle {
        SalesOrderTagStyle(foreground: AppColor.destructive, background: AppColor.destructiveWash, border: AppColor.destructiveBorder)
    }

    private var neutralBadgeStyle: SalesOrderTagStyle {
        SalesOrderTagStyle(
            foreground: AppColor.titanium,
            background: AppColor.titanium2.opacity(0.16),
            border: AppColor.hair
        )
    }
}
