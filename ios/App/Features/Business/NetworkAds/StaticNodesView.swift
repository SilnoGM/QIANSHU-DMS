import Auth
import DesignSystem
import NetworkAds
import SwiftUI

/// 运营工作台「网络与广告 > 静态代理」页：本人静态节点、状态筛选、倒计时与配置复制。
struct StaticNodesView: View {
    let session: AppSession
    let context: AuthContext
    let onOpenRenewal: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var model: StaticNodesModel

    init(session: AppSession, context: AuthContext, onOpenRenewal: @escaping (String) -> Void) {
        self.session = session
        self.context = context
        self.onOpenRenewal = onOpenRenewal
        _model = State(initialValue: StaticNodesModel(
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
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                pageContent(now: model.currentNow(at: timeline.date))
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
                accessibilityLabel: "刷新静态节点",
                isDisabled: model.isLoading || model.isRefreshing
            ) {
                Task { await model.refresh() }
            }
        }
        .padding(.horizontal, AppSpacing.pageHorizontal)
        .padding(.vertical, AppSpacing.sm)
    }

    private func pageContent(now: Date) -> some View {
        let counts = model.counts(at: now)
        let visible = model.visibleNodes(at: now)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: AppSpacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: AppSpacing.sm) {
                    Text("静态节点")
                        .font(AppTypography.largeTitle)
                        .foregroundStyle(AppColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if model.hasLoaded {
                        Text("共 \(model.nodes.count) 条")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColor.titanium)
                            .monospacedDigit()
                    }
                }

                if let notice = model.noticeMessage {
                    SalesOrderFormNotice(style: .success, message: notice)
                }

                if !model.isLoading, let error = model.errorMessage, !model.nodes.isEmpty {
                    QsErrorBanner(error, onRetry: {
                        Task { await model.retry() }
                    })
                }

                if let error = model.errorMessage, model.nodes.isEmpty {
                    QsEmptyState(
                        title: "静态节点加载失败",
                        message: error,
                        systemImage: "exclamationmark.triangle",
                        actionTitle: "重试",
                        action: {
                            Task { await model.retry() }
                        }
                    )
                    .padding(.top, AppSpacing.xl)
                }
                else if !model.hasLoaded || (model.isLoading && model.nodes.isEmpty) {
                    QsLoadingView("正在加载静态节点…")
                        .frame(maxWidth: .infinity)
                        .padding(.top, AppSpacing.xxl)
                }
                else if model.nodes.isEmpty {
                    QsEmptyState(
                        title: "尚未分配静态节点",
                        message: "请联系采运管理员在 IPFoxy 静态节点页面绑定。",
                        systemImage: "server.rack"
                    )
                    .padding(.top, AppSpacing.xl)
                }
                else {
                    if model.expiringCount(at: now) > 0 {
                        expiringAlert(count: model.expiringCount(at: now))
                    }
                    filterTabs(counts: counts)
                    if visible.isEmpty {
                        QsEmptyState(
                            title: "当前视图没有节点",
                            message: "切换状态页签查看其他节点。",
                            systemImage: "line.3.horizontal.decrease.circle"
                        )
                        .padding(.top, AppSpacing.lg)
                    }
                    else {
                        LazyVStack(spacing: AppSpacing.sm) {
                            ForEach(visible) { node in
                                StaticNodeCard(
                                    node: node,
                                    now: now,
                                    canCreateRenewal: model.canCreateRenewal,
                                    onCopy: { _ = model.copyConfig(node) },
                                    onRenew: { onOpenRenewal(node.id) }
                                )
                            }
                        }
                    }
                }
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

    private func expiringAlert(count: Int) -> some View {
        let description = model.canCreateRenewal
            ? "请在需要续费的节点卡片点击「续费」提交续费申请，财务付款后由采运管理员在 IPFoxy 续费并重新同步。"
            : "请联系管理员在 IPFoxy 续费并重新同步。"
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(AppColor.warning)
                Text(NetworkAdsLogic.expiringAlertTitle(count: count))
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(AppColor.ink)
            }
            Text(description)
                .font(AppTypography.captionSmall)
                .foregroundStyle(AppColor.titanium)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppSpacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppColor.warningWash, in: RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppRadius.innerTile, style: .continuous)
                .strokeBorder(AppColor.warningBorder, lineWidth: 0.75)
        }
    }

    private func filterTabs(counts: [ProxyNodeFilter: Int]) -> some View {
        QsSegmentedTabs(
            options: ProxyNodeFilter.allCases.map { filter in
                QsSegmentedTabOption(title: "\(filter.title) \(counts[filter] ?? 0)", value: filter)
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

/// 静态节点卡片：地区/协议/类型标签、配置复制、倒计时与续费入口。
private struct StaticNodeCard: View {
    let node: ProxyNode
    let now: Date
    let canCreateRenewal: Bool
    let onCopy: () -> Void
    let onRenew: () -> Void

    private var status: ProxyNodeStatus {
        NetworkAdsLogic.resolveProxyNodeStatus(expiresAt: node.expiresAt, now: now)
    }

    private var canCopy: Bool {
        NetworkAdsLogic.isProxyNodeCredentialAvailable(node)
    }

    private var renewDisabledReason: String? {
        NetworkAdsLogic.proxyNodeRenewDisabledReason(node)
    }

    var body: some View {
        QsContentCard(padding: AppSpacing.cardPaddingCompact) {
            VStack(alignment: .leading, spacing: AppSpacing.sm) {
                header
                identity
                expiryRow
                if let reason = renewDisabledReason, canCreateRenewal {
                    Text(reason)
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.destructive)
                }
                if !canCopy {
                    Text("凭据不可用，请重新维护或同步")
                        .font(AppTypography.captionSmall)
                        .foregroundStyle(AppColor.titanium2Text)
                }
                Rectangle()
                    .fill(AppColor.hair)
                    .frame(height: 0.5)
                footer
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: AppSpacing.xs) {
                HStack(spacing: 4) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(AppColor.brand)
                        .accessibilityHidden(true)
                    Text(NetworkAdsLogic.proxyNodeCountryLabel(node))
                        .font(AppTypography.captionSmall.weight(.medium))
                        .foregroundStyle(AppColor.ink)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(AppColor.tile, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(AppColor.hair, lineWidth: 0.75)
                }

                SalesOrderFormBadge(
                    title: node.proto,
                    style: SalesOrderTagStyle(
                        foreground: AppColor.info,
                        background: AppColor.infoWash,
                        border: AppColor.infoBorder
                    )
                )

                Spacer(minLength: 0)

                if canCreateRenewal {
                    Button(action: onRenew) {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                            Text("续费")
                                .font(AppTypography.caption.weight(.semibold))
                        }
                        .foregroundStyle(renewDisabledReason == nil ? AppColor.brand : AppColor.titanium2Text)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(AppColor.surface, in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppColor.hair, lineWidth: 0.75)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(renewDisabledReason != nil)
                    .accessibilityLabel("\(node.host) 续费")
                }
            }

            HStack(alignment: .center, spacing: AppSpacing.xs) {
                Text(NetworkAdsLogic.proxyNodeTypeMeta(node))
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
                if node.vendorMissing {
                    SalesOrderFormBadge(
                        title: "供应商侧不可见",
                        style: SalesOrderTagStyle(
                            foreground: AppColor.warning,
                            background: AppColor.warningWash,
                            border: AppColor.warningBorder
                        )
                    )
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: AppSpacing.xs) {
                Text(node.host)
                    .font(.system(size: 21, weight: .semibold, design: .monospaced))
                    .foregroundStyle(AppColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(canCopy ? AppColor.brand : AppColor.titanium2Text)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canCopy)
                .accessibilityLabel("复制完整配置")
                Spacer(minLength: 0)
            }
            if let publicIP = NetworkAdsLogic.proxyNodePublicIPLabel(node) {
                Text(publicIP)
                    .font(AppTypography.captionSmall)
                    .foregroundStyle(AppColor.titanium2Text)
            }
        }
    }

    private var expiryRow: some View {
        HStack(alignment: .center, spacing: AppSpacing.sm) {
            let style = status.tone.tagStyle
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.system(size: 11, weight: .semibold))
                Text(NetworkAdsLogic.formatCountdown(expiresAt: node.expiresAt, now: now))
                    .font(AppTypography.caption.weight(.semibold).monospacedDigit())
            }
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(style.background, in: Capsule())
            .overlay {
                Capsule().strokeBorder(style.border, lineWidth: 0.75)
            }
            Spacer(minLength: 0)
            Text("到期 \(NetworkAdsLogic.formatDateTime(node.expiresAt))")
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            if node.boughtAt != nil || node.lastRenewedAt != nil {
                HStack(spacing: AppSpacing.sm) {
                    if let boughtAt = node.boughtAt {
                        Text("购买 \(NetworkAdsLogic.formatDate(boughtAt))")
                    }
                    if node.boughtAt != nil, node.lastRenewedAt != nil {
                        Text("·")
                    }
                    if let lastRenewedAt = node.lastRenewedAt {
                        Text("续费 \(NetworkAdsLogic.formatDate(lastRenewedAt))")
                    }
                }
                .font(AppTypography.captionSmall.monospacedDigit())
                .foregroundStyle(AppColor.titanium2Text)
            }
            HStack(spacing: AppSpacing.xs) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .medium))
                Text("\(node.source == .manual ? "更新于" : "同步于") \(NetworkAdsLogic.formatShortDateTime(node.lastSyncedAt))")
                    .monospacedDigit()
                Spacer(minLength: 0)
            }
            .font(AppTypography.captionSmall)
            .foregroundStyle(AppColor.titanium2Text)
        }
    }
}
